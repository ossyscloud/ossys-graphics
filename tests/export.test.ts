// Inkscape without a display (components/ossys-graphics/ports/inkscape) on the whole stack in Node: a small drawing
// (tests/fixtures/drawing.svg: a white page, a band shaded from red to blue, a green triangle and a word) exported
// to PNG, whose pixels are read back here; to PDF; its objects listed (--query-all); and an edit made by actions
// (the triangle deleted) seen in a second PNG. Skipped when Inkscape is not built (OSSYS_INKSCAPE=1 pnpm ports
// inkscape).
import { existsSync, readdirSync } from "node:fs";
import { inflateSync } from "node:zlib";
import { beforeAll, describe, expect, it } from "vitest";
import { bootStack, FsOpenFlags, out, type Stack } from "@ossys/test-kit";

const built = (p: string) => existsSync(new URL(p, out));
const app = "apps/Graphics/!Inkscape/";
const ready = built(`${app}bin/inkscape`) && built("etc/fonts/fonts.conf") && built("bin/bash");
const fixtures = new URL("fixtures/", import.meta.url);

/** Every file under a directory of the ports' output, by its path in the image. */
function tree(dir: string): string[] {
  if (!built(dir)) return [];
  return (readdirSync(new URL(dir, out), { recursive: true, withFileTypes: true }) as import("node:fs").Dirent[])
    .filter((e) => e.isFile())
    .map((e) => `${e.parentPath}/${e.name}`.slice(new URL(".", out).pathname.length));
}

function files(): Record<string, URL> {
  const f: Record<string, URL> = {};
  for (const p of ["bin/bash", "etc/fonts/fonts.conf", ...tree(app), ...tree("usr/share/fonts/dejavu/"), ...tree("usr/lib/fontconfig/")]) f[p] = new URL(p, out);
  f["tmp/drawing.svg"] = new URL("drawing.svg", fixtures);
  return f;
}

/** A PNG of 8 bits a channel, not interlaced, as rows of RGBA. */
function png(data: Uint8Array): { width: number; height: number; at: (x: number, y: number) => number[] } {
  const view = new DataView(data.buffer, data.byteOffset, data.byteLength);
  expect([...data.subarray(0, 8)]).toEqual([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  let width = 0, height = 0, channels = 0;
  const parts: Uint8Array[] = [];
  for (let at = 8; at < data.length;) {
    const length = view.getUint32(at), type = String.fromCharCode(...data.subarray(at + 4, at + 8));
    const body = data.subarray(at + 8, at + 8 + length);
    if (type === "IHDR") {
      width = view.getUint32(at + 8); height = view.getUint32(at + 12);
      expect(body[8]).toBe(8); expect(body[12]).toBe(0);
      channels = { 2: 3, 6: 4 }[body[9]!] ?? 0;
      expect(channels).not.toBe(0);
    } else if (type === "IDAT") parts.push(body);
    at += 12 + length;
  }
  const raw = inflateSync(Buffer.concat(parts));
  const stride = width * channels, rows = new Uint8Array(stride * height);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)]!, line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
    for (let x = 0; x < stride; x++) {
      const a = x >= channels ? rows[y * stride + x - channels]! : 0, b = y > 0 ? rows[(y - 1) * stride + x]! : 0;
      const c = x >= channels && y > 0 ? rows[(y - 1) * stride + x - channels]! : 0;
      const p = a + b - c, pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
      const predicted = [0, a, b, (a + b) >> 1, pa <= pb && pa <= pc ? a : pb <= pc ? b : c][filter]!;
      rows[y * stride + x] = (line[x]! + predicted) & 255;
    }
  }
  return { width, height, at: (x, y) => [...rows.subarray(y * stride + x * channels, y * stride + x * channels + 3)] };
}

let s: Stack;

beforeAll(async () => {
  if (!ready) return;
  s = await bootStack(files(), {}, { mounts: "/=memfs /dev=devfs /proc=procfs", user: { name: "user", uid: 1000, gid: 1000 } });
}, 300_000);

/** Runs a script with bash from the Supervisor and returns what it printed. */
async function bash(script: string, timeout: number): Promise<string> {
  const f = await s.root.openAtAsync("tmp/script.sh", FsOpenFlags.write | FsOpenFlags.create | FsOpenFlags.truncate, 0o644);
  if (!f.ok) throw new Error(f.error);
  await f.value.writeAsync(new TextEncoder().encode(`cd /tmp\nexport HOME=/home PATH=/bin:/apps/Graphics/!Inkscape/bin\n${script}\n`));
  await f.value.dropAsync();
  return s.run("/bin/bash /tmp/script.sh", timeout);
}

async function read(path: string): Promise<Uint8Array> {
  const f = await s.root.openAtAsync(path, FsOpenFlags.read, 0);
  if (!f.ok) throw new Error(`${path}: ${f.error}`);
  const parts: Uint8Array[] = [];
  for (;;) {
    const r = await f.value.readAsync(1 << 20);
    if (!r.ok) throw new Error(r.error);
    if (r.value.length === 0) break;
    parts.push(r.value.slice());
  }
  await f.value.dropAsync();
  return Buffer.concat(parts);
}

const near = (got: number[], want: number[], by = 40) => got.every((v, i) => Math.abs(v - want[i]!) <= by);

describe.skipIf(!ready)("Inkscape, without a display", () => {
  it("exports a drawing to PNG and PDF, lists its objects, and edits it by actions", async () => {
    const said = await bash([
      "inkscape --export-type=png -o out.png drawing.svg 2>err1; echo png=$?",
      "inkscape --export-type=pdf -o out.pdf drawing.svg 2>err2; echo pdf=$?; read -r -n 5 magic < out.pdf; echo \"$magic\"",
      "inkscape --query-all drawing.svg 2>err3; echo query=$?",
      "inkscape --actions='select-by-id:tri;delete;export-filename:edited.png;export-do' drawing.svg 2>err4; echo actions=$?",
      "for f in err1 err2 err3 err4; do echo \"$(<$f)\"; done",
    ].join("\n"), 900_000);
    expect(said).toContain("png=0\n");
    expect(said).toContain("pdf=0\n%PDF-\n");
    expect(said).toMatch(/^tri,20,50,80,60$/m);
    expect(said).toMatch(/^band,10,10,180,30$/m);
    expect(said).toMatch(/^word,/m);
    expect(said).toContain("query=0\n");
    expect(said).toContain("actions=0\n");

    const picture = png(await read("tmp/out.png"));
    expect([picture.width, picture.height]).toEqual([200, 120]);
    expect(near(picture.at(3, 3), [255, 255, 255], 2)).toBe(true); // the page
    expect(near(picture.at(14, 25), [250, 0, 5])).toBe(true); // the band's red end
    expect(near(picture.at(186, 25), [5, 0, 250])).toBe(true); // and its blue one
    expect(near(picture.at(100, 25), [127, 0, 127])).toBe(true); // half way
    expect(near(picture.at(60, 90), [0, 160, 0], 2)).toBe(true); // the triangle
    // The word: black ink somewhere in its box, on white.
    let ink = 0;
    for (let y = 78; y < 102; y++) for (let x = 110; x < 160; x++) if (picture.at(x, y).every((v) => v < 80)) ink++;
    expect(ink).toBeGreaterThan(60);
    expect(ink).toBeLessThan(700);

    const edited = png(await read("tmp/edited.png"));
    expect(near(edited.at(60, 90), [255, 255, 255], 2)).toBe(true); // the triangle is gone
    expect(near(edited.at(14, 25), [250, 0, 5])).toBe(true); // the band is not
  }, 900_000);
});

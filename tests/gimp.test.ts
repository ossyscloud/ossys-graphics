// GEGL and GIMP without a display (components/ossys-graphics/ports/gegl and gimp) on the whole stack in Node.
// GEGL: a graph (load a PNG, gaussian blur, save a PNG) run by gegl-blur, the recipe's small program, on
// tests/fixtures/picture.png (a blue field with a red square), whose pixels are read back here: the square's
// middle still red, the field still blue, its edge a mixture. GIMP: started with no interface on the same picture,
// it knows its plug-ins from the list the application carries (it asks none of them) and loads the picture through
// its PNG plug-in, a second program it talks to over pipes. (GIMP has no way to save from the command line without
// Script-Fu, which is not built: the desktop's spec exports.) Skipped when GIMP is not built (OSSYS_GIMP=1 pnpm
// ports gimp).
import { existsSync, lstatSync, readdirSync } from "node:fs";
import { inflateSync } from "node:zlib";
import { beforeAll, describe, expect, it } from "vitest";
import { bootStack, FsOpenFlags, out, type Stack } from "@ossys/test-kit";

const built = (p: string) => existsSync(new URL(p, out));
const app = "apps/Graphics/!GIMP/";
const blur = new URL("../gegl-tools/gegl-blur", out);
const ready = built(`${app}bin/gimp-3.2`) && existsSync(blur) && built("bin/bash");
const plugins = `${app}lib/gimp/3.0/plug-ins/`;

/** Every file under a directory of the ports' output, by its path in the image (links apart). */
function tree(dir: string): string[] {
  return (readdirSync(new URL(dir, out), { recursive: true, withFileTypes: true }) as import("node:fs").Dirent[])
    .filter((e) => e.isFile())
    .map((e) => `${e.parentPath}/${e.name}`.slice(new URL(".", out).pathname.length));
}

/** A PNG of 8 bits a channel, not interlaced, as rows of RGB or RGBA. */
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
  const files: Record<string, URL> = { "bin/bash": new URL("bin/bash", out), "bin/gegl-blur": blur, "tmp/picture.png": new URL("fixtures/picture.png", import.meta.url) };
  // GIMP's programs and configuration, and of its data only the tags, which a first start copies (it is started with --no-data).
  for (const dir of ["bin/", "etc/", "lib/", "share/gimp/3.0/tags/"]) for (const p of tree(app + dir)) files[p] = new URL(p, out);
  s = await bootStack(files, {}, { mounts: "/=memfs /dev=devfs /proc=procfs", user: { name: "user", uid: 1000, gid: 1000 } });
  // Each plug-in's place holds a link to the one program they all are.
  await s.root.createDirAtAsync(plugins.slice(0, -1), 0o755);
  for (const name of readdirSync(new URL(plugins, out))) {
    expect(lstatSync(new URL(`${plugins}${name}/${name}`, out)).isSymbolicLink()).toBe(true);
    await s.root.createDirAtAsync(plugins + name, 0o755);
    await s.root.symlinkAtAsync("../../../../../bin/gimp-plug-ins", `${plugins}${name}/${name}`);
  }
}, 300_000);

/** Runs a script with bash from the Supervisor and returns what it printed. */
async function bash(script: string, timeout: number): Promise<string> {
  const f = await s.root.openAtAsync("tmp/script.sh", FsOpenFlags.write | FsOpenFlags.create | FsOpenFlags.truncate, 0o644);
  if (!f.ok) throw new Error(f.error);
  await f.value.writeAsync(new TextEncoder().encode(`cd /tmp\nexport HOME=/home PATH=/bin GSETTINGS_BACKEND=memory\n${script}\n`));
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

const near = (got: number[], want: number[], by = 25) => got.every((v, i) => Math.abs(v - want[i]!) <= by);

describe.skipIf(!ready)("GEGL and GIMP, without a display", () => {
  it("GEGL blurs a picture: a graph of three operations, the pixels read back", async () => {
    const said = await bash("gegl-blur picture.png out.png 6; echo blur=$?", 300_000);
    expect(said).toContain("blur=0\n");
    expect(Number(/^operations (\d+)$/m.exec(said)?.[1])).toBeGreaterThan(150);
    const image = png(await read("tmp/out.png"));
    expect([image.width, image.height]).toEqual([640, 400]);
    // The fixture: red from 60 to 180 each way, on blue. Far from the edge nothing has changed; on it, half of each.
    expect(near(image.at(120, 120), [220, 30, 30])).toBe(true);
    expect(near(image.at(400, 300), [40, 90, 200])).toBe(true);
    const edge = image.at(60, 120);
    expect(edge[0]).toBeGreaterThan(90); expect(edge[0]).toBeLessThan(180);
    expect(edge[2]).toBeGreaterThan(70); expect(edge[2]).toBeLessThan(160);
    console.log(said.trim().split("\n").filter((l) => /seconds|threads|operations/.test(l)).join("; "));
  }, 400_000);

  it("GIMP starts with no interface, asks none of its plug-ins what they offer, and loads a PNG through one", async () => {
    const said = await bash("'/apps/Graphics/!GIMP/bin/gimp-3.2' --verbose --console-messages --no-interface --no-data --no-fonts --no-splash --quit picture.png 2>&1; echo gimp=$?", 600_000);
    expect(said).toContain("gimp=0\n");
    expect(said).not.toMatch(/Querying plug-in/);
    // (The PNG plug-in says, as every plug-in does when it is run, that it has no translations.)
    expect(said).toMatch(/^\[file-png-load\] /m);
  }, 700_000);
});

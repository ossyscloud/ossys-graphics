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

/** WebP pictures of 48 by 32 in three bands of colour, written once with OSSys's own port of libwebp: lossy; lossless, its third band
    half clear above and clear below; and an animation of three frames. */
const WEBP: Record<string, string> = {
  "lossy.webp": "UklGRmwAAABXRUJQVlA4IGAAAACQBACdASowACAAPmEmj0WkIiGdXMwAQAYEswA8vfgH4zfiryAR36CJUehRcAAA/u+9V//6X3f2+//+7Z6RS3pG+9+v6vVk3Vk31ZN9Se/EIqkiPDN3LjZrfZo690lAAAA=",
  "lossless.webp": "UklGRkYAAABXRUJQVlA4TDoAAAAvL8AHEB8gECCUiJWlVEhAyGb5P8EYgUAyScRDCwiKrlsuIO5iD4TZRpOc5CTP4N4R/Q/Vqm37DvAZ",
  "anim.webp": "UklGRhQBAABXRUJQVlA4WAoAAAACAAAALwAAHwAAQU5JTQYAAAD/////AABBTk1GSAAAAAAAAAAAAC8AAB8AAMgAAAJWUDhMMAAAAC8vwAcAFyAWTEMmI+lOSJAc5H9yh1kgkJhEOdWU8x8y+0BIQDjppLViRP8DoEr1OUFOTUZIAAAAAAAAAAAALwAAHwAAyAAAAFZQOEwwAAAALy/ABwAXIBZMQyYj6U5IkBzkf3KHWSCQmEQ51ZTzHzL7QEhAOOmktWJE/6NKFeA5QU5NRkgAAAAAAAAAAAAvAAAfAADIAAAAVlA4TDAAAAAvL8AHABcgFkxDJiPpTkiQHOR/codZIJCYRDnVlPMfMvtASEA46aS1YkT/QxWg6jk=",
};

/** A picture of 16 by 16, its left half one grey and its right half another, in five formats, written by this file alone. */
function pictures(): Record<string, Uint8Array> {
  const W = 16, H = 16, grey = (x: number) => (x < 8 ? 60 : 200);
  const le = (n: number, bytes: number) => Array.from({ length: bytes }, (_, i) => (n >>> (8 * i)) & 255);
  const be = (n: number, bytes: number) => le(n, bytes).reverse();
  const rgb = Array.from({ length: W * H * 3 }, (_, i) => grey(Math.floor(i / 3) % W));
  const bmp = [0x42, 0x4d, ...le(54 + rgb.length, 4), ...le(0, 4), ...le(54, 4), ...le(40, 4), ...le(W, 4), ...le(H, 4), ...le(1, 2), ...le(24, 2), ...le(0, 4), ...le(rgb.length, 4), ...le(2835, 4), ...le(2835, 4), ...le(0, 8), ...rgb];
  // TIFF: one strip, not compressed; the directory after the pixels.
  const entry = (tag: number, type: number, count: number, value: number) => [...le(tag, 2), ...le(type, 2), ...le(count, 4), ...le(value, 4)];
  const dir = 8 + rgb.length, bits = dir + 2 + 9 * 12 + 4;
  const tiff = [0x49, 0x49, 42, 0, ...le(dir, 4), ...rgb, ...le(9, 2), entry(256, 3, 1, W), entry(257, 3, 1, H), entry(258, 3, 3, bits), entry(259, 3, 1, 1), entry(262, 3, 1, 2),
    entry(273, 4, 1, 8), entry(277, 3, 1, 3), entry(278, 3, 1, H), entry(279, 4, 1, rgb.length), ...le(0, 4), ...le(8, 2), ...le(8, 2), ...le(8, 2)].flat();
  // PSD: no layers, three planes, not compressed.
  const plane = Array.from({ length: W * H }, (_, i) => grey(i % W));
  const psd = [...Buffer.from("8BPS"), ...be(1, 2), ...be(0, 6), ...be(3, 2), ...be(H, 4), ...be(W, 4), ...be(8, 2), ...be(3, 2), ...be(0, 12), ...be(0, 2), ...plane, ...plane, ...plane];
  /** Codes of given widths packed from the low bit (GIF) or the high bit (JPEG). */
  const pack = (codes: [number, number][], low: boolean): number[] => {
    const out: number[] = [];
    let acc = 0, n = 0;
    for (const [code, width] of codes) for (let i = 0; i < width; i++) {
      const bit = (code >> (low ? i : width - 1 - i)) & 1;
      acc |= bit << (low ? n : 7 - n);
      if (++n === 8) { out.push(acc); acc = 0; n = 0; }
    }
    if (n) out.push(low ? acc : acc | (0xff >> n));
    return out;
  };
  // GIF: two colours, codes of three bits, the table cleared every two pixels so that it never grows past them.
  const codes: [number, number][] = [];
  for (let i = 0; i < W * H; i += 2) codes.push([4, 3], [i % W < 8 ? 0 : 1, 3], [(i + 1) % W < 8 ? 0 : 1, 3]);
  codes.push([5, 3]);
  const lzw = pack(codes, true);
  const gif = [...Buffer.from("GIF89a"), ...le(W, 2), ...le(H, 2), 0x80, 0, 0, 60, 60, 60, 200, 200, 200, 0x2c, ...le(0, 4), ...le(W, 2), ...le(H, 2), 0, 2, lzw.length, ...lzw, 0, 0x3b];
  // JPEG: baseline, one component; every block is its average alone (tables of this file's own: twelve sizes of
  // four bits each for that, one bit for "nothing more in this block").
  const seg = (marker: number, body: number[]) => [0xff, marker, ...be(body.length + 2, 2), ...body];
  const scan: [number, number][] = [];
  let last = 0;
  for (let b = 0; b < 4; b++) {
    const dc = grey((b % 2) * 8) - 128, diff = dc - last, size = diff === 0 ? 0 : 32 - Math.clz32(Math.abs(diff));
    last = dc;
    scan.push([size, 4], [diff < 0 ? diff - 1 + (1 << size) : diff, size], [0, 1]);
  }
  const jpeg = [0xff, 0xd8, ...seg(0xdb, [0, ...Array<number>(64).fill(8)]), ...seg(0xc0, [8, ...be(H, 2), ...be(W, 2), 1, 1, 0x11, 0]),
    ...seg(0xc4, [0x00, 0, 0, 0, 12, ...Array<number>(12).fill(0), 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]), ...seg(0xc4, [0x10, 1, ...Array<number>(15).fill(0), 0]),
    ...seg(0xda, [1, 1, 0x00, 0, 63, 0]), ...pack(scan, false).flatMap((v) => (v === 0xff ? [0xff, 0] : [v])), 0xff, 0xd9];
  return Object.fromEntries(Object.entries({ "t.bmp": bmp, "t.tif": tiff, "t.psd": psd, "t.gif": gif, "t.jpg": jpeg }).map(([k, v]) => [k, Uint8Array.from(v)]));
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
    const said = await bash("'/apps/Graphics/!GIMP/bin/gimp-3.2' --verbose --console-messages --no-interface --no-data --no-fonts --no-splash --quit picture.png 2>&1; echo gimp=$?; shopt -s dotglob nullglob; cd /tmp/.ossys/gimp && echo left: * /tmp/*g[ei][mg][pl]*", 600_000);
    // (Its swap and temporary files are where confined programs have nothing, ADR 0178, and none is left.)
    expect(said).toMatch(/gimp=0\nleft:\n$/);
    expect(said).not.toMatch(/Querying plug-in/);
    // (The PNG plug-in says, as every plug-in does when it is run, that it has no translations.)
    expect(said).toMatch(/^\[file-png-load\] /m);
  }, 700_000);

  it("GIMP loads a JPEG, a TIFF, a GIF, a BMP, a PSD and three WebP files, each through its plug-in", async () => {
    for (const [name, data] of Object.entries({ ...pictures(), ...Object.fromEntries(Object.entries(WEBP).map(([k, v]) => [k, Buffer.from(v, "base64")])) })) {
      const f = await s.root.openAtAsync(`tmp/${name}`, FsOpenFlags.write | FsOpenFlags.create | FsOpenFlags.truncate, 0o644);
      if (!f.ok) throw new Error(f.error);
      await f.value.writeAsync(data);
      await f.value.dropAsync();
    }
    const said = await bash("'/apps/Graphics/!GIMP/bin/gimp-3.2' --verbose --console-messages --no-interface --no-data --no-fonts --no-splash --quit t.jpg t.tif t.gif t.bmp t.psd lossy.webp lossless.webp anim.webp 2>&1; echo gimp=$?", 600_000);
    expect(said).toContain("gimp=0\n");
    for (const loader of ["jpeg", "tiff", "gif", "bmp", "psd"]) expect(said).toMatch(new RegExp(`^\\[file-${loader}-load\\] `, "m"));
    // (Each run of a plug-in says the same lines: three WebP files, three times those of the one PSD.)
    const lines = (loader: string) => said.match(new RegExp(`^\\[file-${loader}-load\\] `, "gm"))?.length ?? 0;
    expect(lines("webp")).toBe(3 * lines("psd"));
    expect(said).not.toMatch(/failed|GIMP-Error|GIMP-Warning|GIMP-Critical/);
  }, 700_000);
});

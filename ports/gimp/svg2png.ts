// GIMP's colorsvg2png (gimp-data/tools/colorsvg2png.c, which renders an SVG file to a PNG of a given size), built
// for OSSys by the recipe beside this file and run here on the whole stack in Node, as the fontconfig recipe runs
// fc-cache: GIMP's build runs the tool on the build machine, which here has no librsvg to build it with.
// OSSys's own; GPL-3.0-or-later, as this component.
//
//   node components/ossys-graphics/ports/gimp/svg2png.ts <colorsvg2png.wasm> <in.svg> <out.png> <size>
import { readFileSync, writeFileSync } from "node:fs";
import { boot, install } from "../../../../packages/personalities/conformance/harness.ts";

const FsOpenFlags = { read: 1 } as const;
const [program, input, output, size] = process.argv.slice(2);
if (!program || !input || !output || !/^\d+$/.test(size ?? "")) throw new Error("usage: svg2png.ts <colorsvg2png.wasm> <in.svg> <out.png> <size>");

const s = await boot();
await install(s, "bin/colorsvg2png", readFileSync(program));
await install(s, "tmp/in.svg", readFileSync(input), 0o644);
const said = await s.run(`/bin/colorsvg2png /tmp/in.svg /tmp/out.png ${size}`, 120_000);
const f = await s.root.openAtAsync("tmp/out.png", FsOpenFlags.read, 0);
if (/Return code/.test(said) || !f.ok) throw new Error(`colorsvg2png failed on ${input}:\n${said}`);
const chunks: Uint8Array[] = [];
for (;;) { const r = await f.value.readAsync(1 << 20); if (!r.ok || r.value.length === 0) break; chunks.push(r.value.slice()); }
await f.value.dropAsync();
const png = Buffer.concat(chunks);
if (png.length < 100 || png.readUInt32BE(0) !== 0x89504e47) throw new Error(`colorsvg2png wrote no PNG for ${input}:\n${said}`);
writeFileSync(output, png);
process.exit(0);

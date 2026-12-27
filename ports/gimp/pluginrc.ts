// The list of what GIMP's plug-ins offer (lib/gimp/3.0/pluginrc of the application; edit.py beside this file says
// how GIMP comes to read it): made by running GIMP as staged, with no interface, in OSSys on the whole stack in
// Node, where it starts each plug-in and asks, and writes what it learnt to its user's pluginrc, which is taken.
// OSSys's own; GPL-3.0-or-later, as this component.
//
//   node components/ossys-graphics/ports/gimp/pluginrc.ts <the staged application> <out: pluginrc>
import { lstatSync, readdirSync, readFileSync, readlinkSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { boot, install } from "../../../../packages/personalities/conformance/harness.ts";

const FsOpenFlags = { read: 1 } as const;
const APP = "apps/Graphics/!GIMP";
const [stage, output] = process.argv.slice(2);
if (!stage || !output) throw new Error("usage: pluginrc.ts <the staged application> <pluginrc>");

const s = await boot();
const made = new Set<string>(["apps"]);
async function dirs(path: string): Promise<void> {
  const parts = path.split("/");
  for (let i = 1; i <= parts.length; i++) {
    const d = parts.slice(0, i).join("/");
    if (!made.has(d)) { made.add(d); await s.root.createDirAtAsync(d, 0o755); }
  }
}
// The program, the plug-ins (links to their one program) and GIMP's configuration; of its data (--no-data) only the
// tags, which a user's first start copies.
async function copy(rel: string): Promise<void> {
  const from = join(stage, rel);
  const st = lstatSync(from);
  if (st.isSymbolicLink()) await s.root.symlinkAtAsync(readlinkSync(from), `${APP}/${rel}`);
  else if (st.isDirectory()) { await dirs(`${APP}/${rel}`); for (const name of readdirSync(from).sort()) await copy(`${rel}/${name}`); }
  else await install(s, `${APP}/${rel}`, readFileSync(from), st.mode & 0o777);
}
await dirs(APP);
for (const part of ["bin", "etc", "lib", "share/gimp/3.0/tags"]) await copy(part);
await dirs("tmp/home");
const said = await s.run(`/bin/env HOME=/tmp/home GSETTINGS_BACKEND=memory /${APP}/bin/gimp-3.2 --verbose --console-messages --no-interface --no-data --no-fonts --no-splash --quit`, 600_000);
const f = await s.root.openAtAsync("tmp/home/.config/GIMP/3.2/pluginrc", FsOpenFlags.read, 0);
if (!f.ok) throw new Error(`GIMP wrote no pluginrc:\n${said}`);
const chunks: Uint8Array[] = [];
for (;;) { const r = await f.value.readAsync(1 << 20); if (!r.ok || r.value.length === 0) break; chunks.push(r.value.slice()); }
await f.value.dropAsync();
const text = Buffer.concat(chunks).toString("utf8");
const defs = text.match(/^\(plug-in-def /gm)?.length ?? 0;
const links = readdirSync(join(stage, "lib/gimp/3.0/plug-ins")).length;
// (Every plug-in must have answered: one that did not would be asked again at each start.)
if (defs !== links || !/\(proc-def "file-png-export"/.test(text)) throw new Error(`pluginrc has ${defs} plug-ins of ${links}:\n${said}`);
writeFileSync(output, text);
console.log(`pluginrc: ${defs} plug-ins, ${text.match(/\(proc-def /g)?.length ?? 0} procedures`);
process.exit(0);

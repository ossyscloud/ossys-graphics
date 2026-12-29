// GIMP on the desktop (components/ossys-graphics): the Filer's "Open with GIMP" on a picture (tests/fixtures/
// picture.png: a blue field with a red square) opens it in GIMP's window, an X window under Xossys, through GIMP's
// PNG plug-in, a second program; the picture is seen; a stroke of the paintbrush, drawn with the pointer, is seen in
// black on it; Export (Shift+Ctrl+E), a name and two Returns write a PNG through the plug-in again, and the file
// read back (fixtures/pngread.py) is a PNG of the picture's size with the stroke, the field and the square.
// A second start: two filters that are plug-ins (Jigsaw and Blinds, found by GIMP's search of its commands) change
// the picture, and it is exported as JPEG, TIFF, BMP, GIF, PDF and WebP, each file beginning as its format does; and the
// WebP file, opened in a second GIMP, shows the picture.
// Skipped when GIMP is not built (OSSYS_GIMP=1 pnpm ports gimp).
import { readFileSync } from "node:fs";
import { expect, test, type Locator, type Page } from "@playwright/test";
import { boot, item, openTerminal, sh, viewer } from "@ossys/test-kit/e2e";

const PICTURE = readFileSync(new URL("fixtures/picture.png", import.meta.url)).toString("base64");
const READER = readFileSync(new URL("fixtures/pngread.py", import.meta.url)).toString("base64");
const PROGRAM = "/apps/Graphics/!GIMP/bin/gimp-3.2";
const RED: [number, number, number] = [220, 30, 30], BLACK: [number, number, number] = [0, 0, 0];

/** How many of a canvas's pixels are close to a colour, and where their middle is. */
const coloured = (canvas: Locator, rgb: [number, number, number]) =>
  canvas.evaluate((c, want) => {
    const el = c as HTMLCanvasElement, d = el.getContext("2d")!.getImageData(0, 0, el.width, el.height).data;
    let n = 0, sx = 0, sy = 0;
    for (let i = 0; i < d.length; i += 4) {
      if (Math.abs(d[i]! - want[0]!) > 12 || Math.abs(d[i + 1]! - want[1]!) > 12 || Math.abs(d[i + 2]! - want[2]!) > 12) continue;
      n++; sx += (i / 4) % el.width; sy += Math.floor(i / 4 / el.width);
    }
    return { n, x: n ? sx / n : 0, y: n ? sy / n : 0 };
  }, rgb);

const titled = (page: Page, title: RegExp): Locator =>
  page.locator('.window[data-kind="canvas"]').filter({ has: page.locator(".titlebar .title", { hasText: title }) });

test("a picture opened from the Filer in GIMP, painted on, and exported as a PNG", async ({ page }) => {
  test.setTimeout(600_000);
  await page.setViewportSize({ width: 1600, height: 1000 });
  await boot(page);
  let term = await openTerminal(page);
  // (In single quotes: the path has a "!", which bash would take for its history.)
  test.skip(!(await sh(page, term, `test -x '${PROGRAM}' && echo yes || echo no`)).includes("yes"), "no GIMP in the image");
  await sh(page, term, `echo ${PICTURE} | base64 -d > /home/picture.png; echo ${READER} | base64 -d > /home/pngread.py`);
  await term.locator(".close").click();
  await page.locator('#iconbar .icon[data-icon-name="Files"]').click();
  // File 'picture.png' ▸ Open with GIMP (!GIMP's !Boot: a double-click is still Images's).
  await item(viewer(page, "/home"), "picture.png").click({ button: "right" });
  await page.locator(`.menu > .entry[data-text="File 'picture.png'"]`).hover();
  await page.locator('.menu .entry[data-text="Open with GIMP"]').click();
  // (Its title gains a star while the picture has changes not saved.)
  const win = titled(page, /^\*?\[picture\] \(imported\).* GIMP$/);
  await expect(win).toBeVisible({ timeout: 300_000 });
  const canvas = win.locator("canvas");
  // The picture is on the canvas: the square's red.
  await expect.poll(async () => (await coloured(canvas, RED)).n, { timeout: 120_000 }).toBeGreaterThan(5000);
  // A first start shows GIMP's Welcome window over it, which takes the pointer until it is closed.
  const welcome = titled(page, /^Welcome to GIMP/);
  await expect(welcome).toBeVisible({ timeout: 60_000 });
  await welcome.locator(".close").click();
  await expect(welcome).toBeHidden();
  await page.waitForTimeout(1000);
  // A stroke of the paintbrush (the tool GIMP starts with, in black), from the right of the square across the field.
  const red = await coloured(canvas, RED), before = (await coloured(canvas, BLACK)).n;
  const box = (await canvas.boundingBox())!;
  const x = box.x + red.x + 100, y = box.y + red.y;
  await page.mouse.move(x, y);
  await page.mouse.down();
  for (let i = 1; i <= 30; i++) await page.mouse.move(x + i * 8, y + i * 3);
  await page.mouse.up();
  await expect.poll(async () => (await coloured(canvas, BLACK)).n - before, { timeout: 60_000 }).toBeGreaterThan(2000);
  await expect(titled(page, /^\*\[picture\] \(imported\)/)).toBeVisible({ timeout: 20_000 });
  // Export: the file dialog (the name's stem is selected: "out" replaces it), then the PNG plug-in's own dialog.
  await page.keyboard.press("Control+Shift+e");
  const chooser = titled(page, /^Export Image$/);
  await expect(chooser).toBeVisible({ timeout: 60_000 });
  // (A window that has just opened takes the keyboard a moment later: a click on its title bar makes sure of it.)
  await page.waitForTimeout(2000);
  await chooser.locator(".titlebar .title").click({ position: { x: 5, y: 5 }, force: true, timeout: 30_000 });
  await page.keyboard.type("out");
  await page.keyboard.press("Enter");
  const options = titled(page, /^Export Image as PNG$/);
  await expect(options).toBeVisible({ timeout: 120_000 });
  await page.waitForTimeout(2000);
  await options.locator(".titlebar .title").click({ position: { x: 5, y: 5 }, force: true, timeout: 30_000 });
  await page.keyboard.press("Enter");
  await expect(titled(page, /^\*?\[out\] \(exported\).* GIMP$/)).toBeVisible({ timeout: 120_000 });
  // What was written: a PNG of the picture's size, with the stroke, most of the field and all of the square.
  term = await openTerminal(page);
  const said = await sh(page, term, "python /home/pngread.py /home/out.png", 120_000);
  const [, w, h, black, blue, redCount] = /png (\d+) (\d+) black (\d+) blue (\d+) red (\d+)/.exec(said)!.map(Number);
  expect([w, h]).toEqual([640, 400]);
  expect(black).toBeGreaterThan(2000);
  expect(blue).toBeGreaterThan(200_000);
  expect(redCount).toBe(14_400);
});

test("two plug-in filters change a picture in GIMP, and it is exported as JPEG, TIFF, BMP, GIF, PDF and WebP", async ({ page }) => {
  test.setTimeout(600_000);
  await page.setViewportSize({ width: 1600, height: 1000 });
  await boot(page);
  let term = await openTerminal(page);
  test.skip(!(await sh(page, term, `test -x '${PROGRAM}' && echo yes || echo no`)).includes("yes"), "no GIMP in the image");
  await sh(page, term, `echo ${PICTURE} | base64 -d > /home/picture.png`);
  await page.keyboard.type("APP='/apps/Graphics/!GIMP' sh '/apps/Graphics/!GIMP/!Run' /home/picture.png &\n");
  // (Its title names the file last exported, without its ending: each export has a name of its own, made-jpg.jpg and
  // so on, so that the title says when it is done.)
  const win = titled(page, /^\*?\[(picture|made-\w+)\] .* GIMP$/);
  await expect(win).toBeVisible({ timeout: 300_000 });
  const canvas = win.locator("canvas");
  await expect.poll(async () => (await coloured(canvas, RED)).n, { timeout: 120_000 }).toBeGreaterThan(5000);
  const welcome = titled(page, /^Welcome to GIMP/);
  await expect(welcome).toBeVisible({ timeout: 60_000 });
  await welcome.locator(".close").click();
  await expect(welcome).toBeHidden();
  await page.waitForTimeout(1000);
  /** A window of GIMP's, once it has the keyboard, is answered with Return. */
  const answer = async (title: RegExp) => {
    const w = titled(page, title);
    await expect(w).toBeVisible({ timeout: 120_000 });
    await page.waitForTimeout(2000);
    await w.locator(".titlebar .title").click({ position: { x: 5, y: 5 }, force: true, timeout: 30_000 });
    await page.keyboard.press("Enter");
    await expect(w).toBeHidden({ timeout: 120_000 });
  };
  // Each filter: "/" searches GIMP's commands, Return takes the first found, and the plug-in's own window is answered.
  let seen = (await coloured(canvas, RED)).n;
  for (const filter of ["Jigsaw", "Blinds"]) {
    await canvas.click({ position: { x: 700, y: 500 } });
    await page.keyboard.press("/");
    await page.waitForTimeout(3000);
    await page.keyboard.type(filter);
    await page.waitForTimeout(3000);
    await page.keyboard.press("Enter");
    await answer(new RegExp(`^${filter}$`));
    await expect.poll(async () => (await coloured(canvas, RED)).n, { timeout: 120_000 }).not.toBe(seen);
    seen = (await coloured(canvas, RED)).n;
  }
  // Each export: the name with its ending, GIMP's question where the format cannot hold the picture as it is, the plug-in's window.
  for (const [ending, format] of [["jpg", "JPEG"], ["tif", "TIFF"], ["bmp", "BMP"], ["gif", "GIF"], ["pdf", "PDF"], ["webp", "WebP"]]) {
    await canvas.click({ position: { x: 700, y: 500 } });
    await page.keyboard.press("Control+Shift+e");
    const chooser = titled(page, /^Export Image$/);
    await expect(chooser).toBeVisible({ timeout: 60_000 });
    await page.waitForTimeout(2000);
    await chooser.locator(".titlebar .title").click({ position: { x: 5, y: 5 }, force: true, timeout: 30_000 });
    await page.keyboard.press("Control+a");
    await page.keyboard.type(`made-${ending}.${ending}`);
    await page.keyboard.press("Enter");
    const options = titled(page, new RegExp(`^Export Image as ${format}`)), question = titled(page, /^Export File$/);
    await expect(options.or(question).first()).toBeVisible({ timeout: 120_000 });
    if (await question.isVisible()) await answer(/^Export File$/);
    await answer(new RegExp(`^Export Image as ${format}`));
    // The export is over when the title names its file. Not before: GIMP keeps one export window for a picture, hides
    // it while the plug-in's is up and destroys it when the export returns, so Export asked for before that only shows
    // the old one again, which is then gone (once this waited a second instead, and under load that was too short).
    await expect(titled(page, new RegExp(`^\\*?\\[made-${ending}\\] .* GIMP$`))).toBeVisible({ timeout: 120_000 });
    await expect(chooser).toBeHidden({ timeout: 120_000 });
  }
  term = await openTerminal(page);
  const said = await sh(page, term, "cd /home; for f in made-jpg.jpg made-tif.tif made-bmp.bmp made-gif.gif made-pdf.pdf made-webp.webp; do until [ -s $f ]; do sleep 1; done; sleep 2; echo $f $(head -c 4 $f | od -An -tx1); done; tail -c +9 made-webp.webp | head -c 4; echo; echo pointers missing $(logread | grep -c 'Failed to create cursor')", 300_000);
  expect(said).toMatch(/made-jpg\.jpg ff d8 ff /);
  expect(said).toMatch(/made-tif\.tif (49 49 2a 00|4d 4d 00 2a)/);
  expect(said).toMatch(/made-bmp\.bmp 42 4d /);
  expect(said).toMatch(/made-gif\.gif 47 49 46 38/);
  expect(said).toMatch(/made-pdf\.pdf 25 50 44 46/);
  expect(said).toMatch(/made-webp\.webp 52 49 46 46\s+WEBP/);
  // (The tools' pointers are resources compiled into the program, which a link from static libraries once left out.)
  expect(said).toMatch(/pointers missing 0\b/);
  // The WebP file read again, by a GIMP of its own: what the filters left of the square's red is there (some 9,000 pixels).
  await page.keyboard.type("APP='/apps/Graphics/!GIMP' sh '/apps/Graphics/!GIMP/!Run' /home/made-webp.webp &\n");
  const again = titled(page, /^\[made-webp\] \(imported\).* GIMP$/);
  await expect(again).toBeVisible({ timeout: 300_000 });
  await expect.poll(async () => (await coloured(again.locator("canvas"), RED)).n, { timeout: 120_000 }).toBeGreaterThan(5000);
});

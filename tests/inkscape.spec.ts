// Inkscape on the desktop (components/ossys-graphics): the Filer's "Open with Inkscape" on a drawing
// (tests/fixtures/drawing.svg: a band shaded from red to blue, a green triangle and a word) opens it in Inkscape's
// window, an X window under Xossys, where the triangle is seen, selected by a click and deleted; Ctrl+S saves, and the
// file is then SVG with the band and the word and no triangle. And Inkscape started with no drawing shows its welcome
// window, which grows once its banner is up: Xossys follows a window whose client changes the sizes it allows.
// Skipped when Inkscape is not built (OSSYS_INKSCAPE=1 pnpm ports inkscape).
import { readFileSync } from "node:fs";
import { expect, test, type Locator, type Page } from "@playwright/test";
import { boot, item, openTerminal, sh, viewer } from "@ossys/test-kit/e2e";

const DRAWING = readFileSync(new URL("fixtures/drawing.svg", import.meta.url)).toString("base64");
const PROGRAM = "/apps/Graphics/!Inkscape/bin/inkscape";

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

async function built(page: Page, term: Locator): Promise<boolean> {
  // (In single quotes: the path has a "!", which bash would take for its history.)
  return (await sh(page, term, `test -x '${PROGRAM}' && echo yes || echo no`)).includes("yes");
}

test("a drawing opened from the Filer in Inkscape, an object deleted, the drawing saved", async ({ page }) => {
  test.setTimeout(600_000);
  await page.setViewportSize({ width: 1600, height: 1000 });
  await boot(page);
  let term = await openTerminal(page);
  test.skip(!(await built(page, term)), "no Inkscape in the image");
  await sh(page, term, `echo ${DRAWING} | base64 -d > /home/drawing.svg`);
  await term.locator(".close").click();
  await page.locator('#iconbar .icon[data-icon-name="Files"]').click();
  // File 'drawing.svg' ▸ Open with Inkscape (!Inkscape's !Boot: a double-click is still another application's).
  // (The menu is made as it opens: opened before the Filer has read the applications, it is opened again.)
  await expect(async () => {
    await page.keyboard.press("Escape");
    await item(viewer(page, "/home"), "drawing.svg").click({ button: "right", timeout: 5000 });
    await page.locator(`.menu > .entry[data-text="File 'drawing.svg'"]`).hover({ timeout: 5000 });
    await page.locator('.menu .entry[data-text="Open with Inkscape"]').click({ timeout: 3000 });
  }).toPass({ timeout: 90_000 });
  // (Its title gains a star while the drawing has changes not saved.)
  const win = titled(page, /^\*?drawing\.svg - Inkscape$/);
  await expect(win).toBeVisible({ timeout: 300_000 });
  const canvas = win.locator("canvas");
  // The drawing is on the canvas: the triangle's green.
  const green: [number, number, number] = [0, 160, 0];
  await expect.poll(async () => (await coloured(canvas, green)).n, { timeout: 120_000 }).toBeGreaterThan(2000);
  // (Measured once it has stood still for three seconds: Inkscape lays its panels out after it first draws, which moves the
  // drawing, and on a busy machine that comes late.)
  let tri = await coloured(canvas, green);
  for (let still = 0; still < 6; ) {
    await page.waitForTimeout(500);
    const now = await coloured(canvas, green);
    still = now.n > 2000 && Math.abs(now.x - tri.x) < 1 && Math.abs(now.y - tri.y) < 1 ? still + 1 : 0;
    tri = now;
  }
  // A click selects the triangle, Delete removes it, and the title says the drawing has changed.
  await canvas.click({ position: { x: Math.round(tri.x), y: Math.round(tri.y) } });
  await page.keyboard.press("Delete");
  await expect.poll(async () => (await coloured(canvas, green)).n, { timeout: 60_000 }).toBeLessThan(200);
  await expect(titled(page, /^\*drawing\.svg - Inkscape$/)).toBeVisible({ timeout: 20_000 });
  await page.keyboard.press("Control+s");
  await expect(titled(page, /^drawing\.svg - Inkscape$/)).toBeVisible({ timeout: 60_000 });
  // What was saved: SVG, with the band and the word, and no triangle.
  await page.locator('#iconbar .icon[data-icon-name="Terminal"]').click();
  term = page.locator(".window").filter({ has: page.locator(".titlebar .title", { hasText: /^Terminal$/ }) });
  await term.locator(".titlebar .title").click({ position: { x: 5, y: 5 }, force: true });
  const read = "import xml.etree.ElementTree as E; r = E.parse('/home/drawing.svg').getroot(); "
    + "print('saved', r.tag.split('}')[1], sorted(e.get('id') for e in r.iter() if e.get('id') in ('band', 'tri', 'word')))";
  expect((await sh(page, term, `python -c "${read}"`, 60_000)).replace(/\s+/g, "")).toContain("savedsvg['band','word']");
});

test("Inkscape started with no drawing: its welcome window, grown from its banner", async ({ page }) => {
  test.setTimeout(600_000);
  await page.setViewportSize({ width: 1600, height: 1000 });
  await boot(page);
  const term = await openTerminal(page);
  test.skip(!(await built(page, term)), "no Inkscape in the image");
  await term.locator(".close").click();
  await page.locator('#iconbar .icon[data-icon-name="Apps"]').click();
  await item(viewer(page, "/apps"), "Graphics").dblclick();
  await item(viewer(page, "/apps/Graphics"), "!Inkscape").dblclick();
  const welcome = titled(page, /^Inkscape 1\.4/);
  await expect(welcome).toBeVisible({ timeout: 300_000 });
  // The banner alone is some 250 pixels high; with the pages under it the window is more than twice that.
  await expect.poll(async () => (await welcome.locator("canvas").boundingBox())?.height ?? 0, { timeout: 120_000 }).toBeGreaterThan(500);
});

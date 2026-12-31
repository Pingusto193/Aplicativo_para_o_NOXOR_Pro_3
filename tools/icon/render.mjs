// Gera App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png a partir de icon.svg.
// Uso: node tools/icon/render.mjs   (requer Playwright com Chromium)
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
const require = createRequire(import.meta.url);
const { chromium } = require("playwright");
const here = dirname(fileURLToPath(import.meta.url));
const svg = readFileSync(join(here, "icon.svg"), "utf8");
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1024, height: 1024 }, deviceScaleFactor: 1 });
await page.setContent(`<style>*{margin:0}</style>${svg}`);
await page.screenshot({
  path: join(here, "../../App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"),
});
await browser.close();

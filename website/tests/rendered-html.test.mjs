import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

test("renders production-ready metadata", async () => {
  const html = await readFile(new URL("../out/index.html", import.meta.url), "utf8");
  assert.doesNotMatch(html, /codex-preview/i);
  assert.match(html, /<title>DualMate – Deine DHBW-App \| Rapla &amp; Dualis<\/title>/i);
  assert.match(html, /<meta(?=[^>]*\bname=["']description["'])(?=[^>]*Kostenlose DHBW App für Studierende)[^>]*>/i);
});

test("renders German as the crawlable default", async () => {
  const html = await readFile(new URL("../out/index.html", import.meta.url), "utf8");
  assert.match(html, /<html[^>]*\blang=["']de["']/i);
  assert.match(html, /Deine DHBW-App \| Rapla (?:&amp;|&) Dualis/);
  assert.match(html, /Unterstützt DualMate das neue Rapla der DHBW Karlsruhe/);
  assert.match(html, /rapla\.dhbw\.de/);
  assert.match(html, /"@type":"FAQPage"/);
  assert.match(html, /"@type":"WebSite"/);
  assert.match(html, /"@type":\["SoftwareApplication","MobileApplication"\]/);
  assert.match(html, /<link(?=[^>]*\bhreflang=["']en["'])(?=[^>]*\bhref=["']https:\/\/dualmate\.fariszr\.com\/en["'])[^>]*>/i);
  assert.doesNotMatch(html, /canonical[^>]+\/de["']/i);
});

test("renders the English page at /en", async () => {
  const html = await readFile(new URL("../out/en.html", import.meta.url), "utf8");
  assert.match(html, /<main[^>]*\blang=["']en["']/i);
  assert.match(html, /Your DHBW App \| Rapla (?:&amp;|&) Dualis/);
  assert.match(html, /Does DualMate support the new DHBW Karlsruhe Rapla/);
  assert.match(html, /<link(?=[^>]*\brel=["']canonical["'])(?=[^>]*\bhref=["']https:\/\/dualmate\.fariszr\.com\/en["'])[^>]*>/i);
  assert.match(html, /<link(?=[^>]*\bhreflang=["']de["'])(?=[^>]*\bhref=["']https:\/\/dualmate\.fariszr\.com\/?["'])[^>]*>/i);
});

test("publishes a canonical multilingual sitemap", async () => {
  const sitemap = await readFile(new URL("../public/sitemap.xml", import.meta.url), "utf8");

  assert.match(sitemap, /<loc>https:\/\/dualmate\.fariszr\.com\/<\/loc>/);
  assert.match(sitemap, /<loc>https:\/\/dualmate\.fariszr\.com\/en<\/loc>/);
  assert.match(sitemap, /hreflang="de"/);
  assert.match(sitemap, /hreflang="en"/);
  assert.match(sitemap, /hreflang="x-default"/);
  assert.match(sitemap, /<lastmod>2026-12-21<\/lastmod>/);
  assert.doesNotMatch(sitemap, /<priority>|<changefreq>/);
});

test("allows Google, Bing and AI crawlers and advertises the sitemap", async () => {
  const robots = await readFile(new URL("../public/robots.txt", import.meta.url), "utf8");

  assert.match(robots, /User-agent: Googlebot\s+Allow: \//);
  assert.match(robots, /User-agent: Bingbot\s+Allow: \//);
  assert.match(robots, /User-agent: OAI-SearchBot\s+Allow: \//);
  assert.match(robots, /Sitemap: https:\/\/dualmate\.fariszr\.com\/sitemap\.xml/);
});

test("redirects the legacy German path to the German root", async () => {
  const redirects = await readFile(new URL("../out/_redirects", import.meta.url), "utf8");
  assert.match(redirects, /^\/de\s+\/\s+301$/m);
});

for (const [locale, file] of [["de", "index"], ["en", "en"]]) {
  test(`${locale} publishes campus coverage, app identity and current screens`, async () => {
    const html = await readFile(new URL(`../out/${file}.html`, import.meta.url), "utf8");
    const graph = JSON.parse(html.match(/<script type="application\/ld\+json">(.+?)<\/script>/s)[1])["@graph"];
    const app = graph.find(node => node.operatingSystem === "Android");
    assert.ok(app.alternateName.includes("DualMate DHBW"));
    assert.deepEqual(app.sameAs, ["https://play.google.com/store/apps/details?id=com.fariszr.dualmate"]);
    const faq = graph.find(node => node["@type"] === "FAQPage");
    for (const term of ["Bennik2000", "iPhone", "Dual Space", "iCal", "Mannheim", "Stuttgart", locale === "de" ? "In-App-Käufe" : "in-app purchases"]) {
      assert.ok(JSON.stringify(faq).includes(term), term);
    }
    const locations = await readFile(new URL("../../lib/canteen/model/canteen_location.dart", import.meta.url), "utf8");
    for (const [, name] of locations.matchAll(/subtitle: '([^']+)'/g)) assert.ok(html.includes(name), name);
    for (const url of app.screenshot) {
      const path = new URL(url).pathname;
      assert.ok(path.startsWith(`/app/${locale}/`));
      assert.ok(html.includes(`src="${path}"`));
      await readFile(new URL(`../out${path}`, import.meta.url));
    }
  });
}

test("links to current comparison sources and localized social images", async () => {
  for (const [file, image] of [["index", "dualmate-hero.jpg"], ["en", "dualmate-hero-en.jpg"]]) {
    const html = await readFile(new URL(`../out/${file}.html`, import.meta.url), "utf8");
    for (const domain of ["apps.apple.com", "dhbw.app", "faq.studo.com"]) {
      assert.ok(html.includes(`href="https://${domain}/`));
    }
    assert.ok(html.includes(`property="og:image" content="https://dualmate.fariszr.com/${image}"`));
    await readFile(new URL(`../out/${image}`, import.meta.url));
  }
});

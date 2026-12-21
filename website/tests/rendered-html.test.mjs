import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

test("renders production-ready metadata", async () => {
  const html = await readFile(new URL("../out/index.html", import.meta.url), "utf8");
  assert.doesNotMatch(html, /codex-preview/i);
  assert.match(html, /<title>DualMate: Die DHBW App für dein Studium \| Rapla &amp; Dualis<\/title>/i);
  assert.match(html, /<meta(?=[^>]*\bname=["']description["'])(?=[^>]*Kostenlose DHBW App für Studierende)[^>]*>/i);
});

test("renders German as the crawlable default", async () => {
  const html = await readFile(new URL("../out/index.html", import.meta.url), "utf8");
  assert.match(html, /<html[^>]*\blang=["']de["']/i);
  assert.match(html, /Die DHBW App für dein Studium \| Rapla (?:&amp;|&) Dualis/);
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
  assert.match(html, /The DHBW App for Your Studies \| Rapla (?:&amp;|&) Dualis/);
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
  assert.match(sitemap, /<lastmod>2026-08-25<\/lastmod>/);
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

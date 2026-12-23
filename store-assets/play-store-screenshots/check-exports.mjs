import assert from "node:assert/strict";
import { readFile, readdir } from "node:fs/promises";
import { join } from "node:path";

const formats = {
  phone: "1080x1920",
  "tablet-7": "1920x1080",
  "tablet-10": "2560x1440",
  foldable: ["1680x1680", "2048x1536", "960x1536", "2048x1536"],
};
const pages = ["schedule", "customization", "dualis", "canteen"];
for (const locale of ["de", "en"]) {
  for (const [device, sizes] of Object.entries(formats)) {
    const dir = join("build/play-listing", locale, device);
    const files = (await readdir(dir)).sort();
    assert.deepEqual(
      files,
      pages.map((page, i) => `0${i + 1}-${page}.png`),
    );
    for (const [i, file] of files.entries()) {
      const png = await readFile(join(dir, file));
      assert.equal(png.subarray(0, 8).toString("hex"), "89504e470d0a1a0a");
      assert.ok(png.length < 8_000_000);
      assert.equal(png[24], 8);
      assert.equal(png[25], 2, "Use opaque RGB PNGs");
      const size = `${png.readUInt32BE(16)}x${png.readUInt32BE(20)}`;
      assert.equal(size, Array.isArray(sizes) ? sizes[i] : sizes);
    }
    console.log(`${files.length} verified in ${dir}`);
  }
}

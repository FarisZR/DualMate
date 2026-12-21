import assert from "node:assert/strict";
import { readFile, readdir } from "node:fs/promises";
import { fileURLToPath } from "node:url";

const formats = {
  phone: ["1080x1920"],
  "tablet-7": ["1920x1080"],
  "tablet-10": ["2560x1440"],
  foldable: ["1680x1680", "2048x1536", "960x1536"],
};

for (const [device, sizes] of Object.entries(formats)) {
  let order;
  for (const locale of ["de", "en"]) {
    const dir = new URL(
      `./exports/redesign/${locale}/${device}/`,
      import.meta.url,
    );
    const files = (await readdir(dir)).sort();
    if (device === "phone") {
      const project = JSON.parse(
        await readFile(
          new URL("./app-store-screenshots.json", import.meta.url),
          "utf8",
        ),
      );
      const slides = project.slidesByDevice.android;
      assert.deepEqual(
        files,
        slides.map(
          ({ id }, index) => `0${index + 1}-${id.replace("dualmate-", "")}.png`,
        ),
      );
    }
    assert.ok(files.length >= 4 && files.length <= 8);
    order ??= files;
    assert.deepEqual(files, order);
    const missing = new Set(sizes);
    for (const file of files) {
      const png = await readFile(new URL(file, dir));
      assert.equal(png.subarray(0, 8).toString("hex"), "89504e470d0a1a0a");
      assert.ok(png.length < 8_000_000);
      assert.equal(png[24], 8);
      assert.equal(png[25], 2, "Use opaque RGB PNGs");
      const size = `${png.readUInt32BE(16)}x${png.readUInt32BE(20)}`;
      assert.ok(
        sizes.includes(size),
        `${file} has unexpected dimensions ${size}`,
      );
      missing.delete(size);
    }
    assert.equal(missing.size, 0, [...missing].join(", "));
    console.log(`${files.length} verified in ${fileURLToPath(dir)}`);
  }
}

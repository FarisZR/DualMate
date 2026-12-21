// Run from the repository root after installing the website dependencies.
const sharp = require("../../website/node_modules/sharp");
const fs = require("node:fs");
const path = require("node:path");
const out = path.join(__dirname, "exports/redesign");
const pages = [
  ["schedule", "square"],
  ["customize", "wide"],
  ["dualis", "cover"],
  ["canteen", "wide"],
  ["reminder", "square"],
  ["date_management", "cover"],
  ["details", "square"],
  ["exams", "wide"],
];

async function exportDeck(source) {
  for (const locale of ["de", "en"]) {
    for (const [index, [page, fold]] of pages.entries()) {
      const devices = { phone: "phone", "tablet-7": "mini", "tablet-10": "tablet", foldable: fold };
      const name = `0${index + 1}-${page}`;
      for (const [device, size] of Object.entries(devices)) {
        const folder = path.join(out, locale, device);
        const suffix = device === "foldable" ? "-" + size : "";
        const output = path.join(folder, name + suffix + ".png");
        if (source) {
          fs.mkdirSync(folder, { recursive: true });
          const input = path.join(source, `${locale}-${size}-${page}.png`);
          // Play requires RGB PNGs. Keep every source pixel at its original size.
          await sharp(input).removeAlpha().png().toFile(output);
        }
        if (device === "phone" && page !== "details") {
          const web = path.resolve(__dirname, "../../website/public/app", locale);
          const slug = { date_management: "dates", reminder: "reminders" }[page] ?? page;
          fs.mkdirSync(web, { recursive: true });
          await sharp(output).resize({ width: 618 }).webp({ quality: 92 })
            .toFile(path.join(web, slug + ".webp"));
        }
      }
    }
  }
}

exportDeck(process.argv[2]);

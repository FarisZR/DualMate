// Run from the repository root after installing the website dependencies.
const sharp = require("../../website/node_modules/sharp");
const fs = require("node:fs");
const out = "store-assets/play-store-screenshots/exports/redesign";
const project = require("./app-store-screenshots.json");
const theme = project.customThemes.dualmate;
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
const phoneCaptures = {
  schedule: "schedule",
  customization: "customize",
  reminders: "reminder",
  dualis: "dualis",
  canteen: "canteen",
  dates: "date_management",
};
const svg = (w, h, body) =>
  Buffer.from(
    `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}">${body}</svg>`,
  );
const path = require("node:path");
const fontfile = path.resolve(
  __dirname,
  "../../website/public/fonts/nunito-latin.ttf",
);

async function lettering(line, size, color, weight = 760) {
  return sharp({
    text: {
      text: `<span foreground="${color}" letter_spacing="${-Math.round(size * 27)}">${line.replaceAll("&", "&amp;").replaceAll("<", "&lt;")}</span>`,
      font: `Nunito Bold ${size} @wght=${weight}`,
      fontfile,
      rgba: true,
    },
  })
    .png()
    .toBuffer({ resolveWithObject: true });
}

// Fit the full Android display, including status and gesture navigation.
async function device(input, width, height) {
  const { data, info } = await sharp(input)
    .resize({ width, height, fit: "inside" })
    .png()
    .toBuffer({ resolveWithObject: true });
  const w = info.width,
    h = info.height;
  const rim = Math.round(w * 0.023);
  const radius = Math.round(w * 0.104);
  const W = w + 2 * rim,
    H = h + 2 * rim;
  const screen = await sharp(data)
    .composite([
      {
        input: svg(
          w,
          h,
          `<rect width="${w}" height="${h}" rx="${radius}" fill="white"/>`,
        ),
        blend: "dest-in",
      },
    ])
    .png()
    .toBuffer();
  const bezel = svg(
    W,
    H,
    `<defs><linearGradient id="rim" x2="0" y2="1">
    <stop stop-color="#898889"/><stop offset=".08" stop-color="#444348"/>
    <stop offset=".8" stop-color="#29282d"/><stop offset="1" stop-color="#626166"/>
    </linearGradient></defs>
    <rect width="${W}" height="${H}" rx="${radius + rim}" fill="url(#rim)"/>
    <rect x="3" y="3" width="${W - 6}" height="${H - 6}" rx="${radius + rim - 3}" fill="#19191d"/>`,
  );
  return sharp(bezel)
    .composite([{ input: screen, left: rim, top: rim }])
    .png()
    .toBuffer({ resolveWithObject: true });
}

function centered({ data, info }, top) {
  return { input: data, left: Math.round((1080 - info.width) / 2), top };
}

async function fitted(text, size, color, weight, width = 926) {
  const result = await lettering(text, size, color, weight);
  if (result.info.width <= width) return result;
  return lettering(
    text,
    Math.floor((size * width) / result.info.width),
    color,
    weight,
  );
}

async function caption(slide, locale) {
  const label = await lettering(slide.label[locale], 31, theme.accent, 780);
  const [a, b] = slide.headline[locale].split("\n");
  const lines = async (size) =>
    Promise.all([
      lettering(a.trim(), size, "#272429"),
      lettering(b.trim(), size, theme.accent, 800),
    ]);
  let type = await lines(104);
  const longest = Math.max(...type.map((t) => t.info.width));
  if (longest > 926) type = await lines(Math.floor((104 * 926) / longest));
  const top = Math.round(
    (382 - label.info.height - type[0].info.height - type[1].info.height - 46) /
      2,
  );
  return [
    centered(label, top),
    centered(type[0], top + label.info.height + 28),
    centered(type[1], top + label.info.height + 46 + type[0].info.height),
  ];
}

async function phone(slide, locale, capture) {
  const id = slide.id.replace("dualmate-", "");
  const layers = await caption(slide, locale);
  const bg = svg(
    1080,
    1920,
    `<defs>
    <radialGradient id="wash" cx="70%" cy="87%" r="70%">
      <stop stop-color="#f9d5d0"/><stop offset="1" stop-color="${theme.bg}"/>
    </radialGradient></defs>
    <rect width="1080" height="1920" fill="url(#wash)"/>
    <g transform="rotate(-32 540 1150)" fill="none" stroke="#e9b5b0" stroke-width="2">
      <ellipse cx="540" cy="1150" rx="967" ry="426"/>
      <ellipse cx="540" cy="1150" rx="1002" ry="472" opacity=".55"/>
    </g>`,
  );
  if (id === "widgets") {
    for (const [index, element] of slide.imageElements.entries()) {
      const card = await sharp(path.join(__dirname, "assets", element.src))
        .resize(866)
        .png()
        .toBuffer({ resolveWithObject: true });
      const top = 404 + index * 712;
      layers.push(centered(card, top));
      const note = slide.textElements[index].text[locale];
      layers.push(
        centered(
          await fitted(note, 31, "#615956", 700, 900),
          top + card.info.height + 32,
        ),
      );
    }
  } else if (id === "all-in-one") {
    const [grid, note] = slide.textElements;
    const features = grid.text[locale].split(/\n+/).map((item) => item.trim());
    for (const [i, page] of ["details", "exams"].entries()) {
      const frame = await device(capture(page), 418, 918);
      layers.push({ input: frame.data, left: 82 + i * 484, top: 394 });
    }
    for (const [i, row] of [
      features.slice(0, 3),
      features.slice(3),
    ].entries()) {
      layers.push(
        centered(
          await fitted(row.join("   ·   "), 50, "#272429", 750),
          1430 + i * 86,
        ),
      );
    }
    layers.push(
      centered(await fitted(note.text[locale], 37, "#615956", 600), 1710),
    );
  } else {
    const frame = await device(capture(phoneCaptures[id]), 668, 1420);
    const y = 382;
    const x = Math.round((1080 - frame.info.width) / 2);
    const shadow = await sharp(
      svg(
        1080,
        1920,
        `<rect x="${x + 8}" y="${y + 32}" width="${frame.info.width - 16}" height="${frame.info.height}" rx="84" fill="#42292b" opacity=".25"/>`,
      ),
    )
      .blur(34)
      .png()
      .toBuffer();
    layers.push({ input: shadow, left: 0, top: 0 }, centered(frame, y));
  }
  return sharp(
    await sharp(bg).composite(layers).png().toBuffer(),
  ).removeAlpha();
}
async function social(locale) {
  const web = path.resolve(__dirname, "../../website/public");
  const frame = (name) =>
    device(path.join(web, "app", locale, name + ".webp"), 366, 812);
  const schedule = await frame("schedule");
  const grades = await frame("dualis");
  const icon = await sharp(path.join(web, "app/icon.png"))
    .resize(158)
    .png()
    .toBuffer();
  const brand = await lettering("DualMate", 138, "#28252a", 850);
  const tagline = await lettering(
    locale === "de" ? "Deine DHBW-App" : "Your DHBW app",
    69,
    theme.accent,
  );
  const features = await lettering(
    locale === "de"
      ? "Rapla  ·  Dualis  ·  Mensa  ·  Widgets"
      : "Rapla  ·  Dualis  ·  Canteen  ·  Widgets",
    35,
    "#565154",
    600,
  );
  const bg = svg(
    1672,
    941,
    `<rect width="1672" height="941" fill="${theme.bg}"/>
    <circle cx="1280" cy="585" r="525" fill="#fbe1de"/>`,
  );
  await sharp(bg)
    .composite([
      { input: icon, left: 106, top: 193 },
      { input: brand.data, left: 112, top: 397 },
      { input: tagline.data, left: 112, top: 540 },
      { input: features.data, left: 112, top: 658 },
      { input: grades.data, left: 1232, top: 90 },
      { input: schedule.data, left: 820, top: 26 },
    ])
    .jpeg({ quality: 92 })
    .toFile(
      path.join(
        web,
        locale === "de" ? "dualmate-hero.jpg" : "dualmate-hero-en.jpg",
      ),
    );
}

(async () => {
  for (const locale of project.locales) {
    const source = process.argv[2] ?? path.join(__dirname, "assets/redesign");
    const capture = (page, size = "phone") =>
      path.join(source, `${locale}-${size}-${page}.png`);
    const folder = path.join(out, locale, "phone");
    fs.mkdirSync(folder, { recursive: true });
    for (const [index, slide] of project.slidesByDevice.android.entries()) {
      const image = await phone(slide, locale, capture);
      const name = slide.id.replace("dualmate-", "");
      await image.png().toFile(path.join(folder, `0${index + 1}-${name}.png`));
    }
    const web = path.join("website/public/app", locale);
    fs.mkdirSync(web, { recursive: true });
    for (const [index, [page, fold]] of pages.entries()) {
      if (page !== "details") {
        const slug =
          { date_management: "dates", reminder: "reminders" }[page] ?? page;
        await sharp(capture(page))
          .resize(540)
          .webp({ quality: 92 })
          .toFile(path.join(web, slug + ".webp"));
      }
      if (!process.argv[2]) continue;
      for (const [group, size] of Object.entries({
        "tablet-7": "mini",
        "tablet-10": "tablet",
        foldable: fold,
      })) {
        const dest = path.join(out, locale, group);
        fs.mkdirSync(dest, { recursive: true });
        const suffix = group === "foldable" ? "-" + size : "";
        await sharp(capture(page, size))
          .removeAlpha()
          .png()
          .toFile(path.join(dest, `0${index + 1}-${page}${suffix}.png`));
      }
    }
    await social(locale);
  }
})();

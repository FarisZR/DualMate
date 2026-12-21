// Run from the repository root after installing the website dependencies.
const sharp = require("../../website/node_modules/sharp");
const fs = require("node:fs");
const out = "store-assets/play-store-screenshots/exports/redesign";
const theme = require("./app-store-screenshots.json").customThemes.dualmate;
const pages = [
  [
    "schedule",
    "Deine Woche.|Auf einen Blick.",
    "Your week.|At a glance.",
    "square",
  ],
  [
    "customize",
    "Deine Kurse.|Dein Plan.",
    "Your courses.|Your timetable.",
    "wide",
  ],
  [
    "dualis",
    "Deine Noten.|Direkt aus Dualis.",
    "Your grades.|From Dualis.",
    "cover",
  ],
  ["canteen", "Was gibt’s|in der Mensa?", "What’s|for lunch?", "wide"],
  ["reminder", "Rechtzeitig|erinnert.", "A reminder|before class.", "square"],
  ["date_management", "Klausuren|im Blick.", "Keep track|of exams.", "cover"],
  ["details", "Welcher Raum?|Welche Zeit?", "Which room?|What time?", "square"],
  ["exams", "Prüfungen|im Detail.", "Exam results|in detail.", "wide"],
];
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
      text: `<span foreground="${color}" letter_spacing="${-Math.round(size * 27)}">${line}</span>`,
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

async function phone(input, title) {
  const [a, b] = title.split("|");
  const frame = await device(input, 668, 1420);
  const x = Math.round((1080 - frame.info.width) / 2),
    y = 382;
  const lines = async (size) =>
    Promise.all([
      lettering(a, size, "#272429"),
      lettering(b, size, theme.accent, 800),
    ]);
  let type = await lines(108);
  const longest = Math.max(...type.map((t) => t.info.width));
  if (longest > 926) type = await lines(Math.floor((108 * 926) / longest));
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
  const top = Math.round(
    (y - type[0].info.height - type[1].info.height - 26) / 2,
  );
  return sharp(
    await sharp(bg)
      .composite([
        { input: shadow, left: 0, top: 0 },
        { input: frame.data, left: x, top: y },
        ...type.map(({ data, info }, i) => ({
          input: data,
          left: Math.round((1080 - info.width) / 2),
          top: top + (i ? type[0].info.height + 26 : 0),
        })),
      ])
      .png()
      .toBuffer(),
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
  for (const l of ["de", "en"])
    for (const [i, [p, de, en, fold]] of pages.entries()) {
      for (const [device, size] of Object.entries({
        phone: "phone",
        "tablet-7": "mini",
        "tablet-10": "tablet",
        foldable: fold,
      })) {
        if (!process.argv[2] && device !== "phone") continue;
        const folder = out + "/" + l + "/" + device;
        fs.mkdirSync(folder, { recursive: true });
        const file = `${l}-${size}-${p}.png`,
          input = path.join(
            process.argv[2] ?? __dirname + "/assets/redesign",
            file,
          );
        const img =
          device === "phone"
            ? await phone(input, l === "de" ? de : en)
            : sharp(input).removeAlpha();
        await img
          .png()
          .toFile(
            folder +
              "/0" +
              (i + 1) +
              "-" +
              p +
              (device === "foldable" ? "-" + size : "") +
              ".png",
          );
        if (device === "phone" && p !== "details") {
          const web = "website/public/app/" + l;
          fs.mkdirSync(web, { recursive: true });
          await sharp(input)
            .resize(540)
            .webp({ quality: 92 })
            .toFile(
              web +
                "/" +
                ({ date_management: "dates", reminder: "reminders" }[p] || p) +
                ".webp",
            );
        }
      }
    }
  for (const locale of ["de", "en"]) await social(locale);
})();

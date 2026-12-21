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
async function phone(input, title) {
  const [a, b] = title.split("|"),
    font = Math.min(110, Math.floor(1450 / Math.max(a.length, b.length)));
  const w = 668,
    h = Math.round((w * 892) / 412),
    x = (1080 - w) / 2,
    y = 414;
  const screen = await sharp(input)
    .resize(w, h)
    .composite([
      {
        input: svg(
          w,
          h,
          `<rect width="${w}" height="${h}" rx="46" fill="white"/>`,
        ),
        blend: "dest-in",
      },
    ])
    .png()
    .toBuffer();
  const bg = svg(
    1080,
    1920,
    `<rect width="1080" height="1920" fill="${theme.bg}"/>
 <g transform="rotate(-30 540 1150)"><ellipse cx="540" cy="1150" rx="840" ry="410" stroke="#e7d8d6" fill="none" stroke-width="4"/><circle cx="540" cy="740" r="20" fill="${theme.accent}"/></g>
 <circle cx="990" cy="1500" r="16" fill="${theme.accent}"/><circle cx="95" cy="790" r="9" fill="${theme.accent}"/>
 <g font-family="DejaVu Sans" font-weight="bold" text-anchor="middle" letter-spacing="-5" font-size="${font}"><text x="540" y="165" fill="${theme.fg}">${a}</text><text x="540" y="${165 + font + 6}" fill="${theme.accent}">${b}</text></g>
 <rect x="${x - 17}" y="${y - 17}" width="${w + 34}" height="${h + 34}" rx="60" fill="#222326"/>`,
  );
  return sharp(
    await sharp(bg)
      .composite([{ input: screen, left: x, top: y }])
      .png()
      .toBuffer(),
  ).removeAlpha();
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
          input = require("node:path").join(process.argv[2] ?? __dirname + "/assets/redesign", file);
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
            .resize(618)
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
})();

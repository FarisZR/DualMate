// Run from the repository root after installing the website dependencies.
const sharp = require("../../website/node_modules/sharp");
const fs = require("node:fs");
const out = "build/play-listing";
const project = require("./app-store-screenshots.json");
const theme = project.customThemes.dualmate;
const pages = [
  ["schedule", "schedule", "square"],
  ["customization", "customize", "wide"],
  ["dualis", "dualis", "cover"],
  ["canteen", "canteen", "wide"],
];
const formats = {
  phone: [1080, 1920],
  mini: [1920, 1080],
  tablet: [2560, 1440],
  square: [1680, 1680],
  wide: [2048, 1536],
  cover: [960, 1536],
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
  const rim = Math.round(Math.min(w, h) * (w < h ? 0.023 : 0.028));
  const radius = Math.round(Math.min(w, h) * (w < h ? 0.104 : 0.058));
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

async function design(slide, locale, input, [width, height]) {
  const portrait = width < height;
  const scale = height / 1920;
  const label = await lettering(
    slide.label[locale],
    Math.round(31 * scale * (portrait ? 1 : 1.55)),
    theme.accent,
    780,
  );
  const words = slide.headline[locale].split("\n");
  const lines = (size) =>
    Promise.all(
      words.map((text, i) =>
        lettering(
          text.trim(),
          size,
          i ? theme.accent : "#272429",
          i ? 800 : 760,
        ),
      ),
    );
  const size = Math.round((portrait ? 104 : 110) * scale);
  let [a, b] = await lines(size);
  const gap = Math.round(24 * scale);
  const span = portrait
    ? Math.max(a.info.width, b.info.width)
    : a.info.width + b.info.width + gap;
  if (span > width * 0.86)
    [a, b] = await lines(Math.floor((size * width * 0.86) / span));
  const top = Math.round(height * (portrait ? 0.199 : 0.222));
  const frame = await device(
    input,
    Math.round(width * (portrait ? 0.6185 : 0.88)),
    Math.round(height * (portrait ? 0.7396 : 0.673)),
  );
  const x = Math.round((width - frame.info.width) / 2);
  const layers = [];
  function place(item, y, left = (width - item.info.width) / 2) {
    layers.push({
      input: item.data,
      top: Math.round(y),
      left: Math.round(left),
    });
  }
  const textHeight = portrait
    ? a.info.height + b.info.height + 18 * scale
    : Math.max(a.info.height, b.info.height);
  const spacing = 28 * scale;
  const start = (top - label.info.height - spacing - textHeight) / 2;
  place(label, start);
  const y = start + label.info.height + spacing;
  if (portrait) {
    place(a, y);
    place(b, y + a.info.height + 18 * scale);
  } else {
    const left = (width - a.info.width - gap - b.info.width) / 2;
    place(a, y, left);
    place(b, y, left + a.info.width + gap);
  }
  const bg = svg(
    width,
    height,
    `<defs>
    <radialGradient id="wash" cx="70%" cy="87%" r="70%">
      <stop stop-color="#f9d5d0"/><stop offset="1" stop-color="${theme.bg}"/>
    </radialGradient>
    <linearGradient id="fade" x2="0" y2="1">
      <stop offset="16%" stop-color="${theme.bg}"/>
      <stop offset="31%" stop-color="${theme.bg}" stop-opacity="0"/>
    </linearGradient></defs>
    <rect width="100%" height="100%" fill="url(#wash)"/>
    <g transform="rotate(-32 ${width / 2} ${height * 0.6})" fill="none" stroke="#e9b5b0" stroke-width="2">
      <ellipse cx="50%" cy="60%" rx="90%" ry="22%"/>
      <ellipse cx="50%" cy="60%" rx="93%" ry="25%"/>
    </g>
    <rect width="100%" height="100%" fill="url(#fade)"/>`,
  );
  const shadow = await sharp(
    svg(
      width,
      height,
      `<rect x="${x + 8}" y="${top + 32 * scale}" width="${frame.info.width - 16}" height="${frame.info.height}" rx="${84 * scale}" fill="#42292b" opacity=".25"/>`,
    ),
  )
    .blur(34 * scale)
    .png()
    .toBuffer();
  layers.push({ input: shadow, left: 0, top: 0 });
  place(frame, top, x);
  return sharp(
    await sharp(bg).composite(layers).png().toBuffer(),
  ).removeAlpha();
}
(async () => {
  const source = process.argv[2];
  if (!source)
    throw new Error("Supply a local directory of full app captures.");
  for (const locale of project.locales) {
    for (const [index, [id, page, fold]] of pages.entries()) {
      const slide = project.slidesByDevice.android.find(
        (s) => s.id === "dualmate-" + id,
      );
      for (const [group, viewport] of Object.entries({
        phone: "phone",
        "tablet-7": "mini",
        "tablet-10": "tablet",
        foldable: fold,
      })) {
        const folder = path.join(out, locale, group);
        fs.mkdirSync(folder, { recursive: true });
        const input = path.join(source, `${locale}-${viewport}-${page}.png`);
        const image = await design(slide, locale, input, formats[viewport]);
        await image.png().toFile(path.join(folder, `0${index + 1}-${id}.png`));
      }
    }
  }
})();

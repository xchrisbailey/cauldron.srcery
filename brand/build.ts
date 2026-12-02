// Draws Cauldron's brand assets from one definition of the mark (the brand
// book's m-pot symbol on its 64×64 grid) for both themes.
import { mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { deflateSync } from "node:zlib";
import { Resvg } from "@resvg/resvg-js";

const palettes = {
  mocha: {
    bg: "#1e1e2e",
    crust: "#11111b",
    fg: "#cdd6f4",
    mauve: "#cba6f7",
    peach: "#fab387",
    yellow: "#f9e2af",
    pink: "#f5c2e7",
    lavender: "#b4befe",
  },
  latte: {
    bg: "#eff1f5",
    crust: "#dce0e8",
    fg: "#4c4f69",
    mauve: "#8839ef",
    peach: "#fe640b",
    yellow: "#df8e1d",
    pink: "#ea76cb",
    lavender: "#7287fd",
  },
} as const;
type Palette = (typeof palettes)[keyof typeof palettes];

/** The mark's shapes, with colors from `p`. `id` keeps clip-path ids unique when several marks share a document. */
const markBody = (p: Palette, id: string) => `
  <defs><clipPath id="${id}-pot"><path d="M14.5 28.5H49.5V33A17.5 17.5 0 0 1 14.5 33Z"/></clipPath></defs>
  <path fill="${p.peach}" d="M32 51Q39.5 57 37.8 60.6Q36.3 63.6 32 63.6Q27.7 63.6 26.2 60.6Q24.5 57 32 51Z"/>
  <path d="M19.5 49L16.5 58M44.5 49L47.5 58" stroke="${p.fg}" stroke-width="3" stroke-linecap="round" fill="none"/>
  <path d="M13 27H51V33A19 19 0 0 1 13 33Z" fill="${p.bg}" stroke="${p.fg}" stroke-width="3" stroke-linejoin="round"/>
  <path fill="${p.mauve}" clip-path="url(#${id}-pot)" d="M8 36Q14 31.5 20 36T32 36T44 36T56 36V60H8Z"/>
  <circle fill="${p.bg}" fill-opacity=".55" cx="25" cy="43" r="2.6"/>
  <circle fill="${p.bg}" fill-opacity=".55" cx="36" cy="47" r="1.8"/>
  <rect x="9" y="21" width="46" height="7" rx="3.5" fill="${p.bg}" stroke="${p.fg}" stroke-width="3"/>
  <circle fill="${p.mauve}" cx="27" cy="15" r="2.6"/>
  <circle cx="38" cy="11" r="3" stroke="${p.pink}" stroke-width="2" fill="none"/>
  <circle fill="${p.lavender}" cx="45" cy="3.5" r="2.2"/>
  <path fill="${p.yellow}" d="M12 3Q12 8.5 17.5 8.5Q12 8.5 12 14Q12 8.5 6.5 8.5Q12 8.5 12 3Z"/>`;

const svg = (viewBox: string, body: string, extra = "") =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${viewBox}"${extra}>${body}\n</svg>\n`;

// Just the mark, with a little room for the strokes and the flame.
const mark = (p: Palette) => svg("-1 -1 66 66", markBody(p, "m"));

// The mark beside the wordmark: "cauldron" in Geist 800, the pink ring and
// lavender dot rising out of the o, and a peach cursor.
const lockup = (p: Palette) =>
  svg(
    "0 0 360 80",
    `
  <g transform="translate(4 8)">${markBody(p, "l")}</g>
  <text x="84" y="60" fill="${p.fg}" font-family="Geist, 'Geist Variable', system-ui, sans-serif" font-weight="800" font-size="52" letter-spacing="-2.3">cauldron</text>
  <circle cx="255" cy="22" r="4.4" fill="none" stroke="${p.pink}" stroke-width="2.2"/>
  <circle cx="243" cy="14" r="2.9" fill="${p.lavender}"/>
  <rect x="330" y="55" width="22" height="5" rx="1" fill="${p.peach}"/>`,
  );

const out = process.argv[2] ?? new URL("..", import.meta.url).pathname;
const brandDir = join(out, "brand");
mkdirSync(brandDir, { recursive: true });

writeFileSync(join(brandDir, "mark-dark.svg"), mark(palettes.mocha));
writeFileSync(join(brandDir, "mark-light.svg"), mark(palettes.latte));
writeFileSync(join(brandDir, "lockup-dark.svg"), lockup(palettes.mocha));
writeFileSync(join(brandDir, "lockup-light.svg"), lockup(palettes.latte));

// The app icon, "Bubbles": a paper cauldron and three coral bubbles on an
// indigo tile, in Bedrock's colours. It follows Apple's app icon guidance: one
// focal shape, flat layers (background, pot, bubbles) that Liquid Glass lights
// on its own, and a light, dark and tinted version. Drawn on a 1024 grid.
const bedrock = {
  light: { top: "#5065e6", bottom: "#2f40a6", rim: "#f8f7f3", pot: "#f8f7f3", bubble: "#ec7e65" },
  dark: { top: "#2c2b28", bottom: "#161514", rim: "#a4bbff", pot: "#7e9afe", bubble: "#ec7e65" },
  // The tinted icon is greyscale: iOS recolours it with the person's tint.
  tinted: { top: "#1c1b19", bottom: "#0b0b0a", rim: "#d9d9d9", pot: "#ffffff", bubble: "#8c8c8c" },
} as const;
type Appearance = keyof typeof bedrock;

const bubblesArt = (a: Appearance) => {
  const c = bedrock[a];
  return `
  <defs><linearGradient id="tile" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${c.top}"/><stop offset="1" stop-color="${c.bottom}"/></linearGradient></defs>
  <rect width="1024" height="1024" fill="url(#tile)"/>
  <rect x="232" y="470" width="560" height="80" rx="40" fill="${c.rim}"/>
  <path d="M276 568H748V596A236 206 0 0 1 276 596Z" fill="${c.pot}"/>
  <circle cx="448" cy="384" r="46" fill="${c.bubble}"/>
  <circle cx="584" cy="326" r="31" fill="${c.bubble}"/>
  <circle cx="500" cy="244" r="20" fill="${c.bubble}"/>`;
};

// iPhone: a full-bleed square; the system cuts the corners.
const iosIcon = (a: Appearance) => svg("0 0 1024 1024", bubblesArt(a));

// Mac: the same art in an 824-point rounded square, centred on a clear 1024 canvas.
const macIcon = () =>
  svg(
    "0 0 1024 1024",
    `
  <clipPath id="shape"><rect x="100" y="100" width="824" height="824" rx="185"/></clipPath>
  <g clip-path="url(#shape)"><g transform="translate(100 100) scale(${824 / 1024})">${bubblesArt("light")}</g></g>`,
  );

const render = (source: string, size: number) =>
  new Resvg(source, { fitTo: { mode: "width", value: size } }).render();
const png = (source: string, size: number) => render(source, size).asPng();

// The iPhone icon must have no alpha channel (App Store Connect rejects one), and
// resvg only writes RGBA, so drop the alpha and encode a plain RGB PNG.
const crcTable = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
const crc32 = (bytes: Uint8Array) => {
  let c = 0xffffffff;
  for (const b of bytes) c = crcTable[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
};
const chunk = (type: string, data: Uint8Array) => {
  const out = Buffer.alloc(12 + data.length);
  out.writeUInt32BE(data.length, 0);
  out.write(type, 4, "ascii");
  out.set(data, 8);
  out.writeUInt32BE(crc32(out.subarray(4, 8 + data.length)), 8 + data.length);
  return out;
};
const opaquePng = (source: string, size: number) => {
  const { pixels, width, height } = render(source, size);
  const raw = Buffer.alloc(height * (1 + width * 3));
  for (let y = 0; y < height; y++) {
    const row = y * (1 + width * 3);
    for (let x = 0; x < width; x++) {
      const from = (y * width + x) * 4;
      raw.set(pixels.subarray(from, from + 3), row + 1 + x * 3);
    }
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header.set([8, 2, 0, 0, 0], 8); // 8-bit RGB
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", header),
    chunk("IDAT", deflateSync(raw)),
    chunk("IEND", new Uint8Array()),
  ]);
};

const iconSet = join(out, "apple/Cauldron/Assets.xcassets/AppIcon.appiconset");
for (const a of ["light", "dark", "tinted"] as const) {
  writeFileSync(join(brandDir, `app-icon-ios-${a}.svg`), iosIcon(a));
  writeFileSync(join(iconSet, `ios-${a}.png`), opaquePng(iosIcon(a), 1024));
}
writeFileSync(join(brandDir, "app-icon-mac.svg"), macIcon());
for (const size of [16, 32, 128, 256, 512]) {
  writeFileSync(join(iconSet, `mac-${size}@1x.png`), png(macIcon(), size));
  writeFileSync(join(iconSet, `mac-${size}@2x.png`), png(macIcon(), size * 2));
}

console.log(`Wrote brand assets to ${brandDir} and the app icon to ${iconSet}`);

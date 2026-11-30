#!/usr/bin/osascript -l JavaScript

// Draws the icon for each working status, saved as icons/status-<status>.png.
// Every icon is the same tile as the phases of the day (make-phase-icons.js),
// with its thin light edge, but filled with a single colour
// rather than a scene: a traffic light for scanning which cities a time suits,
// with a white symbol for the status in the middle. Having no horizon keeps
// them from being read as phases. The colours and symbols are set for each
// status in LOOKS below; the statuses come from WORKING_STATUS_WORDS in
// lib/format.js.
//
// Each icon is built as SVG and drawn to a PNG by NSImage, which renders the
// gradients, clipping and blur the SVG uses.
//
// Run from the workflow folder:  resources/make-status-icons.js
// With a folder as its argument, it also writes each icon's SVG there, for
// looking at in a browser.

ObjC.import("Foundation");
ObjC.import("AppKit");

const SIZE = 256; // pixels; the detail view's tile is 88pt, 176px on Retina

// The tile, in a 100×100 viewBox, as for the phases.
const TILE = { inset: 1.5, radius: 22 };
// The tile's finish. `sheen` and `edge` are as in make-phase-icons.js: the
// opacity of the white sheen over the top half (0 for none) and of the thin
// light edge. `gradient` is how much lighter the tile's top is than its
// bottom, in OKLab lightness (0 to 1; 0 is flat), centred on the status's
// colour. `shadow` is the opacity of the symbol's shadow (0 for none), which is
// the status's colour made 0.25 darker in OKLab lightness, whatever the
// gradient.
const FINISH = { sheen: 0, edge: 0.18, gradient: 0.1, shadow: 0.2 };

// The symbols, in the same viewBox, centred on the tile. Each is white
// `shapes`, which cast a shadow, and `details` drawn over them, filled by
// default with the tile's own colour (url(#paint)) so they look cut out. A
// mask would cut them out, but CoreSVG draws a mask's curves jagged.
const SYMBOLS = {
  // A cup of coffee on a saucer, with steam.
  cup: {
    shapes: [
      `<path d="M27 44 H65 L62.5 66 Q61 76 51 76 H41 Q31 76 29.5 66 Z"/>`,
      `<circle cx="66" cy="55" r="7.5" fill="none" stroke="#ffffff" stroke-width="5"/>`,
      `<rect x="20" y="78" width="52" height="5" rx="2.5"/>`,
      `<path d="M39 38 q-4 -5 0 -10 t0 -10 M53 38 q-4 -5 0 -10 t0 -10" fill="none" stroke="#ffffff" stroke-width="4" stroke-linecap="round"/>`,
    ],
  },
  // A briefcase, with a band and clasp across it.
  briefcase: {
    shapes: [
      `<rect x="40" y="25" width="20" height="16" rx="4.5" fill="none" stroke="#ffffff" stroke-width="5"/>`,
      `<rect x="21" y="36" width="58" height="42" rx="7"/>`,
    ],
    details: [
      `<rect x="21" y="51" width="58" height="3.5"/>`,
      `<rect x="41.5" y="45.5" width="17" height="14" rx="3.5"/>`,
      `<rect x="44.5" y="48.5" width="11" height="8" rx="2" fill="#ffffff"/>`,
    ],
  },
  // A table lamp.
  lamp: {
    shapes: [
      `<path d="M37 24 H63 L74 54 H26 Z" stroke="#ffffff" stroke-width="3" stroke-linejoin="round"/>`,
      `<rect x="47.5" y="52" width="5" height="22"/>`,
      `<rect x="33" y="72" width="34" height="7" rx="3.5"/>`,
    ],
  },
  // Someone asleep in bed, seen from the side: their head by the headboard
  // and their body under the covers, with Zs rising, as in 💤.
  bed: {
    shapes: [
      `<rect x="13" y="38" width="7" height="46" rx="3"/>`,
      `<rect x="13" y="69" width="75" height="8" rx="2.5"/>`,
      `<rect x="81" y="69" width="7" height="15" rx="3"/>`,
      `<circle cx="31" cy="57" r="8"/>`,
      `<path d="M43 66 V57 Q43 50 50 50 H84 Q88 50 88 54 V66 Z"/>`,
      `<path d="M39 36 h5 l-5 6 h5 M49 25 h7 l-7 8 h7 M61 13 h9 l-9 11 h9" fill="none" stroke="#ffffff" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"/>`,
    ],
  },
  // A beach umbrella, tilted: a scalloped canopy with ribs, on a pole. Turned
  // about the middle of the tile, then moved so its bounds are centred.
  umbrella: {
    transform: "translate(48.6 49) scale(0.9) rotate(30) translate(-50 -50)",
    shapes: [
      `<path d="M50 30 V90" stroke="#ffffff" stroke-width="5.5" stroke-linecap="round"/>`,
      `<circle cx="50" cy="15" r="3"/>`,
      `<path d="M13 52 Q15 18 50 16 Q85 18 87 52 Q78.5 44 68.5 52 Q59.5 44 50 52 Q40.5 44 31.5 52 Q21.5 44 13 52 Z"/>`,
    ],
    details: [
      `<path d="M50 18 Q38 28 31.5 50 M50 18 Q62 28 68.5 50" fill="none" stroke="url(#paint)" stroke-width="2.5" stroke-linecap="round"/>`,
    ],
  },
};

// Each status's look: the tile's colour, and its symbol. The tile is shaded
// lighter at the top by FINISH.gradient, or by the look's own `gradient` where
// it has one (see "Working statuses" in DEVELOPMENT.md). The colours are a traffic light: green during work, amber
// before it, orange after it and red while asleep, so amber, orange and red run
// through the day, clear of the phases' purples at sunset and dusk. The weekend
// is a royal blue, as strong as the working green, with a hue between the
// phases' sky blues and the violet of dawn and dusk.
const LOOKS = {
  morning: { colour: "#f4a726", symbol: "cup" },
  working: { colour: "#37af5a", symbol: "briefcase" },
  evening: { colour: "#f1792b", symbol: "lamp" },
  // A saturated red looks lighter than OKLab measures, so its gradient looked
  // stronger than the others' at the same step.
  asleep: { colour: "#d5433d", symbol: "bed", gradient: 0.07 },
  weekend: { colour: "#3761ae", symbol: "umbrella" },
};

function run(argv) {
  const source = $.NSString.stringWithContentsOfFileEncodingError("lib/format.js", $.NSUTF8StringEncoding, null);
  if (source.isNil()) throw new Error("Can't load lib/format.js (run from the workflow folder)");
  // The file's last value is the list's, since a const isn't visible outside eval.
  const statuses = Object.keys((0, eval)(`${source.js}\nWORKING_STATUS_WORDS`));

  const missing = statuses.filter((status) => !LOOKS[status]);
  if (missing.length) throw new Error(`No look for ${missing.join(", ")}: add it to LOOKS`);

  const svgFolder = argv[0];
  const fileManager = $.NSFileManager.defaultManager;
  for (const folder of ["icons", svgFolder].filter(Boolean)) {
    fileManager.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(folder, true, $(), null);
  }

  const written = statuses.map((status) => {
    const svg = statusSvg(LOOKS[status]);
    if (svgFolder) writeText(`${svgFolder}/status-${status}.svg`, svg);
    const path = `icons/status-${status}.png`;
    drawSvg(svg, path);
    return path;
  });
  return `Wrote ${written.join(", ")}`;
}

// The SVG for a status's icon.
function statusSvg({ colour, symbol: name, gradient = FINISH.gradient }) {
  const symbol = SYMBOLS[name];
  const colours = [lighten(colour, gradient / 2), lighten(colour, -gradient / 2)];
  const shade = lighten(colour, -0.25);
  const { inset, radius } = TILE;
  const side = 100 - 2 * inset;
  const stop = (offset, colour, opacity = 1) =>
    `<stop offset="${offset}" stop-color="${colour}" stop-opacity="${opacity}"/>`;

  const defs = [
    `<clipPath id="tile"><rect x="${inset}" y="${inset}" width="${side}" height="${side}" rx="${radius}"/></clipPath>`,
    // In user space, so a detail filled with it matches the tile behind it.
    `<linearGradient id="paint" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="0" y2="100">${stop(0, colours[0])}${stop(1, colours[1])}</linearGradient>`,
    // A sheen over the top half, if FINISH.sheen is above 0.
    `<linearGradient id="sheen" x1="0" y1="0" x2="0" y2="1">${stop(0, "#ffffff", FINISH.sheen)}${stop(0.5, "#ffffff", 0)}</linearGradient>`,
    // The symbol's shadow. CoreSVG ignores separate horizontal and vertical
    // blur amounts, so it's one for both.
    `<filter id="shadow" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="1.6"/></filter>`,
  ];

  // Each layer of the symbol, moved into place by its transform, if any.
  const place = (markup) => (symbol.transform ? `<g transform="${symbol.transform}">${markup}</g>` : markup);
  const shapes = place(symbol.shapes.join(""));
  const scene = [
    `<rect width="100" height="100" fill="url(#paint)"/>`,
    `<g transform="translate(0 2)" fill="${shade}" opacity="${FINISH.shadow}" filter="url(#shadow)">` +
      shapes.replace(/#ffffff/g, shade) +
      `</g>`,
    `<g fill="#ffffff">${shapes}</g>`,
    `<g fill="url(#paint)">${place((symbol.details || []).join(""))}</g>`,
    `<rect width="100" height="100" fill="url(#sheen)"/>`,
  ];

  // A thin light edge, as on the phases.
  const edge = `<rect x="${inset + 0.6}" y="${inset + 0.6}" width="${side - 1.2}" height="${side - 1.2}" rx="${radius - 0.5}" fill="none" stroke="#ffffff" stroke-opacity="${FINISH.edge}" stroke-width="1.2"/>`;

  return (
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="${SIZE}" height="${SIZE}">` +
    `<defs>${defs.join("")}</defs>` +
    `<g clip-path="url(#tile)">${scene.join("")}</g>${edge}</svg>\n`
  );
}

// `colour` ("#rrggbb") with its OKLab lightness raised by `amount` (lowered if
// negative), keeping its hue. Where that falls outside sRGB, as a bright
// yellow made lighter does, its saturation is reduced until it fits, rather
// than each channel being clipped, which would shift the hue.
function lighten(colour, amount) {
  const [L, a, b] = oklab([1, 3, 5].map((i) => parseInt(colour.slice(i, i + 2), 16) / 255));
  const at = (saturation) => srgb([L + amount, a * saturation, b * saturation]);
  const fits = (rgb) => rgb.every((v) => v >= 0 && v <= 1);
  let saturation = 1;
  if (!fits(at(1))) {
    let [low, high] = [0, 1];
    while (high - low > 0.001) {
      const middle = (low + high) / 2;
      if (fits(at(middle))) low = middle;
      else high = middle;
    }
    saturation = low;
  }
  const channel = (v) =>
    Math.round(Math.min(1, Math.max(0, v)) * 255)
      .toString(16)
      .padStart(2, "0");
  return `#${at(saturation).map(channel).join("")}`;
}

// sRGB channels (0 to 1) to OKLab, and back, from
// https://bottosson.github.io/posts/oklab/
function oklab(rgb) {
  const [r, g, b] = rgb.map((v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4));
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return [
    0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
  ];
}

function srgb([L, a, b]) {
  const l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3;
  const m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3;
  const s = (L - 0.0894841775 * a - 1.291485548 * b) ** 3;
  const linear = [
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
  ];
  return linear.map((v) => (v <= 0.0031308 ? 12.92 * v : 1.055 * v ** (1 / 2.4) - 0.055));
}

function writeText(path, text) {
  if (!$(text).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null)) {
    throw new Error(`Can't write ${path}`);
  }
}

// Draws `svg` to a SIZE×SIZE PNG at `path`.
function drawSvg(svg, path) {
  const image = $.NSImage.alloc.initWithData($(svg).dataUsingEncoding($.NSUTF8StringEncoding));
  if (image.isNil()) throw new Error(`Can't read the SVG for ${path}`);
  const bitmap =
    $.NSBitmapImageRep.alloc.initWithBitmapDataPlanesPixelsWidePixelsHighBitsPerSampleSamplesPerPixelHasAlphaIsPlanarColorSpaceNameBytesPerRowBitsPerPixel(
      null,
      SIZE,
      SIZE,
      8,
      4,
      true,
      false,
      $.NSDeviceRGBColorSpace,
      0,
      0,
    );
  $.NSGraphicsContext.saveGraphicsState;
  $.NSGraphicsContext.setCurrentContext($.NSGraphicsContext.graphicsContextWithBitmapImageRep(bitmap));
  image.drawInRect($.NSMakeRect(0, 0, SIZE, SIZE));
  $.NSGraphicsContext.restoreGraphicsState;
  const png = bitmap.representationUsingTypeProperties($.NSBitmapImageFileTypePNG, $());
  if (!png.writeToFileAtomically(path, true)) throw new Error(`Can't write ${path}`);
}

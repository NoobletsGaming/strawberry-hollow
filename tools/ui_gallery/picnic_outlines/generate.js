"use strict";

// Deterministic source generator for the picnic outline review samples.
// Run from the project root with: node tools/ui_gallery/picnic_outlines/generate.js

const fs = require("node:fs");
const path = require("node:path");
const zlib = require("node:zlib");

const SCALE = 4;
const OUTER_INSET = 0;
const OUTER_RADIUS = 13;
const FRAME_INSET = 8;
const FRAME_RADIUS = 5;
const STITCH_INSET = 9.75;
const STITCH_RADIUS = 3.25;
const CHECK_ALONG_TARGET = 16;
const CHECK_DEPTH = 4;

const STATE_PALETTES = {
  default: {
    cream: [0xFE, 0xEF, 0xE5],
    coral: [0xEB, 0xAF, 0xA9],
    berry: [0xD8, 0x8F, 0x90],
    seam: [0xD5, 0xA1, 0x9A],
    edge: [0x99, 0x5F, 0x63],
  },
  disabled: {
    cream: [0xE6, 0xE6, 0xE6],
    coral: [0xC4, 0xC4, 0xC4],
    berry: [0xAA, 0xAA, 0xAA],
    seam: [0xA3, 0xA3, 0xA3],
    edge: [0x77, 0x77, 0x77],
  },
  highlight: {
    cream: [0xFF, 0xF0, 0xDA],
    coral: [0xEA, 0xA4, 0x8F],
    berry: [0xC9, 0x6B, 0x6A],
    seam: [0x9C, 0x42, 0x7E],
    edge: [0x78, 0x42, 0x49],
  },
};

const SIZES = [
  { key: "small", width: 160, height: 56 },
  { key: "medium", width: 200, height: 80 },
  { key: "large", width: 290, height: 112 },
];

function clamp(value, lo, hi) {
  return Math.max(lo, Math.min(hi, value));
}

function smoothstep(edge0, edge1, value) {
  const t = clamp((value - edge0) / (edge1 - edge0), 0, 1);
  return t * t * (3 - 2 * t);
}

function mix(a, b, t) {
  return [
    Math.round(a[0] + (b[0] - a[0]) * t),
    Math.round(a[1] + (b[1] - a[1]) * t),
    Math.round(a[2] + (b[2] - a[2]) * t),
  ];
}

function sdRoundRect(x, y, left, top, right, bottom, radius) {
  const qx = Math.abs(x - (left + right) * 0.5) - ((right - left) * 0.5 - radius);
  const qy = Math.abs(y - (top + bottom) * 0.5) - ((bottom - top) * 0.5 - radius);
  return Math.hypot(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) - radius;
}

function roundedPerimeterLength(width, height, radius) {
  return 2 * (width - 2 * radius) + 2 * (height - 2 * radius) + 2 * Math.PI * radius;
}

function roundedPerimeterCoordinates(x, y, width, height, radius) {
  const topLength = width - 2 * radius;
  const sideLength = height - 2 * radius;
  const quarterArc = radius * Math.PI * 0.5;
  let tangent;
  let depth;

  if (x < radius && y < radius) {
    const dx = x - radius;
    const dy = y - radius;
    let angle = Math.atan2(dy, dx);
    if (angle < 0) angle += Math.PI * 2;
    tangent = 2 * topLength + 3 * quarterArc + 2 * sideLength + radius * (angle - Math.PI);
    depth = radius - Math.hypot(dx, dy);
  } else if (x > width - radius && y < radius) {
    const dx = x - (width - radius);
    const dy = y - radius;
    const angle = Math.atan2(dy, dx);
    tangent = topLength + radius * (angle + Math.PI * 0.5);
    depth = radius - Math.hypot(dx, dy);
  } else if (x > width - radius && y > height - radius) {
    const dx = x - (width - radius);
    const dy = y - (height - radius);
    const angle = Math.atan2(dy, dx);
    tangent = topLength + quarterArc + sideLength + radius * angle;
    depth = radius - Math.hypot(dx, dy);
  } else if (x < radius && y > height - radius) {
    const dx = x - radius;
    const dy = y - (height - radius);
    const angle = Math.atan2(dy, dx);
    tangent = topLength + 2 * quarterArc + sideLength + topLength + radius * (angle - Math.PI * 0.5);
    depth = radius - Math.hypot(dx, dy);
  } else if (y < radius) {
    tangent = x - radius;
    depth = y;
  } else if (x > width - radius) {
    tangent = topLength + quarterArc + (y - radius);
    depth = width - x;
  } else if (y > height - radius) {
    tangent = topLength + 2 * quarterArc + sideLength + (width - radius - x);
    depth = height - y;
  } else if (x < radius) {
    tangent = 2 * topLength + 3 * quarterArc + sideLength + (height - radius - y);
    depth = x;
  } else {
    throw new Error("Checker mapping received a point outside the rounded frame band");
  }

  return { tangent, depth: clamp(depth, 0, FRAME_INSET - 0.000001) };
}

function fabricColor(x, y, width, height, tangentCellWidth, palette) {
  const mapped = roundedPerimeterCoordinates(x, y, width, height, OUTER_RADIUS);
  const col = Math.floor(mapped.tangent / tangentCellWidth);
  const row = Math.floor(mapped.depth / CHECK_DEPTH);
  const colStripe = (col & 1) !== 0;
  const rowStripe = (row & 1) !== 0;
  let base = palette.cream;
  if (colStripe && rowStripe) base = palette.berry;
  else if (colStripe || rowStripe) base = palette.coral;

  // Low-contrast cross-grain and a soft, top-left fabric sheen.
  const weave = 0.989
    + 0.006 * Math.sin((x + 0.31 * y) * 1.7)
    + 0.005 * Math.sin((y - 0.17 * x) * 2.1)
    + 0.009 * (1 - y / height);
  const edgeFade = 0.018 * Math.exp(-Math.max(0, Math.min(x, width - x, y, height - y)) / 2.2);
  const factor = clamp(weave - edgeFade, 0.955, 1.015);
  return [Math.round(base[0] * factor), Math.round(base[1] * factor), Math.round(base[2] * factor)];
}

function blendPixel(buffer, stride, x, y, color, coverage, baseAlpha) {
  if (coverage <= 0) return;
  const i = (y * stride + x) * 4;
  const oldAlpha = buffer[i + 3] / 255;
  const addAlpha = coverage * baseAlpha;
  const outAlpha = addAlpha + oldAlpha * (1 - addAlpha);
  if (outAlpha <= 0) return;
  const keep = oldAlpha * (1 - addAlpha);
  const add = addAlpha;
  buffer[i] = Math.round((color[0] * add + buffer[i] * keep) / outAlpha);
  buffer[i + 1] = Math.round((color[1] * add + buffer[i + 1] * keep) / outAlpha);
  buffer[i + 2] = Math.round((color[2] * add + buffer[i + 2] * keep) / outAlpha);
  buffer[i + 3] = Math.round(outAlpha * 255);
}

function makeRoundRectPath(left, top, right, bottom, radius) {
  const points = [];
  const add = (x, y) => points.push({ x, y });
  const arc = (cx, cy, start, end) => {
    const steps = Math.max(4, Math.ceil(Math.abs(end - start) * radius * 2.5));
    for (let i = 1; i <= steps; i++) {
      const angle = start + (end - start) * i / steps;
      add(cx + Math.cos(angle) * radius, cy + Math.sin(angle) * radius);
    }
  };
  add(left + radius, top);
  add(right - radius, top);
  arc(right - radius, top + radius, -Math.PI / 2, 0);
  add(right, bottom - radius);
  arc(right - radius, bottom - radius, 0, Math.PI / 2);
  add(left + radius, bottom);
  arc(left + radius, bottom - radius, Math.PI / 2, Math.PI);
  add(left, top + radius);
  arc(left + radius, top + radius, Math.PI, Math.PI * 1.5);
  return points;
}

function pathLength(points) {
  let total = 0;
  for (let i = 0; i < points.length; i++) {
    const a = points[i];
    const b = points[(i + 1) % points.length];
    total += Math.hypot(b.x - a.x, b.y - a.y);
  }
  return total;
}

function pointAt(points, distance) {
  const total = pathLength(points);
  let remaining = distance % total;
  for (let i = 0; i < points.length; i++) {
    const a = points[i];
    const b = points[(i + 1) % points.length];
    const length = Math.hypot(b.x - a.x, b.y - a.y);
    if (remaining <= length || i === points.length - 1) {
      const t = length <= 0 ? 0 : remaining / length;
      return { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t };
    }
    remaining -= length;
  }
  return points[0];
}

function drawLine(buffer, pixelWidth, pixelHeight, ax, ay, bx, by, color, alpha, lineWidth) {
  const minX = Math.max(0, Math.floor((Math.min(ax, bx) - lineWidth) * SCALE));
  const maxX = Math.min(pixelWidth - 1, Math.ceil((Math.max(ax, bx) + lineWidth) * SCALE));
  const minY = Math.max(0, Math.floor((Math.min(ay, by) - lineWidth) * SCALE));
  const maxY = Math.min(pixelHeight - 1, Math.ceil((Math.max(ay, by) + lineWidth) * SCALE));
  const vx = bx - ax;
  const vy = by - ay;
  const lengthSquared = vx * vx + vy * vy;
  const radius = lineWidth * 0.5;
  for (let py = minY; py <= maxY; py++) {
    const y = (py + 0.5) / SCALE;
    for (let px = minX; px <= maxX; px++) {
      const x = (px + 0.5) / SCALE;
      const t = lengthSquared === 0 ? 0 : clamp(((x - ax) * vx + (y - ay) * vy) / lengthSquared, 0, 1);
      const distance = Math.hypot(x - (ax + t * vx), y - (ay + t * vy));
      const coverage = clamp((radius + 0.45 / SCALE - distance) * SCALE, 0, 1);
      blendPixel(buffer, pixelWidth, px, py, color, coverage, alpha);
    }
  }
}

function drawStitches(buffer, pixelWidth, pixelHeight, size, palette) {
  const path = makeRoundRectPath(
    STITCH_INSET,
    STITCH_INSET,
    size.width - STITCH_INSET,
    size.height - STITCH_INSET,
    STITCH_RADIUS,
  );
  const total = pathLength(path);
  const dashLength = 3;
  const dashPeriod = 5;
  const color = palette.seam;
  const alpha = 1;
  for (let d = 0.45; d < total; d += dashPeriod) {
    const start = pointAt(path, d);
    const end = pointAt(path, d + dashLength);
    drawLine(buffer, pixelWidth, pixelHeight, start.x, start.y, end.x, end.y, color, alpha, 1.25);
  }
}

function render(size, palette) {
  const pixelWidth = size.width * SCALE;
  const pixelHeight = size.height * SCALE;
  const buffer = new Uint8Array(pixelWidth * pixelHeight * 4);
  const outer = [OUTER_INSET, OUTER_INSET, size.width - OUTER_INSET, size.height - OUTER_INSET];
  const inner = [FRAME_INSET, FRAME_INSET, size.width - FRAME_INSET, size.height - FRAME_INSET];
  const perimeter = roundedPerimeterLength(size.width, size.height, OUTER_RADIUS);
  const tangentCellCount = Math.max(2, Math.round(perimeter / (CHECK_ALONG_TARGET * 2)) * 2);
  const tangentCellWidth = perimeter / tangentCellCount;
  const offsets = [-0.25, 0.25];

  for (let py = 0; py < pixelHeight; py++) {
    const y = (py + 0.5) / SCALE;
    for (let px = 0; px < pixelWidth; px++) {
      const x = (px + 0.5) / SCALE;
      let coverage = 0;
      let outerDistance = 0;
      let innerDistance = 0;
      for (const dy of offsets) {
        for (const dx of offsets) {
          const sx = x + dx / SCALE;
          const sy = y + dy / SCALE;
          const outerSd = sdRoundRect(sx, sy, outer[0], outer[1], outer[2], outer[3], OUTER_RADIUS);
          const innerSd = sdRoundRect(sx, sy, inner[0], inner[1], inner[2], inner[3], FRAME_RADIUS);
          if (outerSd <= 0 && innerSd >= 0) coverage += 0.25;
          outerDistance += Math.max(0, -outerSd) * 0.25;
          innerDistance += Math.max(0, innerSd) * 0.25;
        }
      }
      if (coverage === 0) continue;

      let color = fabricColor(x, y, size.width, size.height, tangentCellWidth, palette);
      const edgeShadow = 0.13 * (1 - smoothstep(0.25, 1.65, outerDistance));
      const innerRim = 0.10 * (1 - smoothstep(0.1, 1.25, innerDistance));
      color = mix(color, palette.edge, clamp(edgeShadow + innerRim, 0, 0.2));
      const topLight = 0.025 * (1 - y / size.height);
      color = color.map((channel) => Math.round(clamp(channel * (1 + topLight), 0, 255)));
      blendPixel(buffer, pixelWidth, px, py, color, coverage, 1);
    }
  }

  drawStitches(buffer, pixelWidth, pixelHeight, size, palette);
  return { width: pixelWidth, height: pixelHeight, data: buffer };
}

const CRC_TABLE = new Uint32Array(256);
for (let n = 0; n < 256; n++) {
  let c = n;
  for (let k = 0; k < 8; k++) c = (c & 1) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
  CRC_TABLE[n] = c >>> 0;
}

function crc32(buffer) {
  let c = 0xFFFFFFFF;
  for (const byte of buffer) c = CRC_TABLE[(c ^ byte) & 0xFF] ^ (c >>> 8);
  return (c ^ 0xFFFFFFFF) >>> 0;
}

function pngChunk(type, payload) {
  const typeBuffer = Buffer.from(type, "ascii");
  const length = Buffer.alloc(4);
  length.writeUInt32BE(payload.length, 0);
  const crcInput = Buffer.concat([typeBuffer, payload]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(crcInput), 0);
  return Buffer.concat([length, typeBuffer, payload, crc]);
}

function encodePng(image) {
  const header = Buffer.alloc(13);
  header.writeUInt32BE(image.width, 0);
  header.writeUInt32BE(image.height, 4);
  header[8] = 8;
  header[9] = 6;
  header[10] = 0;
  header[11] = 0;
  header[12] = 0;

  const rowBytes = image.width * 4;
  const scanlines = Buffer.alloc((rowBytes + 1) * image.height);
  for (let y = 0; y < image.height; y++) {
    const dst = y * (rowBytes + 1);
    scanlines[dst] = 0;
    Buffer.from(image.data.buffer, image.data.byteOffset + y * rowBytes, rowBytes)
      .copy(scanlines, dst + 1);
  }

  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    pngChunk("IHDR", header),
    pngChunk("IDAT", zlib.deflateSync(scanlines, { level: 9 })),
    pngChunk("IEND", Buffer.alloc(0)),
  ]);
}

function writeIfChanged(output, image) {
  const pngBytes = encodePng(image);
  try {
    if (fs.readFileSync(output).equals(pngBytes)) return false;
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
  }
  fs.writeFileSync(output, pngBytes);
  return true;
}

const outputDirectories = [
  __dirname,
  path.resolve(__dirname, "../../../ui/menu/art/buttons/picnic"),
];
for (const outputDirectory of outputDirectories) {
  fs.mkdirSync(outputDirectory, { recursive: true });
  for (const [state, palette] of Object.entries(STATE_PALETTES)) {
    for (const size of SIZES) {
      const name = size.key + "_" + state + ".png";
      const output = path.join(outputDirectory, name);
      const changed = writeIfChanged(output, render(size, palette));
      process.stdout.write(output + "  " + (size.width * SCALE) + "x" + (size.height * SCALE)
        + (changed ? " written" : " unchanged") + "\n");
    }
  }
}

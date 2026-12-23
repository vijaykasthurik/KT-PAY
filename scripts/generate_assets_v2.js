#!/usr/bin/env node
'use strict';

/**
 * Generates KT Pay v2.0.0 assets for the approved Option A ("Tread") monogram:
 * - assets/logo/kt_pay_logo.svg
 * - Android adaptive icon (electric blue #1746FF background + white safe-zone foreground + monochrome)
 * - Pure white Android system splash matching intro frame 0 (no flash/jump)
 * - Supersampled anti-aliased pre-API-26 launcher mipmap PNGs
 * - Warm original synthesized confirmation chime (assets/sounds/paid_chime.wav)
 */

const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const root = path.resolve(__dirname, '..');
const resDir = path.join(root, 'android/app/src/main/res');

// Exact approved Option A ("Tread") monogram paths (viewBox 0 0 100 100)
const TREAD_PATHS = [
  'M 9,20 H 22 V 80 H 9 Z',
  'M 26.5,47.5 L 45.5,20 H 60 L 41,47.5 Z',
  'M 26.5,52.5 H 41 L 60,80 H 45.5 Z',
  'M 64.5,20 H 92 V 32.5 H 82.5 V 80 H 69.5 V 32.5 H 56 Z',
];

fs.mkdirSync(path.join(root, 'assets/logo'), { recursive: true });
fs.mkdirSync(path.join(root, 'assets/sounds'), { recursive: true });
fs.mkdirSync(path.join(resDir, 'drawable'), { recursive: true });
fs.mkdirSync(path.join(resDir, 'drawable-v21'), { recursive: true });
fs.mkdirSync(path.join(resDir, 'mipmap-anydpi-v26'), { recursive: true });
fs.mkdirSync(path.join(resDir, 'values'), { recursive: true });

// 1. Master SVG source (monochrome #1746FF on transparent; works flat in any single color)
const svg = [
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="512" height="512">',
  ...TREAD_PATHS.map((d) => `  <path d="${d}" fill="#1746FF"/>`),
  '</svg>',
  '',
].join('\n');
fs.writeFileSync(path.join(root, 'assets/logo/kt_pay_logo.svg'), svg, 'utf8');

// Helper: scale & center 100x100 paths inside 108x108 adaptive icon safe zone
function transformPath(d, scale, tx, ty) {
  return d.replace(/(-?\d*\.?\d+),\s*(-?\d*\.?\d+)/g, (_, x, y) => {
    const nx = (parseFloat(x) * scale + tx).toFixed(2);
    const ny = (parseFloat(y) * scale + ty).toFixed(2);
    return `${nx},${ny}`;
  }).replace(/([HV])\s*(-?\d*\.?\d+)/g, (_, cmd, val) => {
    const n = parseFloat(val);
    const out = cmd === 'H' ? n * scale + tx : n * scale + ty;
    return `${cmd} ${out.toFixed(2)}`;
  });
}

function makeAdaptiveVector(fillHex, iconScale) {
  const tx = (108 - 100 * iconScale) / 2;
  const ty = (108 - 100 * iconScale) / 2;
  const paths = TREAD_PATHS.map(
    (d) => `    <path android:fillColor="${fillHex}" android:pathData="${transformPath(d, iconScale, tx, ty)}"/>`
  );
  return [
    '<vector xmlns:android="http://schemas.android.com/apk/res/android"',
    '    android:width="108dp"',
    '    android:height="108dp"',
    '    android:viewportWidth="108"',
    '    android:viewportHeight="108">',
    ...paths,
    '</vector>',
    '',
  ].join('\n');
}

// Inside 66dp safe circle on 108dp canvas: 100 * 0.54 = 54dp wide, diagonals stay comfortably inside 66dp!
fs.writeFileSync(path.join(resDir, 'drawable/ic_launcher_foreground.xml'), makeAdaptiveVector('#FFFFFF', 0.54), 'utf8');
fs.writeFileSync(path.join(resDir, 'drawable/ic_launcher_monochrome.xml'), makeAdaptiveVector('#000000', 0.54), 'utf8');
fs.writeFileSync(path.join(resDir, 'drawable/ic_launcher_background.xml'), [
  '<vector xmlns:android="http://schemas.android.com/apk/res/android"',
  '    android:width="108dp"',
  '    android:height="108dp"',
  '    android:viewportWidth="108"',
  '    android:viewportHeight="108">',
  '    <path android:fillColor="#1746FF" android:pathData="M0,0h108v108h-108z"/>',
  '</vector>',
  '',
].join('\n'), 'utf8');

const adaptiveXml = [
  '<?xml version="1.0" encoding="utf-8"?>',
  '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">',
  '    <background android:drawable="@drawable/ic_launcher_background"/>',
  '    <foreground android:drawable="@drawable/ic_launcher_foreground"/>',
  '    <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>',
  '</adaptive-icon>',
  '',
].join('\n');
fs.writeFileSync(path.join(resDir, 'mipmap-anydpi-v26/ic_launcher.xml'), adaptiveXml, 'utf8');
fs.writeFileSync(path.join(resDir, 'mipmap-anydpi-v26/ic_launcher_round.xml'), adaptiveXml, 'utf8');

// Pure white system splash matching intro animation frame 0.0s (no flash, no jump!)
const launchXml = [
  '<?xml version="1.0" encoding="utf-8"?>',
  '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">',
  '    <item android:drawable="@android:color/white" />',
  '</layer-list>',
  '',
].join('\n');
fs.writeFileSync(path.join(resDir, 'drawable/launch_background.xml'), launchXml, 'utf8');
fs.writeFileSync(path.join(resDir, 'drawable-v21/launch_background.xml'), launchXml, 'utf8');

// 2. Crisp anti-aliased pre-API-26 launcher PNGs using 4x supersampled polygon rasterizer
const POLYS = [
  [[9, 20], [22, 20], [22, 80], [9, 80]],
  [[26.5, 47.5], [45.5, 20], [60, 20], [41, 47.5]],
  [[26.5, 52.5], [41, 52.5], [60, 80], [45.5, 80]],
  [[64.5, 20], [92, 20], [92, 32.5], [82.5, 32.5], [82.5, 80], [69.5, 80], [69.5, 32.5], [56, 32.5]],
];

function pointInPoly(px, py, poly) {
  let inside = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const xi = poly[i][0], yi = poly[i][1];
    const xj = poly[j][0], yj = poly[j][1];
    const intersect = (yi > py) !== (yj > py) && px < ((xj - xi) * (py - yi)) / (yj - yi + 1e-12) + xi;
    if (intersect) inside = !inside;
  }
  return inside;
}

function insideRoundedSquare(x, y, px, r) {
  if (x < r && y < r) return (x - r) ** 2 + (y - r) ** 2 <= r * r;
  if (x > px - r && y < r) return (x - (px - r)) ** 2 + (y - r) ** 2 <= r * r;
  if (x < r && y > px - r) return (x - r) ** 2 + (y - (px - r)) ** 2 <= r * r;
  if (x > px - r && y > px - r) return (x - (px - r)) ** 2 + (y - (px - r)) ** 2 <= r * r;
  return true;
}

function crc32(buf) {
  let c = -1;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xedb88320 & -(c & 1));
  }
  return (c ^ -1) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([len, body, crc]);
}
function writePng(filePath, w, h, rgba) {
  const raw = Buffer.alloc(h * (1 + w * 4));
  for (let y = 0; y < h; y++) {
    raw[y * (1 + w * 4)] = 0;
    rgba.copy(raw, y * (1 + w * 4) + 1, y * w * 4, (y + 1) * w * 4);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  fs.writeFileSync(filePath, Buffer.concat([sig, chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}

function renderIconPng(px) {
  const buf = Buffer.alloc(px * px * 4);
  const sub = 4; // 4x4 supersampling
  const scale = 0.68;
  const radius = px * 0.22;
  for (let y = 0; y < px; y++) {
    for (let x = 0; x < px; x++) {
      let fgHits = 0;
      let bgHits = 0;
      for (let sy = 0; sy < sub; sy++) {
        for (let sx = 0; sx < sub; sx++) {
          const fx = x + (sx + 0.5) / sub;
          const fy = y + (sy + 0.5) / sub;
          if (!insideRoundedSquare(fx, fy, px, radius)) continue;
          bgHits++;
          // Map into 0..100 logo space centered with scale
          const lx = ((fx / px) - 0.5) / scale * 100 + 50;
          const ly = ((fy / px) - 0.5) / scale * 100 + 50;
          if (POLYS.some((poly) => pointInPoly(lx, ly, poly))) {
            fgHits++;
          }
        }
      }
      const idx = (y * px + x) * 4;
      const total = sub * sub;
      if (bgHits === 0) {
        buf[idx] = 0; buf[idx + 1] = 0; buf[idx + 2] = 0; buf[idx + 3] = 0;
      } else {
        const fgFrac = fgHits / bgHits;
        // Blend electric blue (#1746FF -> 23, 70, 255) and pure white (#FFFFFF)
        buf[idx] = Math.round(23 * (1 - fgFrac) + 255 * fgFrac);
        buf[idx + 1] = Math.round(70 * (1 - fgFrac) + 255 * fgFrac);
        buf[idx + 2] = Math.round(255 * (1 - fgFrac) + 255 * fgFrac);
        buf[idx + 3] = Math.round(255 * (bgHits / total));
      }
    }
  }
  return buf;
}

for (const [folder, px] of [
  ['mipmap-mdpi', 48],
  ['mipmap-hdpi', 72],
  ['mipmap-xhdpi', 96],
  ['mipmap-xxhdpi', 144],
  ['mipmap-xxxhdpi', 192],
]) {
  const dir = path.join(resDir, folder);
  fs.mkdirSync(dir, { recursive: true });
  writePng(path.join(dir, 'ic_launcher.png'), px, px, renderIconPng(px));
}

// 3. Original warm, crisp payment-received chime (E5 -> B5 -> E6 bell harmonic triad, 0.58s)
const sr = 44100;
const dur = 0.58;
const n = Math.floor(sr * dur);
const pcm = Buffer.alloc(n * 2);
const notes = [
  { start: 0.0, freq: 659.25, decay: 7.5, amp: 0.48 },   // E5
  { start: 0.085, freq: 987.77, decay: 6.2, amp: 0.52 }, // B5
  { start: 0.17, freq: 1318.51, decay: 5.0, amp: 0.34 }, // E6 shimmer
];
for (let i = 0; i < n; i++) {
  const t = i / sr;
  let sample = 0;
  for (const note of notes) {
    if (t < note.start) continue;
    const dt = t - note.start;
    const attack = Math.min(1, dt / 0.007);
    const env = attack * Math.exp(-dt * note.decay);
    sample +=
      env *
      note.amp *
      (0.76 * Math.sin(2 * Math.PI * note.freq * dt) +
        0.18 * Math.sin(2 * Math.PI * note.freq * 2 * dt) +
        0.06 * Math.sin(2 * Math.PI * note.freq * 3 * dt));
  }
  const v = Math.max(-1, Math.min(1, sample * 0.65));
  pcm.writeInt16LE(Math.round(v * 32767), i * 2);
}
const wav = Buffer.alloc(44 + pcm.length);
wav.write('RIFF', 0);
wav.writeUInt32LE(36 + pcm.length, 4);
wav.write('WAVE', 8);
wav.write('fmt ', 12);
wav.writeUInt32LE(16, 16);
wav.writeUInt16LE(1, 20);
wav.writeUInt16LE(1, 22);
wav.writeUInt32LE(sr, 24);
wav.writeUInt32LE(sr * 2, 28);
wav.writeUInt16LE(2, 32);
wav.writeUInt16LE(16, 34);
wav.write('data', 36);
wav.writeUInt32LE(pcm.length, 40);
pcm.copy(wav, 44);
fs.writeFileSync(path.join(root, 'assets/sounds/paid_chime.wav'), wav);

console.log('v2 assets generated: Tread SVG, adaptive/monochrome icons, white splash, mipmap PNGs, warm chime WAV (' + wav.length + ' bytes)');

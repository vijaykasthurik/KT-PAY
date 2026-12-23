#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const root = path.resolve(__dirname, '..');
fs.mkdirSync(path.join(root, 'assets/logo'), { recursive: true });
fs.mkdirSync(path.join(root, 'assets/sounds'), { recursive: true });

// 11x7 QR-module KT Pay mark:
// Left: K built from square QR modules where the inner stroke forms a payment tick (✓)
// Right: T built from square QR modules
const ktGrid = [
  [1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1],
  [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0],
  [1, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0],
  [1, 1, 0, 1, 0, 0, 0, 0, 1, 0, 0],
  [1, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0],
  [1, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0],
  [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0],
];

const cols = ktGrid[0].length;
const rows = ktGrid.length;

// 1. SVG logo (square 108x108, black on white)
const pad = 16;
const cell = (108 - pad * 2) / cols;
const gap = cell * 0.14;
const size = cell - gap;
const offsetY = (108 - rows * cell) / 2;
const rects = [];
for (let r = 0; r < rows; r++) {
  for (let c = 0; c < cols; c++) {
    if (!ktGrid[r][c]) continue;
    const x = (pad + c * cell + gap / 2).toFixed(2);
    const y = (offsetY + r * cell + gap / 2).toFixed(2);
    const s = size.toFixed(2);
    const rx = (size * 0.12).toFixed(2);
    rects.push(`  <rect x="${x}" y="${y}" width="${s}" height="${s}" rx="${rx}" fill="#0A0A0A"/>`);
  }
}
const svg = [
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108" width="108" height="108">',
  '  <rect width="108" height="108" fill="#FFFFFF"/>',
  ...rects,
  '</svg>',
  '',
].join('\n');
fs.writeFileSync(path.join(root, 'assets/logo/kt_pay_logo.svg'), svg, 'utf8');

// 2. Android adaptive icon vector drawables (within 66dp safe zone -> inset >= 21dp)
function makeVectorXml(colorHex, insetPad) {
  const vc = (108 - insetPad * 2) / cols;
  const vg = vc * 0.14;
  const vs = vc - vg;
  const oy = (108 - rows * vc) / 2;
  const paths = [];
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      if (!ktGrid[r][c]) continue;
      const x0 = insetPad + c * vc + vg / 2;
      const y0 = oy + r * vc + vg / 2;
      const d = `M${x0.toFixed(2)},${y0.toFixed(2)}h${vs.toFixed(2)}v${vs.toFixed(2)}h-${vs.toFixed(2)}z`;
      paths.push(`    <path android:fillColor="${colorHex}" android:pathData="${d}"/>`);
    }
  }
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

const resDir = path.join(root, 'android/app/src/main/res');
fs.mkdirSync(path.join(resDir, 'drawable'), { recursive: true });
fs.mkdirSync(path.join(resDir, 'drawable-v21'), { recursive: true });
fs.mkdirSync(path.join(resDir, 'mipmap-anydpi-v26'), { recursive: true });
fs.mkdirSync(path.join(resDir, 'xml'), { recursive: true });

fs.writeFileSync(path.join(resDir, 'drawable/ic_launcher_foreground.xml'), makeVectorXml('#0A0A0A', 22), 'utf8');
fs.writeFileSync(path.join(resDir, 'drawable/ic_launcher_monochrome.xml'), makeVectorXml('#000000', 22), 'utf8');
fs.writeFileSync(path.join(resDir, 'drawable/ic_launcher_background.xml'), [
  '<vector xmlns:android="http://schemas.android.com/apk/res/android"',
  '    android:width="108dp"',
  '    android:height="108dp"',
  '    android:viewportWidth="108"',
  '    android:viewportHeight="108">',
  '    <path android:fillColor="#FFFFFF" android:pathData="M0,0h108v108h-108z"/>',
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

// Launch background using the centered KT Pay logo vector
const launchXml = [
  '<?xml version="1.0" encoding="utf-8"?>',
  '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">',
  '    <item android:drawable="@android:color/white" />',
  '    <item',
  '        android:width="120dp"',
  '        android:height="120dp"',
  '        android:gravity="center"',
  '        android:drawable="@drawable/ic_launcher_foreground" />',
  '</layer-list>',
  '',
].join('\n');
fs.writeFileSync(path.join(resDir, 'drawable/launch_background.xml'), launchXml, 'utf8');
fs.writeFileSync(path.join(resDir, 'drawable-v21/launch_background.xml'), launchXml, 'utf8');

// 3. Minimal PNG encoder for pre-API-26 launcher mipmaps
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
function writePng(filePath, w, h, pixelsRgba) {
  const raw = Buffer.alloc(h * (1 + w * 4));
  for (let y = 0; y < h; y++) {
    raw[y * (1 + w * 4)] = 0;
    pixelsRgba.copy(raw, y * (1 + w * 4) + 1, y * w * 4, (y + 1) * w * 4);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const idat = zlib.deflateSync(raw);
  fs.writeFileSync(filePath, Buffer.concat([sig, chunk('IHDR', ihdr), chunk('IDAT', idat), chunk('IEND', Buffer.alloc(0))]));
}
function renderIconPng(px) {
  const buf = Buffer.alloc(px * px * 4, 255);
  const pPad = px * 0.14;
  const pCell = (px - pPad * 2) / cols;
  const pGap = Math.max(1, pCell * 0.14);
  const pSize = pCell - pGap;
  const oy = (px - rows * pCell) / 2;
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) {
      if (!ktGrid[r][c]) continue;
      const x0 = Math.round(pPad + c * pCell + pGap / 2);
      const y0 = Math.round(oy + r * pCell + pGap / 2);
      const x1 = Math.min(px, Math.round(x0 + pSize));
      const y1 = Math.min(px, Math.round(y0 + pSize));
      for (let y = Math.max(0, y0); y < y1; y++) {
        for (let x = Math.max(0, x0); x < x1; x++) {
          const i = (y * px + x) * 4;
          buf[i] = 10;
          buf[i + 1] = 10;
          buf[i + 2] = 10;
          buf[i + 3] = 255;
        }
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

// 4. Crisp two-note confirmation chime WAV (C5 -> G5, 0.48s, 44.1kHz mono 16-bit)
const sr = 44100;
const dur = 0.48;
const numSamples = Math.floor(sr * dur);
const pcm = Buffer.alloc(numSamples * 2);
for (let i = 0; i < numSamples; i++) {
  const t = i / sr;
  let sample = 0;
  const env1 = Math.min(1, t / 0.008) * Math.exp(-t * 9.5);
  sample += env1 * (0.65 * Math.sin(2 * Math.PI * 523.25 * t) + 0.18 * Math.sin(2 * Math.PI * 1046.5 * t));
  if (t >= 0.11) {
    const dt = t - 0.11;
    const env2 = Math.min(1, dt / 0.008) * Math.exp(-dt * 7.0);
    sample += env2 * (0.75 * Math.sin(2 * Math.PI * 783.99 * dt) + 0.2 * Math.sin(2 * Math.PI * 1567.98 * dt));
  }
  const clamped = Math.max(-1, Math.min(1, sample * 0.55));
  pcm.writeInt16LE(Math.round(clamped * 32767), i * 2);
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

console.log('Generated logo SVG, adaptive icons, splash drawable, mipmaps, and paid_chime.wav (' + wav.length + ' bytes)');

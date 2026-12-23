#!/usr/bin/env node
/**
 * Automatic git commit & push helper for KT Pay development.
 * - Runs every 5 minutes (cross-platform: Windows, macOS, Linux).
 * - Stops if `.build-complete` exists, after one final push.
 * - Stops automatically after 8 hours.
 * - Refuses to commit/push if forbidden files or the appKey are found.
 */

'use strict';

const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const ROOT = path.resolve(__dirname, '..');
const COMPLETE_FILE = path.join(ROOT, '.build-complete');
const LOG_FILE = path.join(ROOT, '.autopush.log');
const INTERVAL_MS = 5 * 60 * 1000;
const MAX_DURATION_MS = 8 * 60 * 60 * 1000;
const START_TIME = Date.now();

const FORBIDDEN_BASENAMES = new Set([
  'config.dart',
  'secrets.gs',
  '.clasp.json',
  '.clasprc.json',
  'key.properties',
  '.build-complete',
  '.autopush.log',
  'prompt.md',
  'prompt.txt',
]);

const FORBIDDEN_EXTENSIONS = new Set(['.jks', '.keystore', '.apk', '.aab']);

const FORBIDDEN_PATH_SEGMENTS = ['build/'];

function log(msg) {
  const line = `[${new Date().toISOString()}] ${msg}`;
  console.log(line);
  try {
    fs.appendFileSync(LOG_FILE, line + '\n', 'utf8');
  } catch (_) {
    // Ignore log write errors.
  }
}

function git(args, opts = {}) {
  return execFileSync('git', args, {
    cwd: ROOT,
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'pipe'],
    timeout: 30000,
    env: {
      ...process.env,
      GIT_TERMINAL_PROMPT: '0',
      GCM_INTERACTIVE: 'never',
    },
    ...opts,
  }).trim();
}

function readAppKey() {
  const candidates = [
    path.join(ROOT, 'lib', 'config.dart'),
    path.join(ROOT, 'backend', 'Secrets.gs'),
  ];
  const keys = new Set();
  const hex64 = /[0-9a-fA-F]{64}/g;
  for (const file of candidates) {
    if (!fs.existsSync(file)) continue;
    const content = fs.readFileSync(file, 'utf8');
    const matches = content.match(hex64);
    if (matches) {
      for (const m of matches) {
        if (!/^0+$/.test(m) && !/^f+$/i.test(m)) {
          keys.add(m.toLowerCase());
        }
      }
    }
  }
  return Array.from(keys);
}

function isForbiddenPath(relPath) {
  const normalized = relPath.replace(/\\/g, '/').toLowerCase();
  const base = path.basename(normalized);
  if (FORBIDDEN_BASENAMES.has(base)) return true;
  const ext = path.extname(base);
  if (FORBIDDEN_EXTENSIONS.has(ext)) return true;
  for (const seg of FORBIDDEN_PATH_SEGMENTS) {
    if (normalized === seg.slice(0, -1) || normalized.startsWith(seg)) {
      return true;
    }
  }
  return false;
}

function summarizeAreas(files) {
  const areas = new Set();
  for (const f of files) {
    const n = f.replace(/\\/g, '/');
    if (n.startsWith('backend/')) areas.add('backend');
    else if (n.startsWith('lib/')) areas.add('app');
    else if (n.startsWith('test/')) areas.add('tests');
    else if (n.startsWith('android/')) areas.add('android');
    else if (n.startsWith('assets/')) areas.add('assets');
    else if (n.startsWith('scripts/')) areas.add('scripts');
    else if (n.endsWith('.md')) areas.add('docs');
    else areas.add('config');
  }
  return Array.from(areas).slice(0, 4).join(', ') || 'project';
}

function runCycle(isFinal) {
  try {
    const statusRaw = git(['status', '--porcelain', '-uall']);
    const lines = statusRaw ? statusRaw.split(/\r?\n/).filter(Boolean) : [];
    const changedFiles = [];

    for (const line of lines) {
      // Handle rename lines "R  old -> new"
      let filePart = line.slice(3).trim();
      if (filePart.includes(' -> ')) {
        filePart = filePart.split(' -> ').pop().trim();
      }
      if (filePart.startsWith('"') && filePart.endsWith('"')) {
        filePart = filePart.slice(1, -1);
      }
      if (filePart) changedFiles.push(filePart);
    }

    if (changedFiles.length === 0) {
      // Still push if there are unpushed commits
      const branch = git(['rev-parse', '--abbrev-ref', 'HEAD']);
      let ahead = '';
      try {
        ahead = git(['log', `origin/${branch}..HEAD`, '--oneline']);
      } catch (_) {
        ahead = '';
      }
      if (ahead) {
        log(`Pushing previously committed changes to ${branch}...`);
        git(['push', '-u', 'origin', branch]);
        log('Push succeeded.');
      } else {
        log(isFinal ? 'No final changes to push.' : 'No changes detected.');
      }
      return true;
    }

    // Check forbidden file names before staging
    const forbidden = changedFiles.filter(isForbiddenPath);
    if (forbidden.length > 0) {
      log(`REFUSED: Forbidden file(s) in git status: ${forbidden.join(', ')}`);
      return false;
    }

    // Scan changed file contents for secret appKey
    const secretKeys = readAppKey();
    for (const rel of changedFiles) {
      const full = path.join(ROOT, rel);
      if (!fs.existsSync(full)) continue;
      const stat = fs.statSync(full);
      if (!stat.isFile() || stat.size > 2 * 1024 * 1024) continue;
      const buf = fs.readFileSync(full);
      if (buf.includes(0)) continue; // skip binary
      const lower = buf.toString('utf8').toLowerCase();
      for (const k of secretKeys) {
        if (lower.includes(k)) {
          log(`REFUSED: Potential appKey detected in ${rel}`);
          return false;
        }
      }
    }

    git(['add', '-A']);

    // Double check staged files
    const stagedRaw = git(['diff', '--cached', '--name-only']);
    const stagedFiles = stagedRaw ? stagedRaw.split(/\r?\n/).filter(Boolean) : [];
    const stagedForbidden = stagedFiles.filter(isForbiddenPath);
    if (stagedForbidden.length > 0) {
      git(['reset', 'HEAD']);
      log(`REFUSED: Forbidden file(s) staged: ${stagedForbidden.join(', ')}`);
      return false;
    }

    if (stagedFiles.length === 0) {
      log('Nothing staged after filtering.');
      return true;
    }

    // Double check staged diff text for secretKeys
    if (secretKeys.length > 0) {
      const diffText = git(['diff', '--cached']).toLowerCase();
      for (const k of secretKeys) {
        if (diffText.includes(k)) {
          git(['reset', 'HEAD']);
          log('REFUSED: Potential appKey detected in staged diff.');
          return false;
        }
      }
    }

    const area = summarizeAreas(stagedFiles);
    const msg = isFinal ? `Final update: ${area}` : `Update ${area}`;
    git(['commit', '-m', msg]);
    log(`Committed: "${msg}" (${stagedFiles.length} file(s))`);

    const branch = git(['rev-parse', '--abbrev-ref', 'HEAD']);
    try {
      git(['push', '-u', 'origin', branch]);
      log(`Pushed to origin/${branch}.`);
    } catch (pushErr) {
      log(`Push failed (will retry next cycle): ${pushErr.stderr || pushErr.message}`);
    }
    return true;
  } catch (err) {
    log(`Cycle error: ${err.stderr || err.message}`);
    return false;
  }
}

function main() {
  log('Autopush started (5-min interval, 8-hour max).');

  if (fs.existsSync(COMPLETE_FILE)) {
    log('.build-complete already exists; running final push and exiting.');
    runCycle(true);
    log('Autopush stopped.');
    return;
  }

  // Initial check shortly after start is triggered via --once or wait
  if (process.argv.includes('--once')) {
    runCycle(fs.existsSync(COMPLETE_FILE));
    return;
  }

  const timer = setInterval(() => {
    const elapsed = Date.now() - START_TIME;
    if (fs.existsSync(COMPLETE_FILE)) {
      clearInterval(timer);
      log('.build-complete detected; running final push and exiting.');
      runCycle(true);
      log('Autopush stopped.');
      return;
    }
    if (elapsed >= MAX_DURATION_MS) {
      clearInterval(timer);
      log('8-hour limit reached; stopping autopush.');
      return;
    }
    runCycle(false);
  }, INTERVAL_MS);
}

main();

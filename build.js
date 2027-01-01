#!/usr/bin/env node
/**
 * build.js - Convert DU Navigator Lua source files to DU JSON export format.
 * Usage: node build.js
 * Reads from src/, writes to dist/
 */

const fs   = require('fs');
const path = require('path');

const CONFIGS = {
  ship_screen: {
    // Slots 0-9 deliberately left unnamed: link Screen/Databank/Receiver/
    // Emitter/navdatabank to ANY of them, in any order. The script
    // auto-detects each by probing at startup (see slot=-1 onStart in
    // src/ship_screen.lua) instead of relying on a fixed slot->role mapping.
    output: 'Navigator_Ship_Screen_v2.4.0.txt',
    slots: {
      '-1': 'unit',    '-2': 'construct', '-3': 'player',
      '-4': 'system',  '-5': 'library',
    }
  },
  ship_noscreen: {
    // Same auto-detect approach as ship_screen — see comment there.
    output: 'Navigator_Ship_NoScreen_v2.4.0.txt',
    slots: {
      '-1': 'unit',    '-2': 'construct', '-3': 'player',
      '-4': 'system',  '-5': 'library',
    }
  },
  base: {
    // Same auto-detect approach as the ship PBs — see comment there.
    output: 'Navigator_Base_v2.4.0.txt',
    slots: {
      '-1': 'unit',    '-2': 'construct', '-3': 'player',
      '-4': 'system',  '-5': 'library',
    }
  },
  orgbase_admin: {
    // Same auto-detect approach as the ship PBs — see comment there.
    output: 'Navigator_OrgBase_Admin_v2.4.0.txt',
    slots: {
      '-1': 'unit',    '-2': 'construct', '-3': 'player',
      '-4': 'system',  '-5': 'library',
    }
  },
  orgbase_sync: {
    // Same auto-detect approach as the other four PBs — see comment there.
    output: 'Navigator_OrgBase_Sync_v2.4.0.txt',
    slots: {
      '-1': 'unit',    '-2': 'construct', '-3': 'player',
      '-4': 'system',  '-5': 'library',
    }
  },
};

function makeSlotEntry(name) {
  return { name, type: { events: [], methods: [] } };
}

function parseHandlers(lua) {
  const handlers = [];
  // Match --[[\n@\n...meta...\n]]\n...code... blocks
  const re = /--\[\[@\n([\s\S]*?)\]\]\n([\s\S]*?)(?=--\[\[@|$)/g;
  let m, key = 0;
  while ((m = re.exec(lua)) !== null) {
    const metaStr = m[1];
    const code    = m[2].trimEnd();
    const meta    = {};
    for (const line of metaStr.split('\n')) {
      const eq = line.indexOf('=');
      if (eq !== -1) {
        meta[line.slice(0, eq).trim()] = line.slice(eq + 1).trim();
      }
    }
    handlers.push({ meta, code: code.trim(), key: String(key++) });
  }
  return handlers;
}

function buildFilter(meta) {
  const slotKey  = meta.slot  || '-1';
  const eventStr = meta.event || 'onStart()';
  const argsStr  = (meta.args || '').trim();

  const args = [];
  if (argsStr) {
    for (let arg of argsStr.split(',')) {
      arg = arg.trim().replace(/^["']|["']$/g, '');
      if (arg === '*') args.push({ variable: '*' });
      else if (arg)    args.push({ value: arg });
    }
  }
  return { args, signature: eventStr, slotKey };
}

function buildHandler(handler, slotNames) {
  const { meta, code, key } = handler;
  const slotKey  = meta.slot  || '-1';
  const event    = meta.event || 'onStart()';
  const slotName = slotNames[slotKey] || 'unit';
  const fullCode = `--${slotName}.${event}\n${code}\n--`;
  return { code: fullCode, filter: buildFilter(meta), key };
}

// `slot=*` handlers: DU binds each handler to ONE slot, but auto-detect lets
// the receiver sit in any of them. So a `slot=*` handler is attached to all
// ten slots (0-9). To keep the PB small, its code is emitted once, as a global
// function defined at the top of the onStart handler, and each per-slot
// handler is a one-line call to it. Handlers on slots whose element doesn't
// fire that event are simply never called.
function expandAnySlot(rawHandlers) {
  const out = [];
  const defs = [];
  let n = 0;
  for (const h of rawHandlers) {
    if (h.meta.slot !== '*') { out.push(h); continue; }
    const event  = h.meta.event || '';
    const params = (event.match(/\(([^)]*)\)/) || [, ''])[1];
    const fn     = `__AnySlot${n++}`;
    defs.push(`function ${fn}(${params})\n${h.code}\nend`);
    for (let s = 0; s <= 9; s++) {
      out.push({ meta: { ...h.meta, slot: String(s) }, code: `${fn}(${params})` });
    }
  }
  if (defs.length) {
    const start = out.find(h => (h.meta.slot || '-1') === '-1' &&
                                (h.meta.event || 'onStart()') === 'onStart()');
    if (!start) throw new Error('slot=* handler needs an onStart() handler to hold its function');
    start.code = defs.join('\n') + '\n' + start.code;
  }
  return out.map((h, i) => ({ ...h, key: String(i) }));
}

// Whole-line comments and blank lines only take up room on the board (the limit
// is about 170 KB), so they stay in src/ and are left out of the pastes.
// "--export" and "--[[" lines are kept.
function stripComments(handlers) {
  return handlers.map(h => ({ ...h, code: h.code.split('\n')
    .filter(l => l.trim() !== '' && !/^\s*--(?!\[\[|\s*export)/.test(l)).join('\n') }));
}

function build(sourceName, config) {
  const srcPath = path.join('src', sourceName + '.lua');
  const outPath = path.join('dist', config.output);
  console.log(`Building ${srcPath}  →  ${outPath}`);

  const lua = fs.readFileSync(srcPath, 'utf8').replace(/\r\n/g, '\n');

  fs.mkdirSync('dist', { recursive: true });

  if (config.rawLua) {
    fs.writeFileSync(outPath, lua, 'utf8');
    console.log(`  OK  (raw Lua screen script)`);
    return;
  }

  const rawHandlers = expandAnySlot(stripComments(parseHandlers(lua)));
  const duHandlers  = rawHandlers.map(h => buildHandler(h, config.slots));

  const slots = {};
  for (const [k, name] of Object.entries(config.slots)) {
    slots[k] = makeSlotEntry(name);
  }

  const duJson = { slots, handlers: duHandlers, methods: [], events: [] };

  fs.writeFileSync(outPath, JSON.stringify(duJson), 'utf8');
  console.log(`  OK  (${duHandlers.length} handlers, ${Object.keys(slots).length} slots)`);
}

const TOOLS = {
  databank_inspector: {
    // Same auto-detect approach as the main PBs — see comment there.
    src: 'tools/databank_inspector.lua',
    output: 'tools/Databank_Inspector.txt',
    slots: {
      '-1': 'unit',    '-2': 'construct', '-3': 'player',
      '-4': 'system',  '-5': 'library',
    }
  },
  wipe_databanks: {
    // Same auto-detect approach as the main PBs — wipes any/all linked
    // databanks regardless of slot, so no role disambiguation needed at all.
    src: 'tools/wipe_databanks.lua',
    output: 'tools/Wipe_Databanks.txt',
    slots: {
      '-1': 'unit', '-2': 'construct', '-3': 'player',
      '-4': 'system', '-5': 'library',
    }
  },
  databank_copy: {
    src: 'tools/databank_copy.lua',
    output: 'tools/Databank_Copy.txt',
    slots: {
      '-1': 'unit', '-2': 'construct', '-3': 'player',
      '-4': 'system', '-5': 'library',
    }
  },
};

console.log('=== DU Navigator Build ===');
for (const [name, cfg] of Object.entries(CONFIGS)) {
  build(name, cfg);
}
console.log('\n=== Tools ===');
for (const [, cfg] of Object.entries(TOOLS)) {
  const srcPath = cfg.src;
  const outPath = path.join('dist', cfg.output);
  console.log(`Building ${srcPath}  →  ${outPath}`);
  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  const lua = fs.readFileSync(srcPath, 'utf8').replace(/\r\n/g, '\n');
  const rawHandlers = parseHandlers(lua);
  const duHandlers  = rawHandlers.map(h => buildHandler(h, cfg.slots));
  const slots = {};
  for (const [k, n] of Object.entries(cfg.slots)) slots[k] = makeSlotEntry(n);
  const duJson = { slots, handlers: duHandlers, methods: [], events: [] };
  fs.writeFileSync(outPath, JSON.stringify(duJson), 'utf8');
  console.log(`  OK  (${duHandlers.length} handlers)`);
}
console.log('\nDone. Import .txt files from dist/ into DU programming boards.');

// ── Package ───────────────────────────────────────────────────────────────────
console.log('\n=== Package ===');

const { execSync } = require('child_process');
const os = require('os');

const VERSION    = 'v2.4.0';
const STAGE_DIR  = path.join(os.tmpdir(), 'nav_release');
const ZIP_OUT    = path.resolve(`dist/Navigator_${VERSION}.zip`);

// Clean and rebuild staging area
fs.rmSync(STAGE_DIR, { recursive: true, force: true });
fs.mkdirSync(STAGE_DIR, { recursive: true });

// PB files
for (const cfg of Object.values(CONFIGS)) {
  const src = path.join('dist', cfg.output);
  fs.copyFileSync(src, path.join(STAGE_DIR, cfg.output));
}

// Arch HUD userclass — placed at correct game path, original name preserved
const archOut = path.join(STAGE_DIR, 'autoconf', 'custom', 'archhud');
fs.mkdirSync(archOut, { recursive: true });
fs.copyFileSync('tools/archhud_userclass.lua', path.join(archOut, 'archhud_userclass.lua'));

// Saga HUD patched JSON — optional, warn if missing
const sagaSrc = 'tools/Saga_AP_4.22_Nav.json';
if (fs.existsSync(sagaSrc)) {
  fs.copyFileSync(sagaSrc, path.join(STAGE_DIR, 'Saga_AP_4.22_Nav.json'));
} else {
  console.warn('  WARNING: tools/Saga_AP_4.22_Nav.json not found — Saga integration not included in ZIP');
}

// Docs
fs.copyFileSync('INSTRUCTIONS.md', path.join(STAGE_DIR, 'INSTRUCTIONS.md'));
fs.copyFileSync('THEME_GUIDE.md',  path.join(STAGE_DIR, 'THEME_GUIDE.md'));

// Zip
if (fs.existsSync(ZIP_OUT)) fs.rmSync(ZIP_OUT);
const stageGlob = path.join(STAGE_DIR, '*');
execSync(`powershell -Command "Compress-Archive -Path '${stageGlob}' -DestinationPath '${ZIP_OUT}'"`, { stdio: 'inherit' });

fs.rmSync(STAGE_DIR, { recursive: true, force: true });
console.log(`  Created: ${ZIP_OUT}`);

// ── ScriptRepo (local only, like Helmsman's): loader/uploader pastes for
// servers running the ScriptRepo mod. Skipped when build-sr.js isn't here.
const SR_BUILD = path.join(__dirname, 'build-sr.js');
if (fs.existsSync(SR_BUILD)) {
  console.log('\n=== ScriptRepo ===');
  require(SR_BUILD)({ parseHandlers: lua => stripComments(parseHandlers(lua)), buildHandler, makeSlotEntry, CONFIGS, VERSION, fs, path });
}

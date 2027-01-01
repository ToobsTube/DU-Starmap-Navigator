#!/usr/bin/env node
// Builds the Navigator Setup Guide (separate from build.js and the release zip).
// Usage: node build-guide.js     src/guide/ -> dist/guide/
//   Navigator_Guide.txt  board paste, any server
//   Navigator_Guide_Screen.lua  the same guide, to paste straight into a screen
// With the local build-sr.js present, also the ScriptRepo files in dist/scriptrepo/.
const fs = require('fs'), path = require('path');
const VERSION = 'v1.3';
const read = f => fs.readFileSync(path.join(__dirname, 'src', 'guide', f), 'utf8').replace(/\r\n/g, '\n');
const SLOTS = { '-1': 'unit', '-2': 'construct', '-3': 'player', '-4': 'system', '-5': 'library' };
const makeSlotEntry = name => ({ name, type: { events: [], methods: [] } });
const buildHandler = ({ meta, code, key }, names) => ({
  code: `--${names[meta.slot]}.${meta.event}\n${code}\n--`,
  filter: {
    args: (meta.args || '').split(',').map(a => a.trim().replace(/^["']|["']$/g, '')).filter(Boolean)
      .map(a => a === '*' ? { variable: '*' } : { value: a }),
    signature: meta.event, slotKey: meta.slot,
  }, key,
});

const guide = read('screen.lua');
if (guide.includes(']==]')) throw new Error('screen.lua contains ]==]');
// DU's own limit on a screen script is about 50,000 characters.
if (guide.length > 45000) throw new Error(`screen.lua is ${guide.length} characters: too close to the screen limit`);
const code = read('board.lua').replace('__GUIDE__', () => `[==[\n${guide}]==]`);
const start = { meta: { slot: '-1', event: 'onStart()', args: '' }, code };

const out = path.join(__dirname, 'dist', 'guide');
fs.mkdirSync(out, { recursive: true });
const slots = {};
for (const [k, n] of Object.entries(SLOTS)) slots[k] = makeSlotEntry(n);
fs.writeFileSync(path.join(out, 'Navigator_Guide.txt'),
  JSON.stringify({ slots, handlers: [buildHandler({ ...start, key: '0' }, SLOTS)], methods: [], events: [] }));
fs.writeFileSync(path.join(out, 'Navigator_Guide_Screen.lua'), guide);
console.log(`Guide built: screen script ${guide.length} characters`);

const sr = path.join(__dirname, 'build-sr.js');
if (fs.existsSync(sr)) require(sr)({
  parseHandlers: () => [start], buildHandler, makeSlotEntry, CONFIGS: { guide: { slots: SLOTS } }, VERSION, fs, path,
  ONLY: [{ src: 'guide', lua: ' ', col: 'navigator_guide', label: 'Guide', desc: 'Navigator setup guide (board + screen)' }],
});

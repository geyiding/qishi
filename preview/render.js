// preview/render.js
// 用 wasmoon（Lua 5.4 → WebAssembly）跑真实游戏 Lua 代码，录制 NanoVG 调用，
// 再用 Playwright 在 Chromium Canvas 上回放成 PNG / MP4。仅用于离线看美术效果。
//
// 用法（仓库根目录）：
//   cd preview && npm install && cd ..
//   node preview/render.js            # 输出到 preview/out/
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const { LuaFactory } = require('wasmoon');
const { chromium } = require('playwright');

const ROOT = path.resolve(__dirname, '..');
const OUT = path.join(__dirname, 'out');

function listLua(dir) {
  return fs.readdirSync(path.join(ROOT, dir)).filter(f => f.endsWith('.lua')).map(f => path.join(dir, f));
}

async function main() {
  fs.mkdirSync(path.join(OUT, 'frames'), { recursive: true });
  const factory = new LuaFactory();
  for (const rel of [...listLua('scripts/game'), 'tests/stubs.lua', 'preview/recorder.lua', 'preview/scene.lua']) {
    await factory.mountFile(rel, fs.readFileSync(path.join(ROOT, rel), 'utf8'));
  }
  const lua = await factory.createEngine();
  lua.global.set('print', (...a) => { const s = a.join(' '); if (s.startsWith('[preview]') || s.startsWith('[Game]')) console.log(s); });
  const S = await lua.doString('package.path = "scripts/?.lua;tests/?.lua;preview/?.lua;" .. package.path; return require("scene")');

  const frames = [];      // { name, json }
  const stills = {};
  const STEP = 1 / 60;
  S.Setup();
  frames.push({ t: -1, json: S.Frame() }); stills['01_prep_idle'] = 0;
  S.Throw();
  const throwStart = frames.length;
  let t = 0;
  const wantStill = { 0.10: '02_toss_launch', 0.30: '03_toss_midair', 0.55: '04_toss_bounce', 1.00: '05_rolling', 2.40: '06_settled_pairing', 3.30: '07_resolve_summon', 4.20: '07b_legion' };
  const wantKeys = Object.keys(wantStill).map(Number);
  for (let i = 0; i < 60 * 5.0; i++) {
    S.Step(STEP); t += STEP;
    frames.push({ t, json: S.Frame() });
    for (const k of wantKeys) if (Math.abs(t - k) < STEP / 2 + 1e-6) stills[wantStill[k]] = frames.length - 1;
  }
  const throwEnd = frames.length;
  // 战斗（第 5 波，带 Boss）
  S.StartBattle(5);
  for (let i = 0; i < 30 * 26; i++) {
    S.Step(1 / 30);
    if (i === 30 * 9) { frames.push({ t: 100 + i, json: S.Frame() }); stills['08_battle'] = frames.length - 1; }
    if (i === 30 * 25) { frames.push({ t: 100 + i, json: S.Frame() }); stills['09_battle_boss'] = frames.length - 1; }
  }
  lua.global.close();
  console.log(`recorded ${frames.length} frames`);

  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 1 });
  await page.goto('file://' + path.join(__dirname, 'replay.html'));
  await page.evaluate(() => document.fonts.ready);
  const write = async (i, file) => {
    await page.evaluate(j => window.drawFrame(JSON.parse(j)), frames[i].json);
    const data = await page.evaluate(() => document.getElementById('c').toDataURL('image/png'));
    fs.writeFileSync(file, Buffer.from(data.split(',')[1], 'base64'));
  };
  for (const [name, i] of Object.entries(stills)) await write(i, path.join(OUT, name + '.png'));
  // 视频帧（整段抛掷）
  let k = 0;
  for (let i = throwStart - 1; i < throwEnd; i++) await write(i, path.join(OUT, 'frames', String(k++).padStart(4, '0') + '.png'));
  await browser.close();

  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', '60', '-i', path.join(OUT, 'frames', '%04d.png'),
    '-vf', 'scale=780:-2', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', path.join(OUT, 'throw.mp4')]);
  console.log('done ->', OUT);
}

main().catch(e => { console.error(e); process.exit(1); });

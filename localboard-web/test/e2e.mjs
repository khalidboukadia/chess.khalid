// End-to-end checks of the pass-and-play board, run in headless Chromium against the built
// files (opened from file://, like the app's WebView does).
import { chromium, devices } from 'playwright';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const page_url = pathToFileURL(resolve(here, '../../app/src/main/assets/localboard/index.html')).href;
const START = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

const results = [];
async function test(name, fn) {
  try { await fn(); results.push([name, true]); console.log('PASS', name); }
  catch (e) { results.push([name, false, e]); console.log('FAIL', name, '\n    ', e.message); }
}
function eq(a, b, msg) { if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${msg || 'not equal'}: got ${JSON.stringify(a)}, expected ${JSON.stringify(b)}`); }
function ok(c, msg) { if (!c) throw new Error(msg || 'assertion failed'); }

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const files = 'abcdefgh';

async function open(browser, opts = {}) {
  const ctx = await browser.newContext(opts);
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
  await page.goto(page_url);
  await page.waitForSelector('cg-board');
  await page.evaluate(() => { document.querySelector('cg-board').__mark = 'same-board'; });
  return { ctx, page, errors };
}

const fen = (page) => page.evaluate(() => window.__app.chess.fen());
const piece = (page, sq) => page.evaluate((s) => { const p = window.__app.cg.state.pieces.get(s); return p ? p.color + ' ' + p.role : null; }, sq);
const status = (page) => page.evaluate(() => {
  const d = (id) => document.getElementById(id);
  const turn = d('bar-bottom').dataset.active === 'true' ? 'white' : d('bar-top').dataset.active === 'true' ? 'black' : 'none';
  return { text: d('status').textContent, topText: d('status-top').textContent, state: d('status').dataset.state, turn };
});
const text = (page, id) => page.evaluate((i) => document.getElementById(i).textContent, id);
const css = (page, sel, prop) => page.evaluate(([s, p]) => getComputedStyle(document.querySelector(s))[p], [sel, prop]);

async function center(page, sq) {
  const r = await page.locator('#board').boundingBox();
  const f = files.indexOf(sq[0]), rank = Number(sq[1]) - 1;
  return { x: r.x + ((f + 0.5) * r.width) / 8, y: r.y + ((7 - rank + 0.5) * r.height) / 8 };
}
async function drag(page, from, to) {
  const a = await center(page, from), b = await center(page, to);
  await page.mouse.move(a.x, a.y);
  await page.mouse.down();
  for (let i = 1; i <= 8; i++) await page.mouse.move(a.x + ((b.x - a.x) * i) / 8, a.y + ((b.y - a.y) * i) / 8);
  await page.mouse.up();
  await sleep(320);
}
async function touchDrag(page, client, from, to) {
  const a = await center(page, from), b = await center(page, to);
  await client.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: a.x, y: a.y }] });
  for (let i = 1; i <= 8; i++) {
    await client.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: a.x + ((b.x - a.x) * i) / 8, y: a.y + ((b.y - a.y) * i) / 8 }] });
  }
  await client.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  await sleep(320);
}
async function play(page, moves) { for (const m of moves.split(' ')) await drag(page, m.slice(0, 2), m.slice(2, 4)); }

const browser = await chromium.launch();

// ---------------------------------------------------------------- desktop pointer tests
{
  const { ctx, page, errors } = await open(browser, { viewport: { width: 420, height: 800 } });

  await test('the page uses Chessground (one cg-wrap, cg-board, pieces) and chess.js', async () => {
    eq(await page.locator('#board.cg-wrap').count(), 1);
    eq(await page.locator('cg-board').count(), 1);
    eq(await page.locator('cg-board piece').count(), 32);
    eq(await fen(page), START);
    eq(await page.evaluate(() => window.__cgCreated), 1);
    const a = await page.evaluate(() => window.__app.cg.state.animation);
    ok(a.enabled && a.duration >= 150, 'Chessground animation is on');
    eq((await status(page)).turn, 'white');
    eq(await text(page, 'turn'), 'White to move');
    eq(await text(page, 'turn-top'), 'Black');
  });

  await test('legal moves are shown when a piece is selected', async () => {
    const c = await center(page, 'g1');
    await page.mouse.click(c.x, c.y);
    await sleep(50);
    eq(await page.locator('square.move-dest').count(), 2, 'knight on g1 has two destinations');
    await page.mouse.click(c.x, c.y); // deselect
    await sleep(50);
  });

  await test('drag and drop moves a piece and passes the turn', async () => {
    await drag(page, 'e2', 'e4');
    eq(await piece(page, 'e4'), 'white pawn');
    eq(await piece(page, 'e2'), null);
    eq((await status(page)).turn, 'black');
    ok((await page.locator('square.last-move').count()) === 2, 'last move is highlighted');
  });

  await test('illegal moves and the opponent\'s pieces cannot be moved', async () => {
    const before = await fen(page);
    await drag(page, 'e4', 'e6'); // pawn cannot jump
    await drag(page, 'e1', 'e3'); // white piece while black is to move
    await drag(page, 'a7', 'a3'); // pawn cannot go three squares
    eq(await fen(page), before);
  });

  await test('turns alternate: black moves, then white', async () => {
    await drag(page, 'e7', 'e5');
    eq((await status(page)).turn, 'white');
    await drag(page, 'g1', 'f3');
    eq((await status(page)).turn, 'black');
  });

  await test('castling (king side) moves king and rook', async () => {
    await play(page, 'b8c6 f1c4 g8f6');
    await drag(page, 'e1', 'g1');
    eq(await piece(page, 'g1'), 'white king');
    eq(await piece(page, 'f1'), 'white rook');
    eq(await piece(page, 'h1'), null);
    eq(await piece(page, 'e1'), null);
  });

  await test('undo goes back one move and restart resets, on the same board', async () => {
    const before = await fen(page);
    await page.click('#undo');
    await sleep(320);
    ok((await fen(page)) !== before);
    eq(await piece(page, 'e1'), 'white king');
    eq(await piece(page, 'h1'), 'white rook');
    eq((await status(page)).turn, 'white');
    await page.click('#restart');
    await sleep(320);
    eq(await fen(page), START);
    eq(await piece(page, 'e2'), 'white pawn');
    ok(await page.locator('#undo').isDisabled(), 'undo is disabled at the start');
  });

  await test('check is announced and highlighted', async () => {
    await play(page, 'e2e4 f7f5 d1h5');
    const s = await status(page);
    eq(s.state, 'check');
    ok(s.text === 'Check', 'status text');
    eq(await page.locator('square.check').count(), 1);
    await drag(page, 'g7', 'g6'); // legal: blocks the check
    eq((await status(page)).state, '');
  });

  await test('fool\'s mate: checkmate is announced and the game stops', async () => {
    await page.click('#restart');
    await sleep(300);
    await play(page, 'f2f3 e7e5 g2g4 d8h4');
    const s = await status(page);
    eq(s.state, 'checkmate');
    ok(s.text.includes('Black wins'), s.text);
    const before = await fen(page);
    await drag(page, 'a2', 'a3');
    eq(await fen(page), before, 'no moves after the game ended');
  });

  await test('en passant removes the passed pawn', async () => {
    await page.click('#restart');
    await sleep(300);
    await play(page, 'e2e4 a7a6 e4e5 d7d5 e5d6');
    eq(await piece(page, 'd6'), 'white pawn');
    eq(await piece(page, 'd5'), null);
    eq(await piece(page, 'e5'), null);
  });

  await test('promotion offers queen, rook, bishop and knight', async () => {
    await page.evaluate(() => window.__app.loadFen('8/P6k/8/8/8/8/8/K7 w - - 0 1'));
    await sleep(300);
    await drag(page, 'a7', 'a8');
    ok(await page.locator('#promo').isVisible(), 'dialog is shown');
    eq(await page.locator('#promo-choices button').count(), 4);
    eq(await css(page, '#promo-card', 'transform'), 'none');
    await page.click('#promo-choices button[data-piece="n"]');
    await sleep(320);
    eq(await piece(page, 'a8'), 'white knight');
    eq(await piece(page, 'a7'), null);
    ok(!(await page.locator('#promo').isVisible()), 'dialog is closed');
  });

  await test('promotion can be cancelled and the pawn goes back', async () => {
    await page.evaluate(() => window.__app.loadFen('8/P6k/8/8/8/8/8/K7 w - - 0 1'));
    await sleep(300);
    await drag(page, 'a7', 'a8');
    await page.mouse.click(5, 5); // outside the card
    await sleep(320);
    eq(await piece(page, 'a7'), 'white pawn');
    eq(await piece(page, 'a8'), null);
    eq((await status(page)).turn, 'white');
  });

  await test('promotion to queen, rook and bishop also works', async () => {
    for (const p of ['q', 'r', 'b']) {
      await page.evaluate(() => window.__app.loadFen('8/P6k/8/8/8/8/8/K7 w - - 0 1'));
      await sleep(200);
      await drag(page, 'a7', 'a8');
      await page.click(`#promo-choices button[data-piece="${p}"]`);
      await sleep(300);
      eq(await piece(page, 'a8'), 'white ' + { q: 'queen', r: 'rook', b: 'bishop' }[p]);
    }
  });

  await test('stalemate is a draw', async () => {
    await page.evaluate(() => window.__app.loadFen('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1'));
    await sleep(200);
    const s = await status(page);
    eq(s.state, 'draw');
    ok(s.text.startsWith('Draw'), s.text);
  });

  await test('table play: black pieces are upside down, white pieces upright', async () => {
    await page.click('#restart');
    await sleep(300);
    const decode = async (sel) => {
      const bg = await css(page, sel, 'backgroundImage');
      const b64 = bg.match(/base64,([^"')]+)/)[1];
      return Buffer.from(b64, 'base64').toString('utf8');
    };
    ok((await decode('piece.black.pawn')).includes('rotate(180'), 'black pawn is turned');
    ok((await decode('piece.black.king')).includes('rotate(180'), 'black king is turned');
    ok(!(await decode('piece.white.pawn')).includes('rotate'), 'white pawn is upright');
    eq(await page.locator('cg-board piece.black').count(), 16);
  });

  await test('table play: the black player has a turned bar with their own buttons', async () => {
    ok((await css(page, '#bar-top', 'transform')).startsWith('matrix(-1'), 'top bar is turned half a turn');
    eq(await css(page, '#bar-bottom', 'transform'), 'none');
    await drag(page, 'e2', 'e4');
    eq(await text(page, 'turn-top'), 'Black to move');
    eq(await text(page, 'turn'), 'White');
    eq((await page.evaluate(() => document.getElementById('bar-top').dataset.active)), 'true');
    await page.click('#undo-top');
    await sleep(320);
    eq(await fen(page), START);
    await drag(page, 'e2', 'e4');
    await page.click('#restart-top');
    await sleep(320);
    eq(await fen(page), START);
  });

  await test('table play: both bars show the game status', async () => {
    await play(page, 'f2f3 e7e5 g2g4 d8h4');
    const s = await status(page);
    ok(s.text.includes('Black wins') && s.topText === s.text, `${s.text} / ${s.topText}`);
    eq(s.turn, 'none');
    await page.click('#restart');
    await sleep(300);
  });

  await test('table play: a black promotion is offered facing the black player', async () => {
    await page.evaluate(() => window.__app.loadFen('k7/8/8/8/8/8/p6K/8 b - - 0 1'));
    await sleep(300);
    await drag(page, 'a2', 'a1');
    ok(await page.locator('#promo').isVisible(), 'dialog is shown');
    ok((await css(page, '#promo-card', 'transform')).startsWith('matrix(-1'), 'dialog is turned');
    await page.click('#promo-choices button[data-piece="q"]');
    await sleep(320);
    eq(await piece(page, 'a1'), 'black queen');
  });

  await test('the board was never recreated', async () => {
    eq(await page.evaluate(() => window.__cgCreated), 1);
    eq(await page.evaluate(() => document.querySelector('cg-board').__mark), 'same-board');
    eq(await page.locator('#board.cg-wrap').count(), 1);
    eq(await page.locator('cg-board').count(), 1);
  });

  await test('no errors were logged by the page', async () => { eq(errors, []); });
  await ctx.close();
}

// ---------------------------------------------------------------- resizing
{
  const { ctx, page } = await open(browser, { viewport: { width: 360, height: 640 } });
  await test('the board fits a small portrait phone and stays square', async () => {
    const r = await page.locator('#board').boundingBox();
    ok(Math.abs(r.width - r.height) <= 1, `square: ${r.width}x${r.height}`);
    ok(r.width >= 300 && r.x >= 0 && r.x + r.width <= 360, `fits width: ${JSON.stringify(r)}`);
  });
  await test('the board resizes in landscape and still accepts moves', async () => {
    await page.setViewportSize({ width: 800, height: 360 });
    await sleep(300);
    const r = await page.locator('#board').boundingBox();
    ok(Math.abs(r.width - r.height) <= 1, `square: ${r.width}x${r.height}`);
    ok(r.y >= 0 && r.y + r.height <= 360 && r.width >= 150, `fits height: ${JSON.stringify(r)}`);
    await drag(page, 'd2', 'd4');
    eq(await piece(page, 'd4'), 'white pawn');
    await page.setViewportSize({ width: 412, height: 915 });
    await sleep(300);
    await drag(page, 'd7', 'd5');
    eq(await piece(page, 'd5'), 'black pawn');
    eq(await page.evaluate(() => window.__cgCreated), 1);
  });
  await ctx.close();
}

// ---------------------------------------------------------------- touch
{
  const { ctx, page } = await open(browser, { ...devices['Pixel 7'] });
  const client = await ctx.newCDPSession(page);
  await test('touch: drag with a finger moves a piece', async () => {
    await touchDrag(page, client, 'e2', 'e4');
    eq(await piece(page, 'e4'), 'white pawn');
    eq((await status(page)).turn, 'black');
  });
  await test('touch: tap a piece, then tap its destination', async () => {
    const a = await center(page, 'g8'), b = await center(page, 'f6');
    await page.touchscreen.tap(a.x, a.y);
    await sleep(100);
    eq(await page.locator('square.move-dest').count(), 2);
    await page.touchscreen.tap(b.x, b.y);
    await sleep(320);
    eq(await piece(page, 'f6'), 'black knight');
  });
  await test('touch: an illegal drag is rejected', async () => {
    const before = await fen(page);
    await touchDrag(page, client, 'e4', 'e7');
    eq(await fen(page), before);
  });
  await test('touch: the board is not recreated and page does not scroll', async () => {
    eq(await page.evaluate(() => window.__cgCreated), 1);
    eq(await page.evaluate(() => document.querySelector('cg-board').__mark), 'same-board');
    eq(await page.evaluate(() => window.scrollY), 0);
  });
  await ctx.close();
}

await browser.close();
const failed = results.filter((r) => !r[1]);
console.log(`\n${results.length - failed.length}/${results.length} tests passed`);
process.exit(failed.length ? 1 : 0);

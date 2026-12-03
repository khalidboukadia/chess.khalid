import { Chessground } from '../vendor/chessground/src/chessground.ts';
import { Chess } from '../vendor/chess.js/src/chess.ts';

// Two players share one phone. chess.js decides what is legal and when the game ends;
// Chessground (one instance for the whole game) draws the board and animates the pieces.

const TEXT = {
  en: { white: 'White', black: 'Black', toMove: '{c} to move', check: 'Check', mate: 'Checkmate — {c} wins', stalemate: 'Draw — stalemate', insufficient: 'Draw — insufficient material', repetition: 'Draw — threefold repetition', fifty: 'Draw — fifty-move rule', draw: 'Draw', undo: 'Undo', restart: 'Restart', home: 'Menu', promote: 'Promote to' },
  ar: { white: 'الأبيض', black: 'الأسود', toMove: 'دور {c}', check: 'كش', mate: 'كش مات — فاز {c}', stalemate: 'تعادل — طريق مسدود', insufficient: 'تعادل — قطع غير كافية', repetition: 'تعادل — تكرار ثلاث مرات', fifty: 'تعادل — قاعدة الخمسين حركة', draw: 'تعادل', undo: 'تراجع', restart: 'إعادة', home: 'القائمة', promote: 'الترقية إلى' },
  fr: { white: 'Blancs', black: 'Noirs', toMove: 'Aux {c} de jouer', check: 'Échec', mate: 'Échec et mat — {c} gagnent', stalemate: 'Nulle — pat', insufficient: 'Nulle — matériel insuffisant', repetition: 'Nulle — triple répétition', fifty: 'Nulle — règle des 50 coups', draw: 'Nulle', undo: 'Annuler', restart: 'Recommencer', home: 'Menu', promote: 'Promouvoir en' },
  es: { white: 'Blancas', black: 'Negras', toMove: 'Juegan {c}', check: 'Jaque', mate: 'Jaque mate — ganan {c}', stalemate: 'Tablas — rey ahogado', insufficient: 'Tablas — material insuficiente', repetition: 'Tablas — triple repetición', fifty: 'Tablas — regla de los 50 movimientos', draw: 'Tablas', undo: 'Deshacer', restart: 'Reiniciar', home: 'Menú', promote: 'Coronar en' },
  de: { white: 'Weiß', black: 'Schwarz', toMove: '{c} ist am Zug', check: 'Schach', mate: 'Schachmatt — {c} gewinnt', stalemate: 'Remis — Patt', insufficient: 'Remis — zu wenig Material', repetition: 'Remis — dreifache Stellungswiederholung', fifty: 'Remis — 50-Züge-Regel', draw: 'Remis', undo: 'Zurück', restart: 'Neu starten', home: 'Menü', promote: 'Umwandeln in' },
  ru: { white: 'Белые', black: 'Чёрные', toMove: 'Ход: {c}', check: 'Шах', mate: 'Мат — победа: {c}', stalemate: 'Ничья — пат', insufficient: 'Ничья — недостаточно материала', repetition: 'Ничья — троекратное повторение', fifty: 'Ничья — правило 50 ходов', draw: 'Ничья', undo: 'Отменить', restart: 'Заново', home: 'Меню', promote: 'Превратить в' },
  zh: { white: '白方', black: '黑方', toMove: '轮到{c}', check: '将军', mate: '将杀 — {c}获胜', stalemate: '和棋 — 无子可动', insufficient: '和棋 — 子力不足', repetition: '和棋 — 三次重复', fifty: '和棋 — 五十回合规则', draw: '和棋', undo: '悔棋', restart: '重新开始', home: '菜单', promote: '升变为' },
  ja: { white: '白', black: '黒', toMove: '{c}の手番', check: 'チェック', mate: 'チェックメイト — {c}の勝ち', stalemate: '引き分け — ステイルメイト', insufficient: '引き分け — 駒不足', repetition: '引き分け — 3回同一局面', fifty: '引き分け — 50手ルール', draw: '引き分け', undo: '戻す', restart: 'やり直し', home: 'メニュー', promote: 'プロモーション' },
  lt: { white: 'Baltieji', black: 'Juodieji', toMove: 'Ėjimas: {c}', check: 'Šachas', mate: 'Matas — laimi {c}', stalemate: 'Lygiosios — patas', insufficient: 'Lygiosios — per mažai figūrų', repetition: 'Lygiosios — trigubas pasikartojimas', fifty: 'Lygiosios — 50 ėjimų taisyklė', draw: 'Lygiosios', undo: 'Atšaukti', restart: 'Iš naujo', home: 'Meniu', promote: 'Paversti į' },
};
const lang = (navigator.language || 'en').slice(0, 2).toLowerCase();
const T = TEXT[lang] || TEXT.en;
if (lang === 'ar') document.documentElement.dir = 'rtl';

const $ = (id) => document.getElementById(id);
const chess = new Chess();
const colorName = (c) => (c === 'w' ? 'white' : 'black');

/** Legal moves in the shape Chessground wants: { from: [to, ...] }. */
function legalDests() {
  const dests = new Map();
  for (const m of chess.moves({ verbose: true })) {
    const list = dests.get(m.from);
    if (!list) dests.set(m.from, [m.to]);
    else if (!list.includes(m.to)) list.push(m.to);
  }
  return dests;
}

function lastMoveKeys() {
  const last = chess.history({ verbose: true }).at(-1);
  return last ? [last.from, last.to] : undefined;
}

/** Brings the (single, long-lived) board in line with chess.js through Chessground's own API. */
function sync() {
  const over = chess.isGameOver();
  const turn = colorName(chess.turn());
  cg.set({
    fen: chess.fen(),
    turnColor: turn,
    check: chess.isCheck() ? turn : false,
    lastMove: lastMoveKeys(),
    movable: { color: over ? undefined : turn, dests: over ? new Map() : legalDests() },
  });
  renderStatus();
{ const boot = $('boot'); if (boot) boot.remove(); }
window.__ready = true;
}

function renderStatus() {
  const turn = chess.turn();
  const over = chess.isGameOver();
  let text = '';
  let alert = false;
  if (chess.isCheckmate()) { text = T.mate.replace('{c}', T[colorName(turn === 'w' ? 'b' : 'w')]); alert = true; }
  else if (chess.isStalemate()) text = T.stalemate;
  else if (chess.isInsufficientMaterial()) text = T.insufficient;
  else if (chess.isThreefoldRepetition()) text = T.repetition;
  else if (chess.isDrawByFiftyMoves()) text = T.fifty;
  else if (chess.isDraw()) text = T.draw;
  else if (chess.isCheck()) { text = T.check; alert = true; }
  const state = chess.isCheckmate() ? 'checkmate' : over ? 'draw' : chess.isCheck() ? 'check' : '';
  // Each player has a bar on their own side of the phone.
  for (const [bar, suffix, side] of [['bar-bottom', '', 'w'], ['bar-top', '-top', 'b']]) {
    const mine = turn === side && !over;
    const el = $(bar);
    el.dataset.active = mine ? 'true' : 'false';
    $('turn' + suffix).textContent = mine ? T.toMove.replace('{c}', T[colorName(side)]) : T[colorName(side)];
    const status = $('status' + suffix);
    status.textContent = text;
    status.className = 'status' + (alert ? ' alert' : '');
    status.dataset.state = state;
  }
  const none = chess.history().length === 0;
  $('undo').disabled = none;
  $('undo-top').disabled = none;
}

function isPromotion(from, to) {
  const piece = chess.get(from);
  return !!piece && piece.type === 'p' && (to[1] === '8' || to[1] === '1');
}

function play(from, to, promotion) {
  try {
    chess.move({ from, to, promotion });
  } catch {
    return false;
  }
  return true;
}

function onUserMove(from, to) {
  if (isPromotion(from, to)) {
    askPromotion(chess.turn(), (piece) => {
      if (piece) play(from, to, piece);
      sync(); // an undecided promotion puts the pawn back on its square
    });
    return;
  }
  play(from, to);
  sync();
}

function askPromotion(turn, done) {
  const box = $('promo');
  for (const p of box.querySelectorAll('piece')) {
    p.classList.remove('white', 'black');
    p.classList.add(colorName(turn));
  }
  // The choice faces whoever is promoting.
  $('promo-card').className = colorName(turn);
  const finish = (piece) => {
    box.hidden = true;
    box.onclick = null;
    for (const b of box.querySelectorAll('button')) b.onclick = null;
    done(piece);
  };
  for (const b of box.querySelectorAll('button')) b.onclick = (e) => { e.stopPropagation(); finish(b.dataset.piece); };
  box.onclick = () => finish(null);
  box.hidden = false;
}

const board = $('board');
window.__cgCreated = (window.__cgCreated || 0) + 1;
const cg = Chessground(board, {
  fen: chess.fen(),
  orientation: 'white',
  turnColor: 'white',
  coordinates: true,
  highlight: { lastMove: true, check: true },
  animation: { enabled: true, duration: 200 },
  draggable: { enabled: true, showGhost: true },
  selectable: { enabled: true },
  premovable: { enabled: false },
  movable: { free: false, color: 'white', dests: legalDests(), showDests: true, events: { after: onUserMove } },
});

for (const id of ['undo', 'undo-top']) $(id).textContent = T.undo;
for (const id of ['restart', 'restart-top']) $(id).textContent = T.restart;
$('home').textContent = T.home;
$('promo-title').textContent = T.promote;

for (const id of ['undo', 'undo-top']) $(id).onclick = () => { if (chess.undo()) sync(); };
for (const id of ['restart', 'restart-top']) $(id).onclick = () => { chess.reset(); sync(); };
if (window.Android && typeof window.Android.exit === 'function') {
  $('home').hidden = false;
  $('home').onclick = () => window.Android.exit();
}
// The board is the biggest square that fits the space between the two bars.
let fitted = 0;
function fitBoard() {
  const box = $('board-box');
  const side = Math.max(120, Math.floor(Math.min(box.clientWidth, box.clientHeight)));
  if (side === fitted) return; // same size: leave the board alone
  fitted = side;
  const el = $('board');
  el.style.width = side + 'px';
  el.style.height = side + 'px';
  cg.redrawAll();
}
window.addEventListener('resize', fitBoard);
window.addEventListener('orientationchange', fitBoard);
fitBoard();
requestAnimationFrame(fitBoard);

// Handles used by the automated tests (and handy for debugging); the game does not need them.
window.__app = { cg, chess, loadFen(fen) { chess.load(fen); sync(); } };
renderStatus();

{ const boot = $("boot"); if (boot) boot.remove(); }
window.__ready = true;

// Bundles the page that the app shows in a WebView into app/src/main/assets/localboard.
// Chessground and chess.js are the original sources, copied unmodified into ./vendor; the CSS is Chessground's own.
import { build } from 'esbuild';
import peggy from 'peggy';
import { cpSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const out = resolve(here, '../app/src/main/assets/localboard');
const cg = resolve(here, 'vendor/chessground/assets');

// chess.js ships its PGN parser as a grammar; compile it exactly as chess.js's own build does.
const grammar = resolve(here, 'vendor/chess.js/src/pgn.peggy');
writeFileSync(
  resolve(here, 'vendor/chess.js/src/pgn.js'),
  peggy.generate(readFileSync(grammar, 'utf8'), { output: 'source', format: 'es', allowedStartRules: ['pgn'] }),
);

mkdirSync(out, { recursive: true });

// Everything goes into ONE html file (script and styles inline): the app hands it to the WebView
// as a string, so nothing depends on the WebView being able to read sub-files.
const bundle = await build({
  entryPoints: [resolve(here, 'src/main.js')],
  bundle: true,
  minify: true,
  write: false,
  format: 'iife',
  target: ['chrome67'],
  legalComments: 'none',
});
const js = bundle.outputFiles[0].text;

// Table-top chess: the black pieces face the black player, so Chessground's own black piece
// images are turned half a turn (the pieces themselves stay Chessground's movable elements).
function turnBlackPieces(css) {
  let turned = 0;
  const out = css.replace(
    /(\.cg-wrap piece\.\w+\.black\s*\{\s*background-image:\s*url\('data:image\/svg\+xml;base64,)([A-Za-z0-9+/=]+)('\))/g,
    (_, head, b64, tail) => {
      const svg = Buffer.from(b64, 'base64').toString('utf8');
      const open = svg.indexOf('>');
      const upside = svg.slice(0, open + 1) + '<g transform="rotate(180 22.5 22.5)">' + svg.slice(open + 1).replace('</svg>', '</g></svg>');
      turned++;
      return head + Buffer.from(upside, 'utf8').toString('base64') + tail;
    },
  );
  if (turned !== 6) throw new Error(`expected 6 black piece images, found ${turned}`);
  return out;
}

const css = ['chessground.base.css', 'chessground.brown.css', 'chessground.cburnett.css']
  .map((f) => readFileSync(resolve(cg, f), 'utf8'))
  .map((c, i) => (i === 2 ? turnBlackPieces(c) : c))
  .concat(readFileSync(resolve(here, 'src/style.css'), 'utf8'))
  .join('\n');
const html = readFileSync(resolve(here, 'src/index.html'), 'utf8')
  .replace('<link rel="stylesheet" href="board.css" />', () => `<style>\n${css}\n</style>`)
  .replace('<script src="board.js"></script>', () => `<script>\n${js.replace(/<\/script/gi, '<\\/script')}\n</script>`);
if (html.includes('board.js') || html.includes('board.css')) throw new Error('page still refers to separate files');
writeFileSync(resolve(out, 'index.html'), html);

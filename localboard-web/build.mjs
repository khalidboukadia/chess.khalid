// Bundles the page that the app shows in a WebView into app/src/main/assets/localboard.
// Chessground and chess.js come from npm, unmodified; the CSS is Chessground's own.
import { build } from 'esbuild';
import { cpSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const out = resolve(here, '../app/src/main/assets/localboard');
const cg = resolve(here, 'node_modules/@lichess-org/chessground/assets');

mkdirSync(out, { recursive: true });

await build({
  entryPoints: [resolve(here, 'src/main.js')],
  bundle: true,
  minify: true,
  format: 'iife',
  target: ['chrome80'],
  outfile: resolve(out, 'board.js'),
  legalComments: 'none',
});

const css = ['chessground.base.css', 'chessground.brown.css', 'chessground.cburnett.css']
  .map((f) => readFileSync(resolve(cg, f), 'utf8'))
  .concat(readFileSync(resolve(here, 'src/style.css'), 'utf8'))
  .join('\n');
writeFileSync(resolve(out, 'board.css'), css);
cpSync(resolve(here, 'src/index.html'), resolve(out, 'index.html'));
console.log('Built', out);

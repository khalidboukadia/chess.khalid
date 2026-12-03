# Vendored libraries (unmodified)

- `chessground/` — https://github.com/lichess-org/chessground, tag v10.5.0 (GPL-3.0-or-later). `src/` and `assets/` are copied as they are.
- `chess.js/` — https://github.com/jhlywa/chess.js, tag v1.4.0 (BSD-2-Clause). `src/chess.ts` and `src/node.ts` are copied as they are;
  `src/pgn.peggy` is the grammar that `build.mjs` turns into `pgn.js` (the same step chess.js's own build runs).

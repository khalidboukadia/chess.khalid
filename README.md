# chess.khalid

A chess app for Android, in English and Arabic (full right-to-left).

**Download:** [latest phone build](https://github.com/khalidboukadia/chess.khalid/releases/tag/phone-build)


## Screenshots

| Home | Difficulty | Easy journey |
| --- | --- | --- |
| ![Home](docs/screenshots/home.jpg) | ![Difficulty](docs/screenshots/difficulty.jpg) | ![Easy](docs/screenshots/easy.jpg) |

| Medium journey | Hard journey | Puzzle |
| --- | --- | --- |
| ![Medium](docs/screenshots/medium.jpg) | ![Hard](docs/screenshots/hard.jpg) | ![Puzzle](docs/screenshots/puzzle.jpg) |

| Local game | Analysis |
| --- | --- |
| ![Game](docs/screenshots/game.jpg) | ![Analysis](docs/screenshots/analysis.jpg) |

## Modes

- **Local Chess** — two players on one phone, pieces facing each player.
- **Two phones** — play over your local network or a hotspot, no accounts.
- **Play vs AI** — three levels, fully offline.
- **Puzzles** — three journeys of 100 levels each (Easy, Medium, Hard),
  with a pawn that hops to the next level when you solve one.

## Features

- Lichess board (flutter-chessground) with cburnett pieces.
- Live move grading and full post-game analysis with embedded Stockfish:
  brilliant, great, best, book, mistakes and blunders, with the best line.
- Chess.com-style result markers on the kings, premoves, move sounds.
- 5,000 offline Lichess puzzles, opening book detection.
- Save and resume a local game.

## Built with

- Flutter, with Lichess' [flutter-chessground](https://github.com/lichess-org/flutter-chessground)
  and [dartchess](https://github.com/lichess-org/dartchess) vendored in `packages/`.
- Stockfish 13 (GPL-3.0) embedded for analysis.

## License

GPL-3.0. Forked from [Matewave](https://github.com/kalarina-bit/Matewave).

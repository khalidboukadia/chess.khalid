<div align="center">

# ♞ chess.khalid

### A chess app for Android — in English and Arabic, full right-to-left

**by Khalid Boukadia**

[![Download](https://img.shields.io/badge/Download-latest%20phone%20build-35E07E?style=for-the-badge)](https://github.com/khalidboukadia/chess.khalid/releases/tag/phone-build)
[![Platform](https://img.shields.io/badge/Android-APK-0C0F0E?style=for-the-badge)](https://github.com/khalidboukadia/chess.khalid/releases/tag/phone-build)
[![License](https://img.shields.io/badge/License-GPL--3.0-blue?style=for-the-badge)](LICENSE)

<img src="docs/screenshots/home.jpg" width="200" alt="Home">
<img src="docs/screenshots/easy.jpg" width="200" alt="Easy journey">
<img src="docs/screenshots/medium.jpg" width="200" alt="Medium journey">
<img src="docs/screenshots/hard.jpg" width="200" alt="Hard journey">

</div>

---

## 🎮 Modes

| Mode | What it is |
| --- | --- |
| **Local Chess** | Two players on one phone, pieces facing each player |
| **Two phones** | Play over your local network or a hotspot — no accounts |
| **Play vs AI** | Three levels, fully offline |
| **Puzzles** | Three journeys of 100 levels each, a pawn hops to the next level when you solve one |

## 🧩 Puzzle journeys

Pick your badge — wood, gold or diamond — and climb:

<div align="center">

<img src="docs/screenshots/difficulty.jpg" width="200" alt="Difficulty">
<img src="docs/screenshots/puzzle.jpg" width="200" alt="Puzzle">

</div>

- **Easy** `< 1000` — the wooden path
- **Medium** `> 1000` — the golden Champion path
- **Hard** `> 1400` — the crystal path

5,000 offline Lichess puzzles, progress saved on the phone.

## 📊 Analysis

Live move grading while you play, and a full post-game review with
embedded **Stockfish**: brilliant, great, best, book, inaccuracy,
mistake, blunder and miss — with the best line drawn on the board.

<div align="center">

<img src="docs/screenshots/game.jpg" width="200" alt="Local game">
<img src="docs/screenshots/analysis.jpg" width="200" alt="Analysis">

</div>

## ✨ More

- Lichess board (flutter-chessground) with cburnett pieces
- Chess.com-style result markers on the kings
- Premoves, move sounds, piece entry animation
- Opening book detection, save and resume a local game
- English + Arabic with full RTL layout

## 🛠 Built with

- [Flutter](https://flutter.dev)
- Lichess' [flutter-chessground](https://github.com/lichess-org/flutter-chessground)
  and [dartchess](https://github.com/lichess-org/dartchess), vendored in `packages/`
- [Stockfish 13](https://stockfishchess.org) embedded for analysis

## 👤 Author

**Khalid Boukadia** — design, direction and testing.
Built with Muse.

## 📄 License

GPL-3.0. Forked from [Matewave](https://github.com/kalarina-bit/Matewave).

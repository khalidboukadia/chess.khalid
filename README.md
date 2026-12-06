# Matewave — Local Chess

Two players, one phone. A simple, fully offline chess app: no AI, no online
play, no accounts, no ads.

The board turns to face whoever is to move, the far player's pieces are
turned toward them, and each end of the phone has its own bar with undo and
restart. Full rules — castling, en passant, promotion, check, checkmate and
stalemate — with a move list and last-move highlighting.

## Built with Lichess' own libraries

The board and the rules are not reimplementations. This repository vendors
the complete original projects, used through local path dependencies:

- **flutter-chessground** (`packages/flutter-chessground`) — Lichess'
  Chessground board for Flutter, with its original piece sets and board
  themes (this app uses the cburnett pieces on the brown board).
  Upstream: https://github.com/lichess-org/flutter-chessground
- **dartchess** (`packages/dartchess`) — Lichess' chess rules engine in Dart.
  Upstream: https://github.com/lichess-org/dartchess

Both keep their own licenses inside their folders. The app itself is a
Flutter rewrite of the earlier Kotlin Matewave app and remains under the
GNU General Public License v3.0 (see `LICENSE`).

## Development

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Requires Flutter 3.50 / Dart 3.14 (the vendored chessground 11.1.0 needs
Flutter ≥ 3.29, Dart ≥ 3.7).

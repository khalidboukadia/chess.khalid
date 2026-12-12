import 'dart:convert';

import 'package:flutter/services.dart';

import 'game.dart';

/// An unfinished game saved on the phone: the moves played so far (UCI)
/// and when it was saved. Stored by the Android side in SharedPreferences
/// through the "matewave/storage" channel; works fully offline.
class SavedGame {
  const SavedGame({required this.movesUci, required this.savedAt});

  final List<String> movesUci;
  final DateTime savedAt;

  int get moveCount => movesUci.length;

  /// The game itself, rebuilt by replaying the saved moves.
  LocalGame toGame() => LocalGame.fromMoves(movesUci);

  String encode() =>
      jsonEncode({'moves': movesUci, 'savedAt': savedAt.toIso8601String()});

  static SavedGame? decode(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final moves = (map['moves'] as List<dynamic>).cast<String>();
      if (moves.isEmpty) {
        return null;
      }
      return SavedGame(
        movesUci: moves,
        savedAt: DateTime.parse(map['savedAt'] as String),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Reads and writes the saved game through the native bridge.
/// Every failure (no bridge, storage error) degrades to "no saved game".
class GameStorage {
  static const MethodChannel _channel = MethodChannel('matewave/storage');

  static Future<void> save(LocalGame game) async {
    final saved = SavedGame(movesUci: game.movesUci, savedAt: DateTime.now());
    try {
      await _channel.invokeMethod<void>('save', saved.encode());
    } on MissingPluginException {
      // No native bridge on this platform.
    } on PlatformException {
      // Storage unavailable.
    }
  }

  static Future<SavedGame?> load() async {
    try {
      final raw = await _channel.invokeMethod<String>('load');
      return SavedGame.decode(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<void> clear() async {
    try {
      await _channel.invokeMethod<void>('clear');
    } on MissingPluginException {
      // No native bridge on this platform.
    } on PlatformException {
      // Storage unavailable.
    }
  }

  /// Remembers the chosen UI language ('en' / 'ar' / 'zgh'). Never throws.
  static Future<void> saveLang(String lang) async {
    try {
      await _channel.invokeMethod<void>('saveLang', lang);
    } on MissingPluginException {
      // No native bridge on this platform.
    } on PlatformException {
      // Storage unavailable.
    }
  }

  /// The stored UI language name, or null when none was chosen.
  static Future<void> saveAppearance(String value) async {
    try {
      await _channel.invokeMethod<void>('saveAppearance', value);
    } catch (_) {}
  }

  static Future<String?> loadAppearance() async {
    try {
      return await _channel.invokeMethod<String>('loadAppearance');
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveSettings(String value) async {
    try {
      await _channel.invokeMethod<void>('saveSettings', value);
    } catch (_) {}
  }

  static Future<String?> loadSettings() async {
    try {
      return await _channel.invokeMethod<String>('loadSettings');
    } catch (_) {
      return null;
    }
  }

  static Future<String?> loadLang() async {
    try {
      return await _channel.invokeMethod<String>('loadLang');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

/// Solved puzzle ids, persisted through the same storage channel.
extension SolvedPuzzles on GameStorage {
  static Future<void> saveSolved(Set<String> ids) async {
    try {
      await GameStorage._channel.invokeMethod<void>(
        'saveSolved',
        jsonEncode(ids.toList()),
      );
    } on MissingPluginException {
      // No native bridge on this platform.
    } on PlatformException {
      // Storage unavailable.
    }
  }

  static Future<Set<String>> loadSolved() async {
    try {
      final raw = await GameStorage._channel.invokeMethod<String>('loadSolved');
      if (raw == null || raw.isEmpty) {
        return {};
      }
      return (jsonDecode(raw) as List<dynamic>).cast<String>().toSet();
    } catch (_) {
      return {};
    }
  }
}

/// One finished game in the history: mode, result, moves, date.
class HistoryGame {
  const HistoryGame({
    required this.mode,
    required this.result,
    required this.movesUci,
    required this.playedAt,
    this.saved = false,
  });

  /// 'local', 'ai' or 'online'.
  final String mode;

  /// 'white', 'black' or 'draw'.
  final String result;
  final List<String> movesUci;
  final DateTime playedAt;

  /// Permanent save: never deleted by the history trim.
  final bool saved;

  HistoryGame copyWith({bool? saved}) => HistoryGame(
    mode: mode,
    result: result,
    movesUci: movesUci,
    playedAt: playedAt,
    saved: saved ?? this.saved,
  );

  Map<String, dynamic> toJson() => {
    'mode': mode,
    'result': result,
    'moves': movesUci,
    'at': playedAt.toIso8601String(),
    'saved': saved,
  };

  static HistoryGame? fromJson(dynamic raw) {
    try {
      final map = raw as Map<String, dynamic>;
      return HistoryGame(
        mode: map['mode'] as String,
        result: map['result'] as String,
        movesUci: (map['moves'] as List<dynamic>).cast<String>(),
        playedAt: DateTime.parse(map['at'] as String),
        saved: map['saved'] == true,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Finished-game history, newest first. The owner's rule: 10
/// games; at the cap the two oldest are deleted, except
/// permanently saved games, which are never deleted (only by
/// hand). If every game is permanently saved, the cap grows by
/// 5 for each full ten of them.
extension GameHistory on GameStorage {
  static List<HistoryGame> trimHistory(List<HistoryGame> games) {
    final list = List<HistoryGame>.of(games);
    final permanent = list.where((g) => g.saved).length;
    final cap = 10 + 5 * (permanent ~/ 10);
    while (list.length >= cap) {
      var removed = 0;
      for (var i = list.length - 1; i >= 0 && removed < 2; i--) {
        if (!list[i].saved) {
          list.removeAt(i);
          removed++;
        }
      }
      if (removed == 0) {
        break;
      }
    }
    return list;
  }

  static Future<void> saveAll(List<HistoryGame> games) async {
    try {
      await GameStorage._channel.invokeMethod<void>(
        'saveHistory',
        jsonEncode(games.map((g) => g.toJson()).toList()),
      );
    } catch (_) {
      // Storage unavailable.
    }
  }

  static Future<List<HistoryGame>> loadHistory() async {
    try {
      final raw = await GameStorage._channel.invokeMethod<String>(
        'loadHistory',
      );
      if (raw == null || raw.isEmpty) {
        return const [];
      }
      return (jsonDecode(raw) as List<dynamic>)
          .map(HistoryGame.fromJson)
          .whereType<HistoryGame>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> recordGame(HistoryGame game) async {
    if (game.movesUci.isEmpty) {
      return;
    }
    final games = trimHistory([game, ...await loadHistory()]);
    try {
      await GameStorage._channel.invokeMethod<void>(
        'saveHistory',
        jsonEncode(games.map((g) => g.toJson()).toList()),
      );
    } catch (_) {
      // Storage unavailable.
    }
  }
}

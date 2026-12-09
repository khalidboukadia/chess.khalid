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

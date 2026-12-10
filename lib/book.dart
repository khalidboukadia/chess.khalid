import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// The opening book: every position and continuation from Lichess'
/// official chess-openings dataset (3,865 named lines), bundled as
/// gzip-compressed JSON and loaded fully offline. A move played from
/// a book position along a known line is a "book move".
class BookDb {
  static Map<String, List<String>>? _cache;

  /// The lookup key for a position: board, side to move and castling
  /// rights (counters and en-passant state do not affect book status).
  static String keyOf(String fen) => fen.split(' ').take(3).join(' ');

  static Map<String, List<String>> parseBytes(List<int> bytes) {
    final decoded = jsonDecode(utf8.decode(gzip.decode(bytes)));
    return (decoded as Map<String, dynamic>).map(
      (key, value) => MapEntry(key, (value as List<dynamic>).cast<String>()),
    );
  }

  static Future<Map<String, List<String>>> load() async {
    final cached = _cache;
    if (cached != null) {
      return cached;
    }
    final data = await rootBundle.load('assets/openings.json.gz');
    final map = parseBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    _cache = map;
    return map;
  }

  /// Whether [uci] is a known book continuation from [fen].
  static bool isBookMove(String fen, String uci) {
    final map = _cache;
    if (map == null) {
      return false;
    }
    return map[keyOf(fen)]?.contains(uci) ?? false;
  }
}

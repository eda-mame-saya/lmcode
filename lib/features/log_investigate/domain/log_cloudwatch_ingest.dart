import 'dart:convert';

import 'log_investigate_models.dart';

/// CloudWatch export／プレーンログをチャンク化する。
final class LogCloudWatchIngest {
  const LogCloudWatchIngest({
    this.maxMessageChars = 8000,
    this.overlapChars = 200,
  });

  final int maxMessageChars;
  final int overlapChars;

  /// [text] をパースしてチャンク列にする。[sourceFile] はメタ用。
  List<LogChunk> parse(String text, {String sourceFile = ''}) {
    final trimmed = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (trimmed.isEmpty) return const [];

    if (_looksLikeJsonArray(trimmed)) {
      return _fromJsonArray(trimmed, sourceFile: sourceFile);
    }
    if (_looksLikeJsonLines(trimmed)) {
      return _fromJsonLines(trimmed, sourceFile: sourceFile);
    }
    return _fromPlainText(trimmed, sourceFile: sourceFile);
  }

  bool _looksLikeJsonArray(String text) {
    final t = text.trimLeft();
    return t.startsWith('[');
  }

  bool _looksLikeJsonLines(String text) {
    final first = text
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty, orElse: () => '');
    return first.startsWith('{') && first.endsWith('}');
  }

  List<LogChunk> _fromJsonArray(String text, {required String sourceFile}) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is! List) {
        return _fromPlainText(text, sourceFile: sourceFile);
      }
      final out = <LogChunk>[];
      var ordinal = 0;
      for (final item in decoded) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        for (final chunk in _chunksFromEvent(
          map,
          sourceFile: sourceFile,
          startOrdinal: ordinal,
        )) {
          out.add(chunk);
          ordinal = chunk.ordinal + 1;
        }
      }
      return out;
    } catch (_) {
      return _fromPlainText(text, sourceFile: sourceFile);
    }
  }

  List<LogChunk> _fromJsonLines(String text, {required String sourceFile}) {
    final out = <LogChunk>[];
    var ordinal = 0;
    for (final line in text.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) continue;
      try {
        final decoded = jsonDecode(t);
        if (decoded is! Map) {
          out.addAll(
            _splitMessage(
              message: t,
              sourceFile: sourceFile,
              startOrdinal: ordinal,
            ),
          );
          ordinal = out.isEmpty ? 0 : out.last.ordinal + 1;
          continue;
        }
        final map = Map<String, dynamic>.from(decoded);
        for (final chunk in _chunksFromEvent(
          map,
          sourceFile: sourceFile,
          startOrdinal: ordinal,
        )) {
          out.add(chunk);
          ordinal = chunk.ordinal + 1;
        }
      } catch (_) {
        out.addAll(
          _splitMessage(
            message: t,
            sourceFile: sourceFile,
            startOrdinal: ordinal,
          ),
        );
        ordinal = out.isEmpty ? 0 : out.last.ordinal + 1;
      }
    }
    return out;
  }

  List<LogChunk> _fromPlainText(String text, {required String sourceFile}) {
    final out = <LogChunk>[];
    var ordinal = 0;
    for (final line in text.split('\n')) {
      final t = line.trimRight();
      if (t.trim().isEmpty) continue;
      final ts = _tryParseLeadingTimestamp(t);
      final level = _guessLevel(t);
      for (final chunk in _splitMessage(
        message: t,
        sourceFile: sourceFile,
        startOrdinal: ordinal,
        timestamp: ts,
        level: level,
      )) {
        out.add(chunk);
        ordinal = chunk.ordinal + 1;
      }
    }
    return out;
  }

  List<LogChunk> _chunksFromEvent(
    Map<String, dynamic> map, {
    required String sourceFile,
    required int startOrdinal,
  }) {
    final message = _pickMessage(map);
    if (message.trim().isEmpty) return const [];
    final ts = _pickTimestamp(map);
    final stream =
        '${map['logStreamName'] ?? map['logStream'] ?? map['logStreamId'] ?? ''}'
            .trim();
    final group = '${map['logGroup'] ?? map['logGroupName'] ?? ''}'.trim();
    final level = _guessLevel(message);
    final raw = jsonEncode(map);
    return _splitMessage(
      message: message,
      sourceFile: sourceFile,
      startOrdinal: startOrdinal,
      timestamp: ts,
      logStream: stream,
      logGroup: group,
      level: level,
      rawJson: raw,
    );
  }

  String _pickMessage(Map<String, dynamic> map) {
    final direct = map['@message'] ?? map['message'] ?? map['msg'];
    if (direct != null && '$direct'.trim().isNotEmpty) return '$direct';
    // CloudWatch GetLogEvents 風: message が無いとき全体を残す。
    return jsonEncode(map);
  }

  DateTime? _pickTimestamp(Map<String, dynamic> map) {
    final raw =
        map['@timestamp'] ??
        map['timestamp'] ??
        map['eventTimestamp'] ??
        map['ingestionTime'];
    if (raw == null) return null;
    if (raw is num) {
      final n = raw.toInt();
      // ms or seconds
      if (n > 1000000000000) {
        return DateTime.fromMillisecondsSinceEpoch(n, isUtc: true);
      }
      if (n > 1000000000) {
        return DateTime.fromMillisecondsSinceEpoch(n * 1000, isUtc: true);
      }
    }
    final s = '$raw'.trim();
    if (s.isEmpty) return null;
    final asNum = int.tryParse(s);
    if (asNum != null) {
      if (asNum > 1000000000000) {
        return DateTime.fromMillisecondsSinceEpoch(asNum, isUtc: true);
      }
      if (asNum > 1000000000) {
        return DateTime.fromMillisecondsSinceEpoch(asNum * 1000, isUtc: true);
      }
    }
    return DateTime.tryParse(s)?.toUtc();
  }

  DateTime? _tryParseLeadingTimestamp(String line) {
    // 2026-12-01T12:00:00Z … / 2026-12-01 12:00:00 …
    final iso = RegExp(
      r'^(\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)',
    ).firstMatch(line);
    if (iso != null) {
      return DateTime.tryParse(iso.group(1)!.replaceFirst(' ', 'T'))?.toUtc();
    }
    return null;
  }

  String _guessLevel(String message) {
    final u = message.toUpperCase();
    if (u.contains('ERROR') || u.contains('"LEVEL":"ERROR"')) return 'ERROR';
    if (u.contains('WARN') || u.contains('"LEVEL":"WARN"')) return 'WARN';
    if (u.contains('DEBUG') || u.contains('"LEVEL":"DEBUG"')) return 'DEBUG';
    if (u.contains('INFO') || u.contains('"LEVEL":"INFO"')) return 'INFO';
    return '';
  }

  List<LogChunk> _splitMessage({
    required String message,
    required String sourceFile,
    required int startOrdinal,
    DateTime? timestamp,
    String logStream = '',
    String logGroup = '',
    String level = '',
    String rawJson = '',
  }) {
    if (message.length <= maxMessageChars) {
      return [
        LogChunk(
          id: _chunkId(sourceFile, startOrdinal),
          ordinal: startOrdinal,
          message: message,
          timestamp: timestamp,
          logStream: logStream,
          logGroup: logGroup,
          level: level,
          sourceFile: sourceFile,
          rawJson: rawJson,
        ),
      ];
    }
    final out = <LogChunk>[];
    var start = 0;
    var ordinal = startOrdinal;
    while (start < message.length) {
      final end = (start + maxMessageChars).clamp(0, message.length);
      final piece = message.substring(start, end);
      out.add(
        LogChunk(
          id: _chunkId(sourceFile, ordinal),
          ordinal: ordinal,
          message: piece,
          timestamp: timestamp,
          logStream: logStream,
          logGroup: logGroup,
          level: level,
          sourceFile: sourceFile,
          rawJson: ordinal == startOrdinal ? rawJson : '',
        ),
      );
      ordinal++;
      if (end >= message.length) break;
      start = (end - overlapChars).clamp(0, message.length);
      if (start >= end) start = end;
    }
    return out;
  }

  String _chunkId(String sourceFile, int ordinal) {
    final leaf = sourceFile.isEmpty
        ? 'src'
        : sourceFile.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    return '${leaf}_$ordinal';
  }
}

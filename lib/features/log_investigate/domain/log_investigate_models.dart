// ログ調査（基本設計 19）のドメインモデル。

enum LogInvestigateAgentPaneMode {
  coding,
  logInvestigate,
}

/// Pack 一覧用の薄いメタ。
final class LogPackSummary {
  const LogPackSummary({
    required this.id,
    required this.name,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory LogPackSummary.fromJson(Map<String, dynamic> json) {
    return LogPackSummary(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      updatedAt:
          DateTime.tryParse('${json['updatedAt'] ?? ''}')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

/// Pack 詳細メタ（meta.json）。
final class LogPackMeta {
  const LogPackMeta({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    required this.sourceKind,
    required this.sourceFiles,
    required this.chunkCount,
    this.timeRangeFrom,
    this.timeRangeTo,
    this.notes = '',
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String sourceKind;
  final List<String> sourceFiles;
  final int chunkCount;
  final DateTime? timeRangeFrom;
  final DateTime? timeRangeTo;
  final String notes;

  LogPackSummary toSummary() =>
      LogPackSummary(id: id, name: name, updatedAt: updatedAt);

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'sourceKind': sourceKind,
    'sourceFiles': sourceFiles,
    'chunkCount': chunkCount,
    if (timeRangeFrom != null || timeRangeTo != null)
      'timeRange': {
        if (timeRangeFrom != null)
          'from': timeRangeFrom!.toUtc().toIso8601String(),
        if (timeRangeTo != null) 'to': timeRangeTo!.toUtc().toIso8601String(),
      },
    'notes': notes,
  };

  factory LogPackMeta.fromJson(Map<String, dynamic> json) {
    final range = json['timeRange'];
    DateTime? from;
    DateTime? to;
    if (range is Map) {
      from = DateTime.tryParse('${range['from'] ?? ''}')?.toUtc();
      to = DateTime.tryParse('${range['to'] ?? ''}')?.toUtc();
    }
    final files = json['sourceFiles'];
    return LogPackMeta(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      createdAt:
          DateTime.tryParse('${json['createdAt'] ?? ''}')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      updatedAt:
          DateTime.tryParse('${json['updatedAt'] ?? ''}')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      sourceKind: '${json['sourceKind'] ?? 'cloudwatch_export'}',
      sourceFiles: files is List
          ? files.map((e) => '$e').where((e) => e.isNotEmpty).toList()
          : const [],
      chunkCount: (json['chunkCount'] as num?)?.toInt() ?? 0,
      timeRangeFrom: from,
      timeRangeTo: to,
      notes: '${json['notes'] ?? ''}',
    );
  }
}

/// 取込・索引用の1チャンク。
final class LogChunk {
  const LogChunk({
    required this.id,
    required this.ordinal,
    required this.message,
    this.timestamp,
    this.logStream = '',
    this.logGroup = '',
    this.level = '',
    this.sourceFile = '',
    this.rawJson = '',
  });

  final String id;
  final int ordinal;
  final String message;
  final DateTime? timestamp;
  final String logStream;
  final String logGroup;
  final String level;
  final String sourceFile;
  final String rawJson;
}

/// 検索ヒット。
final class LogSearchHit {
  const LogSearchHit({
    required this.id,
    required this.ordinal,
    required this.message,
    required this.score,
    this.timestamp,
    this.logStream = '',
    this.level = '',
    this.snippet = '',
  });

  final String id;
  final int ordinal;
  final String message;
  final double score;
  final DateTime? timestamp;
  final String logStream;
  final String level;
  final String snippet;
}

/// 定型クエリ。
final class LogSavedQuery {
  const LogSavedQuery({
    required this.id,
    required this.name,
    required this.query,
    required this.createdAt,
    required this.updatedAt,
    this.relativeTimeRange,
    this.logStream,
    this.level,
    this.notes = '',
  });

  final String id;
  final String name;
  final String query;

  /// `last_24h` / `last_7d` / null。
  final String? relativeTimeRange;
  final String? logStream;
  final String? level;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String notes;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'query': query,
    if (relativeTimeRange != null)
      'timeRange': {'relative': relativeTimeRange},
    'logStream': logStream,
    'level': level,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'notes': notes,
  };

  factory LogSavedQuery.fromJson(Map<String, dynamic> json) {
    String? relative;
    final range = json['timeRange'];
    if (range is Map) {
      relative = '${range['relative'] ?? ''}'.trim();
      if (relative.isEmpty) relative = null;
    }
    final stream = '${json['logStream'] ?? ''}'.trim();
    final level = '${json['level'] ?? ''}'.trim();
    return LogSavedQuery(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      query: '${json['query'] ?? ''}',
      relativeTimeRange: relative,
      logStream: stream.isEmpty ? null : stream,
      level: level.isEmpty ? null : level,
      createdAt:
          DateTime.tryParse('${json['createdAt'] ?? ''}')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      updatedAt:
          DateTime.tryParse('${json['updatedAt'] ?? ''}')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      notes: '${json['notes'] ?? ''}',
    );
  }
}

/// index.json
final class LogInvestigateIndex {
  const LogInvestigateIndex({
    this.version = 1,
    this.selectedPackId,
    this.packs = const [],
  });

  final int version;
  final String? selectedPackId;
  final List<LogPackSummary> packs;

  Map<String, dynamic> toJson() => {
    'version': version,
    'selectedPackId': selectedPackId,
    'packs': packs.map((e) => e.toJson()).toList(),
  };

  factory LogInvestigateIndex.fromJson(Map<String, dynamic> json) {
    final raw = json['packs'];
    final packs = <LogPackSummary>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map<String, dynamic>) {
          packs.add(LogPackSummary.fromJson(e));
        } else if (e is Map) {
          packs.add(LogPackSummary.fromJson(Map<String, dynamic>.from(e)));
        }
      }
    }
    final selected = '${json['selectedPackId'] ?? ''}'.trim();
    return LogInvestigateIndex(
      version: (json['version'] as num?)?.toInt() ?? 1,
      selectedPackId: selected.isEmpty ? null : selected,
      packs: packs,
    );
  }
}

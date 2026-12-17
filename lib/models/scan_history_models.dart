import 'json_value.dart';

class ScanSeverityCounts {
  final Map<String, int?> values;

  const ScanSeverityCounts(this.values);

  factory ScanSeverityCounts.fromJson(Object? json) {
    final map = readJsonMap(json);
    return ScanSeverityCounts(<String, int?>{
      for (final entry in map.entries)
        entry.key.toUpperCase(): readInt(entry.value),
    });
  }

  int? operator [](String severity) => values[severity.toUpperCase()];

  int get knownTotal => values.values.whereType<int>().fold(0, (a, b) => a + b);
}

class ScanFinding {
  final String ruleId;
  final String severity;
  final String severityLabel;
  final String resourceType;
  final String resourceName;
  final String title;
  final String description;
  final String recommendation;
  final Object? evidence;

  const ScanFinding({
    required this.ruleId,
    required this.severity,
    required this.severityLabel,
    required this.resourceType,
    required this.resourceName,
    required this.title,
    required this.description,
    required this.recommendation,
    required this.evidence,
  });

  String get id => '$ruleId|$resourceType|$resourceName';

  factory ScanFinding.fromJson(Object? json) {
    final map = readJsonMap(json);
    final severity = (readString(map['severity']) ?? 'UNKNOWN').toUpperCase();
    return ScanFinding(
      ruleId: readString(map['rule_id']) ?? 'UNKNOWN',
      severity: severity,
      severityLabel: readString(map['severity_label']) ?? severity,
      resourceType: readString(map['resource_type']) ?? 'Unknown',
      resourceName: readString(map['resource_name']) ?? 'Unknown',
      title: readString(map['title']) ?? 'Phát hiện chưa có tiêu đề',
      description: readString(map['description']) ?? '',
      recommendation: readString(map['recommendation']) ?? '',
      evidence: map['evidence'],
    );
  }
}

enum ScanRecordOrigin { scanResponse, history }

class ScanRecord {
  final ScanRecordOrigin origin;
  final String? accountId;
  final String? scanKey;
  final String? scanId;
  final DateTime? timestamp;
  final String? service;
  final String? version;
  final String? source;
  final bool? simulated;
  final int? securityScore;
  final String? scoreType;
  final int? totalFindings;
  final ScanSeverityCounts severityCounts;
  final List<ScanFinding> findings;
  final String? scanStatus;
  final Object? coverage;
  final List<String> errors;
  final JsonMap inventorySummary;
  final double? durationSeconds;
  final bool? storageSaved;
  final String? tableName;

  const ScanRecord({
    this.origin = ScanRecordOrigin.history,
    this.accountId,
    this.scanKey,
    this.scanId,
    this.timestamp,
    this.service,
    this.version,
    this.source,
    this.simulated,
    this.securityScore,
    this.scoreType,
    this.totalFindings,
    this.severityCounts = const ScanSeverityCounts(<String, int?>{}),
    this.findings = const <ScanFinding>[],
    this.scanStatus,
    this.coverage,
    this.errors = const <String>[],
    this.inventorySummary = const <String, dynamic>{},
    this.durationSeconds,
    this.storageSaved,
    this.tableName,
  });

  String get formattedTime {
    final value = timestamp;
    if (value == null) return 'Thời gian chưa được cung cấp';
    final local = value.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    final dd = local.day.toString().padLeft(2, '0');
    final mo = local.month.toString().padLeft(2, '0');
    return '$hh:$mm:$ss · $dd/$mo/${local.year}';
  }

  factory ScanRecord.fromJson(
    Object? json, {
    ScanRecordOrigin origin = ScanRecordOrigin.history,
  }) {
    final root = readJsonMap(json);
    final analysis = readJsonMap(root['analysis']);
    final storage = readJsonMap(root['storage']);
    final data = readJsonMap(root['data']);
    final scoreSource = analysis.isNotEmpty ? analysis : root;
    final summary = readJsonMap(
      root['inventory_summary'] ?? data['summary'] ?? data['inventory_summary'],
    );
    final rawErrors = scoreSource['errors'] ?? root['errors'];

    return ScanRecord(
      origin: origin,
      accountId: readString(root['account_id']),
      scanKey: readString(root['scan_key']) ?? readString(storage['scan_key']),
      scanId: readString(root['scan_id']),
      timestamp: readDateTime(root['timestamp']),
      service: readString(root['service']),
      version: readString(root['version']),
      source: readString(root['source']),
      simulated: root['simulated'] is bool ? root['simulated'] as bool : null,
      securityScore: readInt(scoreSource['security_score']),
      scoreType: readString(scoreSource['score_type']),
      totalFindings: readInt(scoreSource['total_findings']),
      severityCounts: ScanSeverityCounts.fromJson(
        scoreSource['severity_counts'],
      ),
      findings: readJsonMapList(scoreSource['findings'])
          .map(ScanFinding.fromJson)
          .toList(growable: false),
      scanStatus: readString(scoreSource['scan_status']),
      coverage: scoreSource['coverage'] ?? root['coverage'],
      errors: rawErrors is List
          ? rawErrors.map((item) => item.toString()).toList(growable: false)
          : const <String>[],
      inventorySummary: summary,
      durationSeconds: readDouble(root['duration_seconds']),
      storageSaved: storage['saved'] is bool ? storage['saved'] as bool : null,
      tableName: readString(storage['table_name']),
    );
  }

  factory ScanRecord.fromScanResponse(Object? json) {
    final root = readJsonMap(json);
    final analysis = readJsonMap(root['analysis']);
    final storage = readJsonMap(root['storage']);
    final inventory = readJsonMap(root['data']);
    return ScanRecord.fromJson(<String, Object?>{
      ...root,
      'inventory_summary': inventory['summary'],
      'scan_key': storage['scan_key'] ?? root['scan_key'],
      'scan_id': root['scan_id'],
      'analysis': analysis,
      'storage': storage,
    }, origin: ScanRecordOrigin.scanResponse);
  }
}

class ScanHistoryPage {
  final int count;
  final List<ScanRecord> items;
  final bool hasMore;
  final String? nextCursor;

  const ScanHistoryPage({
    required this.count,
    required this.items,
    required this.hasMore,
    required this.nextCursor,
  });

  factory ScanHistoryPage.fromJson(Object? json) {
    final map = readJsonMap(json);
    final data = readJsonMap(map['data']);
    return ScanHistoryPage(
      count: readInt(data['count']) ?? readJsonMapList(data['items']).length,
      items: readJsonMapList(data['items'])
          .map(ScanRecord.fromJson)
          .toList(growable: false),
      hasMore: data['has_more'] == true,
      nextCursor: readString(data['next_cursor']),
    );
  }
}

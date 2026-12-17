import 'dart:async';

import 'package:flutter/foundation.dart';

import 'cloudwatch_telemetry_service.dart';

/// Giới hạn lỗi giống nhau trong từng phiên. Chỉ lưu mã băm và thời điểm.
class ClientErrorDeduplicator {
  static const defaultWindow = Duration(seconds: 60);
  final Duration window;
  final int capacity;
  final DateTime Function() clock;
  final Map<int, DateTime> _seen = <int, DateTime>{};
  int? _generation;

  ClientErrorDeduplicator({
    this.window = defaultWindow,
    this.capacity = 128,
    DateTime Function()? clock,
  }) : assert(capacity > 0),
       clock = clock ?? DateTime.now;

  bool shouldReport(int fingerprint, int generation) {
    if (_generation != generation) {
      _seen.clear();
      _generation = generation;
    }
    final now = clock();
    _seen.removeWhere((_, time) {
      final age = now.difference(time);
      return age.isNegative || age >= window;
    });
    if (_seen.containsKey(fingerprint)) return false;
    if (_seen.length >= capacity) _seen.remove(_seen.keys.first);
    _seen[fingerprint] = now;
    return true;
  }

  void clear() {
    _seen.clear();
    _generation = null;
  }
}

/// Tạo định danh cục bộ từ loại lỗi, thông báo và vị trí mã nguồn.
int flutterErrorFingerprint(FlutterErrorDetails details) {
  try {
    final message =
        redactDiagnosticText(details.exceptionAsString().split('\n').first)
            .replaceAll(RegExp(r'0x[0-9a-fA-F]+'), '<address>')
            .replaceAll(RegExp(r'\d+(?:\.\d+)? pixels?'), '<pixels>')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
    final frames = (details.stack?.toString() ?? '').split('\n');
    final appFrames = frames
        .where((line) => line.contains('package:cloudguard/'))
        .take(3)
        .toList();
    final location =
        (appFrames.isNotEmpty
                ? appFrames
                : frames.where((line) => line.trim().startsWith('#')).take(3))
            .map((line) => line.replaceFirst(RegExp(r'^\s*#\d+\s*'), '').trim())
            .join('|');
    return Object.hash(
      details.exception.runtimeType,
      message,
      details.library,
      location,
      _widgetLocation(details),
    );
  } catch (_) {
    return Object.hash(details.exception.runtimeType, details.library);
  }
}

String _widgetLocation(FlutterErrorDetails details) {
  if (!kDebugMode) return '';
  try {
    final nodes =
        details.informationCollector?.call() ?? const <DiagnosticsNode>[];
    final location = RegExp(
      r'(?:package:cloudguard/|file:///)[^\s)]+\.dart:\d+(?::\d+)?',
    );
    for (final node in nodes) {
      final match = location.firstMatch(node.toStringDeep());
      if (match != null) return match.group(0) ?? '';
    }
  } catch (_) {
    // Một số lỗi không cung cấp thông tin widget.
  }
  return '';
}

/// Che các mẫu thông tin xác thực thường gặp trước khi ghi chẩn đoán.
String redactDiagnosticText(String value) => value
    .replaceAll(
      RegExp(r'Bearer\s+[^\s,;]+', caseSensitive: false),
      'Bearer [đã ẩn]',
    )
    .replaceAll(
      RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+'),
      '[JWT đã ẩn]',
    )
    .replaceAll(RegExp(r'\b(?:AKIA|ASIA)[A-Z0-9]{16}\b'), '[khóa đã ẩn]')
    .replaceAll(RegExp(r'[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}'), '[email đã ẩn]')
    .replaceAllMapped(
      RegExp(
        r'''\b(password|pass|access[_-]?token|id[_-]?token|refresh[_-]?token|secret(?:[_-]?key)?|authorization)["']?\s*[:=]\s*(?:"[^"]*"|'[^']*'|[^\s,;]+)''',
        caseSensitive: false,
      ),
      (match) => '${match[1]}=[đã ẩn]',
    )
    .replaceAll(
      RegExp(
        r'(?:file:///)?[a-z]:[/\\]Users[/\\][^/\\\s)]+',
        caseSensitive: false,
      ),
      '[thư mục người dùng]',
    );

class FlutterErrorMonitor {
  final CloudWatchTelemetryService telemetry;
  final ClientErrorDeduplicator _telemetryLimiter;
  final ClientErrorDeduplicator _diagnosticLimiter = ClientErrorDeduplicator();
  static String _activeScreen = 'chưa xác định';

  FlutterErrorMonitor(this.telemetry, {ClientErrorDeduplicator? limiter})
    : _telemetryLimiter = limiter ?? ClientErrorDeduplicator();

  static void setActiveScreen(String screen) {
    if (kDebugMode) _activeScreen = screen;
  }

  /// Bên gọi vẫn chuyển lỗi cho FlutterError.presentError ở mọi lần báo lỗi.
  void handle(
    FlutterErrorDetails details, {
    required bool telemetryAuthorized,
  }) {
    final fingerprint = flutterErrorFingerprint(details);
    final generation = telemetry.sessionGeneration;
    if (kDebugMode &&
        _diagnosticLimiter.shouldReport(fingerprint, generation)) {
      _writeDiagnostic(details);
    }
    if (!telemetryAuthorized ||
        !_telemetryLimiter.shouldReport(fingerprint, generation)) {
      return;
    }
    unawaited(
      telemetry.trackEvent(
        CloudGuardTelemetryEvent.clientError,
        sessionGeneration: generation,
        metadata: <String, Object?>{
          'errorType': details.exception.runtimeType.toString(),
        },
      ),
    );
  }

  void reset() {
    _telemetryLimiter.clear();
    _diagnosticLimiter.clear();
  }

  void _writeDiagnostic(FlutterErrorDetails details) {
    try {
      String safe(String? text) {
        final redacted = redactDiagnosticText(text ?? 'chưa có');
        return redacted.length > 16000
            ? '${redacted.substring(0, 16000)}…'
            : redacted;
      }

      final stack = details.stack?.toString();
      final source = _widgetLocation(details).isNotEmpty
          ? _widgetLocation(details)
          : stack
                ?.split('\n')
                .where((line) => line.contains('package:cloudguard/'))
                .firstOrNull;
      debugPrint(
        'CloudGuard chẩn đoán FlutterError\n'
        'Màn hình: $_activeScreen\n'
        'Exception: ${safe(details.exceptionAsString())}\n'
        'Library: ${safe(details.library)}\n'
        'Context: ${safe(details.context?.toDescription())}\n'
        'Nguồn: ${safe(source)}\n'
        'Stack trace:\n${safe(stack)}',
      );
    } catch (_) {
      // Không để việc ghi chẩn đoán phát sinh lỗi trong handler.
    }
  }
}

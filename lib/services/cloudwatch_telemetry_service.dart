import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'cognito_auth_service.dart';

enum CloudGuardTelemetryEvent {
  appStarted('app_started'),
  scanStarted('scan_started'),
  scanCompleted('scan_completed'),
  scanFailed('scan_failed'),
  alertRead('alert_read'),
  clientError('client_error');

  final String eventName;

  const CloudGuardTelemetryEvent(this.eventName);
}

class _TelemetryQueue {
  Future<void> tail = Future<void>.value();
  int pending = 0;
}

/// Gửi telemetry đã xác thực qua API Gateway đến Lambda/CloudWatch.
/// Lỗi telemetry không được phép làm gián đoạn chức năng chính của app.
class CloudWatchTelemetryService {
  static const String endpointUrl =
      'https://j4edfrr4bf.execute-api.ap-southeast-2.amazonaws.com/events';

  static const String lambdaFunctionName = 'CloudGuard-CW-Ingestion';

  static const String logGroupName = '/aws/lambda/CloudGuard-CW-Ingestion';

  final CognitoAuthService _authService;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final Duration timeout;
  _TelemetryQueue _queue = _TelemetryQueue();
  int? _queueGeneration;
  bool _disposed = false;

  int get sessionGeneration => _authService.sessionGeneration;
  bool isCurrentSession(int generation) =>
      !_disposed && generation == sessionGeneration;

  // Keep the public `authService:` argument while storing it privately.
  CloudWatchTelemetryService({
    required CognitoAuthService authService,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 8),
  }) : _authService = authService, // ignore: prefer_initializing_formals
       _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null;

  Future<void> trackEvent(
    CloudGuardTelemetryEvent event, {
    Map<String, Object?> metadata = const <String, Object?>{},
    int? durationMs,
    int? sessionGeneration,
  }) {
    final generation = sessionGeneration ?? this.sessionGeneration;
    if (!isCurrentSession(generation)) return Future<void>.value();
    if (_queueGeneration != generation) {
      _queue = _TelemetryQueue();
      _queueGeneration = generation;
    }
    final queue = _queue;
    // Giới hạn số sự kiện chờ khi kết nối chậm.
    if (queue.pending >= 32) return Future<void>.value();
    final cleanMetadata = _sanitizeMetadata(metadata);
    final timestamp = DateTime.now().toUtc().toIso8601String();
    queue.pending++;
    final sent = queue.tail
        .then(
          (_) => _send(event, cleanMetadata, durationMs, timestamp, generation),
        )
        .whenComplete(() => queue.pending--);
    queue.tail = sent;
    return sent;
  }

  /// Chờ các sự kiện đã xếp hàng trong phiên hiện tại.
  Future<void> flush() => _queue.tail;

  Future<void> _send(
    CloudGuardTelemetryEvent event,
    Map<String, Object?> metadata,
    int? durationMs,
    String timestamp,
    int generation,
  ) async {
    try {
      if (!isCurrentSession(generation)) return;
      final accessToken = await _authService.getValidAccessToken().timeout(
        timeout,
      );

      if (!isCurrentSession(generation) ||
          accessToken == null ||
          accessToken.trim().isEmpty) {
        debugPrint(
          'Telemetry ${event.eventName} skipped: '
          'no Cognito access token',
        );
        return;
      }

      final payload = <String, Object?>{
        'eventName': event.eventName,
        'status':
            event == CloudGuardTelemetryEvent.scanFailed ||
                event == CloudGuardTelemetryEvent.clientError
            ? 'error'
            : 'success',
        'source': 'android',
        'timestamp': timestamp,
        'metadata': metadata,
      };

      if (durationMs != null && durationMs >= 0) {
        payload['durationMs'] = durationMs;
      }

      final response = await _httpClient
          .post(
            Uri.parse(endpointUrl),
            headers: <String, String>{
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode(payload),
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        debugPrint(
          'Telemetry ${event.eventName} rejected: '
          'HTTP ${response.statusCode}',
        );
      } else {
        debugPrint(
          'Telemetry ${event.eventName} accepted by API: '
          'HTTP ${response.statusCode}',
        );
      }
    } catch (error) {
      // Không ghi Access Token hoặc dữ liệu nhạy cảm vào log.
      debugPrint(
        'Telemetry ${event.eventName} failed: '
        '${error.runtimeType}',
      );
    }
  }

  /// Lọc dữ liệu nhạy cảm trước khi gửi lên AWS.
  Map<String, Object?> _sanitizeMetadata(Map<String, Object?> raw) {
    const blockedKeys = <String>{
      'password',
      'pass',
      'token',
      'accesstoken',
      'idtoken',
      'refreshtoken',
      'secret',
      'authorization',
      'email',
      'username',
      'name',
      'userid',
      'user',
    };

    final clean = <String, Object?>{};

    raw.forEach((key, value) {
      final normalizedKey = key
          .toLowerCase()
          .replaceAll('_', '')
          .replaceAll('-', '')
          .replaceAll(' ', '');

      if (blockedKeys.contains(normalizedKey)) {
        return;
      }

      if (value == null || value is num || value is bool) {
        clean[key] = value;
      } else if (value is String) {
        if (value.length <= 80) {
          clean[key] = value;
        }
      } else if (value is List) {
        clean[key] = value.length;
      } else if (value is Map) {
        clean[key] = value.length;
      } else {
        clean[key] = value.runtimeType.toString();
      }
    });

    return clean;
  }

  /// Giải phóng HTTP Client nếu service tự tạo client.
  void dispose() {
    _disposed = true;
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }
}

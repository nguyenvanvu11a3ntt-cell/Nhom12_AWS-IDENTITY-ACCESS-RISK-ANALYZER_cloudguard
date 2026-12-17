import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/cloudguard_role.dart';
import '../models/iam_inventory_models.dart';
import '../models/scan_history_models.dart';
import '../services/cloudwatch_telemetry_service.dart';
import '../services/scanner_api_service.dart';

class CloudGuardStore extends ChangeNotifier {
  final ScannerApiService scannerApi;
  final CloudWatchTelemetryService telemetryService;
  final CloudGuardRole role;
  final VoidCallback? onSessionExpired;
  final int _sessionGeneration;

  IamInventory? inventory;
  ScanRecord? latestScan;
  ScanRecord? scanDetail;

  final List<ScanRecord> history = <ScanRecord>[];

  bool isLoadingLatest = false;
  bool isLoadingInventory = false;
  bool isScanning = false;
  bool isLoadingHistory = false;
  bool isLoadingDetail = false;

  String? latestError;
  String? inventoryError;
  String? scanError;
  String? historyError;
  String? detailError;

  bool historyHasMore = false;
  String? _historyNextCursor;
  int historyCount = 0;
  bool _disposed = false;
  bool _sessionExpiryScheduled = false;
  int _detailRequest = 0;
  final Set<String> _viewedFindingIds = <String>{};

  CloudGuardStore({
    required this.scannerApi,
    required this.telemetryService,
    required this.role,
    this.onSessionExpired,
  }) : _sessionGeneration = telemetryService.sessionGeneration;

  bool get _active =>
      !_disposed && telemetryService.isCurrentSession(_sessionGeneration);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  String _errorMessage(Object error) {
    if (error is ScannerApiException) return error.message;
    return 'Đã xảy ra lỗi khi kết nối Backend AWS. Vui lòng thử lại.';
  }

  void _handleSessionError(Object error) {
    if (error is ScannerApiException &&
        error.requiresSignIn &&
        !_sessionExpiryScheduled) {
      _sessionExpiryScheduled = true;
      scheduleMicrotask(() {
        if (!_disposed) onSessionExpired?.call();
      });
    }
  }

  Future<void> loadLatest() async {
    if (!_active || !role.canViewResults || isLoadingLatest) return;
    isLoadingLatest = true;
    latestError = null;
    _notify();
    try {
      final result = await scannerApi.getLatestScan();
      if (_active) latestScan = result;
    } on Object catch (error) {
      if (!_active) return;
      latestError = _errorMessage(error);
      _handleSessionError(error);
    } finally {
      isLoadingLatest = false;
      _notify();
    }
  }

  Future<void> loadInventory() async {
    if (!_active) return;
    if (!role.canInventory) {
      inventoryError = 'Chỉ Admin được kiểm kê IAM trực tiếp.';
      _notify();
      return;
    }
    if (isLoadingInventory) return;
    isLoadingInventory = true;
    inventoryError = null;
    _notify();
    try {
      final result = await scannerApi.getInventory();
      if (_active) inventory = result;
    } on Object catch (error) {
      if (!_active) return;
      inventoryError = _errorMessage(error);
      _handleSessionError(error);
    } finally {
      isLoadingInventory = false;
      _notify();
    }
  }

  Future<ScanRecord?> runScan() async {
    if (!_active) return null;
    if (!role.canScan) {
      scanError = 'Chỉ Admin được bắt đầu lần quét mới.';
      _notify();
      return null;
    }
    if (isScanning) return null;

    isScanning = true;
    scanError = null;
    _notify();
    final stopwatch = Stopwatch()..start();
    unawaited(
      telemetryService.trackEvent(
        CloudGuardTelemetryEvent.scanStarted,
        metadata: <String, Object?>{'source': 'scanner_api'},
        sessionGeneration: _sessionGeneration,
      ),
    );

    try {
      final result = await scannerApi.startScan();
      if (!_active) return null;
      latestScan = result;

      if (result.storageSaved != true) {
        scanError = result.storageSaved == false
            ? 'Backend đã trả kết quả nhưng xác nhận chưa lưu lịch sử quét.'
            : 'Backend chưa xác nhận trạng thái lưu lịch sử quét.';
        unawaited(
          telemetryService.trackEvent(
            CloudGuardTelemetryEvent.scanFailed,
            sessionGeneration: _sessionGeneration,
            durationMs: stopwatch.elapsedMilliseconds,
            metadata: <String, Object?>{
              'errorType': 'HistoryStorageNotConfirmed',
              'scanId': result.scanId,
              'scanStatus': result.scanStatus,
            },
          ),
        );
        return result;
      }

      scanError = null;
      unawaited(
        telemetryService.trackEvent(
          CloudGuardTelemetryEvent.scanCompleted,
          sessionGeneration: _sessionGeneration,
          durationMs: stopwatch.elapsedMilliseconds,
          metadata: <String, Object?>{
            'scanId': result.scanId,
            'scanStatus': result.scanStatus,
            'securityScore': result.securityScore,
            'findingsCount': result.totalFindings,
            'storageSaved': result.storageSaved,
          },
        ),
      );
      return result;
    } on Object catch (error) {
      if (!_active) return null;
      scanError = _errorMessage(error);
      _handleSessionError(error);
      unawaited(
        telemetryService.trackEvent(
          CloudGuardTelemetryEvent.scanFailed,
          sessionGeneration: _sessionGeneration,
          durationMs: stopwatch.elapsedMilliseconds,
          metadata: <String, Object?>{
            'errorType': error is ScannerApiException ? error.code : 'Unknown',
            'httpStatus': error is ScannerApiException
                ? error.statusCode
                : null,
          },
        ),
      );
      return null;
    } finally {
      stopwatch.stop();
      isScanning = false;
      _notify();
    }
  }

  Future<void> loadHistory({bool loadMore = false}) async {
    if (!_active || !role.canViewResults || isLoadingHistory) return;
    if (loadMore && (!historyHasMore || _historyNextCursor == null)) return;

    isLoadingHistory = true;
    historyError = null;
    if (!loadMore) {
      history.clear();
      historyHasMore = false;
      _historyNextCursor = null;
      historyCount = 0;
    }
    _notify();

    try {
      final page = await scannerApi.getHistory(
        limit: 20,
        cursor: loadMore ? _historyNextCursor : null,
      );
      if (!_active) return;
      if (loadMore) {
        final existingKeys = history.map(_recordKey).toSet();
        history.addAll(
          page.items.where((item) => !existingKeys.contains(_recordKey(item))),
        );
      } else {
        history.addAll(page.items);
      }
      historyCount = page.count;
      historyHasMore = page.hasMore;
      _historyNextCursor = page.nextCursor;
      if (page.hasMore && page.nextCursor == null) {
        historyError =
            'Backend báo còn dữ liệu nhưng không trả cursor phân trang.';
        historyHasMore = false;
      }
    } on Object catch (error) {
      if (!_active) return;
      historyError = _errorMessage(error);
      _handleSessionError(error);
    } finally {
      isLoadingHistory = false;
      _notify();
    }
  }

  String _recordKey(ScanRecord record) =>
      record.scanKey ?? record.scanId ?? record.formattedTime;

  Future<ScanRecord?> loadDetail(ScanRecord record) async {
    if (!_active || !role.canViewResults) return null;
    final request = ++_detailRequest;
    final scanKey = record.scanKey;
    if (scanKey == null || scanKey.isEmpty) {
      isLoadingDetail = false;
      detailError = 'Backend không cung cấp scan_key cho lần quét này.';
      scanDetail = null;
      _notify();
      return null;
    }
    isLoadingDetail = true;
    detailError = null;
    scanDetail = null;
    _notify();
    try {
      final result = await scannerApi.getScanDetail(scanKey: scanKey);
      if (!_active || request != _detailRequest) return null;
      scanDetail = result;
      return scanDetail;
    } on Object catch (error) {
      if (!_active || request != _detailRequest) return null;
      detailError = _errorMessage(error);
      _handleSessionError(error);
      return null;
    } finally {
      if (request == _detailRequest) {
        isLoadingDetail = false;
        _notify();
      }
    }
  }

  void recordFindingViewed(ScanFinding finding) {
    if (!_active || !role.canViewResults) return;
    if (!_viewedFindingIds.add(finding.id)) return;
    unawaited(
      telemetryService.trackEvent(
        CloudGuardTelemetryEvent.alertRead,
        sessionGeneration: _sessionGeneration,
        metadata: <String, Object?>{
          'ruleId': finding.ruleId,
          'severity': finding.severity,
        },
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    inventory = null;
    latestScan = null;
    scanDetail = null;
    history.clear();
    _viewedFindingIds.clear();
    super.dispose();
  }
}

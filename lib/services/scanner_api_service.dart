import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/iam_inventory_models.dart';
import '../models/scan_history_models.dart';
import 'cognito_auth_service.dart';

class ScannerApiException implements Exception {
  final String code;
  final String message;
  final int? statusCode;

  const ScannerApiException(this.code, this.message, {this.statusCode});

  bool get requiresSignIn => statusCode == 401 || code == 'SessionExpired';

  @override
  String toString() => message;
}

/// Client cho POST /scanner. Mọi dữ liệu nghiệp vụ đều đến từ Backend AWS.
class ScannerApiService {
  static const String endpointUrl =
      'https://j4edfrr4bf.execute-api.ap-southeast-2.amazonaws.com/scanner';

  final CognitoAuthService authService;
  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;
  final Uri _endpoint;

  ScannerApiService({
    required this.authService,
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
    String endpointUrl = ScannerApiService.endpointUrl,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _endpoint = Uri.parse(endpointUrl);

  Future<IamInventory> getInventory() async {
    final response = await _post(<String, Object?>{'action': 'inventory'});
    final data = response['data'];
    if (data is! Map || data['summary'] is! Map) {
      throw const ScannerApiException(
        'InvalidResponse',
        'Backend không trả cấu trúc kiểm kê IAM hợp lệ.',
      );
    }
    final inventoryData = Map<String, Object?>.from(data)
      ..['timestamp'] ??= response['timestamp']
      ..['source'] ??= response['source'];
    return IamInventory.fromJson(inventoryData);
  }

  Future<ScanRecord> startScan() async {
    final response = await _post(<String, Object?>{'action': 'scan'});
    final record = ScanRecord.fromScanResponse(response);
    final status = record.scanStatus?.toUpperCase();
    if (status != 'COMPLETED' && status != 'PARTIAL') {
      throw const ScannerApiException(
        'InvalidResponse',
        'Backend không trả trạng thái COMPLETED hoặc PARTIAL. Không thể xác nhận kết quả quét.',
      );
    }
    return record;
  }

  Future<ScanHistoryPage> getHistory({int limit = 20, String? cursor}) async {
    final body = <String, Object?>{
      'action': 'history',
      'limit': limit.clamp(1, 100),
    };
    if (cursor != null && cursor.trim().isNotEmpty) {
      body['cursor'] = cursor;
    }
    final response = await _post(body);
    final data = response['data'];
    if (data is! Map || data['items'] is! List) {
      throw const ScannerApiException(
        'InvalidResponse',
        'Backend không trả cấu trúc lịch sử quét hợp lệ.',
      );
    }
    return ScanHistoryPage.fromJson(response);
  }

  Future<ScanRecord?> getLatestScan() async {
    final response = await _post(<String, Object?>{'action': 'latest'});
    final value = response['data'];
    if (value == null) return null;
    if (value is! Map) {
      throw const ScannerApiException(
        'InvalidResponse',
        'Backend trả kết quả gần nhất không đúng định dạng.',
      );
    }
    return ScanRecord.fromJson(value);
  }

  Future<ScanRecord> getScanDetail({required String scanKey}) async {
    if (scanKey.trim().isEmpty) {
      throw const ScannerApiException(
        'InvalidScanKey',
        'Thiếu mã khóa của lần quét để tải chi tiết.',
      );
    }
    final response = await _post(<String, Object?>{
      'action': 'detail',
      'scan_key': scanKey,
    });
    final value = response['data'];
    if (value is! Map) {
      throw const ScannerApiException(
        'NotFound',
        'Backend không tìm thấy chi tiết lần quét này.',
        statusCode: 404,
      );
    }
    return ScanRecord.fromJson(value);
  }

  Future<Map<String, dynamic>> _post(Map<String, Object?> body) async {
    final generation = authService.sessionGeneration;
    final accessToken = await authService.getValidAccessToken();
    if (generation != authService.sessionGeneration ||
        accessToken == null ||
        accessToken.trim().isEmpty) {
      throw const ScannerApiException(
        'SessionExpired',
        'Phiên Cognito đã hết hạn. Vui lòng đăng nhập lại.',
        statusCode: 401,
      );
    }
    if (CognitoAuthService.tokenUseFromJwt(accessToken) != 'access') {
      throw const ScannerApiException(
        'InvalidTokenType',
        'Ứng dụng chỉ gửi Cognito Access Token đến Scanner API.',
        statusCode: 401,
      );
    }

    late final http.Response response;
    try {
      response = await _client
          .post(
            _endpoint,
            headers: <String, String>{
              'Authorization': 'Bearer $accessToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const ScannerApiException(
        'Timeout',
        'Scanner API phản hồi quá lâu. Hãy kiểm tra mạng và thử lại.',
      );
    } on SocketException {
      throw const ScannerApiException(
        'NetworkError',
        'Không kết nối được Scanner API. Hãy kiểm tra Internet.',
      );
    } on http.ClientException {
      throw const ScannerApiException(
        'NetworkError',
        'Không kết nối được Scanner API. Hãy kiểm tra Internet.',
      );
    }

    if (generation != authService.sessionGeneration) {
      throw const ScannerApiException(
        'SessionExpired',
        'Phiên đăng nhập đã thay đổi. Vui lòng tải lại dữ liệu.',
        statusCode: 401,
      );
    }
    final decoded = _decodeResponse(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionForStatus(response.statusCode, decoded);
    }
    if (decoded == null) {
      throw const ScannerApiException(
        'InvalidResponse',
        'Scanner API trả dữ liệu không đúng định dạng JSON.',
      );
    }
    if (decoded['success'] != true) {
      throw ScannerApiException(
        decoded['code']?.toString() ?? 'InvalidResponse',
        'Backend không xác nhận yêu cầu Scanner thành công. Dữ liệu chưa được cập nhật.',
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  Map<String, dynamic>? _decodeResponse(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      return decoded.map((key, value) => MapEntry(key.toString(), value));
    } on FormatException {
      return null;
    }
  }

  ScannerApiException _exceptionForStatus(
    int statusCode,
    Map<String, dynamic>? body,
  ) {
    final code = body?['code']?.toString() ?? 'Http$statusCode';
    final message = switch (statusCode) {
      400 => 'Yêu cầu Scanner API không hợp lệ. Hãy thử tải lại dữ liệu.',
      401 => 'Phiên Cognito không còn hợp lệ. Vui lòng đăng nhập lại.',
      403 =>
        'Tài khoản Cognito hiện tại không có quyền thực hiện thao tác này.',
      404 => 'Backend không tìm thấy dữ liệu được yêu cầu.',
      405 => 'Backend không hỗ trợ phương thức yêu cầu này.',
      429 => 'Backend đang nhận quá nhiều yêu cầu. Hãy chờ rồi thử lại.',
      >= 500 => 'Scanner Backend đang gặp sự cố. Dữ liệu chưa được cập nhật.',
      _ => 'Scanner API từ chối yêu cầu (HTTP $statusCode).',
    };
    return ScannerApiException(code, message, statusCode: statusCode);
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'cognito_auth_service.dart';

class CognitoRegistrationException implements Exception {
  final String code;
  final String message;

  const CognitoRegistrationException(this.code, this.message);

  @override
  String toString() => message;
}

/// Uses Cognito's public registration APIs. Never put AWS credentials or an
/// app-client secret in a mobile application.
class CognitoRegistrationService {
  final http.Client _client;
  final bool _ownsClient;

  CognitoRegistrationService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  Uri get _endpoint {
    final region = CognitoAuthService.region;
    return Uri.https('cognito-idp.$region.amazonaws.com', '/');
  }

  /// Returns true if the pool confirms users automatically.
  Future<bool> signUp({
    required String username,
    required String email,
    required String password,
  }) async {
    final result = await _invoke('SignUp', <String, Object?>{
      'ClientId': CognitoAuthService.clientId,
      'Username': username.trim(),
      'Password': password,
      'UserAttributes': <Map<String, String>>[
        <String, String>{'Name': 'email', 'Value': email.trim()},
      ],
    });
    return result['UserConfirmed'] == true;
  }

  Future<Map<String, dynamic>> authenticate({
    required String username,
    required String password,
  }) {
    return _invoke('InitiateAuth', <String, Object?>{
      'AuthFlow': 'USER_PASSWORD_AUTH',
      'ClientId': CognitoAuthService.clientId,
      'AuthParameters': <String, String>{
        'USERNAME': username.trim(),
        'PASSWORD': password,
      },
    });
  }

  Future<Map<String, dynamic>> refreshTokens({required String refreshToken}) {
    return _invoke('InitiateAuth', <String, Object?>{
      'AuthFlow': 'REFRESH_TOKEN_AUTH',
      'ClientId': CognitoAuthService.clientId,
      'AuthParameters': <String, String>{'REFRESH_TOKEN': refreshToken},
    });
  }

  Future<void> confirmSignUp({
    required String username,
    required String confirmationCode,
  }) async {
    await _invoke('ConfirmSignUp', <String, Object?>{
      'ClientId': CognitoAuthService.clientId,
      'Username': username.trim(),
      'ConfirmationCode': confirmationCode.trim(),
    });
  }

  Future<void> resendConfirmationCode({required String username}) async {
    await _invoke('ResendConfirmationCode', <String, Object?>{
      'ClientId': CognitoAuthService.clientId,
      'Username': username.trim(),
    });
  }

  Future<Map<String, dynamic>> _invoke(
    String operation,
    Map<String, Object?> payload,
  ) async {
    late final http.Response response;
    try {
      response = await _client
          .post(
            _endpoint,
            headers: <String, String>{
              'Content-Type': 'application/x-amz-json-1.1',
              'X-Amz-Target': 'AWSCognitoIdentityProviderService.$operation',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const CognitoRegistrationException(
        'NetworkTimeout',
        'Kết nối Cognito quá lâu. Kiểm tra mạng rồi thử lại.',
      );
    } on http.ClientException {
      throw const CognitoRegistrationException(
        'NetworkError',
        'Không kết nối được Cognito. Kiểm tra mạng rồi thử lại.',
      );
    }

    Map<String, dynamic> body = <String, dynamic>{};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      } on FormatException {
        // Use the safe status-based error below if Cognito's reply is malformed.
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final rawType = body['__type']?.toString() ?? 'CognitoError';
      final code = rawType.split('#').last.split('.').last;
      throw CognitoRegistrationException(
        code,
        _messageFor(
          code,
          operation: operation,
          serviceMessage: body['message']?.toString(),
        ),
      );
    }
    return body;
  }

  String _messageFor(
    String code, {
    required String operation,
    String? serviceMessage,
  }) {
    final detail = serviceMessage?.toUpperCase() ?? '';
    if (operation == 'SignUp' &&
        code == 'UserLambdaValidationException' &&
        detail.contains('EMAIL_ALREADY_REGISTERED')) {
      return 'Email này đã được đăng ký hoặc đang chờ xác nhận. Hãy dùng tài khoản hiện có hoặc đăng ký bằng email khác.';
    }
    if (operation == 'InitiateAuth' && detail.contains('SECRET HASH')) {
      return 'App Client đang có client secret. Android cần dùng App Client public không có secret.';
    }
    if (operation == 'InitiateAuth' && code == 'InvalidParameterException') {
      if (detail.contains('USER_PASSWORD_AUTH')) {
        return 'App Client Cognito chưa bật ALLOW_USER_PASSWORD_AUTH. Hãy bật luồng này trong Authentication flows.';
      }
      if (detail.contains('REFRESH_TOKEN_AUTH')) {
        return 'App Client Cognito chưa bật ALLOW_REFRESH_TOKEN_AUTH.';
      }
    }

    return switch (code) {
      'UsernameExistsException' => 'Tên đăng nhập hoặc email đã được sử dụng. Hãy đăng nhập hoặc kiểm tra tài khoản hiện có.',
      'InvalidPasswordException' =>
        'Mật khẩu chưa đáp ứng chính sách bảo mật của Cognito.',
      'InvalidParameterException' =>
        'Thông tin đăng ký chưa hợp lệ. Kiểm tra tên đăng nhập và email.',
      'UserNotConfirmedException' =>
        'Tài khoản chưa xác nhận email. Hãy hoàn tất xác nhận rồi đăng nhập.',
      'UserNotFoundException' || 'NotAuthorizedException'
          when operation == 'InitiateAuth' =>
        'Tên đăng nhập/email hoặc mật khẩu không đúng.',
      'PasswordResetRequiredException' =>
        'Tài khoản cần đặt lại mật khẩu trước khi đăng nhập.',
      'CodeMismatchException' => 'Mã xác nhận không đúng. Hãy kiểm tra email.',
      'ExpiredCodeException' => 'Mã xác nhận đã hết hạn. Bấm “Gửi lại mã” rồi nhập mã mới nhất trong email.',
      'AliasExistsException' => 'Email này đã được liên kết với một tài khoản Cognito khác. Hãy đăng nhập hoặc khôi phục tài khoản đó; nếu muốn tạo tài khoản mới, hãy dùng email khác.',
      'CodeDeliveryFailureException' =>
        'Cognito chưa gửi được email. Kiểm tra cấu hình email của User Pool.',
      'LimitExceededException' || 'TooManyRequestsException' =>
        'Bạn đã thử quá nhiều lần. Chờ một chút rồi thử lại.',
      'NotAuthorizedException' =>
        'Tài khoản có thể đã được xác nhận. Hãy quay lại đăng nhập.',
      _ => 'Cognito từ chối yêu cầu ($code). Kiểm tra cấu hình User Pool.',
    };
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

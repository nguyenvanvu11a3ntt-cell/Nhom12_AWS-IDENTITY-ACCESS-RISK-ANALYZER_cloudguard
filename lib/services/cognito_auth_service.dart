import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'cognito_registration_service.dart';

/// Phiên Cognito được giữ trong bộ nhớ của ứng dụng.
class CognitoSession {
  final String? accessToken;
  final String? idToken;
  final String? refreshToken;
  final DateTime? accessTokenExpirationTime;

  const CognitoSession({
    this.accessToken,
    this.idToken,
    this.refreshToken,
    this.accessTokenExpirationTime,
  });

  bool get hasAccessToken =>
      accessToken != null && accessToken!.trim().isNotEmpty;

  Map<String, dynamic> get accessTokenClaims => decodeJwtClaims(accessToken);

  String? get accessTokenUse =>
      accessTokenClaims['token_use']?.toString().toLowerCase();

  List<String> get accessTokenGroups {
    final value = accessTokenClaims['cognito:groups'];
    if (value is! List) return const <String>[];
    return value
        .whereType<String>()
        .map((group) => group.trim())
        .where((group) => group.isNotEmpty)
        .toList(growable: false);
  }

  bool get isNearExpiration {
    final expiration = accessTokenExpirationTime;
    if (expiration == null) return false;
    return DateTime.now().isAfter(
      expiration.subtract(const Duration(seconds: 60)),
    );
  }
}

/// Giải mã claim JWT để điều chỉnh giao diện; backend vẫn là nơi xác thực.
Map<String, dynamic> decodeJwtClaims(String? token) {
  if (token == null || token.trim().isEmpty) return <String, dynamic>{};
  final parts = token.split('.');
  if (parts.length != 3) return <String, dynamic>{};
  try {
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final decoded = jsonDecode(payload);
    if (decoded is! Map) return <String, dynamic>{};
    return decoded.map((key, value) => MapEntry(key.toString(), value));
  } on FormatException {
    return <String, dynamic>{};
  } on ArgumentError {
    return <String, dynamic>{};
  }
}

/// Xác thực trực tiếp với Cognito User Pools API để giữ toàn bộ giao diện
/// đăng nhập trên thiết bị di động, không mở Hosted UI trong trình duyệt.
class CognitoAuthService {
  static const String userPoolId = 'ap-southeast-2_1679Ww1F6';
  static const String clientId = 'pi9ec7d6kbs05ec352gr4ihig';
  static const String region = 'ap-southeast-2';

  static String? tokenUseFromJwt(String token) =>
      decodeJwtClaims(token)['token_use']?.toString().toLowerCase();

  final CognitoRegistrationService _userPoolService;
  final bool _ownsUserPoolService;
  CognitoSession _session = const CognitoSession();
  int _sessionGeneration = 0;
  Future<String?>? _refreshFuture;

  CognitoAuthService({CognitoRegistrationService? userPoolService})
    : _userPoolService = userPoolService ?? CognitoRegistrationService(),
      _ownsUserPoolService = userPoolService == null;

  CognitoSession get currentSession => _session;
  int get sessionGeneration => _sessionGeneration;

  Future<CognitoSession> signIn({
    required String username,
    required String password,
  }) async {
    final generation = ++_sessionGeneration;
    _session = const CognitoSession();
    _refreshFuture = null;
    final response = await _userPoolService.authenticate(
      username: username,
      password: password,
    );
    if (generation != _sessionGeneration) {
      throw const CognitoRegistrationException(
        'SessionChanged',
        'Phiên đăng nhập đã thay đổi. Vui lòng thử lại.',
      );
    }

    final challenge = response['ChallengeName']?.toString();
    if (challenge != null && challenge.isNotEmpty) {
      _session = const CognitoSession();
      throw CognitoRegistrationException(
        challenge,
        _messageForChallenge(challenge),
      );
    }

    final rawResult = response['AuthenticationResult'];
    if (rawResult is! Map) {
      _session = const CognitoSession();
      throw const CognitoRegistrationException(
        'MissingAuthenticationResult',
        'Cognito chưa trả về phiên đăng nhập. Hãy thử lại.',
      );
    }

    final result = Map<String, dynamic>.from(rawResult);
    final expiresIn = (result['ExpiresIn'] as num?)?.toInt() ?? 3600;
    _session = CognitoSession(
      accessToken: result['AccessToken']?.toString(),
      idToken: result['IdToken']?.toString(),
      refreshToken: result['RefreshToken']?.toString(),
      accessTokenExpirationTime: DateTime.now().add(
        Duration(seconds: expiresIn),
      ),
    );

    if (!_session.hasAccessToken) {
      _session = const CognitoSession();
      throw const CognitoRegistrationException(
        'MissingAccessToken',
        'Cognito không trả về Access Token. Hãy thử lại.',
      );
    }
    return _session;
  }

  String _messageForChallenge(String challenge) {
    return switch (challenge) {
      'NEW_PASSWORD_REQUIRED' => 'Tài khoản yêu cầu đổi mật khẩu lần đầu; luồng này chưa được bật trong app.',
      'SMS_MFA' || 'SOFTWARE_TOKEN_MFA' || 'EMAIL_OTP' => 'Tài khoản yêu cầu mã MFA. Hãy cấu hình phương thức MFA trong ứng dụng.',
      'MFA_SETUP' || 'SELECT_MFA_TYPE' =>
        'Tài khoản yêu cầu thiết lập MFA trước khi đăng nhập.',
      _ => 'Cognito yêu cầu bước xác thực bổ sung ($challenge).',
    };
  }

  /// Lấy Access Token còn hạn; tự làm mới bằng refresh token khi gần hết hạn.
  Future<String?> getValidAccessToken() async {
    if (!_session.hasAccessToken) return null;
    if (!_session.isNearExpiration) return _session.accessToken;

    final pending = _refreshFuture;
    if (pending != null) return pending;
    final generation = _sessionGeneration;
    late final Future<String?> refresh;
    refresh = _refreshAccessToken(generation).whenComplete(() {
      if (identical(_refreshFuture, refresh)) _refreshFuture = null;
    });
    _refreshFuture = refresh;
    return refresh;
  }

  Future<String?> _refreshAccessToken(int generation) async {
    final refreshToken = _session.refreshToken;
    if (refreshToken == null || refreshToken.trim().isEmpty) {
      _session = const CognitoSession();
      return null;
    }

    try {
      final response = await _userPoolService.refreshTokens(
        refreshToken: refreshToken,
      );
      if (generation != _sessionGeneration) return null;
      final rawResult = response['AuthenticationResult'];
      if (rawResult is! Map) {
        _session = const CognitoSession();
        return null;
      }

      final result = Map<String, dynamic>.from(rawResult);
      final accessToken = result['AccessToken']?.toString();
      if (accessToken == null || accessToken.isEmpty) {
        _session = const CognitoSession();
        return null;
      }

      final expiresIn = (result['ExpiresIn'] as num?)?.toInt() ?? 3600;
      _session = CognitoSession(
        accessToken: accessToken,
        idToken: result['IdToken']?.toString() ?? _session.idToken,
        refreshToken: result['RefreshToken']?.toString() ?? refreshToken,
        accessTokenExpirationTime: DateTime.now().add(
          Duration(seconds: expiresIn),
        ),
      );
      return _session.accessToken;
    } catch (error) {
      if (generation != _sessionGeneration) return null;
      // Không ghi token, mật khẩu, username hoặc email vào log.
      debugPrint('Cognito token refresh failed: ${error.runtimeType}');
      _session = const CognitoSession();
      return null;
    }
  }

  Future<void> signOut() async {
    _sessionGeneration++;
    _refreshFuture = null;
    _session = const CognitoSession();
  }

  void dispose() {
    _sessionGeneration++;
    _session = const CognitoSession();
    if (_ownsUserPoolService) _userPoolService.dispose();
  }
}

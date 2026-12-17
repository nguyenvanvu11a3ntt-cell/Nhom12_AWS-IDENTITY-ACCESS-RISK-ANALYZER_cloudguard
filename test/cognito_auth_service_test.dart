import 'dart:convert';

import 'package:cloudguard/services/cognito_auth_service.dart';
import 'package:cloudguard/services/cognito_registration_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'Cognito sign-in, refresh and sign-out preserve in-memory session flow',
    () async {
      final oldAccessToken = _jwt('access', 'old');
      final refreshedAccessToken = _jwt('access', 'new');
      var authCalls = 0;
      final client = MockClient((request) async {
        expect(request.headers['x-amz-target'], contains('InitiateAuth'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        authCalls++;
        if (body['AuthFlow'] == 'USER_PASSWORD_AUTH') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'AuthenticationResult': <String, Object?>{
                'AccessToken': oldAccessToken,
                'IdToken': _jwt('id', 'old'),
                'RefreshToken': 'test-refresh-token',
                'ExpiresIn': 0,
              },
            }),
            200,
          );
        }

        expect(body['AuthFlow'], 'REFRESH_TOKEN_AUTH');
        expect(
          (body['AuthParameters'] as Map<String, dynamic>)['REFRESH_TOKEN'],
          'test-refresh-token',
        );
        return http.Response(
          jsonEncode(<String, Object?>{
            'AuthenticationResult': <String, Object?>{
              'AccessToken': refreshedAccessToken,
              'ExpiresIn': 3600,
            },
          }),
          200,
        );
      });
      final userPool = CognitoRegistrationService(client: client);
      final auth = CognitoAuthService(userPoolService: userPool);

      final session = await auth.signIn(
        username: 'test-user',
        password: 'unused-test-password',
      );
      expect(session.accessToken, oldAccessToken);
      expect(session.accessTokenUse, 'access');

      final currentToken = await auth.getValidAccessToken();
      expect(currentToken, refreshedAccessToken);
      expect(auth.currentSession.accessToken, refreshedAccessToken);
      expect(authCalls, 2);

      await auth.signOut();
      expect(auth.currentSession.hasAccessToken, isFalse);

      auth.dispose();
      userPool.dispose();
    },
  );
}

String _jwt(String tokenUse, String subject) {
  final payload = base64Url
      .encode(
        utf8.encode(
          jsonEncode(<String, Object?>{
            'token_use': tokenUse,
            'sub': subject,
            'cognito:groups': <String>['CloudGuard-Admins'],
          }),
        ),
      )
      .replaceAll('=', '');
  return 'header.$payload.signature';
}

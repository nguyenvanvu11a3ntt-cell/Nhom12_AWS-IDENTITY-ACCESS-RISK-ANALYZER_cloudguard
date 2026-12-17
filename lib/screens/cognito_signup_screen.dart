import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/cognito_registration_service.dart';

class CognitoSignUpScreen extends StatefulWidget {
  const CognitoSignUpScreen({super.key});

  @override
  State<CognitoSignUpScreen> createState() => _CognitoSignUpScreenState();
}

class _CognitoSignUpScreenState extends State<CognitoSignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordConfirmController = TextEditingController();
  final _codeController = TextEditingController();
  final _codeFocusNode = FocusNode();
  late final CognitoRegistrationService _registrationService;

  bool _awaitingCode = false;
  bool _confirmed = false;
  bool _emailAliasConflict = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _errorMessage;
  String? _noticeMessage;

  @override
  void initState() {
    super.initState();
    _registrationService = CognitoRegistrationService();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _passwordConfirmController.dispose();
    _codeController.dispose();
    _codeFocusNode.dispose();
    _registrationService.dispose();
    super.dispose();
  }

  Future<void> _createAccount() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
      _noticeMessage = null;
    });

    var accountConfirmed = false;
    String? error;
    try {
      accountConfirmed = await _registrationService.signUp(
        username: _usernameController.text,
        email: _emailController.text,
        password: _passwordController.text,
      );
    } on CognitoRegistrationException catch (exception) {
      error = exception.message;
    } catch (_) {
      error = 'Không thể tạo tài khoản lúc này. Hãy thử lại sau.';
    }

    if (!mounted) return;
    setState(() {
      _busy = false;
      _errorMessage = error;
      if (error == null && !accountConfirmed) {
        _awaitingCode = true;
        _noticeMessage =
            'Cognito đã tạo tài khoản và gửi mã xác nhận đến email của bạn.';
      } else if (error == null) {
        _confirmed = true;
      }
    });
    if (error == null) {
      _passwordController.clear();
      _passwordConfirmController.clear();
      if (!accountConfirmed) _codeFocusNode.requestFocus();
    }
  }

  Future<void> _confirmAccount() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
      _noticeMessage = null;
    });

    String? error;
    var alreadyConfirmed = false;
    var emailAliasConflict = false;
    try {
      await _registrationService.confirmSignUp(
        username: _usernameController.text,
        confirmationCode: _codeController.text,
      );
    } on CognitoRegistrationException catch (exception) {
      if (exception.code == 'NotAuthorizedException') {
        alreadyConfirmed = true;
      } else {
        error = exception.message;
        emailAliasConflict = exception.code == 'AliasExistsException';
      }
    } catch (_) {
      error = 'Không thể xác nhận tài khoản lúc này. Hãy thử lại.';
    }

    if (!mounted) return;
    setState(() {
      _busy = false;
      _errorMessage = error;
      _emailAliasConflict = emailAliasConflict;
      _confirmed = error == null;
      _noticeMessage = alreadyConfirmed
          ? 'Amazon Cognito đã xác nhận tài khoản này. Bạn có thể đăng nhập.'
          : null;
    });
  }

  Future<void> _resendCode() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorMessage = null;
      _noticeMessage = null;
    });

    String? error;
    var alreadyConfirmed = false;
    try {
      await _registrationService.resendConfirmationCode(
        username: _usernameController.text,
      );
    } on CognitoRegistrationException catch (exception) {
      if (exception.code == 'NotAuthorizedException') {
        alreadyConfirmed = true;
      } else {
        error = exception.message;
      }
    } catch (_) {
      error = 'Không thể gửi lại mã lúc này. Hãy thử lại sau.';
    }

    if (!mounted) return;
    setState(() {
      _busy = false;
      _errorMessage = error;
      _confirmed = alreadyConfirmed;
      _noticeMessage = alreadyConfirmed
          ? 'Amazon Cognito đã xác nhận tài khoản này. Bạn có thể đăng nhập.'
          : (error == null
                ? 'Đã gửi mã xác nhận mới. Hãy dùng mã mới nhất trong email.'
                : null);
    });
    if (error == null && !alreadyConfirmed) {
      _codeController.clear();
      _codeFocusNode.requestFocus();
    }
  }

  void _returnToLogin() {
    if (mounted) Navigator.of(context).pop(true);
  }

  void _returnToExistingAccountLogin() {
    if (mounted) Navigator.of(context).pop(false);
  }

  String? _required(String? value, String field) {
    if (value == null || value.trim().isEmpty) return 'Vui lòng nhập $field.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _confirmed
              ? 'Tạo tài khoản thành công'
              : (_awaitingCode ? 'Xác nhận email' : 'Tạo tài khoản'),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_confirmed) ...[
                          const Icon(
                            Icons.check_circle_outline,
                            size: 54,
                            color: Color(0xFF059669),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Tài khoản đã tạo thành công',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF172554),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Email đã được xác nhận với Amazon Cognito. Bấm bên dưới để về màn hình đăng nhập.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF64748B),
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 22),
                          SizedBox(
                            height: 50,
                            child: FilledButton.icon(
                              onPressed: _returnToLogin,
                              icon: const Icon(Icons.login),
                              label: const Text('Về đăng nhập'),
                            ),
                          ),
                        ] else ...[
                          Icon(
                            _awaitingCode
                                ? Icons.mark_email_read_outlined
                                : Icons.person_add_alt_1,
                            size: 42,
                            color: const Color(0xFF2563EB),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _awaitingCode
                                ? 'Nhập mã xác nhận'
                                : 'Đăng ký CloudGuard',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF172554),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _awaitingCode
                                ? 'Sau khi xác nhận, ứng dụng sẽ báo thành công và đưa bạn về đăng nhập.'
                                : 'Đăng ký và xác nhận email ngay trong ứng dụng, không phải chờ ở trang trình duyệt.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF64748B),
                              height: 1.4,
                            ),
                          ),
                          if (_errorMessage != null) ...[
                            const SizedBox(height: 16),
                            _MessageBox(message: _errorMessage!, isError: true),
                          ],
                          if (_noticeMessage != null) ...[
                            const SizedBox(height: 16),
                            _MessageBox(message: _noticeMessage!),
                          ],
                          const SizedBox(height: 18),
                          if (!_awaitingCode) ...[
                            TextFormField(
                              controller: _usernameController,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              decoration: const InputDecoration(
                                labelText: 'Tên đăng nhập',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) =>
                                  _required(value, 'tên đăng nhập'),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final required = _required(value, 'email');
                                if (required != null) return required;
                                if (!(value ?? '').trim().contains('@')) {
                                  return 'Email chưa đúng định dạng.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: !_showPassword,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: 'Mật khẩu',
                                helperText: 'Theo chính sách mật khẩu Cognito.',
                                border: const OutlineInputBorder(),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                    () => _showPassword = !_showPassword,
                                  ),
                                  icon: Icon(
                                    _showPassword
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                  ),
                                ),
                              ),
                              validator: (value) =>
                                  _required(value, 'mật khẩu'),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passwordConfirmController,
                              obscureText: true,
                              textInputAction: TextInputAction.done,
                              decoration: const InputDecoration(
                                labelText: 'Nhập lại mật khẩu',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final required = _required(value, 'mật khẩu');
                                if (required != null) return required;
                                if (value != _passwordController.text) {
                                  return 'Hai mật khẩu không khớp.';
                                }
                                return null;
                              },
                              onFieldSubmitted: (_) => _createAccount(),
                            ),
                          ] else if (_emailAliasConflict) ...[
                            const SizedBox(height: 18),
                            const Text(
                              'Mã xác nhận không thể chuyển email này sang tài khoản mới. Hãy dùng tài khoản đã có hoặc đăng ký bằng email khác.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFF64748B),
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 18),
                            SizedBox(
                              height: 50,
                              child: FilledButton.icon(
                                onPressed: _returnToExistingAccountLogin,
                                icon: const Icon(Icons.login),
                                label: const Text(
                                  'Về đăng nhập tài khoản có sẵn',
                                ),
                              ),
                            ),
                          ] else ...[
                            TextFormField(
                              controller: _codeController,
                              focusNode: _codeFocusNode,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(6),
                              ],
                              textInputAction: TextInputAction.done,
                              decoration: const InputDecoration(
                                labelText: 'Mã trong email',
                                border: OutlineInputBorder(),
                                counterText: '',
                              ),
                              maxLength: 6,
                              validator: (value) {
                                final required = _required(
                                  value,
                                  'mã xác nhận',
                                );
                                if (required != null) return required;
                                if (!RegExp(r'^\d{6}$')
                                    .hasMatch(value!.trim())) {
                                  return 'Mã xác nhận phải gồm 6 chữ số.';
                                }
                                return null;
                              },
                              onFieldSubmitted: (_) => _confirmAccount(),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                onPressed: _busy ? null : _resendCode,
                                child: const Text('Gửi lại mã'),
                              ),
                            ),
                          ],
                        ],
                        if (!_confirmed && !_emailAliasConflict) ...[
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 50,
                            child: FilledButton.icon(
                              onPressed: _busy
                                  ? null
                                  : (_awaitingCode
                                        ? _confirmAccount
                                        : _createAccount),
                              icon: _busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(
                                      _awaitingCode
                                          ? Icons.verified_outlined
                                          : Icons.person_add_alt_1,
                                    ),
                              label: Text(
                                _busy
                                    ? 'Đang xử lý…'
                                    : (_awaitingCode
                                          ? 'Xác nhận tài khoản'
                                          : 'Tạo tài khoản'),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageBox extends StatelessWidget {
  final String message;
  final bool isError;

  const _MessageBox({required this.message, this.isError = false});

  @override
  Widget build(BuildContext context) {
    final color = isError ? const Color(0xFFB91C1C) : const Color(0xFF047857);
    final background = isError
        ? const Color(0xFFFEF2F2)
        : const Color(0xFFECFDF5);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(message, style: TextStyle(color: color, fontSize: 13)),
    );
  }
}

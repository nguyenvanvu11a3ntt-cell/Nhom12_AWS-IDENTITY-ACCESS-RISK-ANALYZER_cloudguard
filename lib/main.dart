import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'models/cloudguard_role.dart';
import 'models/cloudguard_tab.dart';
import 'screens/alerts_page.dart';
import 'screens/analyzer_page.dart';
import 'screens/cognito_signup_screen.dart';
import 'screens/dashboard_page.dart';
import 'screens/scan_history_page.dart';
import 'screens/users_page.dart';
import 'services/cloudwatch_telemetry_service.dart';
import 'services/cognito_auth_service.dart';
import 'services/flutter_error_monitor.dart';
import 'services/scanner_api_service.dart';
import 'state/cloudguard_store.dart';
import 'theme/app_colors.dart';

void main() => runApp(const CloudGuardApp());

@visibleForTesting
bool shouldSendAppStartedTelemetryForGroups(Iterable<String> groups) =>
    cloudGuardRoleFromGroups(groups).canViewResults;

class CloudGuardApp extends StatefulWidget {
  const CloudGuardApp({super.key});

  @override
  State<CloudGuardApp> createState() => _CloudGuardAppState();
}

class _CloudGuardAppState extends State<CloudGuardApp> {
  late final CognitoAuthService _authService;
  late final CloudWatchTelemetryService _telemetryService;
  late final FlutterErrorMonitor _errorMonitor;
  FlutterExceptionHandler? _previousErrorHandler;
  late final FlutterExceptionHandler _errorHandler;
  bool _isAuthenticated = false;
  String? _loginNotice;

  @override
  void initState() {
    super.initState();
    _authService = CognitoAuthService();
    _telemetryService = CloudWatchTelemetryService(authService: _authService);
    _errorMonitor = FlutterErrorMonitor(_telemetryService);
    FlutterErrorMonitor.setActiveScreen('Đăng nhập');
    _previousErrorHandler = FlutterError.onError;
    _errorHandler = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      if (mounted) {
        final telemetryAuthorized =
            _isAuthenticated &&
            shouldSendAppStartedTelemetryForGroups(
              _authService.currentSession.accessTokenGroups,
            );
        _errorMonitor.handle(details, telemetryAuthorized: telemetryAuthorized);
      }
    };
    FlutterError.onError = _errorHandler;
  }

  @override
  void dispose() {
    if (identical(FlutterError.onError, _errorHandler)) {
      FlutterError.onError = _previousErrorHandler;
    }
    _errorMonitor.reset();
    _telemetryService.dispose();
    _authService.dispose();
    super.dispose();
  }

  void _handleAuthenticated() {
    _errorMonitor.reset();
    FlutterErrorMonitor.setActiveScreen('Tổng quan');
    setState(() {
      _isAuthenticated = true;
      _loginNotice = null;
    });
    if (shouldSendAppStartedTelemetryForGroups(
      _authService.currentSession.accessTokenGroups,
    )) {
      unawaited(
        _telemetryService.trackEvent(
          CloudGuardTelemetryEvent.appStarted,
          metadata: <String, Object?>{
            'authProvider': 'cognito',
            'region': CognitoAuthService.region,
          },
        ),
      );
    }
  }

  void _handleSignedOut() {
    _errorMonitor.reset();
    FlutterErrorMonitor.setActiveScreen('Đăng nhập');
    setState(() {
      _isAuthenticated = false;
      _loginNotice = null;
    });
  }

  void _handleSessionExpired() {
    _errorMonitor.reset();
    FlutterErrorMonitor.setActiveScreen('Đăng nhập');
    unawaited(_authService.signOut());
    if (!mounted) return;
    setState(() {
      _isAuthenticated = false;
      _loginNotice = 'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'CloudGuard',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: blue),
        scaffoldBackgroundColor: const Color(0xFFF5F7FB),
        fontFamily: 'Roboto',
      ),
      home: _isAuthenticated
          ? MainScreen(
              authService: _authService,
              telemetryService: _telemetryService,
              onSignOut: _handleSignedOut,
              onSessionExpired: _handleSessionExpired,
            )
          : CognitoLoginScreen(
              authService: _authService,
              onAuthenticated: _handleAuthenticated,
              initialMessage: _loginNotice,
            ),
    );
  }
}

class CognitoLoginScreen extends StatefulWidget {
  final CognitoAuthService authService;
  final VoidCallback onAuthenticated;
  final String? initialMessage;

  const CognitoLoginScreen({
    super.key,
    required this.authService,
    required this.onAuthenticated,
    this.initialMessage,
  });

  @override
  State<CognitoLoginScreen> createState() => _CognitoLoginScreenState();
}

class _CognitoLoginScreenState extends State<CognitoLoginScreen> {
  final _loginFormKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSigningIn = false;
  bool _showPassword = false;
  String? _errorMessage;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _successMessage = widget.initialMessage;
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _openSignUp() async {
    if (_isSigningIn) return;
    FlutterErrorMonitor.setActiveScreen('Đăng ký');
    bool? accountCreated;
    try {
      accountCreated = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(builder: (_) => const CognitoSignUpScreen()),
      );
    } finally {
      if (mounted) FlutterErrorMonitor.setActiveScreen('Đăng nhập');
    }
    if (!mounted || accountCreated != true) return;
    setState(() {
      _successMessage =
          'Tài khoản đã xác nhận thành công. Hãy đăng nhập bằng AWS Cognito.';
      _errorMessage = null;
    });
  }

  Future<void> _startSignIn() async {
    if (_isSigningIn || !(_loginFormKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _isSigningIn = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final session = await widget.authService.signIn(
        username: _usernameController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      if (!session.hasAccessToken || session.accessTokenUse != 'access') {
        setState(() {
          _isSigningIn = false;
          _errorMessage =
              'Cognito chưa trả về Access Token hợp lệ. Vui lòng thử lại.';
        });
        return;
      }
      setState(() => _isSigningIn = false);
      _passwordController.clear();
      widget.onAuthenticated();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _isSigningIn = false;
        _errorMessage = 'Đăng nhập Cognito thất bại: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxWidth: 440),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE9EEF5)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.verified_user_outlined,
                          color: blue,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'CloudGuard',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: navy,
                              ),
                            ),
                            Text(
                              'AWS Cognito Authentication',
                              style: TextStyle(
                                fontSize: 12,
                                color: muted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Đăng nhập an toàn với Amazon Cognito ngay trên ứng dụng Android.',
                    style: TextStyle(color: muted, fontSize: 13, height: 1.45),
                  ),
                  const SizedBox(height: 18),
                  Form(
                    key: _loginFormKey,
                    child: AutofillGroup(
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _usernameController,
                            enabled: !_isSigningIn,
                            autofillHints: const [AutofillHints.username],
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Tên đăng nhập hoặc email',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? 'Vui lòng nhập tên đăng nhập hoặc email.'
                                : null,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _passwordController,
                            enabled: !_isSigningIn,
                            autofillHints: const [AutofillHints.password],
                            obscureText: !_showPassword,
                            autocorrect: false,
                            textInputAction: TextInputAction.done,
                            decoration: InputDecoration(
                              labelText: 'Mật khẩu',
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.lock_outline),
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
                            validator: (value) => value == null || value.isEmpty
                                ? 'Vui lòng nhập mật khẩu.'
                                : null,
                            onFieldSubmitted: (_) => _startSignIn(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Thông tin cấu hình AWS',
                          style: TextStyle(
                            color: navy,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Region: ${CognitoAuthService.region}',
                          style: TextStyle(color: muted, fontSize: 11),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'User Pool: ${CognitoAuthService.userPoolId}',
                          style: TextStyle(color: muted, fontSize: 11),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'App Client: ${CognitoAuthService.clientId}',
                          style: TextStyle(color: muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 14),
                    _MessageBox(message: _errorMessage!, isError: true),
                  ],
                  if (_successMessage != null) ...[
                    const SizedBox(height: 14),
                    _MessageBox(message: _successMessage!),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: _isSigningIn ? null : _startSignIn,
                      icon: _isSigningIn
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.login),
                      label: Text(
                        _isSigningIn ? 'Đang xác thực với AWS...' : 'Đăng nhập',
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'Tài khoản mới? Hãy đăng ký bằng nút bên dưới để xác nhận ngay trong ứng dụng.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                    ),
                  ),
                  Center(
                    child: TextButton.icon(
                      onPressed: _isSigningIn ? null : _openSignUp,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Tạo tài khoản mới'),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Center(
                    child: Text(
                      'Dashboard và kết quả phân tích được tải từ Scanner Backend AWS sau khi đăng nhập.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MainScreen extends StatefulWidget {
  final CognitoAuthService authService;
  final CloudWatchTelemetryService telemetryService;
  final VoidCallback onSignOut;
  final VoidCallback onSessionExpired;

  const MainScreen({
    super.key,
    required this.authService,
    required this.telemetryService,
    required this.onSignOut,
    required this.onSessionExpired,
  });

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  late final ScannerApiService _scannerApi;
  late final CloudGuardStore _store;
  late final CloudGuardRole _role;
  CloudGuardTab _selectedTab = CloudGuardTab.dashboard;

  List<CloudGuardTab> get _tabs => <CloudGuardTab>[
    CloudGuardTab.dashboard,
    if (_role.canInventory) CloudGuardTab.inventory,
    CloudGuardTab.analyzer,
    CloudGuardTab.alerts,
    CloudGuardTab.history,
  ];

  @override
  void initState() {
    super.initState();
    _role = cloudGuardRoleFromGroups(
      widget.authService.currentSession.accessTokenGroups,
    );
    _scannerApi = ScannerApiService(authService: widget.authService);
    _store = CloudGuardStore(
      scannerApi: _scannerApi,
      telemetryService: widget.telemetryService,
      role: _role,
      onSessionExpired: widget.onSessionExpired,
    );
    if (_role.canViewResults) unawaited(_store.loadLatest());
  }

  @override
  void dispose() {
    _store.dispose();
    _scannerApi.dispose();
    super.dispose();
  }

  void _selectTab(CloudGuardTab tab) {
    FlutterErrorMonitor.setActiveScreen(tab.name);
    setState(() => _selectedTab = tab);
    switch (tab) {
      case CloudGuardTab.inventory:
        unawaited(_store.loadInventory());
        break;
      case CloudGuardTab.history:
        unawaited(_store.loadHistory());
        break;
      case CloudGuardTab.dashboard:
      case CloudGuardTab.analyzer:
      case CloudGuardTab.alerts:
        break;
    }
  }

  Future<void> _signOut() async {
    await widget.authService.signOut();
    if (mounted) widget.onSignOut();
  }

  @override
  Widget build(BuildContext context) {
    if (_role == CloudGuardRole.none) {
      return _NoScannerAccess(onSignOut: _signOut);
    }

    final pages = _tabs.map(_pageFor).toList(growable: false);
    final selectedIndex = _tabs
        .indexOf(_selectedTab)
        .clamp(0, _tabs.length - 1)
        .toInt();
    return Scaffold(
      body: IndexedStack(index: selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) => _selectTab(_tabs[index]),
        destinations: _tabs.map(_destinationFor).toList(growable: false),
      ),
    );
  }

  Widget _pageFor(CloudGuardTab tab) => switch (tab) {
    CloudGuardTab.dashboard => DashboardPage(
      store: _store,
      onNavigateTab: _selectTab,
      onSignOut: _signOut,
    ),
    CloudGuardTab.inventory => UsersPage(store: _store),
    CloudGuardTab.analyzer => AnalyzerPage(
      store: _store,
      onNavigateTab: _selectTab,
    ),
    CloudGuardTab.alerts => AlertsPage(store: _store),
    CloudGuardTab.history => ScanHistoryPage(store: _store),
  };

  NavigationDestination _destinationFor(CloudGuardTab tab) => switch (tab) {
    CloudGuardTab.dashboard => const NavigationDestination(
      icon: Icon(Icons.dashboard_outlined),
      selectedIcon: Icon(Icons.dashboard),
      label: 'Tổng quan',
    ),
    CloudGuardTab.inventory => const NavigationDestination(
      icon: Icon(Icons.people_outline),
      selectedIcon: Icon(Icons.people),
      label: 'IAM',
    ),
    CloudGuardTab.analyzer => const NavigationDestination(
      icon: Icon(Icons.policy_outlined),
      selectedIcon: Icon(Icons.policy),
      label: 'Phân tích',
    ),
    CloudGuardTab.alerts => const NavigationDestination(
      icon: Icon(Icons.warning_amber_outlined),
      selectedIcon: Icon(Icons.warning),
      label: 'Phát hiện',
    ),
    CloudGuardTab.history => const NavigationDestination(
      icon: Icon(Icons.history),
      selectedIcon: Icon(Icons.history),
      label: 'Lịch sử',
    ),
  };
}

class _NoScannerAccess extends StatelessWidget {
  final VoidCallback onSignOut;

  const _NoScannerAccess({required this.onSignOut});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('CloudGuard')),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 52, color: muted),
            const SizedBox(height: 15),
            const Text(
              'Tài khoản chưa được cấp quyền CloudGuard Scanner',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: navy,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tài khoản cần thuộc nhóm CloudGuard-Admins hoặc CloudGuard-Auditors. Backend AWS vẫn là nơi xác thực quyền truy cập.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, height: 1.4),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onSignOut,
              icon: const Icon(Icons.logout),
              label: const Text('Đăng xuất'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _MessageBox extends StatelessWidget {
  final String message;
  final bool isError;

  const _MessageBox({required this.message, this.isError = false});

  @override
  Widget build(BuildContext context) {
    final background = isError
        ? const Color(0xFFFEF2F2)
        : const Color(0xFFECFDF5);
    final border = isError ? const Color(0xFFFECACA) : const Color(0xFFA7F3D0);
    final foreground = isError
        ? const Color(0xFF991B1B)
        : const Color(0xFF047857);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Text(message, style: TextStyle(color: foreground, fontSize: 12)),
    );
  }
}

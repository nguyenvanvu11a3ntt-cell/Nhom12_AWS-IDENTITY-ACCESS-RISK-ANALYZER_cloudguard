import 'package:flutter/material.dart';
import '../models/risk_models.dart';

class CloudGuardStore extends ChangeNotifier {
  static const List<IamUser> _initialUsers = [
    IamUser(
      name: 'admin-vu',
      userId: 'AIDAX7EXAMPLE01',
      group: 'Administrators',
      mfaEnabled: false,
      lastActivity: 'Hôm nay, 09:15',
      accessLevel: 'Administrator',
    ),
    IamUser(
      name: 'nguyen.hoa',
      userId: 'AIDAX7EXAMPLE02',
      group: 'Developers',
      mfaEnabled: true,
      lastActivity: 'Hôm nay, 08:42',
      accessLevel: 'Developer',
    ),
    IamUser(
      name: 'tran.hoang',
      userId: 'AIDAX7EXAMPLE03',
      group: 'Developers',
      mfaEnabled: true,
      lastActivity: 'Hôm qua, 16:20',
      accessLevel: 'ReadOnly',
    ),
    IamUser(
      name: 'le.thien',
      userId: 'AIDAX7EXAMPLE04',
      group: 'Auditors',
      mfaEnabled: false,
      lastActivity: '3 ngày trước',
      accessLevel: 'ReadOnly',
    ),
    IamUser(
      name: 'service-backup',
      userId: 'AIDAX7EXAMPLE05',
      group: 'ServiceAccounts',
      mfaEnabled: true,
      lastActivity: '7 ngày trước',
      accessLevel: 'Administrator',
    ),
    IamUser(
      name: 'pham.linh',
      userId: 'AIDAX7EXAMPLE06',
      group: 'Support',
      mfaEnabled: true,
      lastActivity: 'Hôm nay, 10:05',
      accessLevel: 'Support',
    ),
    IamUser(
      name: 'test-account',
      userId: 'AIDAX7EXAMPLE07',
      group: 'Testing',
      mfaEnabled: false,
      lastActivity: 'Chưa đăng nhập',
      accessLevel: 'Developer',
    ),
  ];

  final List<IamUser> _users = List<IamUser>.from(_initialUsers);

  List<IamUser> get users => List.unmodifiable(_users);

  final Map<String, bool> _readState = {};
  final Map<String, bool> _resolvedState = {};
  final List<SecurityScanRecord> _scanHistory = [];
  bool _isScanning = false;

  bool get isScanning => _isScanning;
  List<SecurityScanRecord> get scanHistory => List.unmodifiable(_scanHistory);
  SecurityScanRecord? get latestScan =>
      _scanHistory.isEmpty ? null : _scanHistory.first;

  CloudGuardStore() {
    _recordScanSnapshot(isInitial: true);
  }

  void _recordScanSnapshot({bool isInitial = false}) {
    final prevScore =
    _scanHistory.isEmpty ? riskScore : _scanHistory.first.riskScore;
    final delta = isInitial ? 0 : (riskScore - prevScore);
    final record = SecurityScanRecord(
      id: 'SCAN-${DateTime.now().millisecondsSinceEpoch}',
      timestamp: DateTime.now(),
      riskScore: riskScore,
      riskLevel: riskLevel,
      totalUsers: totalUsers,
      findingsCount: findings.length,
      openAlertsCount: openAlertsCount,
      scoreDelta: delta,
    );
    _scanHistory.insert(0, record);
    if (_scanHistory.length > 15) {
      _scanHistory.removeRange(15, _scanHistory.length);
    }
  }

  Future<SecurityScanRecord> runSecurityInspection() async {
    if (_isScanning) {
      return _scanHistory.first;
    }
    _isScanning = true;
    notifyListeners();

    await Future<void>.delayed(const Duration(milliseconds: 550));

    _recordScanSnapshot(isInitial: false);
    _isScanning = false;
    notifyListeners();
    return _scanHistory.first;
  }

  void updateUserSecurity(
      String userId, {
        bool? mfaEnabled,
        String? accessLevel,
        String? lastActivity,
      }) {
    final index = _users.indexWhere((u) => u.userId == userId);
    if (index == -1) return;

    final current = _users[index];
    final nextMfa = mfaEnabled ?? current.mfaEnabled;
    final nextAccess = accessLevel ?? current.accessLevel;
    final nextActivity = lastActivity ?? current.lastActivity;

    _users[index] = current.copyWith(
      mfaEnabled: nextMfa,
      accessLevel: nextAccess,
      lastActivity: nextActivity,
    );

    if (nextMfa) {
      _resolvedState.remove('MFA-$userId');
      _readState.remove('MFA-$userId');
    }
    if (nextAccess != 'Administrator') {
      _resolvedState.remove('ADMIN-$userId');
      _readState.remove('ADMIN-$userId');
    }

    notifyListeners();
  }

  void resetDemoData() {
    _users
      ..clear()
      ..addAll(_initialUsers);
    _readState.clear();
    _resolvedState.clear();
    _scanHistory.clear();
    _recordScanSnapshot(isInitial: true);
    notifyListeners();
  }

  List<UserRiskAssessment> get assessments =>
      _users.map((u) => u.assessRisk()).toList();

  List<UserRiskAssessment> get rankedAssessments {
    final list = assessments;
    list.sort((a, b) {
      final scoreCmp = b.score.compareTo(a.score);
      if (scoreCmp != 0) return scoreCmp;
      return a.user.name.compareTo(b.user.name);
    });
    return list;
  }

  List<UserRiskAssessment> topRiskUsers({int limit = 4}) {
    return rankedAssessments.take(limit).toList();
  }

  UserRiskAssessment assessmentFor(IamUser user) => user.assessRisk();

  UserRiskAssessment? assessmentByUserId(String userId) {
    for (final user in _users) {
      if (user.userId == userId) return user.assessRisk();
    }
    return null;
  }

  int countUsersByLevel(String level) =>
      assessments.where((a) => a.level == level).length;

  int get totalUsers => _users.length;
  int get highRiskUsers => assessments.where((a) => a.score >= 40).length;
  int get secureUsers => totalUsers - highRiskUsers;

  int get safeAccountsCount => assessments.where((a) => a.score < 20).length;
  int get unsafeAccountsCount => totalUsers - safeAccountsCount;

  int get mfaEnabledUsers => _users.where((u) => u.mfaEnabled).length;
  int get mfaDisabledUsers => totalUsers - mfaEnabledUsers;

  int get riskScore {
    if (assessments.isEmpty) return 0;
    final sum = assessments.fold<int>(0, (acc, item) => acc + item.score);
    return (sum / assessments.length).round();
  }

  String get riskLevel => riskLevelForScore(riskScore);

  List<SecurityFinding> get findings {
    final result = <SecurityFinding>[];

    for (final user in _users) {
      final userAssessment = user.assessRisk();
      final level = userAssessment.level;
      final score = userAssessment.score;

      if (!user.mfaEnabled) {
        result.add(SecurityFinding(
          id: 'MFA-${user.userId}',
          userId: user.userId,
          title: 'MFA chưa được kích hoạt',
          target: user.name,
          description:
          'Tài khoản chưa bật xác thực đa yếu tố (+25 điểm rủi ro; Smart Risk Score tài khoản: $score/100 - $level).',
          severity: level,
          userRiskScore: score,
          recommendation:
          'Bật MFA cho tài khoản, ưu tiên tài khoản có quyền cao.',
          icon: Icons.phonelink_lock_outlined,
        ));
      }

      if (user.accessLevel == 'Administrator') {
        result.add(SecurityFinding(
          id: 'ADMIN-${user.userId}',
          userId: user.userId,
          title: 'Quyền Administrator cần rà soát',
          target: user.name,
          description:
          'Tài khoản đang có quyền quản trị (+30 điểm rủi ro; Smart Risk Score tài khoản: $score/100 - $level).',
          severity: level,
          userRiskScore: score,
          recommendation:
          'Chỉ cấp quyền quản trị khi thực sự cần thiết; áp dụng nguyên tắc Least Privilege.',
          icon: Icons.admin_panel_settings_outlined,
        ));
      }

      if (user.isNeverLoggedIn) {
        result.add(SecurityFinding(
          id: 'NEVER-LOGIN-${user.userId}',
          userId: user.userId,
          title: 'Tài khoản chưa từng đăng nhập',
          target: user.name,
          description:
          'Tài khoản chưa ghi nhận lần đăng nhập nào (+20 điểm rủi ro; Smart Risk Score tài khoản: $score/100 - $level).',
          severity: level,
          userRiskScore: score,
          recommendation:
          'Xác minh mục đích tạo tài khoản; khóa hoặc xóa tài khoản dư thừa.',
          icon: Icons.person_off_outlined,
        ));
      } else if (user.isInactive7Days) {
        result.add(SecurityFinding(
          id: 'INACTIVE-7D-${user.userId}',
          userId: user.userId,
          title: 'Không hoạt động từ 7 ngày',
          target: user.name,
          description:
          'Tài khoản không có hoạt động từ 7 ngày trở lên (+15 điểm rủi ro; lần cuối: ${user.lastActivity}).',
          severity: level,
          userRiskScore: score,
          recommendation:
          'Kiểm tra chủ sở hữu và nhu cầu sử dụng; vô hiệu hóa thông tin đăng nhập không còn cần thiết.',
          icon: Icons.schedule_outlined,
        ));
      } else if (user.isInactive3Days) {
        result.add(SecurityFinding(
          id: 'INACTIVE-3D-${user.userId}',
          userId: user.userId,
          title: 'Tài khoản ít hoạt động',
          target: user.name,
          description:
          'Tài khoản không có hoạt động gần đây (${user.lastActivity}). Cần theo dõi thêm để tránh tài khoản bỏ quên.',
          severity: level,
          userRiskScore: score,
          recommendation:
          'Theo dõi lịch sử truy cập và rà soát quyền định kỳ.',
          icon: Icons.hourglass_bottom_outlined,
        ));
      }
    }

    return result;
  }

  int get criticalFindings =>
      findings.where((f) => f.severity == 'CRITICAL').length;
  int get highFindings =>
      findings.where((f) => f.severity == 'HIGH').length;
  int get mediumFindings =>
      findings.where((f) => f.severity == 'MEDIUM').length;
  int get lowFindings =>
      findings.where((f) => f.severity == 'LOW').length;

  List<SecurityAlert> get alerts {
    final list = findings.map((finding) {
      return SecurityAlert(
        id: finding.id,
        finding: finding,
        isRead: _readState[finding.id] ?? false,
        isResolved: _resolvedState[finding.id] ?? false,
      );
    }).toList();

    int severityRank(String s) {
      switch (s) {
        case 'CRITICAL':
          return 0;
        case 'HIGH':
          return 1;
        case 'MEDIUM':
          return 2;
        default:
          return 3;
      }
    }

    list.sort((a, b) {
      final resCmp = (a.isResolved ? 1 : 0).compareTo(b.isResolved ? 1 : 0);
      if (resCmp != 0) return resCmp;
      final sevCmp = severityRank(a.severity).compareTo(severityRank(b.severity));
      if (sevCmp != 0) return sevCmp;
      return b.userRiskScore.compareTo(a.userRiskScore);
    });

    return list;
  }

  int countAlertsBySeverity(String severity) =>
      alerts.where((a) => a.severity == severity).length;

  int countUnresolvedBySeverity(String severity) =>
      alerts.where((a) => !a.isResolved && a.severity == severity).length;

  int get openAlertsCount => alerts.where((a) => !a.isResolved).length;

  int get unreadCount =>
      alerts.where((a) => !a.isRead && !a.isResolved).length;

  List<SecurityAlert> get recentAlerts {
    final list = alerts.where((a) => !a.isResolved).toList();
    return list.take(3).toList();
  }

  void markAlertRead(String id) {
    _readState[id] = true;
    notifyListeners();
  }

  void markAllAlertsRead() {
    for (final alert in alerts) {
      _readState[alert.id] = true;
    }
    notifyListeners();
  }

  void resolveAlert(String id) {
    _resolvedState[id] = true;
    _readState[id] = true;
    notifyListeners();
  }

  void resetAlert(String id) {
    _resolvedState[id] = false;
    _readState[id] = false;
    notifyListeners();
  }
}
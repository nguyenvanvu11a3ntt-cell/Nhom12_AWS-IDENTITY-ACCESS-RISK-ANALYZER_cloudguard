import 'package:flutter/material.dart';

void main() {
  runApp(const CloudGuardApp());
}

const Color navy = Color(0xFF172554);
const Color blue = Color(0xFF2563EB);
const Color muted = Color(0xFF64748B);
const Color red = Color(0xFFDC2626);
const Color amber = Color(0xFFD97706);
const Color green = Color(0xFF059669);
const Color purple = Color(0xFF7C3AED);

const List<String> kAccessLevels = [
  'Administrator',
  'Developer',
  'ReadOnly',
  'Support',
];

const List<String> kActivityPresets = [
  'Hôm nay, vừa cập nhật',
  'Hôm qua, 16:20',
  '3 ngày trước',
  '7 ngày trước',
  'Chưa đăng nhập',
];

class CloudGuardApp extends StatelessWidget {
  const CloudGuardApp({super.key});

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
      home: const MainScreen(),
    );
  }
}

// -----------------------------------------------------------------------------
// 1. MODELS - Dữ liệu IAM, Smart Risk Score, Risk Detail, Alerts & Scan History
// -----------------------------------------------------------------------------

class RiskFactor {
  final String label;
  final int points;
  final String detail;
  final String remediation;

  const RiskFactor({
    required this.label,
    required this.points,
    required this.detail,
    required this.remediation,
  });
}

class UserRiskAssessment {
  final IamUser user;
  final int score;
  final String level; // LOW, MEDIUM, HIGH, CRITICAL
  final List<RiskFactor> factors;

  const UserRiskAssessment({
    required this.user,
    required this.score,
    required this.level,
    required this.factors,
  });

  bool get isHighRisk => score >= 40;
  bool get isUnsafe => score >= 20;

  List<String> get recommendations {
    if (factors.isEmpty) {
      return const [
        'Tài khoản đang đáp ứng các tiêu chí bảo mật cơ bản. Tiếp tục rà soát quyền và lịch sử truy cập định kỳ.',
      ];
    }
    return factors.map((f) => f.remediation).toList();
  }
}

class IamUser {
  final String name;
  final String userId;
  final String group;
  final bool mfaEnabled;
  final String lastActivity;
  final String accessLevel;

  const IamUser({
    required this.name,
    required this.userId,
    required this.group,
    required this.mfaEnabled,
    required this.lastActivity,
    required this.accessLevel,
  });

  IamUser copyWith({
    String? name,
    String? userId,
    String? group,
    bool? mfaEnabled,
    String? lastActivity,
    String? accessLevel,
  }) {
    return IamUser(
      name: name ?? this.name,
      userId: userId ?? this.userId,
      group: group ?? this.group,
      mfaEnabled: mfaEnabled ?? this.mfaEnabled,
      lastActivity: lastActivity ?? this.lastActivity,
      accessLevel: accessLevel ?? this.accessLevel,
    );
  }

  bool get isHighRisk => !mfaEnabled || accessLevel == 'Administrator';

  bool get isNeverLoggedIn {
    final normalized = lastActivity.toLowerCase();
    return normalized.contains('chưa đăng nhập') ||
        normalized.contains('never');
  }

  bool get isInactive7Days {
    if (isNeverLoggedIn) return false;
    final normalized = lastActivity.toLowerCase();
    if (normalized.contains('hôm nay') || normalized.contains('hôm qua')) {
      return false;
    }
    if (normalized.contains('7 ngày') ||
        normalized.contains('1 tuần') ||
        normalized.contains('tuần')) {
      return true;
    }
    final dayMatch = RegExp(r'(\d+)\s*ngày').firstMatch(normalized);
    if (dayMatch != null) {
      final days = int.tryParse(dayMatch.group(1) ?? '') ?? 0;
      return days >= 7;
    }
    return false;
  }

  bool get isInactive3Days {
    if (isNeverLoggedIn || isInactive7Days) return false;
    final normalized = lastActivity.toLowerCase();
    if (normalized.contains('3 ngày')) return true;
    final dayMatch = RegExp(r'(\d+)\s*ngày').firstMatch(normalized);
    if (dayMatch != null) {
      final days = int.tryParse(dayMatch.group(1) ?? '') ?? 0;
      return days >= 3;
    }
    return false;
  }

  UserRiskAssessment assessRisk() {
    final factors = <RiskFactor>[];
    var total = 0;

    if (!mfaEnabled) {
      total += 25;
      factors.add(const RiskFactor(
        label: 'Chưa bật MFA',
        points: 25,
        detail: 'Tài khoản chưa kích hoạt xác thực đa yếu tố (+25 điểm).',
        remediation:
        'Bật MFA (ứng dụng authenticator hoặc khóa bảo mật phần cứng) cho tài khoản ngay.',
      ));
    }

    if (accessLevel == 'Administrator') {
      total += 30;
      factors.add(const RiskFactor(
        label: 'Có quyền Administrator',
        points: 30,
        detail: 'Tài khoản nắm giữ quyền quản trị cấp cao (+30 điểm).',
        remediation:
        'Thu hẹp quyền xuống mức tối thiểu cần thiết (Least Privilege), chỉ giữ Administrator cho tài khoản vận hành bắt buộc.',
      ));
    }

    if (isInactive7Days) {
      total += 15;
      factors.add(RiskFactor(
        label: 'Không hoạt động từ 7 ngày',
        points: 15,
        detail: 'Hoạt động gần nhất: $lastActivity (+15 điểm).',
        remediation:
        'Kiểm tra xem tài khoản còn được sử dụng hay không; tạm khóa hoặc thu hồi credential nếu không cần thiết.',
      ));
    }

    if (isNeverLoggedIn) {
      total += 20;
      factors.add(const RiskFactor(
        label: 'Chưa từng đăng nhập',
        points: 20,
        detail: 'Tài khoản chưa ghi nhận lần đăng nhập nào (+20 điểm).',
        remediation:
        'Xác minh mục đích tạo tài khoản; xóa hoặc vô hiệu hóa tài khoản chưa sử dụng để tránh tài khoản mồ côi.',
      ));
    }

    final clampedScore = total.clamp(0, 100);
    final level = riskLevelForScore(clampedScore);

    return UserRiskAssessment(
      user: this,
      score: clampedScore,
      level: level,
      factors: factors,
    );
  }
}

String riskLevelForScore(int score) {
  if (score >= 60) return 'CRITICAL';
  if (score >= 40) return 'HIGH';
  if (score >= 20) return 'MEDIUM';
  return 'LOW';
}

String riskLevelLabelVi(String level) {
  switch (level) {
    case 'CRITICAL':
      return 'Nghiêm trọng';
    case 'HIGH':
      return 'Cao';
    case 'MEDIUM':
      return 'Trung bình';
    default:
      return 'Thấp';
  }
}

class SecurityFinding {
  final String id;
  final String userId;
  final String title;
  final String target;
  final String description;
  final String severity; // CRITICAL, HIGH, MEDIUM, LOW
  final int userRiskScore;
  final String recommendation;
  final IconData icon;

  const SecurityFinding({
    required this.id,
    required this.userId,
    required this.title,
    required this.target,
    required this.description,
    required this.severity,
    required this.userRiskScore,
    required this.recommendation,
    required this.icon,
  });
}

class SecurityAlert {
  final String id;
  final SecurityFinding finding;
  bool isRead;
  bool isResolved;

  SecurityAlert({
    required this.id,
    required this.finding,
    this.isRead = false,
    this.isResolved = false,
  });

  String get title => finding.title;
  String get description => finding.description;
  String get severity => finding.severity;
  String get target => finding.target;
  String get userId => finding.userId;
  int get userRiskScore => finding.userRiskScore;
  String get recommendation => finding.recommendation;
}

class SecurityScanRecord {
  final String id;
  final DateTime timestamp;
  final int riskScore;
  final String riskLevel;
  final int totalUsers;
  final int findingsCount;
  final int openAlertsCount;
  final int scoreDelta; // + hoặc - điểm so với lần quét trước

  const SecurityScanRecord({
    required this.id,
    required this.timestamp,
    required this.riskScore,
    required this.riskLevel,
    required this.totalUsers,
    required this.findingsCount,
    required this.openAlertsCount,
    required this.scoreDelta,
  });

  String get formattedTime {
    final hh = timestamp.hour.toString().padLeft(2, '0');
    final mm = timestamp.minute.toString().padLeft(2, '0');
    final ss = timestamp.second.toString().padLeft(2, '0');
    final dd = timestamp.day.toString().padLeft(2, '0');
    final mo = timestamp.month.toString().padLeft(2, '0');
    return '$hh:$mm:$ss · $dd/$mo/${timestamp.year}';
  }
}

// -----------------------------------------------------------------------------
// 2. CENTRAL STORE - Nguồn dữ liệu dùng chung cho toàn bộ ứng dụng
// -----------------------------------------------------------------------------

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
    final prevScore = _scanHistory.isEmpty ? riskScore : _scanHistory.first.riskScore;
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

// -----------------------------------------------------------------------------
// RISK DETAIL SHEET - Trang/Sheet chi tiết rủi ro kết nối Smart Risk Score
// -----------------------------------------------------------------------------

void openRiskDetailSheet(
    BuildContext context, {
      required CloudGuardStore store,
      required String userId,
    }) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final assessment =
            store.assessmentByUserId(userId) ?? store.assessments.first;
        final currentUser = assessment.user;
        final levelColor = riskLevelColor(assessment.level);
        final activityValue = kActivityPresets.contains(currentUser.lastActivity)
            ? currentUser.lastActivity
            : 'Hôm nay, vừa cập nhật';

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            24 + MediaQuery.of(context).viewInsets.bottom,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.black12,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 25,
                        backgroundColor: levelColor.withValues(alpha: 0.12),
                        child: Text(
                          currentUser.name[0].toUpperCase(),
                          style: TextStyle(
                            color: levelColor,
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Risk Detail · Chi tiết rủi ro',
                              style: TextStyle(
                                color: muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              currentUser.name,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                                color: navy,
                              ),
                            ),
                            Text(
                              '${currentUser.group} · ${currentUser.accessLevel}',
                              style: const TextStyle(color: muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      _RiskLevelBadge(level: assessment.level),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Điểm rủi ro (Smart Risk Score)',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: navy,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              '${assessment.score} / 100',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: levelColor,
                                fontSize: 18,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Mức độ nghiêm trọng: ${assessment.level} (${riskLevelLabelVi(assessment.level)})',
                          style: TextStyle(
                            color: levelColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: assessment.score / 100,
                            minHeight: 9,
                            backgroundColor: const Color(0xFFE2E8F0),
                            color: levelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Nguyên nhân làm tăng điểm',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: navy,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (assessment.factors.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: const Text(
                        'Tài khoản không có yếu tố nào bị cộng điểm rủi ro (0/100 - LOW).',
                        style: TextStyle(color: green, fontSize: 12),
                      ),
                    )
                  else
                    ...assessment.factors.map(
                          (factor) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: levelColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '+${factor.points}đ',
                                style: TextStyle(
                                  color: levelColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    factor.label,
                                    style: const TextStyle(
                                      color: navy,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    factor.detail,
                                    style: const TextStyle(
                                      color: muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  const Text(
                    'Khuyến nghị khắc phục',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: navy,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...assessment.recommendations.map(
                        (rec) => Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.shield_outlined,
                            color: red,
                            size: 18,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              rec,
                              style: const TextStyle(
                                color: Color(0xFF991B1B),
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Mô phỏng khắc phục & cấu hình IAM',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: navy,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Kích hoạt xác thực đa yếu tố (MFA)',
                            style: TextStyle(fontSize: 13, color: navy),
                          ),
                          subtitle: Text(
                            currentUser.mfaEnabled
                                ? 'Đang bật (giảm 25 điểm rủi ro)'
                                : 'Đang tắt (+25 điểm rủi ro)',
                            style: const TextStyle(fontSize: 11, color: muted),
                          ),
                          value: currentUser.mfaEnabled,
                          onChanged: (value) => store.updateUserSecurity(
                            currentUser.userId,
                            mfaEnabled: value,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Quyền truy cập (Access Level)',
                          style: TextStyle(
                            fontSize: 12,
                            color: navy,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: kAccessLevels.map((lvl) {
                            return ChoiceChip(
                              label: Text(lvl),
                              selected: currentUser.accessLevel == lvl,
                              onSelected: (_) => store.updateUserSecurity(
                                currentUser.userId,
                                accessLevel: lvl,
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Mô phỏng trạng thái hoạt động',
                          style: TextStyle(
                            fontSize: 12,
                            color: navy,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          initialValue: activityValue,
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: Color(0xFFCBD5E1),
                              ),
                            ),
                          ),
                          items: kActivityPresets
                              .map((preset) => DropdownMenuItem<String>(
                            value: preset,
                            child: Text(
                              preset,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ))
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              store.updateUserSecurity(
                                currentUser.userId,
                                lastActivity: value,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _detailRow('User ID', currentUser.userId),
                  _detailRow('Nhóm', currentUser.group),
                  _detailRow('Quyền truy cập', currentUser.accessLevel),
                  _detailRow(
                    'MFA',
                    currentUser.mfaEnabled ? 'Đã bật' : 'Chưa bật',
                  ),
                  _detailRow('Hoạt động gần nhất', currentUser.lastActivity),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: const Text('Đóng chi tiết rủi ro'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

// -----------------------------------------------------------------------------
// 3. MAIN NAVIGATION
// -----------------------------------------------------------------------------

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int selectedIndex = 0;
  late final CloudGuardStore store;

  @override
  void initState() {
    super.initState();
    store = CloudGuardStore();
  }

  @override
  void dispose() {
    store.dispose();
    super.dispose();
  }

  void _goToTab(int index) {
    setState(() => selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardPage(store: store, onNavigateTab: _goToTab),
      UsersPage(store: store),
      AnalyzerPage(store: store),
      AlertsPage(store: store),
    ];

    return Scaffold(
      body: IndexedStack(index: selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: _goToTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Users',
          ),
          NavigationDestination(
            icon: Icon(Icons.policy_outlined),
            selectedIcon: Icon(Icons.policy),
            label: 'Analyzer',
          ),
          NavigationDestination(
            icon: Icon(Icons.warning_amber_outlined),
            selectedIcon: Icon(Icons.warning),
            label: 'Alerts',
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 4. DASHBOARD NÂNG CAO + TRẠNG THÁI KIỂM TRA BẢO MẬT
// -----------------------------------------------------------------------------

class DashboardPage extends StatelessWidget {
  final CloudGuardStore store;
  final ValueChanged<int> onNavigateTab;

  const DashboardPage({
    super.key,
    required this.store,
    required this.onNavigateTab,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final score = store.riskScore;
        final level = store.riskLevel;
        final levelColor = riskLevelColor(level);
        final topUsers = store.topRiskUsers(limit: 4);
        final lastScan = store.latestScan;

        final critCount = store.countUsersByLevel('CRITICAL');
        final highCount = store.countUsersByLevel('HIGH');
        final medCount = store.countUsersByLevel('MEDIUM');
        final lowCount = store.countUsersByLevel('LOW');

        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            title: const Row(
              children: [
                Icon(Icons.cloud_outlined, color: blue, size: 30),
                SizedBox(width: 9),
                Text('CloudGuard',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, color: navy)),
              ],
            ),
            actions: [
              Stack(
                alignment: Alignment.topRight,
                children: [
                  IconButton(
                    onPressed: () => onNavigateTab(3),
                    icon: const Icon(Icons.notifications_none),
                  ),
                  if (store.unreadCount > 0)
                    Positioned(
                      right: 10,
                      top: 9,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                            color: red, shape: BoxShape.circle),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              const Text('Security Overview',
                  style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                      color: navy)),
              const SizedBox(height: 5),
              const Text(
                  'Dashboard nâng cao · Smart Risk Score, phân bố & cảnh báo',
                  style: TextStyle(color: muted)),
              const SizedBox(height: 18),
              const DemoBanner(),
              const SizedBox(height: 14),
              if (lastScan != null)
                _LastScanStrip(
                  record: lastScan,
                  onRunScan: () => _triggerScanAndNotify(context, store),
                  isScanning: store.isScanning,
                ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFF1E40AF), blue]),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Smart Risk Score',
                            style: TextStyle(
                                color: Colors.white70, fontSize: 14)),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: levelColor.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: levelColor.withValues(alpha: 0.65)),
                          ),
                          child: Text(
                            '$level · ${riskLevelLabelVi(level)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('$score',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 48,
                                fontWeight: FontWeight.bold)),
                        const Padding(
                          padding: EdgeInsets.only(bottom: 9, left: 8),
                          child: Text('/100',
                              style: TextStyle(color: Colors.white70)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Mức độ rủi ro toàn hệ thống: ${riskLevelLabelVi(level)} ($level)',
                      style: const TextStyle(
                          color: Color(0xFFFDE68A),
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: score / 100,
                        backgroundColor: Colors.white24,
                        color: const Color(0xFFFBBF24),
                        minHeight: 8,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Text('Trạng thái an toàn tài khoản',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: navy)),
              const SizedBox(height: 4),
              const Text(
                  'An toàn: điểm < 20 (LOW) · Không an toàn: điểm >= 20 (MEDIUM trở lên)',
                  style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _SafetyStatusCard(
                      title: 'Tài khoản an toàn',
                      count: store.safeAccountsCount,
                      total: store.totalUsers,
                      subtitle: 'Mức LOW (< 20 điểm)',
                      color: green,
                      icon: Icons.verified_user_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SafetyStatusCard(
                      title: 'Không an toàn',
                      count: store.unsafeAccountsCount,
                      total: store.totalUsers,
                      subtitle: 'Từ MEDIUM (>= 20 điểm)',
                      color: red,
                      icon: Icons.gpp_bad_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const Text('Biểu đồ phân bố rủi ro',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: navy)),
              const SizedBox(height: 4),
              const Text(
                  'Phân bổ số lượng tài khoản theo mức Smart Risk Score',
                  style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 12),
              _RiskDistributionChartCard(
                total: store.totalUsers,
                criticalCount: critCount,
                highCount: highCount,
                mediumCount: medCount,
                lowCount: lowCount,
              ),
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Top tài khoản rủi ro cao nhất',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: navy)),
                  TextButton(
                    onPressed: () => onNavigateTab(1),
                    child: Text('Tất cả (${store.totalUsers})'),
                  ),
                ],
              ),
              const Text(
                  'Bấm vào tài khoản để mở Risk Detail & mô phỏng khắc phục',
                  style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 10),
              ...topUsers.asMap().entries.map((entry) {
                final rank = entry.key + 1;
                final item = entry.value;
                return _RiskRankingTile(
                  rank: rank,
                  assessment: item,
                  onTap: () => openRiskDetailSheet(
                    context,
                    store: store,
                    userId: item.user.userId,
                  ),
                );
              }),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Thống kê cảnh báo chưa xử lý',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: navy)),
                  TextButton(
                    onPressed: () => onNavigateTab(3),
                    child: const Text('Mở Alerts'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _UnresolvedAlertsSummaryCard(
                store: store,
                onOpenAlerts: () => onNavigateTab(3),
              ),
              const SizedBox(height: 14),
              if (store.recentAlerts.isEmpty)
                const EmptyState(
                    message: 'Tất cả cảnh báo đã được xử lý.')
              else
                ...store.recentAlerts.map((alert) => InkWell(
                  borderRadius: BorderRadius.circular(13),
                  onTap: () => onNavigateTab(3),
                  child: AlertItem(
                    title: alert.title,
                    description:
                    '${alert.target} · ${alert.description}',
                    severity: alert.severity,
                    color: riskLevelColor(alert.severity),
                    icon: alert.finding.icon,
                  ),
                )),
              const SizedBox(height: 18),
              const Text('Security Statistics',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: navy)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      title: 'IAM Users',
                      value: '${store.totalUsers}',
                      subtitle: 'Người dùng',
                      icon: Icons.people_outline,
                      color: blue,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StatCard(
                      title: 'Findings',
                      value: '${store.findings.length}',
                      subtitle: 'Phát hiện',
                      icon: Icons.policy_outlined,
                      color: purple,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      title: 'High Risk',
                      value: '${store.highRiskUsers}',
                      subtitle: 'Điểm >= 40',
                      icon: Icons.warning_amber_rounded,
                      color: red,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: StatCard(
                      title: 'Secure',
                      value: '${store.secureUsers}',
                      subtitle: 'Điểm < 40',
                      icon: Icons.shield_outlined,
                      color: green,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LastScanStrip extends StatelessWidget {
  final SecurityScanRecord record;
  final VoidCallback onRunScan;
  final bool isScanning;

  const _LastScanStrip({
    required this.record,
    required this.onRunScan,
    required this.isScanning,
  });

  @override
  Widget build(BuildContext context) {
    final deltaText = record.scoreDelta == 0
        ? 'Không đổi'
        : (record.scoreDelta > 0
        ? '+${record.scoreDelta} điểm'
        : '${record.scoreDelta} điểm');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFE9EEF5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.radar_outlined, color: blue, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Quét gần nhất: ${record.formattedTime}',
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                Text(
                  'Score ${record.riskScore}/100 ($deltaText) · ${record.findingsCount} phát hiện',
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: isScanning ? null : onRunScan,
            child: Text(isScanning ? 'Đang quét...' : 'Quét lại'),
          ),
        ],
      ),
    );
  }
}

Future<void> _triggerScanAndNotify(
    BuildContext context,
    CloudGuardStore store,
    ) async {
  final record = await store.runSecurityInspection();
  if (!context.mounted) return;
  final deltaLabel = record.scoreDelta == 0
      ? 'không thay đổi'
      : (record.scoreDelta > 0
      ? 'tăng +${record.scoreDelta} điểm'
      : 'giảm ${record.scoreDelta} điểm');
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        'Kiểm tra xong lúc ${record.formattedTime}: Smart Risk Score ${record.riskScore}/100 ($deltaLabel), ${record.openAlertsCount} cảnh báo mở.',
      ),
    ),
  );
}

class _SafetyStatusCard extends StatelessWidget {
  final String title;
  final int count;
  final int total;
  final String subtitle;
  final Color color;
  final IconData icon;

  const _SafetyStatusCard({
    required this.title,
    required this.count,
    required this.total,
    required this.subtitle,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final pct = total == 0 ? 0 : ((count / total) * 100).round();
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: color, size: 24),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$pct%',
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '$count / $total',
            style: const TextStyle(
              color: navy,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: const TextStyle(
              color: navy,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(color: muted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _RiskDistributionChartCard extends StatelessWidget {
  final int total;
  final int criticalCount;
  final int highCount;
  final int mediumCount;
  final int lowCount;

  const _RiskDistributionChartCard({
    required this.total,
    required this.criticalCount,
    required this.highCount,
    required this.mediumCount,
    required this.lowCount,
  });

  @override
  Widget build(BuildContext context) {
    final segments = [
      _DistributionSegment('CRITICAL', criticalCount, riskLevelColor('CRITICAL')),
      _DistributionSegment('HIGH', highCount, riskLevelColor('HIGH')),
      _DistributionSegment('MEDIUM', mediumCount, riskLevelColor('MEDIUM')),
      _DistributionSegment('LOW', lowCount, riskLevelColor('LOW')),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE9EEF5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 116,
                height: 116,
                child: CustomPaint(
                  painter: _RiskDonutPainter(
                    total: total,
                    segments: segments,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$total',
                          style: const TextStyle(
                            color: navy,
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                          ),
                        ),
                        const Text(
                          'Users',
                          style: TextStyle(color: muted, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: segments.map((seg) {
                    final pct =
                    total == 0 ? 0 : ((seg.count / total) * 100).round();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: seg.color,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    seg.label,
                                    style: const TextStyle(
                                      color: navy,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                '${seg.count} ($pct%)',
                                style: TextStyle(
                                  color: seg.color,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: total == 0 ? 0 : seg.count / total,
                              minHeight: 6,
                              backgroundColor: const Color(0xFFF1F5F9),
                              color: seg.color,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DistributionSegment {
  final String label;
  final int count;
  final Color color;

  const _DistributionSegment(this.label, this.count, this.color);
}

class _RiskDonutPainter extends CustomPainter {
  final int total;
  final List<_DistributionSegment> segments;

  const _RiskDonutPainter({
    required this.total,
    required this.segments,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 14.0;
    final rect = Offset.zero & size;
    final insetRect = rect.deflate(strokeWidth / 2);

    final bgPaint = Paint()
      ..color = const Color(0xFFE2E8F0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawArc(insetRect, 0, 6.2831853, false, bgPaint);

    if (total <= 0) return;

    var startAngle = -1.5707963;
    for (final seg in segments) {
      if (seg.count <= 0) continue;
      final sweep = (seg.count / total) * 6.2831853;
      final paint = Paint()
        ..color = seg.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(insetRect, startAngle, sweep, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _RiskDonutPainter oldDelegate) {
    if (oldDelegate.total != total) return true;
    if (oldDelegate.segments.length != segments.length) return true;
    for (var i = 0; i < segments.length; i++) {
      if (oldDelegate.segments[i].count != segments[i].count ||
          oldDelegate.segments[i].color != segments[i].color) {
        return true;
      }
    }
    return false;
  }
}

class _UnresolvedAlertsSummaryCard extends StatelessWidget {
  final CloudGuardStore store;
  final VoidCallback onOpenAlerts;

  const _UnresolvedAlertsSummaryCard({
    required this.store,
    required this.onOpenAlerts,
  });

  @override
  Widget build(BuildContext context) {
    final openCount = store.openAlertsCount;
    final critOpen = store.countUnresolvedBySeverity('CRITICAL');
    final highOpen = store.countUnresolvedBySeverity('HIGH');
    final medOpen = store.countUnresolvedBySeverity('MEDIUM');
    final lowOpen = store.countUnresolvedBySeverity('LOW');

    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: onOpenAlerts,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: const Color(0xFFE9EEF5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Cảnh báo chưa xử lý (OPEN)',
                      style: TextStyle(
                        color: navy,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$openCount đang mở · ${store.unreadCount} chưa đọc',
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
                Text(
                  '$openCount',
                  style: TextStyle(
                    color: openCount > 0 ? red : green,
                    fontWeight: FontWeight.bold,
                    fontSize: 26,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _openBadge('CRITICAL: $critOpen', riskLevelColor('CRITICAL')),
                _openBadge('HIGH: $highOpen', riskLevelColor('HIGH')),
                _openBadge('MEDIUM: $medOpen', riskLevelColor('MEDIUM')),
                _openBadge('LOW: $lowOpen', riskLevelColor('LOW')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _openBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class _RiskRankingTile extends StatelessWidget {
  final int rank;
  final UserRiskAssessment assessment;
  final VoidCallback onTap;

  const _RiskRankingTile({
    required this.rank,
    required this.assessment,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = riskLevelColor(assessment.level);
    final reasonSummary = assessment.factors.isEmpty
        ? 'Không phát hiện yếu tố cộng điểm rủi ro'
        : assessment.factors
        .map((f) => '${f.label} (+${f.points})')
        .join(' · ');

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE9EEF5)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: color.withValues(alpha: 0.12),
                    child: Text(
                      '#$rank',
                      style: TextStyle(
                        color: color,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          assessment.user.name,
                          style: const TextStyle(
                            color: navy,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '${assessment.user.group} · ${assessment.user.accessLevel}',
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  _RiskLevelBadge(level: assessment.level),
                  const SizedBox(width: 8),
                  Text(
                    '${assessment.score}/100',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right, color: muted, size: 18),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: assessment.score / 100,
                  minHeight: 7,
                  backgroundColor: const Color(0xFFE2E8F0),
                  color: color,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                reasonSummary,
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 5. USERS - Theo dõi, đánh giá Smart Risk Score & mở Risk Detail
// -----------------------------------------------------------------------------

class UsersPage extends StatefulWidget {
  final CloudGuardStore store;
  const UsersPage({super.key, required this.store});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final TextEditingController searchController = TextEditingController();
  String selectedFilter = 'All';

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  List<IamUser> get filteredUsers {
    final query = searchController.text.trim().toLowerCase();
    return widget.store.users.where((user) {
      final assessment = widget.store.assessmentFor(user);
      final matchesQuery = user.name.toLowerCase().contains(query) ||
          user.group.toLowerCase().contains(query) ||
          user.accessLevel.toLowerCase().contains(query);
      final matchesFilter = selectedFilter == 'All' ||
          (selectedFilter == 'High Risk' && assessment.score >= 40) ||
          (selectedFilter == 'MFA Enabled' && user.mfaEnabled) ||
          (selectedFilter == 'MFA Disabled' && !user.mfaEnabled);
      return matchesQuery && matchesFilter;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final users = filteredUsers;
        return Scaffold(
          appBar: AppBar(
            title: const Text('IAM Users',
                style:
                TextStyle(color: navy, fontWeight: FontWeight.bold)),
            backgroundColor: Colors.white,
            elevation: 0,
            actions: [
              TextButton.icon(
                onPressed: () {
                  widget.store.resetDemoData();
                  _showMessage(context, 'Đã đặt lại dữ liệu IAM mẫu ban đầu.');
                },
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('Đặt lại'),
              ),
              IconButton(
                tooltip: 'Thông tin dữ liệu',
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Dữ liệu Demo'),
                    content: const Text(
                        'Bấm vào từng tài khoản để xem Risk Detail (điểm /100, nguyên nhân, khuyến nghị) và mô phỏng khắc phục.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Đóng'),
                      ),
                    ],
                  ),
                ),
                icon: const Icon(Icons.info_outline),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('User Management',
                  style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                      color: navy)),
              const SizedBox(height: 5),
              const Text(
                  'Theo dõi tài khoản, Smart Risk Score và Risk Detail chi tiết',
                  style: TextStyle(color: muted)),
              const SizedBox(height: 16),
              const DemoBanner(),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: MiniSummaryCard(
                      title: 'Total Users',
                      value: '${widget.store.totalUsers}',
                      icon: Icons.people_alt_outlined,
                      color: blue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MiniSummaryCard(
                      title: 'High Risk',
                      value: '${widget.store.highRiskUsers}',
                      icon: Icons.warning_amber_rounded,
                      color: red,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MiniSummaryCard(
                      title: 'MFA Active',
                      value: '${widget.store.mfaEnabledUsers}',
                      icon: Icons.verified_user_outlined,
                      color: green,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                controller: searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Tìm theo username, nhóm hoặc quyền...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: searchController.text.isEmpty
                      ? null
                      : IconButton(
                    onPressed: () {
                      searchController.clear();
                      setState(() {});
                    },
                    icon: const Icon(Icons.close),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(13),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip('All'),
                    _filterChip('High Risk'),
                    _filterChip('MFA Enabled'),
                    _filterChip('MFA Disabled'),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Danh sách tài khoản',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: navy)),
                  Text('${users.length} kết quả',
                      style: const TextStyle(color: muted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 10),
              if (users.isEmpty)
                const EmptyState(
                    message: 'Không tìm thấy tài khoản phù hợp.')
              else
                ...users.map((user) => UserCard(
                  user: user,
                  assessment: widget.store.assessmentFor(user),
                  onTap: () => openRiskDetailSheet(
                    context,
                    store: widget.store,
                    userId: user.userId,
                  ),
                )),
            ],
          ),
        );
      },
    );
  }

  Widget _filterChip(String label) {
    final selected = selectedFilter == label;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => selectedFilter = label),
        showCheckmark: false,
        selectedColor: const Color(0xFFDBEAFE),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 6. ANALYZER + MÔ PHỎNG KIỂM TRA BẢO MẬT & LỊCH SỬ QUÉT
// -----------------------------------------------------------------------------

class AnalyzerPage extends StatefulWidget {
  final CloudGuardStore store;
  const AnalyzerPage({super.key, required this.store});

  @override
  State<AnalyzerPage> createState() => _AnalyzerPageState();
}

class _AnalyzerPageState extends State<AnalyzerPage> {
  String selectedSeverity = 'All';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final findings = widget.store.findings;
        final visible = selectedSeverity == 'All'
            ? findings
            : findings.where((f) => f.severity == selectedSeverity).toList();
        final isScanning = widget.store.isScanning;
        final lastScan = widget.store.latestScan;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Security Analyzer',
                style:
                TextStyle(color: navy, fontWeight: FontWeight.bold)),
            backgroundColor: Colors.white,
            elevation: 0,
            actions: [
              IconButton(
                icon: const Icon(Icons.info_outline),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Mô phỏng kiểm tra bảo mật'),
                    content: const Text(
                        'Nhấn nút kiểm tra để chạy lại phân tích trên dữ liệu IAM hiện tại, ghi nhận lịch sử lần quét và cập nhật Smart Risk Score cùng danh sách cảnh báo.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Đóng'))
                    ],
                  ),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('IAM Risk Analysis',
                  style: TextStyle(
                      color: navy,
                      fontSize: 23,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 5),
              const Text(
                  'Mô phỏng kiểm tra bảo mật, Smart Risk Score & lịch sử quét',
                  style: TextStyle(color: muted)),
              const SizedBox(height: 15),
              const DemoBanner(),
              const SizedBox(height: 15),
              _riskScoreCard(widget.store.riskScore, widget.store.riskLevel),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _AnalyzerMetric(
                        title: 'Critical / High',
                        value:
                        '${widget.store.criticalFindings + widget.store.highFindings}',
                        color: red,
                        icon: Icons.error_outline),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _AnalyzerMetric(
                        title: 'Medium',
                        value: '${widget.store.mediumFindings}',
                        color: amber,
                        icon: Icons.warning_amber_outlined),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _AnalyzerMetric(
                        title: 'Open alerts',
                        value: '${widget.store.openAlertsCount}',
                        color: blue,
                        icon: Icons.notifications_active_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Nút mô phỏng kiểm tra bảo mật
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: isScanning
                      ? null
                      : () => _triggerScanAndNotify(context, widget.store),
                  icon: isScanning
                      ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : const Icon(Icons.security_update_good_outlined),
                  label: Text(
                    isScanning
                        ? 'Đang kiểm tra dữ liệu IAM...'
                        : 'Kiểm tra bảo mật ngay',
                  ),
                ),
              ),
              if (lastScan != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle, color: green, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Lần quét gần nhất: ${lastScan.formattedTime} · Điểm ${lastScan.riskScore}/100 · ${lastScan.findingsCount} phát hiện · ${lastScan.openAlertsCount} cảnh báo mở.',
                          style: const TextStyle(
                            color: Color(0xFF065F46),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              // Lịch sử các lần kiểm tra bảo mật
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Lịch sử kiểm tra bảo mật',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: navy)),
                  Text('${widget.store.scanHistory.length} lần quét',
                      style: const TextStyle(color: muted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 8),
              ...widget.store.scanHistory.take(5).map(
                    (rec) => _ScanHistoryTile(record: rec),
              ),
              const SizedBox(height: 22),
              const Text('Security Findings',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: navy)),
              const SizedBox(height: 9),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: ['All', 'CRITICAL', 'HIGH', 'MEDIUM', 'LOW']
                      .map((filter) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(filter == 'All' ? 'Tất cả' : filter),
                      selected: selectedSeverity == filter,
                      onSelected: (_) =>
                          setState(() => selectedSeverity = filter),
                    ),
                  ))
                      .toList(),
                ),
              ),
              const SizedBox(height: 8),
              if (visible.isEmpty)
                const EmptyState(
                    message: 'Không có phát hiện phù hợp.')
              else
                ...visible.map((finding) => _FindingCard(finding: finding)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFDE68A))),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lightbulb_outline, color: amber),
                    SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Khuyến nghị: ưu tiên bật MFA cho tài khoản quản trị, rà soát quyền theo Least Privilege và kiểm tra các tài khoản không còn sử dụng.',
                        style: TextStyle(
                            color: Color(0xFF92400E), fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _riskScoreCard(int score, String level) {
    final badgeColor = riskLevelColor(level);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [Color(0xFF172554), Color(0xFF2563EB)]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Smart Risk Score (Overall)',
              style: TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 7),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('$score',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 46,
                      fontWeight: FontWeight.bold)),
              const Padding(
                padding: EdgeInsets.only(left: 6, bottom: 8),
                child:
                Text('/100', style: TextStyle(color: Colors.white70)),
              ),
              const Spacer(),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: badgeColor.withValues(alpha: 0.65))),
                child: Text(level,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: score / 100,
              minHeight: 9,
              backgroundColor: Colors.white24,
              color: const Color(0xFFFBBF24),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Mức ${riskLevelLabelVi(level)} ($level) · Điểm trung bình tính theo quy tắc Smart Risk Score trên dữ liệu mẫu.',
            style: const TextStyle(color: Colors.white70, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _ScanHistoryTile extends StatelessWidget {
  final SecurityScanRecord record;
  const _ScanHistoryTile({required this.record});

  @override
  Widget build(BuildContext context) {
    final color = riskLevelColor(record.riskLevel);
    final deltaWidget = record.scoreDelta == 0
        ? const Text(
      '0đ',
      style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600),
    )
        : Text(
      record.scoreDelta > 0
          ? '+${record.scoreDelta}đ'
          : '${record.scoreDelta}đ',
      style: TextStyle(
        color: record.scoreDelta > 0 ? red : green,
        fontSize: 11,
        fontWeight: FontWeight.bold,
      ),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE9EEF5)),
      ),
      child: Row(
        children: [
          Icon(Icons.history, color: color, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.formattedTime,
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                Text(
                  '${record.findingsCount} phát hiện · ${record.openAlertsCount} cảnh báo mở · ${record.totalUsers} users',
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              ],
            ),
          ),
          deltaWidget,
          const SizedBox(width: 10),
          Text(
            '${record.riskScore}/100',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _FindingCard extends StatelessWidget {
  final SecurityFinding finding;
  const _FindingCard({required this.finding});

  @override
  Widget build(BuildContext context) {
    final color = riskLevelColor(finding.severity);
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE9EEF5)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (context) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(finding.icon, color: color, size: 27),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(finding.title,
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: navy)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  _findingDetail('Đối tượng', finding.target),
                  _findingDetail('Mức độ', finding.severity),
                  _findingDetail(
                      'Điểm user', '${finding.userRiskScore}/100'),
                  const SizedBox(height: 8),
                  const Text('Mô tả rủi ro',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, color: navy)),
                  const SizedBox(height: 5),
                  Text(finding.description,
                      style: const TextStyle(color: muted, height: 1.4)),
                  const SizedBox(height: 15),
                  const Text('Khuyến nghị xử lý',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, color: navy)),
                  const SizedBox(height: 5),
                  Text(finding.recommendation,
                      style: const TextStyle(color: muted, height: 1.4)),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Đóng'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(11)),
                child: Icon(finding.icon, color: color, size: 21),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(finding.title,
                        style: const TextStyle(
                            color: navy,
                            fontWeight: FontWeight.bold,
                            fontSize: 13)),
                    const SizedBox(height: 4),
                    Text(
                        'Đối tượng: ${finding.target} · Điểm: ${finding.userRiskScore}/100',
                        style:
                        const TextStyle(color: muted, fontSize: 11)),
                    const SizedBox(height: 7),
                    Text(finding.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: muted, fontSize: 11, height: 1.35)),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _severityTag(finding.severity),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 7. ALERTS NÂNG CAO - Phân loại Critical/High/Medium/Low, lọc, đọc & xử lý
// -----------------------------------------------------------------------------

class AlertsPage extends StatefulWidget {
  final CloudGuardStore store;
  const AlertsPage({super.key, required this.store});

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  String selectedFilter = 'ALL';

  List<SecurityAlert> get filteredAlerts {
    final alerts = widget.store.alerts;
    if (selectedFilter == 'ALL') return alerts;
    if (selectedFilter == 'UNREAD') {
      return alerts.where((a) => !a.isRead && !a.isResolved).toList();
    }
    if (selectedFilter == 'RESOLVED') {
      return alerts.where((a) => a.isResolved).toList();
    }
    return alerts.where((a) => a.severity == selectedFilter).toList();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final visibleAlerts = filteredAlerts;
        final critCount = widget.store.countAlertsBySeverity('CRITICAL');
        final highCount = widget.store.countAlertsBySeverity('HIGH');
        final medCount = widget.store.countAlertsBySeverity('MEDIUM');
        final lowCount = widget.store.countAlertsBySeverity('LOW');

        return Scaffold(
          appBar: AppBar(
            title: const Text('Security Alerts',
                style: TextStyle(fontWeight: FontWeight.bold, color: navy)),
            backgroundColor: Colors.white,
            elevation: 0,
            actions: [
              TextButton(
                onPressed: widget.store.unreadCount == 0
                    ? null
                    : widget.store.markAllAlertsRead,
                child: const Text('Đọc tất cả'),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFF172554), Color(0xFF2563EB)]),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_active_outlined,
                        color: Colors.white, size: 36),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Alerts nâng cao · Smart Risk Sync',
                              style: TextStyle(color: Colors.white70)),
                          Text(
                            '${widget.store.unreadCount} chưa đọc · ${widget.store.openAlertsCount} đang mở',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tổng ${widget.store.alerts.length} cảnh báo từ Smart Risk Score',
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _SeveritySummaryMini(
                      label: 'CRITICAL',
                      count: critCount,
                      color: riskLevelColor('CRITICAL'),
                      selected: selectedFilter == 'CRITICAL',
                      onTap: () => _toggleSeverityFilter('CRITICAL'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SeveritySummaryMini(
                      label: 'HIGH',
                      count: highCount,
                      color: riskLevelColor('HIGH'),
                      selected: selectedFilter == 'HIGH',
                      onTap: () => _toggleSeverityFilter('HIGH'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SeveritySummaryMini(
                      label: 'MEDIUM',
                      count: medCount,
                      color: riskLevelColor('MEDIUM'),
                      selected: selectedFilter == 'MEDIUM',
                      onTap: () => _toggleSeverityFilter('MEDIUM'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SeveritySummaryMini(
                      label: 'LOW',
                      count: lowCount,
                      color: riskLevelColor('LOW'),
                      selected: selectedFilter == 'LOW',
                      onTap: () => _toggleSeverityFilter('LOW'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text('Lọc cảnh báo',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: navy)),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip('ALL', 'Tất cả (${widget.store.alerts.length})'),
                    _filterChip('CRITICAL', 'Critical ($critCount)'),
                    _filterChip('HIGH', 'High ($highCount)'),
                    _filterChip('MEDIUM', 'Medium ($medCount)'),
                    _filterChip('LOW', 'Low ($lowCount)'),
                    _filterChip('UNREAD', 'Chưa đọc (${widget.store.unreadCount})'),
                    _filterChip(
                      'RESOLVED',
                      'Đã xử lý (${widget.store.alerts.where((a) => a.isResolved).length})',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Danh sách cảnh báo',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: navy)),
                  Text('${visibleAlerts.length} cảnh báo',
                      style: const TextStyle(color: muted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 10),
              if (visibleAlerts.isEmpty)
                const EmptyState(
                    message: 'Không có cảnh báo phù hợp với bộ lọc hiện tại.')
              else
                ...visibleAlerts.map(_alertCard),
              const SizedBox(height: 18),
              const Center(
                child: Text(
                  'DEMO MODE · Cảnh báo phân loại theo Smart Risk Score',
                  style: TextStyle(color: muted, fontSize: 11),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _toggleSeverityFilter(String level) {
    setState(() {
      selectedFilter = selectedFilter == level ? 'ALL' : level;
    });
  }

  Widget _filterChip(String value, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selectedFilter == value,
        onSelected: (_) => setState(() => selectedFilter = value),
      ),
    );
  }

  Widget _alertCard(SecurityAlert alert) {
    final color = riskLevelColor(alert.severity);
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 11),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(
          color: alert.isRead
              ? const Color(0xFFE5E7EB)
              : color.withValues(alpha: 0.40),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _showAlertDetails(alert),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(alert.finding.icon, color: color, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(alert.title,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: navy)),
                        ),
                        if (!alert.isRead && !alert.isResolved)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                                color: blue, shape: BoxShape.circle),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(alert.description,
                        style: const TextStyle(
                            color: muted, fontSize: 12)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 5,
                      children: [
                        _tag('${alert.severity} · ${riskLevelLabelVi(alert.severity)}', color),
                        _tag(
                          alert.isResolved ? 'RESOLVED' : 'OPEN',
                          alert.isResolved ? green : muted,
                        ),
                        _tag(
                          alert.isRead ? 'READ' : 'UNREAD',
                          alert.isRead ? muted : blue,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tài khoản: ${alert.target} · Risk Score: ${alert.userRiskScore}/100',
                      style: const TextStyle(
                          color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: muted),
            ],
          ),
        ),
      ),
    );
  }

  void _showAlertDetails(SecurityAlert alert) {
    widget.store.markAlertRead(alert.id);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => AnimatedBuilder(
        animation: widget.store,
        builder: (context, _) {
          final current = widget.store.alerts.firstWhere(
                (a) => a.id == alert.id,
            orElse: () => alert,
          );
          return Padding(
            padding: EdgeInsets.fromLTRB(
                20, 24, 20, 24 + MediaQuery.of(context).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(current.title,
                          style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: navy)),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _RiskLevelBadge(level: current.severity),
                const SizedBox(height: 12),
                _alertDetail('Alert ID', current.id),
                _alertDetail('Affected account', current.target),
                _alertDetail(
                    'Account Risk Score', '${current.userRiskScore}/100'),
                _alertDetail(
                    'Status', current.isResolved ? 'Đã xử lý' : 'Đang mở'),
                const SizedBox(height: 14),
                const Text('Description',
                    style: TextStyle(fontWeight: FontWeight.bold, color: navy)),
                const SizedBox(height: 6),
                Text(current.description,
                    style: const TextStyle(color: muted, height: 1.35)),
                const SizedBox(height: 14),
                const Text('Recommended Action',
                    style: TextStyle(fontWeight: FontWeight.bold, color: navy)),
                const SizedBox(height: 6),
                Text(current.recommendation,
                    style: const TextStyle(color: muted, height: 1.35)),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          openRiskDetailSheet(
                            context,
                            store: widget.store,
                            userId: current.userId,
                          );
                        },
                        icon: const Icon(Icons.analytics_outlined),
                        label: const Text('Xem Risk Detail'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: current.isResolved
                            ? () => widget.store.resetAlert(current.id)
                            : () => widget.store.resolveAlert(current.id),
                        icon: Icon(current.isResolved
                            ? Icons.refresh
                            : Icons.check_circle_outline),
                        label: Text(current.isResolved
                            ? 'Mở lại'
                            : 'Đã xử lý'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _alertDetail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 145,
              child: Text(label,
                  style: const TextStyle(color: muted, fontSize: 13))),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, color: navy, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _tag(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }
}

class _SeveritySummaryMini extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _SeveritySummaryMini({
    required this.label,
    required this.count,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.12) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? color : const Color(0xFFE9EEF5),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 9,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 8. REUSABLE UI COMPONENTS
// -----------------------------------------------------------------------------

class DemoBanner extends StatelessWidget {
  const DemoBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: const Row(
        children: [
          Icon(Icons.science_outlined, color: blue),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'DEMO MODE · Dữ liệu mẫu, chưa kết nối AWS trực tiếp',
              style: TextStyle(
                  color: Color(0xFF1D4ED8),
                  fontSize: 12,
                  fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class StatCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const StatCard({
    super.key,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.035),
              blurRadius: 10,
              offset: const Offset(0, 3)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 25),
          const SizedBox(height: 12),
          Text(value,
              style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                  color: navy)),
          const SizedBox(height: 3),
          Text(title,
              style:
              const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          Text(subtitle,
              style: const TextStyle(color: muted, fontSize: 11)),
        ],
      ),
    );
  }
}

class MiniSummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const MiniSummaryCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFE9EEF5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(height: 9),
          Text(value,
              style: const TextStyle(
                  color: navy, fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: muted, fontSize: 10)),
        ],
      ),
    );
  }
}

class UserCard extends StatelessWidget {
  final IamUser user;
  final UserRiskAssessment assessment;
  final VoidCallback onTap;

  const UserCard({
    super.key,
    required this.user,
    required this.assessment,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final levelColor = riskLevelColor(assessment.level);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: const BorderSide(color: Color(0xFFE9EEF5)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: const Color(0xFFEFF6FF),
                child: Text(user.name[0].toUpperCase(),
                    style: const TextStyle(
                        color: blue, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user.name,
                        style: const TextStyle(
                            color: navy,
                            fontWeight: FontWeight.bold,
                            fontSize: 14)),
                    const SizedBox(height: 4),
                    Text('${user.group} · ${user.accessLevel}',
                        style: const TextStyle(color: muted, fontSize: 11)),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Icon(
                          user.mfaEnabled
                              ? Icons.verified_user
                              : Icons.gpp_bad_outlined,
                          size: 14,
                          color: user.mfaEnabled ? green : red,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          user.mfaEnabled ? 'MFA Enabled' : 'MFA Disabled',
                          style: TextStyle(
                            fontSize: 11,
                            color: user.mfaEnabled ? green : red,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Score: ${assessment.score}/100',
                          style: TextStyle(
                            fontSize: 11,
                            color: levelColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _RiskLevelBadge(level: assessment.level),
                  const SizedBox(height: 8),
                  const Icon(Icons.chevron_right, color: muted),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RiskLevelBadge extends StatelessWidget {
  final String level;
  const _RiskLevelBadge({required this.level});

  @override
  Widget build(BuildContext context) {
    final color = riskLevelColor(level);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20)),
      child: Text(level,
          style: TextStyle(
              color: color, fontSize: 9, fontWeight: FontWeight.bold)),
    );
  }
}

class _AnalyzerMetric extends StatelessWidget {
  final String title;
  final String value;
  final Color color;
  final IconData icon;

  const _AnalyzerMetric({
    required this.title,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFE9EEF5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 7),
          Text(value,
              style: const TextStyle(
                  color: navy, fontSize: 21, fontWeight: FontWeight.bold)),
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: muted, fontSize: 10)),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final String message;
  const EmptyState({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          const Icon(Icons.inbox_outlined, size: 42, color: muted),
          const SizedBox(height: 10),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted)),
        ],
      ),
    );
  }
}

class AlertItem extends StatelessWidget {
  final String title;
  final String description;
  final String severity;
  final Color color;
  final IconData icon;

  const AlertItem({
    super.key,
    required this.title,
    required this.description,
    required this.severity,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(13)),
      child: Row(
        children: [
          Icon(icon, color: color, size: 27),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(description,
                    style: const TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Text(severity,
              style: TextStyle(
                  color: color, fontSize: 10, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

Widget _detailRow(String label, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
            width: 142,
            child: Text(label,
                style: const TextStyle(color: muted, fontSize: 13))),
        Expanded(
          child: Text(value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                  color: navy, fontWeight: FontWeight.w600, fontSize: 13)),
        ),
      ],
    ),
  );
}

Widget _findingDetail(String label, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        SizedBox(
            width: 95,
            child: Text(label,
                style: const TextStyle(color: muted, fontSize: 12))),
        Expanded(
          child: Text(value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                  color: navy, fontWeight: FontWeight.w600, fontSize: 12)),
        ),
      ],
    ),
  );
}

Widget _severityTag(String severity) {
  final color = riskLevelColor(severity);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(severity,
        style: TextStyle(
            color: color, fontSize: 9, fontWeight: FontWeight.bold)),
  );
}

Color severityColor(String severity) {
  switch (severity) {
    case 'CRITICAL':
      return const Color(0xFF991B1B);
    case 'HIGH':
      return red;
    case 'MEDIUM':
      return amber;
    case 'LOW':
      return green;
    default:
      return blue;
  }
}

Color riskLevelColor(String level) {
  switch (level) {
    case 'CRITICAL':
      return const Color(0xFF991B1B);
    case 'HIGH':
      return red;
    case 'MEDIUM':
      return amber;
    default:
      return green;
  }
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));
}

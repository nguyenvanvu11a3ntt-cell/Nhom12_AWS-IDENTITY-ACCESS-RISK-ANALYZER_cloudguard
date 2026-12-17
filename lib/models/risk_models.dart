import 'package:material_ui/material_ui.dart';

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

class RiskFactor {
  final String label;
  final int points;
  final String detail;
  final String remediation;

  RiskFactor({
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
      factors.add(RiskFactor(
        label: 'Chưa bật MFA',
        points: 25,
        detail: 'Tài khoản chưa kích hoạt xác thực đa yếu tố (+25 điểm).',
        remediation:
        'Bật MFA (ứng dụng authenticator hoặc khóa bảo mật phần cứng) cho tài khoản ngay.',
      ));
    }

    if (accessLevel == 'Administrator') {
      total += 30;
      factors.add(RiskFactor(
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
      factors.add(RiskFactor(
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
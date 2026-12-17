import 'package:material_ui/material_ui.dart';
import '../models/risk_models.dart';
import '../theme/app_colors.dart';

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
                  RiskLevelBadge(level: assessment.level),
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

class RiskLevelBadge extends StatelessWidget {
  final String level;
  const RiskLevelBadge({super.key, required this.level});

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

Widget detailRow(String label, String value) {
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

Widget findingDetail(String label, String value) {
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

Widget severityTag(String severity) {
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

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));
}
import 'package:flutter/material.dart';
import '../models/risk_models.dart';
import '../state/cloudguard_store.dart';
import '../theme/app_colors.dart';
import '../widgets/common_widgets.dart';
import '../widgets/risk_detail_sheet.dart';
import '../widgets/risk_donut_chart.dart';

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
                  onRunScan: () => triggerScanAndNotify(context, store),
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
              RiskDistributionChartCard(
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
              Text(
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

Future<void> triggerScanAndNotify(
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
                  RiskLevelBadge(level: assessment.level),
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

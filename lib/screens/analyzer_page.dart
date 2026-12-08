import 'package:flutter/material.dart';
import '../models/risk_models.dart';
import '../state/cloudguard_store.dart';
import '../theme/app_colors.dart';
import '../widgets/common_widgets.dart';
import 'dashboard_page.dart';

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
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: isScanning
                      ? null
                      : () => triggerScanAndNotify(context, widget.store),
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
                  findingDetail('Đối tượng', finding.target),
                  findingDetail('Mức độ', finding.severity),
                  findingDetail(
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
              severityTag(finding.severity),
            ],
          ),
        ),
      ),
    );
  }
}
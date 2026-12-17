import 'package:material_ui/material_ui.dart';

import '../models/cloudguard_role.dart';
import '../models/cloudguard_tab.dart';
import '../models/json_value.dart';
import '../models/scan_history_models.dart';
import '../state/cloudguard_store.dart';
import '../theme/app_colors.dart';
import '../widgets/backend_state_widgets.dart';

class DashboardPage extends StatelessWidget {
  final CloudGuardStore store;
  final ValueChanged<CloudGuardTab> onNavigateTab;
  final VoidCallback onSignOut;

  const DashboardPage({
    super.key,
    required this.store,
    required this.onNavigateTab,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final latest = store.latestScan;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.white,
            title: const Row(
              children: [
                Icon(Icons.cloud_outlined, color: blue, size: 29),
                SizedBox(width: 9),
                Flexible(
                  child: Text(
                    'CloudGuard',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: navy, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Lịch sử quét',
                onPressed: () => onNavigateTab(CloudGuardTab.history),
                icon: const Icon(Icons.history),
              ),
              IconButton(
                tooltip: 'Đăng xuất',
                onPressed: onSignOut,
                icon: const Icon(Icons.logout),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: store.loadLatest,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(18),
              children: [
                const Text(
                  'Tổng quan bảo mật',
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                    color: navy,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Backend AWS · ${store.role.label}',
                  style: const TextStyle(color: muted),
                ),
                const SizedBox(height: 16),
                _SourceBanner(record: latest),
                if (store.latestError != null) ...[
                  const SizedBox(height: 12),
                  BackendErrorCard(
                    message: store.latestError!,
                    onRetry: store.loadLatest,
                  ),
                ],
                const SizedBox(height: 16),
                if (store.isLoadingLatest && latest == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 45),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (latest == null)
                  const BackendEmptyCard(
                    icon: Icons.inventory_2_outlined,
                    message: 'Backend chưa có lần quét nào được lưu. Admin có thể bắt đầu quét tại mục Phân tích.',
                  )
                else ...[
                  _LatestScanCard(record: latest),
                  const SizedBox(height: 14),
                  _ScoreCard(record: latest),
                  const SizedBox(height: 16),
                  const Text(
                    'Tóm tắt tài nguyên IAM',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: navy,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _ResourceSummary(record: latest),
                  const SizedBox(height: 18),
                  const Text(
                    'Phát hiện theo mức độ',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: navy,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _SeveritySummary(record: latest),
                  const SizedBox(height: 18),
                  if (store.role.canScan)
                    FilledButton.icon(
                      onPressed: () => onNavigateTab(CloudGuardTab.analyzer),
                      icon: const Icon(Icons.manage_search),
                      label: const Text('Mở phân tích rủi ro'),
                    ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => onNavigateTab(CloudGuardTab.history),
                    icon: const Icon(Icons.history),
                    label: const Text('Xem lịch sử quét'),
                  ),
                ],
                const SizedBox(height: 20),
                const Text(
                  'Điểm bảo mật và findings do CloudGuard Backend trả về. Ứng dụng không tự tính lại điểm và không thay dữ liệu AWS bằng dữ liệu mẫu.',
                  style: TextStyle(color: muted, fontSize: 11, height: 1.4),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SourceBanner extends StatelessWidget {
  final ScanRecord? record;

  const _SourceBanner({required this.record});

  @override
  Widget build(BuildContext context) {
    final isRealAws = record?.source == 'AWS_IAM' && record?.simulated == false;
    final isSimulated = record?.simulated == true;
    final color = isRealAws ? green : (isSimulated ? amber : blue);
    final label = isRealAws
        ? 'Dữ liệu thực từ AWS IAM'
        : (isSimulated
              ? 'Backend đánh dấu kết quả mô phỏng'
              : 'Đang hiển thị dữ liệu Backend');
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(
            isRealAws ? Icons.cloud_done_outlined : Icons.cloud_sync_outlined,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
                const Text(
                  'ap-southeast-2',
                  style: TextStyle(color: muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LatestScanCard extends StatelessWidget {
  final ScanRecord record;

  const _LatestScanCard({required this.record});

  @override
  Widget build(BuildContext context) {
    final status = record.scanStatus ?? 'UNKNOWN';
    final color = status == 'COMPLETED'
        ? green
        : (status == 'PARTIAL' ? amber : red);
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Icon(Icons.schedule, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Lần quét gần nhất',
                  style: TextStyle(fontWeight: FontWeight.bold, color: navy),
                ),
                const SizedBox(height: 3),
                Text(
                  record.formattedTime,
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
                if (record.scanId != null)
                  Text(
                    'Scan ID: ${record.scanId}',
                    style: const TextStyle(color: muted, fontSize: 11),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              scanStatusLabelVi(status),
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  final ScanRecord record;

  const _ScoreCard({required this.record});

  @override
  Widget build(BuildContext context) {
    final score = record.securityScore;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF1E40AF), blue]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 6,
            children: [
              const Text(
                'Điểm bảo mật',
                style: TextStyle(color: Colors.white70),
              ),
              if (record.scoreType != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 145),
                    child: Text(
                      record.scoreType!,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                score?.toString() ?? '—',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 7, bottom: 9),
                child: Text('/100', style: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
          Text(
            score == null
                ? 'Backend chưa trả Security Score cho lần phân tích này.'
                : 'Loại điểm: ${record.scoreType ?? 'Backend không cung cấp'}',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 5),
            child: Text(
              'Điểm heuristic của CloudGuard, không phải điểm bảo mật chính thức của AWS.',
              style: TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ),
          if (score != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: score.clamp(0, 100) / 100,
                backgroundColor: Colors.white24,
                color: const Color(0xFFFBBF24),
                minHeight: 8,
              ),
            ),
          ],
          if (record.scanStatus == 'PARTIAL') ...[
            const SizedBox(height: 11),
            const Text(
              'Kết quả một phần; xem độ bao phủ và lỗi từ Backend trước khi kết luận.',
              style: TextStyle(color: Color(0xFFFFF7CC), fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _ResourceSummary extends StatelessWidget {
  final ScanRecord record;

  const _ResourceSummary({required this.record});

  @override
  Widget build(BuildContext context) {
    final values = <(String, String, IconData)>[
      (
        'Người dùng IAM',
        _value(record.inventorySummary['total_users']),
        Icons.people_outline,
      ),
      (
        'Vai trò IAM',
        _value(record.inventorySummary['total_roles']),
        Icons.admin_panel_settings_outlined,
      ),
      (
        'Nhóm IAM',
        _value(record.inventorySummary['total_groups']),
        Icons.groups_outlined,
      ),
      (
        'Chính sách IAM',
        _value(record.inventorySummary['total_policies']),
        Icons.policy_outlined,
      ),
    ];
    return Wrap(
      spacing: 9,
      runSpacing: 9,
      children: values
          .map(
            (item) => SizedBox(
              width: (MediaQuery.sizeOf(context).width - 45) / 2,
              child: _MetricCard(label: item.$1, value: item.$2, icon: item.$3),
            ),
          )
          .toList(),
    );
  }

  String _value(Object? raw) => readInt(raw)?.toString() ?? '—';
}

class _SeveritySummary extends StatelessWidget {
  final ScanRecord record;

  const _SeveritySummary({required this.record});

  @override
  Widget build(BuildContext context) {
    const values = ['CRITICAL', 'HIGH', 'MEDIUM', 'LOW'];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: values
          .map(
            (severity) => SeverityChip(
              severity: severity,
              count: record.severityCounts[severity],
            ),
          )
          .toList(),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE2E8F0)),
    ),
    child: Row(
      children: [
        Icon(icon, color: blue),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            color: navy,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
      ],
    ),
  );
}

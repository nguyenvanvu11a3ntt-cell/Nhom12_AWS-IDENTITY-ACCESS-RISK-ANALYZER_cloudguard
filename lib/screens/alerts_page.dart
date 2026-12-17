import 'package:material_ui/material_ui.dart';

import '../models/scan_history_models.dart';
import '../state/cloudguard_store.dart';
import '../theme/app_colors.dart';
import '../widgets/backend_state_widgets.dart';
import '../widgets/risk_detail_sheet.dart';

class AlertsPage extends StatefulWidget {
  final CloudGuardStore store;

  const AlertsPage({super.key, required this.store});

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  String _selectedSeverity = 'ALL';

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final record = widget.store.latestScan;
        final findings = record?.findings ?? const <ScanFinding>[];
        final visible = _selectedSeverity == 'ALL'
            ? findings
            : findings
                  .where((item) => item.severity == _selectedSeverity)
                  .toList();
        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Cảnh báo bảo mật',
              style: TextStyle(color: navy, fontWeight: FontWeight.bold),
            ),
            backgroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: 'Làm mới findings gần nhất',
                onPressed: widget.store.isLoadingLatest
                    ? null
                    : widget.store.loadLatest,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: widget.store.loadLatest,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Phát hiện bảo mật',
                  style: TextStyle(
                    color: navy,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Findings từ lần phân tích IAM gần nhất do Backend trả về',
                  style: TextStyle(color: muted),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: blue),
                      SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          'Đây là findings từ IAM Scanner, không phải CloudWatch Alarm. Trạng thái đọc/đã xử lý chưa được Backend lưu nên ứng dụng không giả lập các trạng thái đó.',
                          style: TextStyle(
                            color: navy,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.store.latestError != null) ...[
                  const SizedBox(height: 12),
                  BackendErrorCard(
                    message: widget.store.latestError!,
                    onRetry: widget.store.loadLatest,
                  ),
                ],
                if (record != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Lần quét: ${record.formattedTime} · ${scanStatusLabelVi(record.scanStatus)}',
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                ],
                if (widget.store.isLoadingLatest && record == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (record == null)
                  const BackendEmptyCard(
                    message: 'Chưa có dữ liệu findings từ Backend.',
                    icon: Icons.notifications_off_outlined,
                  )
                else if (findings.isEmpty)
                  const BackendEmptyCard(
                    message:
                        'Backend không trả phát hiện cho lần quét gần nhất.',
                    icon: Icons.verified_outlined,
                  )
                else ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        'ALL',
                        'CRITICAL',
                        'HIGH',
                        'MEDIUM',
                        'LOW',
                      ].map(_filterChip).toList(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${visible.length} phát hiện',
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  ...visible.map(
                    (finding) => FindingCard(
                      finding: finding,
                      onTap: () {
                        widget.store.recordFindingViewed(finding);
                        openRiskDetailSheet(context, finding: finding);
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _filterChip(String severity) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(severity == 'ALL' ? 'Tất cả' : severity),
      selected: _selectedSeverity == severity,
      onSelected: (_) => setState(() => _selectedSeverity = severity),
    ),
  );
}

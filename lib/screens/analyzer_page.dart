import 'package:material_ui/material_ui.dart';

import '../models/cloudguard_role.dart';
import '../models/cloudguard_tab.dart';
import '../models/scan_history_models.dart';
import '../state/cloudguard_store.dart';
import '../theme/app_colors.dart';
import '../widgets/backend_state_widgets.dart';
import '../widgets/coverage_section.dart';
import '../widgets/risk_detail_sheet.dart';

class AnalyzerPage extends StatefulWidget {
  final CloudGuardStore store;
  final ValueChanged<CloudGuardTab> onNavigateTab;

  const AnalyzerPage({
    super.key,
    required this.store,
    required this.onNavigateTab,
  });

  @override
  State<AnalyzerPage> createState() => _AnalyzerPageState();
}

class _AnalyzerPageState extends State<AnalyzerPage> {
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
                  .where((finding) => finding.severity == _selectedSeverity)
                  .toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Phân tích rủi ro',
              style: TextStyle(color: navy, fontWeight: FontWeight.bold),
            ),
            backgroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: 'Làm mới kết quả gần nhất',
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
                  'Phân tích rủi ro IAM',
                  style: TextStyle(
                    color: navy,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  widget.store.role.canScan
                      ? 'Phân tích trực tiếp qua CloudGuard-IAM-Scanner'
                      : 'Chế độ chỉ xem · Không được tạo lần quét mới',
                  style: const TextStyle(color: muted),
                ),
                if (widget.store.latestError != null) ...[
                  const SizedBox(height: 12),
                  BackendErrorCard(
                    message: widget.store.latestError!,
                    onRetry: widget.store.loadLatest,
                  ),
                ],
                if (widget.store.scanError != null) ...[
                  const SizedBox(height: 12),
                  BackendErrorCard(message: widget.store.scanError!),
                ],
                const SizedBox(height: 14),
                if (widget.store.isLoadingLatest && record == null)
                  const Padding(
                    padding: EdgeInsets.all(30),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (record == null)
                  const BackendEmptyCard(
                    message: 'Chưa có kết quả quét được lưu trên Backend.',
                    icon: Icons.manage_search,
                  )
                else ...[
                  _AnalysisSummary(record: record),
                  const SizedBox(height: 15),
                ],
                if (widget.store.role.canScan)
                  SizedBox(
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: widget.store.isScanning ? null : _runScan,
                      icon: widget.store.isScanning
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
                        widget.store.isScanning
                            ? 'Đang quét IAM trên AWS...'
                            : 'Bắt đầu quét IAM',
                      ),
                    ),
                  ),
                if (!widget.store.role.canScan)
                  const BackendEmptyCard(
                    message: 'Quyền Auditor chỉ cho phép xem dữ liệu đã lưu; API không được gọi action scan.',
                    icon: Icons.visibility_outlined,
                  ),
                const SizedBox(height: 17),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Phát hiện rủi ro',
                      style: TextStyle(
                        color: navy,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (record != null)
                      Text(
                        '${record.totalFindings ?? findings.length} mục',
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                  ],
                ),
                const SizedBox(height: 9),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      'ALL',
                      'CRITICAL',
                      'HIGH',
                      'MEDIUM',
                      'LOW',
                    ].map(_severityChip).toList(),
                  ),
                ),
                const SizedBox(height: 9),
                if (record == null)
                  const SizedBox.shrink()
                else if (findings.isEmpty)
                  const BackendEmptyCard(
                    message: 'Backend không trả findings cho lần quét này.',
                    icon: Icons.verified_outlined,
                  )
                else
                  ...visible.map(
                    (finding) => FindingCard(
                      finding: finding,
                      onTap: () {
                        widget.store.recordFindingViewed(finding);
                        openRiskDetailSheet(context, finding: finding);
                      },
                    ),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => widget.onNavigateTab(CloudGuardTab.history),
                  icon: const Icon(Icons.history),
                  label: const Text('Mở lịch sử quét'),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Security Score và mức độ nghiêm trọng được lấy từ Backend; ứng dụng không tính lại quy tắc hoặc điểm.',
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

  Widget _severityChip(String severity) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(severity == 'ALL' ? 'Tất cả' : severity),
      selected: _selectedSeverity == severity,
      onSelected: (_) => setState(() => _selectedSeverity = severity),
    ),
  );

  Future<void> _runScan() async {
    final result = await widget.store.runScan();
    if (!mounted) return;
    final message = result == null
        ? widget.store.scanError ?? 'Backend chưa trả kết quả quét.'
        : (widget.store.scanError ?? 'Backend đã trả kết quả quét mới.');
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _AnalysisSummary extends StatelessWidget {
  final ScanRecord record;

  const _AnalysisSummary({required this.record});

  @override
  Widget build(BuildContext context) {
    final isPartial = record.scanStatus?.toUpperCase() == 'PARTIAL';
    final statusColor = isPartial ? amber : green;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Lần quét: ${record.formattedTime}',
                  style: const TextStyle(
                    color: navy,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  scanStatusLabelVi(record.scanStatus),
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              Expanded(
                child: _SummaryValue(
                  label: 'Điểm bảo mật',
                  value: record.securityScore?.toString() ?? '—',
                ),
              ),
              Expanded(
                child: _SummaryValue(
                  label: 'Phát hiện',
                  value:
                      record.totalFindings?.toString() ??
                      '${record.findings.length}',
                ),
              ),
              Expanded(
                child: _SummaryValue(
                  label: 'Thời lượng',
                  value: record.durationSeconds == null
                      ? '—'
                      : '${record.durationSeconds!.toStringAsFixed(1)}s',
                ),
              ),
            ],
          ),
          if (record.scoreType != null) ...[
            const SizedBox(height: 9),
            Text(
              'Loại điểm: ${record.scoreType}',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 9),
          Row(
            children: [
              Icon(
                record.origin == ScanRecordOrigin.history ||
                        record.storageSaved == true
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_off_outlined,
                size: 17,
                color:
                    record.origin == ScanRecordOrigin.history ||
                        record.storageSaved == true
                    ? green
                    : amber,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  record.origin == ScanRecordOrigin.history
                      ? 'Đã đọc từ lịch sử quét'
                      : record.storageSaved == true
                      ? 'Backend xác nhận đã lưu lịch sử'
                      : 'Backend chưa xác nhận đã lưu lịch sử',
                  style: TextStyle(
                    color:
                        record.origin == ScanRecordOrigin.history ||
                            record.storageSaved == true
                        ? green
                        : amber,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          if (record.errors.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Lỗi/thiếu dữ liệu do Backend báo',
              style: TextStyle(
                color: navy,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 4),
            ...record.errors.map(
              (error) => Text(
                '• $error',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
            ),
          ],
          if (record.coverage != null) ...[
            const SizedBox(height: 12),
            CoverageSection(coverage: record.coverage),
          ],
          if (isPartial)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(
                'Kết quả PARTIAL không được diễn giải thành điểm 0 hoặc 100.',
                style: TextStyle(color: Color(0xFF92400E), fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _SummaryValue extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryValue({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: const TextStyle(
          color: navy,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
      Text(label, style: const TextStyle(color: muted, fontSize: 10)),
    ],
  );
}

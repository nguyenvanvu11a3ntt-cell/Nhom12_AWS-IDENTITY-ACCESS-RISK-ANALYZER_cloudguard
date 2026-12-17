import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/scan_history_models.dart';
import '../state/cloudguard_store.dart';
import '../theme/app_colors.dart';
import '../widgets/backend_state_widgets.dart';
import '../widgets/coverage_section.dart';
import '../widgets/risk_detail_sheet.dart';

class ScanHistoryPage extends StatelessWidget {
  final CloudGuardStore store;

  const ScanHistoryPage({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text(
            'Lịch sử quét',
            style: TextStyle(color: navy, fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.white,
          actions: [
            IconButton(
              tooltip: 'Làm mới lịch sử',
              onPressed: store.isLoadingHistory
                  ? null
                  : () => store.loadHistory(),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () => store.loadHistory(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Lịch sử Scanner Backend',
                style: TextStyle(
                  color: navy,
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Dữ liệu phân trang bằng cursor do Backend cung cấp',
                style: TextStyle(color: muted),
              ),
              if (store.historyError != null) ...[
                const SizedBox(height: 12),
                BackendErrorCard(
                  message: store.historyError!,
                  onRetry: () => store.loadHistory(),
                ),
              ],
              if (store.isLoadingHistory && store.history.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(34),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (store.history.isEmpty && store.historyError == null)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: BackendEmptyCard(
                    message: 'Backend chưa có lịch sử quét được lưu.',
                    icon: Icons.history_toggle_off,
                  ),
                )
              else if (store.history.isEmpty)
                const SizedBox.shrink()
              else ...[
                const SizedBox(height: 12),
                Text(
                  '${store.historyCount} bản ghi theo phản hồi Backend · ${store.history.length} đang hiển thị',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 8),
                ...store.history.map(
                  (record) => _HistoryCard(
                    record: record,
                    onTap: () => _openDetail(context, record),
                  ),
                ),
                if (store.historyHasMore) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: store.isLoadingHistory
                        ? null
                        : () => store.loadHistory(loadMore: true),
                    icon: store.isLoadingHistory
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.expand_more),
                    label: const Text('Tải thêm'),
                  ),
                ],
              ],
              const SizedBox(height: 18),
              const Text(
                'Ứng dụng chỉ dùng next_cursor do Backend trả về và không tự tạo cursor.',
                style: TextStyle(color: muted, fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openDetail(BuildContext context, ScanRecord record) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => _ScanDetailSheet(store: store, record: record),
    );
    unawaited(store.loadDetail(record));
  }
}

class _HistoryCard extends StatelessWidget {
  final ScanRecord record;
  final VoidCallback onTap;

  const _HistoryCard({required this.record, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final partial = record.scanStatus?.toUpperCase() == 'PARTIAL';
    final color = partial ? amber : green;
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.1),
          child: Icon(Icons.query_stats, color: color),
        ),
        title: Text(
          record.formattedTime,
          style: const TextStyle(color: navy, fontWeight: FontWeight.bold),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 9,
            runSpacing: 6,
            children: [
              Text(
                'Điểm: ${record.securityScore?.toString() ?? '—'}',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
              Text(
                'Phát hiện: ${record.totalFindings?.toString() ?? '—'}',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
              Text(
                scanStatusLabelVi(record.scanStatus),
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        trailing: const Icon(Icons.chevron_right, color: muted),
      ),
    );
  }
}

class _ScanDetailSheet extends StatefulWidget {
  final CloudGuardStore store;
  final ScanRecord record;

  const _ScanDetailSheet({required this.store, required this.record});

  @override
  State<_ScanDetailSheet> createState() => _ScanDetailSheetState();
}

class _ScanDetailSheetState extends State<_ScanDetailSheet> {
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final detail = widget.store.scanDetail;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.82,
              ),
              child: ListView(
                shrinkWrap: true,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Chi tiết lần quét',
                          style: TextStyle(
                            color: navy,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  Text(
                    widget.record.formattedTime,
                    style: const TextStyle(color: muted),
                  ),
                  const SizedBox(height: 12),
                  if (widget.store.isLoadingDetail && detail == null)
                    const Padding(
                      padding: EdgeInsets.all(26),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (widget.store.detailError != null)
                    BackendErrorCard(message: widget.store.detailError!),
                  if (detail != null) ...[
                    _DetailHeader(record: detail),
                    const SizedBox(height: 16),
                    const Text(
                      'Phát hiện rủi ro',
                      style: TextStyle(
                        color: navy,
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (detail.findings.isEmpty)
                      const BackendEmptyCard(
                        message: 'Backend không trả findings cho chi tiết này.',
                        icon: Icons.verified_outlined,
                      )
                    else
                      ...detail.findings.map(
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
          ),
        );
      },
    );
  }
}

class _DetailHeader extends StatelessWidget {
  final ScanRecord record;

  const _DetailHeader({required this.record});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _field('Mã lần quét', record.scanId),
        _field('Khóa lịch sử', record.scanKey),
        _field('Trạng thái', record.scanStatus),
        _field('Điểm bảo mật', record.securityScore?.toString()),
        _field('Loại điểm', record.scoreType),
        _field('Nguồn', record.source),
        if (record.origin == ScanRecordOrigin.history)
          _field('Nguồn lưu', 'Lịch sử quét')
        else
          _field('Xác nhận lưu', record.storageSaved?.toString()),
        if (record.coverage != null) ...[
          const SizedBox(height: 8),
          CoverageSection(coverage: record.coverage),
        ],
        if (record.errors.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text(
            'Lỗi Backend báo',
            style: TextStyle(color: navy, fontWeight: FontWeight.bold),
          ),
          ...record.errors.map(
            (error) => Text(
              '• $error',
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _field(String label, String? value) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 125,
            child: Text(
              label,
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                color: navy,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

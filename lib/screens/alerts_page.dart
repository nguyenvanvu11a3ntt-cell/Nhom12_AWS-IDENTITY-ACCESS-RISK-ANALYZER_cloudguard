import 'package:flutter/material.dart';
import '../models/risk_models.dart';
import '../state/cloudguard_store.dart';
import '../theme/app_colors.dart';
import '../widgets/common_widgets.dart';
import '../widgets/risk_detail_sheet.dart';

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
                RiskLevelBadge(level: current.severity),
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
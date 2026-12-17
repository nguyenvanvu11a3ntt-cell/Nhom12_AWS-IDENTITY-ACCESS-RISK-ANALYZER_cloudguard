import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Hiển thị các trường phạm vi mà Backend thực sự trả về.
class CoverageSection extends StatelessWidget {
  final Object? coverage;

  const CoverageSection({super.key, required this.coverage});

  static const _labels = <String, String>{
    'usersanalyzed': 'Số IAM Users đã phân tích',
    'usersanalysed': 'Số IAM Users đã phân tích',
    'analyzedusers': 'Số IAM Users đã phân tích',
    'totalusersanalyzed': 'Số IAM Users đã phân tích',
    'iamusersanalyzed': 'Số IAM Users đã phân tích',
    'userschecked': 'Số IAM Users đã kiểm tra',
    'standardrolesanalyzed': 'Số Standard Roles đã phân tích',
    'analyzedstandardroles': 'Số Standard Roles đã phân tích',
    'standardrolesanalysed': 'Số Standard Roles đã phân tích',
    'standardroleschecked': 'Số Standard Roles đã kiểm tra',
    'managedpolicieschecked': 'Số Managed Policies đã kiểm tra',
    'policieschecked': 'Số Policies đã kiểm tra',
    'policiesanalyzed': 'Số Policies đã phân tích',
    'customermanagedpolicieschecked':
        'Số Customer Managed Policies đã kiểm tra',
    'customermanagedpoliciesanalyzed':
        'Số Customer Managed Policies đã phân tích',
    'rolesskipped': 'Số Roles được bỏ qua',
    'skippedroles': 'Roles được bỏ qua',
    'skippedrolecount': 'Số Roles được bỏ qua',
    'rolesskippedcount': 'Số Roles được bỏ qua',
    'groupsanalyzed': 'Số Groups đã phân tích',
    'groupscovered': 'Phạm vi phân tích Groups',
    'groups': 'Phạm vi phân tích Groups',
    'groupanalysis': 'Phạm vi phân tích Groups',
    'grouppolicyanalysis': 'Phạm vi chính sách Groups',
    'limitations': 'Giới hạn bộ phân tích',
    'limitationsnotes': 'Giới hạn bộ phân tích',
    'skippedresources': 'Tài nguyên được bỏ qua',
    'skippedobjects': 'Đối tượng được bỏ qua',
    'skipped': 'Đối tượng được bỏ qua',
    'effectivepermissions': 'Phạm vi quyền hiệu lực',
  };

  String _label(String key) {
    final normalized = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final known = _labels[normalized];
    if (known != null) return known;
    final words = key
        .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .trim();
    return words.isEmpty
        ? 'Thông tin bổ sung'
        : '${words[0].toUpperCase()}${words.substring(1)}';
  }

  Widget _entry(String label, Object? value) {
    if (value is Map || value is List) {
      final entries = value is Map
          ? value.entries
                .map((e) => MapEntry(e.key.toString(), e.value))
                .toList()
          : (value as List)
                .asMap()
                .entries
                .map((e) => MapEntry('Mục ${e.key + 1}', e.value))
                .toList();
      return Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(label, style: const TextStyle(color: navy, fontSize: 13)),
          subtitle: Text(
            '${entries.length} mục',
            style: const TextStyle(color: muted),
          ),
          children: [
            for (final entry in entries)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: _entry(_label(entry.key), entry.value),
              ),
          ],
        ),
      );
    }
    final text = value == null
        ? 'Chưa được cung cấp'
        : value is bool
        ? (value ? 'Có' : 'Không')
        : value.toString();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: navy,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          SelectableText(
            text,
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Phạm vi phân tích',
        style: TextStyle(color: navy, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 4),
      if (coverage is Map && (coverage as Map).isNotEmpty)
        for (final entry in (coverage as Map).entries)
          _entry(_label(entry.key.toString()), entry.value)
      else if (coverage == null ||
          (coverage is Map && (coverage as Map).isEmpty))
        const Text(
          'Backend chưa cung cấp phạm vi phân tích.',
          style: TextStyle(color: muted),
        )
      else
        _entry('Thông tin phạm vi', coverage),
      const SizedBox(height: 6),
      const Text(
        'Phạm vi phụ thuộc dữ liệu Backend cung cấp. CloudGuard chưa phân tích toàn bộ quyền hiệu lực.',
        style: TextStyle(color: muted, fontSize: 11),
      ),
    ],
  );
}

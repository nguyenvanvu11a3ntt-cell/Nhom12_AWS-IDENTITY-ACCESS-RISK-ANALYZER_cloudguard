import 'package:material_ui/material_ui.dart';

import '../models/iam_inventory_models.dart';
import '../state/cloudguard_store.dart';
import '../theme/app_colors.dart';
import '../widgets/backend_state_widgets.dart';

class UsersPage extends StatefulWidget {
  final CloudGuardStore store;

  const UsersPage({super.key, required this.store});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final TextEditingController _searchController = TextEditingController();
  IamResourceKind _selectedKind = IamResourceKind.user;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<IamInventoryItem> _itemsFor(IamInventory? inventory) {
    if (inventory == null) return const <IamInventoryItem>[];
    final items = switch (_selectedKind) {
      IamResourceKind.user => inventory.users,
      IamResourceKind.role => inventory.roles,
      IamResourceKind.group => inventory.groups,
      IamResourceKind.policy => inventory.policies,
    };
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return items;
    return items
        .where((item) {
          return item.name.toLowerCase().contains(query) ||
              item.arn.toLowerCase().contains(query) ||
              (item.path?.toLowerCase().contains(query) ?? false) ||
              (item.description?.toLowerCase().contains(query) ?? false) ||
              (item.roleType?.toLowerCase().contains(query) ?? false);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final inventory = widget.store.inventory;
        final items = _itemsFor(inventory);
        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Kiểm kê IAM',
              style: TextStyle(color: navy, fontWeight: FontWeight.bold),
            ),
            backgroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: 'Làm mới kiểm kê',
                onPressed: widget.store.isLoadingInventory
                    ? null
                    : widget.store.loadInventory,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: widget.store.loadInventory,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Tài nguyên AWS IAM',
                  style: TextStyle(
                    color: navy,
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Kiểm kê trực tiếp từ Scanner Backend · Chỉ Admin',
                  style: TextStyle(color: muted),
                ),
                if (inventory?.timestamp != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Thời điểm backend: ${inventory!.timestamp}',
                    style: const TextStyle(color: muted, fontSize: 11),
                  ),
                ],
                if (widget.store.inventoryError != null) ...[
                  const SizedBox(height: 12),
                  BackendErrorCard(
                    message: widget.store.inventoryError!,
                    onRetry: widget.store.loadInventory,
                  ),
                ],
                const SizedBox(height: 14),
                if (inventory != null)
                  _InventorySummary(summary: inventory.summary),
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _kindChip(IamResourceKind.user, 'Người dùng'),
                      _kindChip(IamResourceKind.role, 'Vai trò'),
                      _kindChip(IamResourceKind.group, 'Nhóm'),
                      _kindChip(IamResourceKind.policy, 'Chính sách'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Tìm theo tên, ARN, path hoặc loại...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.close),
                          ),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (widget.store.isLoadingInventory && inventory == null)
                  const Padding(
                    padding: EdgeInsets.all(35),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (inventory == null)
                  const BackendEmptyCard(
                    message: 'Chưa tải được kiểm kê IAM từ Backend. Hãy thử làm mới; ứng dụng không hiển thị dữ liệu mẫu thay thế.',
                  )
                else if (items.isEmpty)
                  BackendEmptyCard(
                    icon: Icons.search_off,
                    message: _searchController.text.isEmpty
                        ? 'AWS không trả về tài nguyên thuộc nhóm này.'
                        : 'Không tìm thấy tài nguyên phù hợp.',
                  )
                else ...[
                  Text(
                    '${items.length} tài nguyên từ AWS',
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  ...items.map(
                    (item) => _InventoryItemCard(
                      item: item,
                      onTap: () => _showDetails(item),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _kindChip(IamResourceKind kind, String label) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: _selectedKind == kind,
      onSelected: (_) => setState(() => _selectedKind = kind),
    ),
  );

  void _showDetails(IamInventoryItem item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        item.name,
                        style: const TextStyle(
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
                  item.kindLabel,
                  style: const TextStyle(
                    color: blue,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                _detailRow('ID', item.id),
                _detailRow('ARN', item.arn),
                if (item.path != null) _detailRow('Đường dẫn', item.path!),
                if (item.roleType != null)
                  _detailRow('Loại vai trò', _roleTypeLabel(item.roleType!)),
                if (item.createdAt != null)
                  _detailRow('Tạo lúc', item.createdAt!),
                if (item.attachmentCount != null)
                  _detailRow('Số lần gắn', '${item.attachmentCount}'),
                if (item.defaultVersion != null)
                  _detailRow('Phiên bản mặc định', item.defaultVersion!),
                if (item.description != null &&
                    item.description!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Mô tả',
                    style: TextStyle(color: navy, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 5),
                  SelectableText(
                    item.description!,
                    style: const TextStyle(color: muted, height: 1.4),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 135,
          child: Text(label, style: const TextStyle(color: muted)),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: const TextStyle(color: navy, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  String _roleTypeLabel(String value) => switch (value.toUpperCase()) {
    'SERVICE_LINKED' => 'Vai trò liên kết dịch vụ',
    'AWS_SYSTEM' => 'Vai trò hệ thống AWS',
    'STANDARD' => 'Vai trò tiêu chuẩn',
    _ => value,
  };
}

class _InventorySummary extends StatelessWidget {
  final IamInventorySummary summary;

  const _InventorySummary({required this.summary});

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      _SummaryCard(label: 'Người dùng', value: summary.totalUsers),
      _SummaryCard(label: 'Vai trò', value: summary.totalRoles),
      _SummaryCard(label: 'Nhóm', value: summary.totalGroups),
      _SummaryCard(label: 'Chính sách', value: summary.totalPolicies),
    ],
  );
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final int? value;

  const _SummaryCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: (MediaQuery.sizeOf(context).width - 47) / 2,
    child: Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE2E8F0)),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: muted, fontSize: 12),
            ),
          ),
          Text(
            value?.toString() ?? '—',
            style: const TextStyle(
              color: navy,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    ),
  );
}

class _InventoryItemCard extends StatelessWidget {
  final IamInventoryItem item;
  final VoidCallback onTap;

  const _InventoryItemCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final type = item.roleType;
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
          backgroundColor: const Color(0xFFEFF6FF),
          child: Icon(_icon(item.kind), color: blue),
        ),
        title: Text(
          item.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: navy, fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.arn.isEmpty ? item.kindLabel : item.arn,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: muted, fontSize: 11),
            ),
            if (type != null) ...[
              const SizedBox(height: 5),
              Text(
                type,
                style: const TextStyle(
                  color: blue,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
        trailing: const Icon(Icons.chevron_right, color: muted),
      ),
    );
  }

  IconData _icon(IamResourceKind kind) => switch (kind) {
    IamResourceKind.user => Icons.person_outline,
    IamResourceKind.role => Icons.admin_panel_settings_outlined,
    IamResourceKind.group => Icons.groups_outlined,
    IamResourceKind.policy => Icons.policy_outlined,
  };
}

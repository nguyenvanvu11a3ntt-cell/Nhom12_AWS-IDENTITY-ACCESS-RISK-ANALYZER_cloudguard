import 'package:flutter/material.dart';
import '../models/risk_models.dart';
import '../state/cloudguard_store.dart';
import '../theme/app_colors.dart';
import '../widgets/common_widgets.dart';
import '../widgets/risk_detail_sheet.dart';

class UsersPage extends StatefulWidget {
  final CloudGuardStore store;
  const UsersPage({super.key, required this.store});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final TextEditingController searchController = TextEditingController();
  String selectedFilter = 'All';

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  List<IamUser> get filteredUsers {
    final query = searchController.text.trim().toLowerCase();
    return widget.store.users.where((user) {
      final assessment = widget.store.assessmentFor(user);
      final matchesQuery = user.name.toLowerCase().contains(query) ||
          user.group.toLowerCase().contains(query) ||
          user.accessLevel.toLowerCase().contains(query);
      final matchesFilter = selectedFilter == 'All' ||
          (selectedFilter == 'High Risk' && assessment.score >= 40) ||
          (selectedFilter == 'MFA Enabled' && user.mfaEnabled) ||
          (selectedFilter == 'MFA Disabled' && !user.mfaEnabled);
      return matchesQuery && matchesFilter;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final users = filteredUsers;
        return Scaffold(
          appBar: AppBar(
            title: const Text('IAM Users',
                style:
                TextStyle(color: navy, fontWeight: FontWeight.bold)),
            backgroundColor: Colors.white,
            elevation: 0,
            actions: [
              TextButton.icon(
                onPressed: () {
                  widget.store.resetDemoData();
                  showMessage(context, 'Đã đặt lại dữ liệu IAM mẫu ban đầu.');
                },
                icon: const Icon(Icons.restart_alt, size: 18),
                label: const Text('Đặt lại'),
              ),
              IconButton(
                tooltip: 'Thông tin dữ liệu',
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Dữ liệu Demo'),
                    content: const Text(
                        'Bấm vào từng tài khoản để xem Risk Detail (điểm /100, nguyên nhân, khuyến nghị) và mô phỏng khắc phục.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Đóng'),
                      ),
                    ],
                  ),
                ),
                icon: const Icon(Icons.info_outline),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('User Management',
                  style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                      color: navy)),
              const SizedBox(height: 5),
              const Text(
                  'Theo dõi tài khoản, Smart Risk Score và Risk Detail chi tiết',
                  style: TextStyle(color: muted)),
              const SizedBox(height: 16),
              const DemoBanner(),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: MiniSummaryCard(
                      title: 'Total Users',
                      value: '${widget.store.totalUsers}',
                      icon: Icons.people_alt_outlined,
                      color: blue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MiniSummaryCard(
                      title: 'High Risk',
                      value: '${widget.store.highRiskUsers}',
                      icon: Icons.warning_amber_rounded,
                      color: red,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MiniSummaryCard(
                      title: 'MFA Active',
                      value: '${widget.store.mfaEnabledUsers}',
                      icon: Icons.verified_user_outlined,
                      color: green,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                controller: searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Tìm theo username, nhóm hoặc quyền...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: searchController.text.isEmpty
                      ? null
                      : IconButton(
                    onPressed: () {
                      searchController.clear();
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
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip('All'),
                    _filterChip('High Risk'),
                    _filterChip('MFA Enabled'),
                    _filterChip('MFA Disabled'),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Danh sách tài khoản',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: navy)),
                  Text('${users.length} kết quả',
                      style: const TextStyle(color: muted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 10),
              if (users.isEmpty)
                const EmptyState(
                    message: 'Không tìm thấy tài khoản phù hợp.')
              else
                ...users.map((user) => UserCard(
                  user: user,
                  assessment: widget.store.assessmentFor(user),
                  onTap: () => openRiskDetailSheet(
                    context,
                    store: widget.store,
                    userId: user.userId,
                  ),
                )),
            ],
          ),
        );
      },
    );
  }

  Widget _filterChip(String label) {
    final selected = selectedFilter == label;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => selectedFilter = label),
        showCheckmark: false,
        selectedColor: const Color(0xFFDBEAFE),
      ),
    );
  }
}
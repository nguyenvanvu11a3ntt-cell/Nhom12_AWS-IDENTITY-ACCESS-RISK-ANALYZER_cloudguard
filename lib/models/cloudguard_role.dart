enum CloudGuardRole { admin, auditor, none }

extension CloudGuardRoleLabels on CloudGuardRole {
  String get label => switch (this) {
    CloudGuardRole.admin => 'Quản trị viên',
    CloudGuardRole.auditor => 'Kiểm toán viên',
    CloudGuardRole.none => 'Không có quyền Scanner',
  };

  bool get canInventory => this == CloudGuardRole.admin;
  bool get canScan => this == CloudGuardRole.admin;
  bool get canViewResults =>
      this == CloudGuardRole.admin || this == CloudGuardRole.auditor;
}

CloudGuardRole cloudGuardRoleFromGroups(Iterable<String> groups) {
  final groupSet = groups.toSet();
  if (groupSet.contains('CloudGuard-Admins')) return CloudGuardRole.admin;
  if (groupSet.contains('CloudGuard-Auditors')) return CloudGuardRole.auditor;
  return CloudGuardRole.none;
}

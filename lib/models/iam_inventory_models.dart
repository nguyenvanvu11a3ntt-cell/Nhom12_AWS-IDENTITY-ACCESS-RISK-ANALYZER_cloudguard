import 'json_value.dart';

class IamInventorySummary {
  final int? totalUsers;
  final int? totalRoles;
  final int? totalGroups;
  final int? totalPolicies;
  final int? serviceLinkedRoles;
  final int? awsSystemRoles;
  final int? standardRoles;

  const IamInventorySummary({
    this.totalUsers,
    this.totalRoles,
    this.totalGroups,
    this.totalPolicies,
    this.serviceLinkedRoles,
    this.awsSystemRoles,
    this.standardRoles,
  });

  factory IamInventorySummary.fromJson(Object? json) {
    final map = readJsonMap(json);
    return IamInventorySummary(
      totalUsers: readInt(map['total_users']),
      totalRoles: readInt(map['total_roles']),
      totalGroups: readInt(map['total_groups']),
      totalPolicies: readInt(map['total_policies']),
      serviceLinkedRoles: readInt(map['service_linked_roles']),
      awsSystemRoles: readInt(map['aws_system_roles']),
      standardRoles: readInt(map['standard_roles']),
    );
  }
}

enum IamResourceKind { user, role, group, policy }

class IamInventoryItem {
  final IamResourceKind kind;
  final String id;
  final String name;
  final String arn;
  final String? createdAt;
  final String? path;
  final String? description;
  final String? roleType;
  final int? attachmentCount;
  final String? defaultVersion;

  const IamInventoryItem({
    required this.kind,
    required this.id,
    required this.name,
    required this.arn,
    this.createdAt,
    this.path,
    this.description,
    this.roleType,
    this.attachmentCount,
    this.defaultVersion,
  });

  factory IamInventoryItem.fromJson(
    Object? json, {
    required IamResourceKind kind,
  }) {
    final map = readJsonMap(json);
    final arn = readString(map['arn']) ?? '';
    final name = readString(map['name']) ?? arn.split('/').last;
    return IamInventoryItem(
      kind: kind,
      id: readString(map['id']) ?? arn,
      name: name.isEmpty ? 'Không có tên' : name,
      arn: arn,
      createdAt: readString(map['created_at']),
      path: readString(map['path']),
      description: readString(map['description']),
      roleType: readString(map['type']),
      attachmentCount: readInt(map['attachment_count']),
      defaultVersion: readString(map['default_version']),
    );
  }

  String get kindLabel => switch (kind) {
    IamResourceKind.user => 'Người dùng IAM',
    IamResourceKind.role => 'Vai trò IAM',
    IamResourceKind.group => 'Nhóm IAM',
    IamResourceKind.policy => 'Chính sách do khách hàng quản lý',
  };
}

class IamInventory {
  final IamInventorySummary summary;
  final List<IamInventoryItem> users;
  final List<IamInventoryItem> roles;
  final List<IamInventoryItem> groups;
  final List<IamInventoryItem> policies;
  final String? timestamp;
  final String? source;

  const IamInventory({
    required this.summary,
    required this.users,
    required this.roles,
    required this.groups,
    required this.policies,
    this.timestamp,
    this.source,
  });

  factory IamInventory.fromJson(Object? json) {
    final map = readJsonMap(json);
    List<IamInventoryItem> readItems(String key, IamResourceKind kind) =>
        readJsonMapList(map[key])
            .map((item) => IamInventoryItem.fromJson(item, kind: kind))
            .toList(growable: false);

    return IamInventory(
      summary: IamInventorySummary.fromJson(map['summary']),
      users: readItems('users', IamResourceKind.user),
      roles: readItems('roles', IamResourceKind.role),
      groups: readItems('groups', IamResourceKind.group),
      policies: readItems('policies', IamResourceKind.policy),
      timestamp: readString(map['timestamp']),
      source: readString(map['source']),
    );
  }
}

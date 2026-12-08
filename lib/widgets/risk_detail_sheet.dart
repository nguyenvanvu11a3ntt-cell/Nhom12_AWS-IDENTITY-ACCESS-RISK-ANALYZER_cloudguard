import 'package:flutter/material.dart';
import '../models/risk_models.dart';
import '../state/cloudguard_store.dart';
import '../theme/app_colors.dart';
import 'common_widgets.dart';

void openRiskDetailSheet(
    BuildContext context, {
      required CloudGuardStore store,
      required String userId,
    }) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final assessment =
            store.assessmentByUserId(userId) ?? store.assessments.first;
        final currentUser = assessment.user;
        final levelColor = riskLevelColor(assessment.level);
        final activityValue = kActivityPresets.contains(currentUser.lastActivity)
            ? currentUser.lastActivity
            : 'Hôm nay, vừa cập nhật';

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            12,
            20,
            24 + MediaQuery.of(context).viewInsets.bottom,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.black12,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 25,
                        backgroundColor: levelColor.withValues(alpha: 0.12),
                        child: Text(
                          currentUser.name[0].toUpperCase(),
                          style: TextStyle(
                            color: levelColor,
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Risk Detail · Chi tiết rủi ro',
                              style: TextStyle(
                                color: muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              currentUser.name,
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                                color: navy,
                              ),
                            ),
                            Text(
                              '${currentUser.group} · ${currentUser.accessLevel}',
                              style: const TextStyle(color: muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      RiskLevelBadge(level: assessment.level),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Điểm rủi ro (Smart Risk Score)',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: navy,
                                fontSize: 14,
                              ),
                            ),
                            Text(
                              '${assessment.score} / 100',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: levelColor,
                                fontSize: 18,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Mức độ nghiêm trọng: ${assessment.level} (${riskLevelLabelVi(assessment.level)})',
                          style: TextStyle(
                            color: levelColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: assessment.score / 100,
                            minHeight: 9,
                            backgroundColor: const Color(0xFFE2E8F0),
                            color: levelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Nguyên nhân làm tăng điểm',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: navy,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (assessment.factors.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: const Text(
                        'Tài khoản không có yếu tố nào bị cộng điểm rủi ro (0/100 - LOW).',
                        style: TextStyle(color: green, fontSize: 12),
                      ),
                    )
                  else
                    ...assessment.factors.map(
                          (factor) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: levelColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '+${factor.points}đ',
                                style: TextStyle(
                                  color: levelColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    factor.label,
                                    style: const TextStyle(
                                      color: navy,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    factor.detail,
                                    style: const TextStyle(
                                      color: muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  const Text(
                    'Khuyến nghị khắc phục',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: navy,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...assessment.recommendations.map(
                        (rec) => Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.shield_outlined,
                            color: red,
                            size: 18,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              rec,
                              style: const TextStyle(
                                color: Color(0xFF991B1B),
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Mô phỏng khắc phục & cấu hình IAM',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: navy,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Kích hoạt xác thực đa yếu tố (MFA)',
                            style: TextStyle(fontSize: 13, color: navy),
                          ),
                          subtitle: Text(
                            currentUser.mfaEnabled
                                ? 'Đang bật (giảm 25 điểm rủi ro)'
                                : 'Đang tắt (+25 điểm rủi ro)',
                            style: const TextStyle(fontSize: 11, color: muted),
                          ),
                          value: currentUser.mfaEnabled,
                          onChanged: (value) => store.updateUserSecurity(
                            currentUser.userId,
                            mfaEnabled: value,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Quyền truy cập (Access Level)',
                          style: TextStyle(
                            fontSize: 12,
                            color: navy,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: kAccessLevels.map((lvl) {
                            return ChoiceChip(
                              label: Text(lvl),
                              selected: currentUser.accessLevel == lvl,
                              onSelected: (_) => store.updateUserSecurity(
                                currentUser.userId,
                                accessLevel: lvl,
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Mô phỏng trạng thái hoạt động',
                          style: TextStyle(
                            fontSize: 12,
                            color: navy,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          initialValue: activityValue,
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: Color(0xFFCBD5E1),
                              ),
                            ),
                          ),
                          items: kActivityPresets
                              .map((preset) => DropdownMenuItem<String>(
                            value: preset,
                            child: Text(
                              preset,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ))
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              store.updateUserSecurity(
                                currentUser.userId,
                                lastActivity: value,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  detailRow('User ID', currentUser.userId),
                  detailRow('Nhóm', currentUser.group),
                  detailRow('Quyền truy cập', currentUser.accessLevel),
                  detailRow(
                    'MFA',
                    currentUser.mfaEnabled ? 'Đã bật' : 'Chưa bật',
                  ),
                  detailRow('Hoạt động gần nhất', currentUser.lastActivity),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: const Text('Đóng chi tiết rủi ro'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
import 'package:drone_academy/models/organization_tree.dart';
import 'package:flutter/material.dart';
import 'personnel_table/personnel_table_models.dart';
import 'personnel_table/personnel_table_screen.dart';

export 'personnel_table/personnel_table_models.dart';

class OrgPersonnelTablePdfService {
  /// فتح شاشة التقرير الجدولي الشامل بملء الشاشة
  static Future<void> openPrintWizard({
    required BuildContext context,
    required List<UserMap> users,
    required String reportTitle,
    String? subtitle,
    OrganizationTree? tree,
    String? branchRootId,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PersonnelTableReportScreen(
          users: users,
          reportTitle: reportTitle,
          subtitle: subtitle,
          tree: tree,
          branchRootId: branchRootId,
        ),
      ),
    );
  }
}
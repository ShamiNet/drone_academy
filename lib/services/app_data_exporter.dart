import 'package:flutter/material.dart';

/// Legacy entry point routes to the verified export/restore workflow.
class AppDataExporter {
  static Future<void> exportAllApiData(BuildContext context) async {
    await Navigator.of(context).pushNamed('/data_operations');
  }
}

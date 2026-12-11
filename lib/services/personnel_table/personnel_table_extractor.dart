import 'package:drone_academy/models/personnel_report_entry.dart';
import 'package:intl/intl.dart';
import 'personnel_table_models.dart';

class PersonnelTableExtractor {
  static String sanitizeForPdf(String text) {
    return text
        .replaceAll(
          RegExp(r'[\u{1F000}-\u{1FAFF}\uFE0F\u200D]', unicode: true),
          '',
        )
        .replaceAll('←', 'إلى')
        .replaceAll('→', 'إلى')
        .trim();
  }

  static String normalizeFilterText(dynamic raw) {
    final s = (raw ?? '').toString().trim();
    return s.isEmpty ? 'غير محدد' : s;
  }

  static DateTime? parseCreatedAt(UserMap user) {
    final raw = user['createdAt'] ?? user['joinedAt'] ?? user['created_at'];
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    if (raw is int) {
      return raw > 1000000000000
          ? DateTime.fromMillisecondsSinceEpoch(raw)
          : DateTime.fromMillisecondsSinceEpoch(raw * 1000);
    }
    if (raw is String) return DateTime.tryParse(raw.trim());
    try {
      final dynamic dyn = raw;
      final dt = dyn.toDate();
      if (dt is DateTime) return dt;
    } catch (_) {}
    return null;
  }

  static String? extractBrigadeLabel(UserMap u, PersonnelReportEntry entry) {
    final unit = entry.unit;
    final unitType = (u['unitType'] ?? '').toString().trim().toLowerCase();
    if (unit == 'المركزية' || unit.startsWith('المركزية / ')) {
      return 'المركزية';
    }
    if (unit.startsWith('اللواء') ||
        unit == 'المدفعية' ||
        unit == 'ألوية / غير محدد' ||
        unitType == 'liwa') {
      return unit;
    }
    return null;
  }

  static String? extractSariyaLabel(UserMap u, PersonnelReportEntry entry) {
    final unit = entry.unit;
    final group = (u['groupName'] ?? '').toString().trim();
    if (unit.startsWith('المركزية / ')) {
      return unit.replaceFirst('المركزية / ', '').trim();
    }
    if (unit == 'المركزية') {
      return group.isNotEmpty ? group : 'المركزية (عام)';
    }
    if (group.contains('سرية')) return group;
    return null;
  }

  static String cellValue(UserMap user, PersonnelTableColumn col) {
    final entry = PersonnelReportEntry(user);
    String clean(dynamic v) {
      final s = (v ?? '').toString().trim();
      return s.isEmpty ? '-' : s;
    }

    switch (col) {
      case PersonnelTableColumn.militaryNumber:
        return clean(user['militaryNumber']);
      case PersonnelTableColumn.fullName:
        return entry.name;
      case PersonnelTableColumn.nickname:
        return clean(user['nickname']);
      case PersonnelTableColumn.unit:
        return entry.unit;
      case PersonnelTableColumn.groupName:
        return clean(user['groupName']);
      case PersonnelTableColumn.specialization:
        return clean(user['specialization']);
      case PersonnelTableColumn.attribute:
        return clean(user['attribute']);
      case PersonnelTableColumn.job:
        return clean(user['job']);
      case PersonnelTableColumn.level:
        return entry.level;
      case PersonnelTableColumn.role:
        return entry.role;
      case PersonnelTableColumn.contact:
        final phone = (user['phoneSyria'] ?? '').toString().trim();
        final wa = (user['whatsapp'] ?? '').toString().trim();
        if (phone.isNotEmpty && wa.isNotEmpty && phone != wa) {
          return '$phone / $wa';
        }
        return phone.isNotEmpty ? phone : (wa.isNotEmpty ? wa : '-');
      case PersonnelTableColumn.joinDate:
        final dt = parseCreatedAt(user);
        return dt == null ? '-' : DateFormat('yyyy/MM/dd').format(dt);
      case PersonnelTableColumn.age:
        return clean(user['age']);
      case PersonnelTableColumn.maritalStatus:
        final ms = (user['maritalStatus'] ?? '').toString();
        if (ms == 'married') return 'متزوج';
        if (ms == 'single') return 'أعزب';
        return '-';
      case PersonnelTableColumn.recommendation:
        return clean(user['recommendation']);
    }
  }
}
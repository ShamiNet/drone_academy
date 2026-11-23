import 'package:drone_academy/utils/organization_mapping.dart';

class PersonnelReportEntry {
  PersonnelReportEntry(this.data);

  final Map<String, dynamic> data;

  String get name =>
      _text('displayName').isEmpty ? 'اسم غير محدد' : _text('displayName');
  int? get levelNumber {
    final value = int.tryParse(_text('level'));
    return value != null && value > 0 ? value : null;
  }

  String get level => levelNumber == null ? 'غير محدد' : 'المستوى $levelNumber';

  String get role => switch (_text('role').toLowerCase()) {
    'owner' => 'مالك',
    'admin' => 'مدير',
    'trainer' => 'مدرب',
    'trainee' => 'متدرب',
    _ => 'غير محدد',
  };

  String get unit {
    final type = _text('unitType').toLowerCase();
    final affiliation = affiliationFromDivision(_text('division'));
    final code = affiliation.isEmpty
        ? _text('affiliation').toLowerCase()
        : affiliation;
    if (type == 'markazia') {
      final section = switch (code) {
        'first' => 'السرية الأولى',
        'second' => 'السرية الثانية',
        'third' => 'السرية الثالثة',
        'fourth' => 'السرية الرابعة',
        'administrative' => 'إداري',
        _ => '',
      };
      return section.isEmpty ? 'المركزية' : 'المركزية / $section';
    }
    final division = divisionLabelFromUser(data);
    if (division.isNotEmpty) return division;
    return type == 'liwa' ? 'ألوية / غير محدد' : 'غير محدد';
  }

  List<String> get missingFields => [
    if (_text('displayName').isEmpty ||
        {
          'no name',
          'unknown',
          'غير محدد',
        }.contains(_text('displayName').toLowerCase()))
      'الاسم',
    if (_text('unitType').isEmpty) 'نوع الوحدة',
    if (unit == 'غير محدد' || unit == 'ألوية / غير محدد') 'التبعية',
    if (_text('specialization').isEmpty) 'التخصص',
    if ([
      'phoneSyria',
      'whatsapp',
      'telegram',
    ].every((key) => _text(key).isEmpty))
      'وسيلة تواصل',
  ];

  String _text(String key) => normalizeOrganizationValue(data[key]);
}

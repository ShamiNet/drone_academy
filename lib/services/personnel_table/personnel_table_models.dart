typedef UserMap = Map<String, dynamic>;

enum PersonnelTableColumn {
  militaryNumber('الرقم العسكري', true, 0.95, false),
  fullName('الاسم الكامل', true, 1.90, true),
  nickname('اللقب', true, 1.15, true),
  unit('الوحدة / التبعية', true, 1.25, true),
  groupName('المجموعة', true, 1.40, true),
  specialization('الاختصاص', true, 1.40, true),
  attribute('الصفة', true, 1.05, true),
  job('العمل', true, 1.15, true),
  level('المستوى', true, 0.90, false),
  role('الدور', false, 0.75, false),
  contact('التواصل', false, 1.35, false),
  joinDate('تاريخ الانضمام', false, 0.95, false),
  age('العمر', false, 0.55, false),
  maritalStatus('الحالة الاجتماعية', false, 0.75, false),
  recommendation('التزكية', false, 0.95, true);

  final String label;
  final bool defaultSelected;
  final double flexWeight;
  final bool isWideText;

  const PersonnelTableColumn(
    this.label,
    this.defaultSelected,
    this.flexWeight,
    this.isWideText,
  );
}

enum PersonnelSortOption {
  hierarchy('التسلسل الهرمي للشجرة'),
  levelDesc('المستوى (الأعلى إلى الأدنى: 3 - 1)'),
  levelAsc('المستوى (الأدنى إلى الأعلى: 1 - 3)'),
  saraya('السرايا (الأولى إلى الرابعة والمجموعات)'),
  centralAndAlwiya('المركزية والألوية (المركزية أولاً ثم الألوية)'),
  alwiyaAndCentral('الألوية والمركزية (الألوية أولاً ثم المركزية)'),
  oldestFirst('بالأقدم (تاريخ الانضمام)'),
  newestFirst('بالأحدث (تاريخ الانضمام)'),
  unitAndName('الوحدة ثم الاسم أبجدياً');

  final String label;
  const PersonnelSortOption(this.label);
}

enum PersonnelStatusFilter {
  all('الكل'),
  alwiyaOnly('الألوية فقط'),
  sarayaOnly('سرايا المركزية فقط'),
  complete('مكتملو البيانات'),
  incomplete('ناقصو البيانات'),
  hasMilitaryId('لديهم رقم عسكري'),
  noMilitaryId('بدون رقم عسكري');

  final String label;
  const PersonnelStatusFilter(this.label);
}
import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../services/report_arabic_font.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/personnel_report_entry.dart';
import '../services/api_service.dart';
import '../utils/admin_access.dart';
import 'user_details_screen.dart';

class PersonnelReportsScreen extends StatefulWidget {
  const PersonnelReportsScreen({super.key, this.users});

  final List<dynamic>? users;

  @override
  State<PersonnelReportsScreen> createState() => _PersonnelReportsScreenState();
}

class _PersonnelReportsScreenState extends State<PersonnelReportsScreen> {
  late final Future<List<dynamic>> _users;
  late final String _alertKey;
  String? _unit;
  int _level = 0;

  String get _levelLabel => switch (_level) {
    0 => 'جميع المستويات',
    -1 => 'غير محدد',
    _ => 'المستوى $_level',
  };
  bool _alert = false;
  bool _onlyIncomplete = false;
  bool _includeDetails = true;
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    final actor = ApiService.currentUser;
    _alertKey = 'personnel_report_alert_${actor?['uid'] ?? actor?['id'] ?? ''}';
    _users = AdminAccess.isAdmin(actor)
        ? widget.users == null
              ? ApiService().getUsers(forceRefresh: true)
              : Future.value(widget.users)
        : Future.value([]);
    _loadPreference();
  }

  Future<void> _loadPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() => _alert = prefs.getBool(_alertKey) ?? false);
  }

  static const _centralGroup = 'المركزية بكل أقسامها';

  bool _matchesUnit(PersonnelReportEntry row) =>
      _unit == null ||
      row.unit == _unit ||
      (_unit == _centralGroup &&
          (row.unit == 'المركزية' || row.unit.startsWith('المركزية / ')));

  Map<String, List<PersonnelReportEntry>> _group(
    List<PersonnelReportEntry> rows,
  ) {
    final groups = <String, List<PersonnelReportEntry>>{};
    for (final row in rows) {
      groups.putIfAbsent(row.unit, () => []).add(row);
    }
    return groups;
  }

  Future<void> _print(
    List<PersonnelReportEntry> rows, {
    required bool download,
  }) async {
    if (_printing ||
        rows.isEmpty ||
        !AdminAccess.isAdmin(ApiService.currentUser)) {
      return;
    }
    final details = _includeDetails;
    final missing = _alert || _onlyIncomplete;
    final scope = [
      _unit ?? 'جميع الوحدات',
      _levelLabel,
      if (_onlyIncomplete) 'ملفات ناقصة فقط',
    ].join(' | ');
    setState(() => _printing = true);
    try {
      final font = ReportArabicFont(
        await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
      );
      final groups = _group(rows);
      final document = pw.Document();
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          maxPages: 200,
          theme: pw.ThemeData.withFont(base: font, bold: font),
          textDirection: pw.TextDirection.rtl,
          margin: const pw.EdgeInsets.fromLTRB(34, 32, 34, 32),
          header: (_) => pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 16),
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 14,
            ),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#10283D'),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'أكاديمية الدرون  /  إدارة المستخدمين',
                  style: pw.TextStyle(
                    fontSize: 10,
                    color: PdfColor.fromHex('#77DDD0'),
                  ),
                ),
                pw.Text(
                  'تقرير المستخدمين والوحدات',
                  style: const pw.TextStyle(
                    fontSize: 21,
                    color: PdfColors.white,
                  ),
                ),
                pw.Text(
                  scope,
                  style: const pw.TextStyle(
                    fontSize: 10,
                    color: PdfColors.blueGrey100,
                  ),
                ),
              ],
            ),
          ),
          footer: (context) => pw.Container(
            padding: const pw.EdgeInsets.only(top: 6),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(color: PdfColors.blueGrey200, width: .5),
              ),
            ),
            child: pw.Text(
              '${context.pageNumber} / ${context.pagesCount}',
              style: const pw.TextStyle(
                fontSize: 9,
                color: PdfColors.blueGrey700,
              ),
            ),
          ),
          build: (pdfContext) => [
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              margin: const pw.EdgeInsets.only(bottom: 12),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#E5F5F2'),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Text(
                '${rows.length} حسابًا   |   ${groups.length} مجموعات',
                style: pw.TextStyle(
                  fontSize: 15,
                  color: PdfColor.fromHex('#125E5A'),
                ),
              ),
            ),
            pw.TableHelper.fromTextArray(
              context: pdfContext,
              tableDirection: pw.TextDirection.rtl,
              defaultColumnWidth: const pw.FlexColumnWidth(),
              border: null,
              cellAlignment: pw.Alignment.centerRight,
              headerAlignment: pw.Alignment.centerRight,
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                font: font,
                fontSize: 10,
              ),
              oddRowDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#EEF5FA'),
              ),
              headers: ['الوحدة', 'عدد الحسابات'],
              data: [
                for (final item in groups.entries)
                  [item.key, item.value.length.toString()],
              ],
              headerDecoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#176D70'),
              ),
            ),
            if (details) ...[
              pw.SizedBox(height: 18),
              pw.Text(
                'تفاصيل الأفراد',
                style: const pw.TextStyle(
                  fontSize: 14,
                  color: PdfColors.blueGrey900,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                context: pdfContext,
                tableDirection: pw.TextDirection.rtl,
                defaultColumnWidth: const pw.FlexColumnWidth(),
                border: null,
                cellAlignment: pw.Alignment.centerRight,
                headerAlignment: pw.Alignment.centerRight,
                headerStyle: pw.TextStyle(
                  color: PdfColors.white,
                  font: font,
                  fontSize: 10,
                ),
                oddRowDecoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#EEF5FA'),
                ),
                headers: [
                  'الاسم',
                  'الوحدة',
                  'مستوى المستخدم',
                  if (missing) 'الحقول الناقصة',
                ],
                data: [
                  for (final row in rows)
                    [
                      row.name
                          .replaceAll(
                            RegExp(
                              r'[\u{1F000}-\u{1FAFF}\uFE0F\u200D]',
                              unicode: true,
                            ),
                            '',
                          )
                          .trim(),
                      row.unit,
                      row.level,
                      if (missing) row.missingFields.join('، '),
                    ],
                ],
                cellStyle: const pw.TextStyle(fontSize: 9),
                headerDecoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#176D70'),
                ),
              ),
            ],
          ],
        ),
      );
      final bytes = await document.save();
      if (!mounted || !AdminAccess.isAdmin(ApiService.currentUser)) return;
      if (download) {
        await Printing.sharePdf(
          bytes: bytes,
          filename: 'academy-personnel-a4.pdf',
        );
      } else {
        await Printing.layoutPdf(
          name: 'academy-personnel-a4',
          format: PdfPageFormat.a4,
          onLayout: (_) async => bytes,
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('تعذّر تجهيز التقرير: $error')));
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Widget _metric(String label, int count, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white12,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: const Color(0xFF8BE8D7), size: 18),
        const SizedBox(width: 7),
        Text(
          '$label · $count',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  Widget _panel(BuildContext context, String title, List<Widget> children) =>
      Card(
        margin: EdgeInsets.zero,
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ...children,
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final authorized = AdminAccess.isAdmin(ApiService.currentUser);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ScrollAwareScaffold(
        child: Scaffold(
          appBar: AppBar(title: const Text('إحصاءات المستخدمين والتقارير')),
          body: !authorized
              ? const Center(child: Text('هذه التقارير متاحة للإدارة.'))
              : FutureBuilder<List<dynamic>>(
                  future: _users,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Center(
                        child: Text('تعذّر تحميل المستخدمين.'),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final all =
                        snapshot.data!
                            .whereType<Map>()
                            .map(
                              (data) => PersonnelReportEntry(
                                Map<String, dynamic>.from(data),
                              ),
                            )
                            .toList()
                          ..sort((a, b) {
                            final unit = a.unit.compareTo(b.unit);
                            return unit == 0 ? a.name.compareTo(b.name) : unit;
                          });
                    final groups = _group(all);
                    final centralCount = all
                        .where(
                          (row) =>
                              row.unit == 'المركزية' ||
                              row.unit.startsWith('المركزية / '),
                        )
                        .length;
                    final incompleteCount = all
                        .where((row) => row.missingFields.isNotEmpty)
                        .length;
                    final filtered = all
                        .where(
                          (row) =>
                              _matchesUnit(row) &&
                              (_level == 0 ||
                                  (row.levelNumber ?? -1) == _level) &&
                              (!_onlyIncomplete ||
                                  row.missingFields.isNotEmpty),
                        )
                        .toList();
                    final palette = Theme.of(context).colorScheme;
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
                      children: [
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1040),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(22),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF10283D),
                                        Color(0xFF125E5A),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'أكاديمية الدرون',
                                        style: TextStyle(
                                          color: Color(0xFF8BE8D7),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      const Text(
                                        'نظرة عامة على المستخدمين',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 24,
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Wrap(
                                        spacing: 10,
                                        runSpacing: 8,
                                        children: [
                                          _metric(
                                            'إجمالي الحسابات',
                                            all.length,
                                            Icons.people_outline,
                                          ),
                                          _metric(
                                            'نتائج التصفية',
                                            filtered.length,
                                            Icons.filter_alt_outlined,
                                          ),
                                          _metric(
                                            'المجموعات',
                                            groups.length,
                                            Icons.account_tree_outlined,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 18),
                                _panel(context, 'نطاق التقرير', [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      ChoiceChip(
                                        label: const Text('جميع الوحدات'),
                                        selected: _unit == null,
                                        onSelected: (_) =>
                                            setState(() => _unit = null),
                                      ),
                                      if (centralCount > 0)
                                        ChoiceChip(
                                          label: Text(
                                            '$_centralGroup · $centralCount',
                                          ),
                                          selected: _unit == _centralGroup,
                                          onSelected: (selected) => setState(
                                            () => _unit = selected
                                                ? _centralGroup
                                                : null,
                                          ),
                                        ),
                                      for (final group in groups.entries)
                                        ChoiceChip(
                                          label: Text(
                                            '${group.key} · ${group.value.length}',
                                          ),
                                          selected: _unit == group.key,
                                          onSelected: (selected) => setState(
                                            () => _unit = selected
                                                ? group.key
                                                : null,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  DropdownButton<int>(
                                    value: _level,
                                    isExpanded: true,
                                    items: [
                                      const DropdownMenuItem(
                                        value: 0,
                                        child: Text('جميع المستويات'),
                                      ),
                                      for (final level
                                          in (all
                                              .map(
                                                (row) => row.levelNumber ?? -1,
                                              )
                                              .toSet()
                                              .toList()
                                            ..sort()))
                                        DropdownMenuItem(
                                          value: level,
                                          child: Text(
                                            level == -1
                                                ? 'غير محدد'
                                                : 'المستوى $level',
                                          ),
                                        ),
                                    ],
                                    onChanged: (level) =>
                                        setState(() => _level = level ?? 0),
                                  ),
                                ]),
                                const SizedBox(height: 12),
                                _panel(context, 'خيارات التقرير والتصدير', [
                                  SwitchListTile(
                                    title: const Text(
                                      'إظهار تنبيه للملفات الناقصة',
                                    ),
                                    value: _alert,
                                    onChanged: (value) async {
                                      setState(() => _alert = value);
                                      final prefs =
                                          await SharedPreferences.getInstance();
                                      await prefs.setBool(_alertKey, value);
                                    },
                                  ),
                                  if (_alert && incompleteCount > 0)
                                    ListTile(
                                      leading: const Icon(
                                        Icons.info_outline,
                                        color: Colors.orange,
                                      ),
                                      title: Text(
                                        '$incompleteCount ملف يحتاج إلى استكمال',
                                      ),
                                    ),
                                  CheckboxListTile(
                                    title: const Text(
                                      'عرض الملفات الناقصة فقط',
                                    ),
                                    value: _onlyIncomplete,
                                    onChanged: (value) => setState(
                                      () => _onlyIncomplete = value ?? false,
                                    ),
                                  ),
                                  CheckboxListTile(
                                    title: const Text(
                                      'إدراج تفاصيل الأفراد في التقرير',
                                    ),
                                    value: _includeDetails,
                                    onChanged: (value) => setState(
                                      () => _includeDetails = value ?? false,
                                    ),
                                  ),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 8,
                                    children: [
                                      FilledButton.icon(
                                        onPressed: _printing || filtered.isEmpty
                                            ? null
                                            : () => _print(
                                                filtered,
                                                download: false,
                                              ),
                                        icon: const Icon(Icons.print_outlined),
                                        label: const Text('طباعة A4'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: _printing || filtered.isEmpty
                                            ? null
                                            : () => _print(
                                                filtered,
                                                download: true,
                                              ),
                                        icon: const Icon(
                                          Icons.picture_as_pdf_outlined,
                                        ),
                                        label: const Text('تصدير PDF'),
                                      ),
                                    ],
                                  ),
                                  if (_printing)
                                    const LinearProgressIndicator(),
                                ]),
                                const SizedBox(height: 18),
                                Text(
                                  'تفاصيل النتائج  ·  ${filtered.length}',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                if (filtered.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text(
                                      'لا توجد حسابات تطابق خيارات التصفية.',
                                    ),
                                  ),
                                for (final group in _group(filtered).entries)
                                  Card(
                                    color: palette.surfaceContainerLow,
                                    margin: const EdgeInsets.only(top: 8),
                                    clipBehavior: Clip.antiAlias,
                                    child: ExpansionTile(
                                      leading: Icon(
                                        Icons.groups_outlined,
                                        color: palette.primary,
                                      ),
                                      key: PageStorageKey(group.key),
                                      title: Text(
                                        '${group.key} · ${group.value.length}',
                                      ),
                                      children: [
                                        for (final row in group.value)
                                          ListTile(
                                            title: Text(row.name),
                                            subtitle: Text(
                                              [
                                                row.role,
                                                if ((_alert ||
                                                        _onlyIncomplete) &&
                                                    row
                                                        .missingFields
                                                        .isNotEmpty)
                                                  'ناقص: ${row.missingFields.join('، ')}',
                                              ].join(' • '),
                                            ),
                                            trailing: const Icon(
                                              Icons.chevron_left,
                                            ),
                                            onTap: () =>
                                                Navigator.of(context).push(
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        UserDetailsScreen(
                                                          userData: row.data,
                                                          forceInfoView: true,
                                                        ),
                                                  ),
                                                ),
                                          ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }
}

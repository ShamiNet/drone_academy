import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import '../models/app_backup.dart';
import '../services/backup_file_service.dart';
import '../services/backup_service.dart';
import '../utils/admin_access.dart';

class DataOperationsScreen extends StatefulWidget {
  const DataOperationsScreen({super.key, this.service, this.files});
  final BackupService? service;
  final BackupFileService? files;
  @override
  State<DataOperationsScreen> createState() => _DataOperationsScreenState();
}

class _DataOperationsScreenState extends State<DataOperationsScreen> {
  late final BackupService _service;
  late final BackupFileService _files;
  Map<String, dynamic>? _actor;
  String? _accessError;
  bool _busy = false;
  String _stage = '';
  String? _message;
  double? _progress;
  final Set<String> _exportSections = {'trainings'};
  final Set<String> _restoreSections = {};
  AppBackup? _backup;
  RestorePlan? _plan;
  RestoreMode _mode = RestoreMode.missingOnly;
  List<DataAccessCheck> _checks = [];

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? BackupService();
    _files = widget.files ?? BackupFileService();
    _authorize();
  }

  Future<void> _authorize() async {
    try {
      final actor = await _service.authorize();
      if (!mounted) return;
      if (!AdminAccess.isAdmin(actor)) {
        throw StateError('هذه الغرفة مخصصة للإدارة.');
      }
      setState(() {
        _actor = actor;
        _accessError = null;
      });
    } catch (error) {
      if (mounted) setState(() => _accessError = error.toString());
    }
  }

  bool _allowed(String id) =>
      !BackupSection.byId(id).ownerOnly || AdminAccess.isOwner(_actor);
  void _status(String stage, {int? done, int? total}) {
    if (!mounted) return;
    setState(() {
      _stage = stage;
      _progress = done != null && total != null && total > 0
          ? done / total
          : null;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
      _progress = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _message = 'لم تكتمل العملية: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() => _run(() async {
    _status('قراءة الأقسام المختارة من الخادم…');
    final backup = await _service.exportSections(
      Set.of(_exportSections),
      onProgress: (section, count) => _status('$section: $count سجل'),
    );
    _status('اختيار مكان حفظ الملف…');
    final uri = await _files.save(backup);
    if (!mounted) return;
    setState(
      () => _message = uri == null
          ? 'أُلغي الحفظ؛ لم يُصدَّر ملف.'
          : 'تم حفظ ${backup.count} سجلًا من ${backup.sections.length} أقسام.\n$uri',
    );
  });
  Future<void> _pick() => _run(() async {
    _status('اختيار الملف وفحص سلامته…');
    final bytes = await _files.pick();
    if (bytes == null) return;
    final backup = _service.parse(bytes);
    if (!mounted) return;
    setState(() {
      _backup = backup;
      _plan = null;
      _restoreSections
        ..clear()
        ..addAll(backup.sections.keys.where(_allowed));
      _message =
          'تم فحص سلامة الملف. اختر الأقسام ثم اعرض المعاينة قبل الاستعادة.';
    });
  });
  Future<void> _preview() => _run(() async {
    _status('مقارنة الملف بالسجلات الحالية…');
    final plan = await _service.preview(
      _backup!,
      Set.of(_restoreSections),
      _mode,
      onProgress: (done, total) =>
          _status('فحص التعارضات: $done / $total', done: done, total: total),
    );
    if (mounted) setState(() => _plan = plan);
  });
  Future<void> _checkAccess() => _run(() async {
    _status('فحص قراءة الأقسام من الخادم…');
    final checks = await _service.checkReadAccess(
      onProgress: (done, total) =>
          _status('فحص $done / $total', done: done, total: total),
    );
    if (mounted) setState(() => _checks = checks);
  });
  Widget _accessPanel() => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      _card([
        const Text(
          'فحص صلاحيات القراءة الفعلية',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'يُجرى الفحص بالحساب الحالي وعلى الخادم. لا يغيّر البيانات، ولا يختبر الكتابة أو الحذف. الأقسام الفارغة قد لا تسمح بفحص المجموعات الفرعية حتى يوجد سجل أب.',
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _checkAccess,
          icon: const Icon(Icons.fact_check_outlined),
          label: const Text('بدء فحص الوصول'),
        ),
        if (_checks.isNotEmpty)
          Text(
            'متاح للقراءة: ${_checks.where((c) => c.readable).length} / ${_checks.length}',
          ),
        ..._checks.map(
          (check) => ListTile(
            leading: Icon(
              check.readable ? Icons.check_circle_outline : Icons.error_outline,
              color: check.readable ? Colors.green : Colors.orange,
            ),
            title: Text(BackupSection.byId(check.sectionId).title),
            subtitle: Text(check.message),
          ),
        ),
      ]),
      _card([
        const Text(
          'حدود الفحص الإداري',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'تُحمى المسارات الإدارية بتحقق حديث من الحساب. نجاح قراءة قسم لا يثبت صلاحية كل إجراء داخله؛ اختبارات الحذف والبث وتعديل الصلاحيات تحتاج بيانات تجريبية مخصصة.',
        ),
        const SizedBox(height: 8),
        const Text(
          'خدمة الذكاء الاصطناعي غير موصولة حاليًا. أدواتها تعرض عدم التوفر بدل إنتاج درجات أو تقارير ثابتة غير حقيقية.',
        ),
      ]),
    ],
  );

  String _modeLabel(RestoreMode mode) => switch (mode) {
    RestoreMode.missingOnly => 'إضافة السجلات الناقصة فقط',
    RestoreMode.merge => 'دمج حقول السجلات المتطابقة',
    RestoreMode.replace => 'استبدال السجلات المتطابقة بالكامل',
  };
  Future<void> _restore() async {
    final plan = _plan;
    if (plan == null || plan.changes == 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأكيد خطة الاستعادة'),
        content: Text(
          '${_modeLabel(plan.mode)}\nسيُكتب ${plan.changes} سجلًا، ويُتخطى ${plan.skipped}.\n\nستختار أولًا مكان حفظ نسخة من السجلات الحالية. لا تُحذف سجلات خارج الملف. قد تُشغَّل إشعارات الخادم المرتبطة بالسجلات الجديدة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حفظ النسخة السابقة والمتابعة'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      _status('حفظ نسخة السجلات الحالية قبل التعديل…');
      final saved = await _files.save(
        plan.safetyBackup,
        prefix: 'drone_before_restore',
      );
      if (saved == null) {
        if (mounted) {
          setState(
            () => _message = 'أُلغيت الاستعادة لأن النسخة السابقة لم تُحفظ.',
          );
        }
        return;
      }
      try {
        _status('تنفيذ خطة الاستعادة…');
        final count = await _service.restore(
          plan,
          onProgress: (done, total) =>
              _status('استعادة $done / $total', done: done, total: total),
        );
        if (mounted) {
          setState(
            () => _message =
                'اكتملت الاستعادة: $count سجلًا، وتُخطّي ${plan.skipped}.\nالنسخة السابقة: $saved',
          );
        }
      } finally {
        if (mounted) setState(() => _plan = null);
      }
    });
  }

  Widget _card(List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
  Widget _sections(
    Iterable<String> ids,
    Set<String> selection, {
    bool restoring = false,
  }) => Column(
    children: ids.map((id) {
      final section = BackupSection.byId(id), allowed = _allowed(id);
      return CheckboxListTile(
        key: ValueKey('${restoring ? 'restore' : 'export'}-$id'),
        contentPadding: EdgeInsets.zero,
        value: selection.contains(id),
        onChanged: _busy || !allowed
            ? null
            : (value) => setState(() {
                if (value == true) {
                  selection.add(id);
                } else {
                  selection.remove(id);
                }
                if (restoring) _plan = null;
              }),
        title: Text(section.title),
        subtitle: Text(
          !allowed
              ? 'للمالك فقط'
              : restoring
              ? '${_backup!.sections[id]!.length} سجلًا'
              : section.children.isEmpty
              ? 'يشمل سجلات هذا القسم'
              : 'يشمل السجلات والمجموعات الفرعية',
        ),
      );
    }).toList(),
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: DefaultTabController(
      length: 3,
      child: ScrollAwareScaffold(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('غرفة عمليات البيانات'),
            bottom: const TabBar(
              tabs: [
                Tab(text: 'تصدير نسخة'),
                Tab(text: 'استعادة ملف'),
                Tab(text: 'فحص الوصول'),
              ],
            ),
          ),
          body: _accessError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline, size: 42),
                        Text(_accessError!, textAlign: TextAlign.center),
                        TextButton(
                          onPressed: _authorize,
                          child: const Text('إعادة التحقق'),
                        ),
                      ],
                    ),
                  ),
                )
              : _actor == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    if (_busy)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            LinearProgressIndicator(value: _progress),
                            const SizedBox(height: 8),
                            Text(_stage),
                          ],
                        ),
                      ),
                    if (_message != null)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: SelectableText(_message!),
                      ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          ListView(
                            padding: const EdgeInsets.all(12),
                            children: [
                              _card([
                                const Text(
                                  'نسخة قابلة للاستعادة',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'تحفظ معرّفات السجلات والعلاقات والتواريخ وأنواع Firestore. اختر قسمًا أو عدة أقسام، ثم مكان حفظ الملف من منتقي النظام.',
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'النطاق: بيانات Firestore وروابط الوسائط. لا تشمل كلمات المرور أو حسابات Firebase Auth أو ملفات الوسائط نفسها أو الطلبات المحلية المعلقة. استعادة ملفات المستخدمين لا تنشئ حسابات تسجيل دخول.',
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => setState(
                                              () => _exportSections.addAll(
                                                BackupSection.all
                                                    .map((s) => s.id)
                                                    .where(_allowed),
                                              ),
                                            ),
                                      child: const Text('تحديد الكل المتاح'),
                                    ),
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () =>
                                                setState(_exportSections.clear),
                                      child: const Text('إلغاء التحديد'),
                                    ),
                                  ],
                                ),
                                FilledButton.icon(
                                  onPressed: _busy || _exportSections.isEmpty
                                      ? null
                                      : _export,
                                  icon: const Icon(Icons.download),
                                  label: Text(
                                    'تصدير ${_exportSections.length} أقسام',
                                  ),
                                ),
                                _sections(
                                  BackupSection.all.map((s) => s.id),
                                  _exportSections,
                                ),
                              ]),
                            ],
                          ),
                          ListView(
                            padding: const EdgeInsets.all(12),
                            children: [
                              _card([
                                const Text(
                                  'فحص، معاينة، ثم استعادة',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'لا يُكتب أي سجل بمجرد فتح الملف. تُفحص بصمته وإصداره ومشروعه ومساراته، ثم تُعرض التعارضات. النسخة السابقة تحفظ السجلات الموجودة فقط؛ لا تزيل السجلات الجديدة عند استعادتها.',
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: _busy ? null : _pick,
                                  icon: const Icon(Icons.upload_file),
                                  label: const Text('اختيار ملف JSON'),
                                ),
                                if (_backup != null) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    'المشروع: ${_backup!.projectId}\nالتاريخ: ${_backup!.createdAt.toLocal()}\nإجمالي السجلات: ${_backup!.count}',
                                  ),
                                  _sections(
                                    _backup!.sections.keys,
                                    _restoreSections,
                                    restoring: true,
                                  ),
                                  DropdownButtonFormField<RestoreMode>(
                                    isExpanded: true,
                                    initialValue: _mode,
                                    decoration: const InputDecoration(
                                      labelText: 'التعامل مع السجلات الموجودة',
                                    ),
                                    items: RestoreMode.values
                                        .map(
                                          (mode) => DropdownMenuItem(
                                            value: mode,
                                            child: Text(
                                              _modeLabel(mode),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: _busy
                                        ? null
                                        : (mode) => setState(() {
                                            _mode = mode!;
                                            _plan = null;
                                          }),
                                  ),
                                  const SizedBox(height: 16),
                                  OutlinedButton(
                                    onPressed: _busy || _restoreSections.isEmpty
                                        ? null
                                        : _preview,
                                    child: const Text(
                                      'معاينة الاستعادة دون كتابة',
                                    ),
                                  ),
                                ],
                              ]),
                              if (_plan != null)
                                _card([
                                  const Text(
                                    'خطة التنفيذ',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 18,
                                    ),
                                  ),
                                  Text(
                                    'جديد: ${_plan!.newRecords}\nموجود: ${_plan!.existing}\nسيُكتب: ${_plan!.changes}\nسيُتخطى: ${_plan!.skipped}',
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'تُنفَّذ الاستعادة على دفعات. عند حدوث خطأ يظهر عدد السجلات المكتملة ويجب إعادة المعاينة. أي تعديل متزامن بعد المعاينة يوقف الدفعة لحمايته.',
                                  ),
                                  FilledButton.icon(
                                    onPressed: _busy || _plan!.changes == 0
                                        ? null
                                        : _restore,
                                    icon: const Icon(Icons.restore),
                                    label: const Text('تنفيذ خطة الاستعادة'),
                                  ),
                                ]),
                            ],
                          ),
                          _accessPanel(),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    ),
  );
}

import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../models/civil_training_program.dart';
import '../services/civil_program_pdf.dart';
import '../services/civil_program_repository.dart';
import '../utils/admin_access.dart';

class CivilTrainingPlannerScreen extends StatefulWidget {
  const CivilTrainingPlannerScreen({super.key});

  @override
  State<CivilTrainingPlannerScreen> createState() =>
      _CivilTrainingPlannerScreenState();
}

class _CivilTrainingPlannerScreenState
    extends State<CivilTrainingPlannerScreen> {
  final _repository = CivilProgramRepository();
  final _name = TextEditingController(text: 'برنامج إعطاء المنهاج التدريبي');
  final _days = TextEditingController(text: '10');
  final _minutes = TextEditingController(text: '45');
  final _dailyLimit = TextEditingController(text: '300');
  final _levels = <int>{1, 2, 3};
  final _selected = <String>{};

  List<TrainingMap> _trainings = [];
  CivilTrainingProgram? _program;
  DateTime _start = DateTime.now();
  String _searchQuery = '';
  bool _expandSteps = false;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _days.dispose();
    _minutes.dispose();
    _dailyLimit.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _repository.trainings();
      if (mounted) {
        setState(() {
          _trainings = rows;
          _selected
            ..clear()
            ..addAll(rows.map((r) => r['id'] as String));
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'تعذّر تحميل التدريبات. تحقّق من الاتصال بالإنترنت.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _level(TrainingMap row) =>
      int.tryParse(row['level']?.toString() ?? '') ?? 0;

  Future<void> _run(Future<void> Function() action, {String? success}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted && success != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(success)));
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error.toString().replaceFirst('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _generate() => _run(() async {
    final count = int.tryParse(_days.text);
    final minutes = int.tryParse(_minutes.text);
    final daily = int.tryParse(_dailyLimit.text);
    if (_selected.isEmpty ||
        count == null ||
        count < 1 ||
        count > 180 ||
        minutes == null ||
        minutes < 5 ||
        minutes > 720 ||
        daily == null ||
        daily < 30 ||
        daily > 720 ||
        _name.text.trim().isEmpty ||
        _name.text.trim().length > 120) {
      throw const FormatException(
        'اختر المواد واسم البرنامج. المدة 1–180 يومًا، والدرس 5–720 دقيقة، والحد اليومي 30–720 دقيقة.',
      );
    }
    final actor = await AdminAccess.verify();
    final ids = {
      for (final row in _trainings)
        if (_levels.contains(_level(row)) && _selected.contains(row['id']))
          row['id'] as String,
    };
    final lessons = await _repository.lessons(
      ids,
      minutes,
      expandStepsAsLessons: _expandSteps,
    );
    final currentActor = await AdminAccess.verify();
    if (actor['uid'] != currentActor['uid']) {
      throw StateError('تغيّر الحساب. أعد المحاولة.');
    }
    final random = Random.secure().nextInt(1 << 30).toRadixString(16);
    final program = planCivilProgram(
      id: '${DateTime.now().microsecondsSinceEpoch}_$random',
      name: _name.text,
      start: _start,
      dayCount: count,
      dailyMinutes: daily,
      lessons: lessons,
    );
    if (mounted) setState(() => _program = program);
  });

  Future<void> _saved(bool cloud) => _run(() async {
    final programs = cloud
        ? await _repository.cloudPrograms()
        : await _repository.localPrograms();
    if (!mounted) return;
    final program = await showDialog<CivilTrainingProgram>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(cloud ? 'برامج Firebase' : 'البرامج المحفوظة على الجهاز'),
        content: SizedBox(
          width: 540,
          height: 360,
          child: programs.isEmpty
              ? const Center(child: Text('لا توجد برامج محفوظة.'))
              : ListView(
                  children: [
                    for (final program in programs)
                      ListTile(
                        title: Text(program.name),
                        subtitle: Text(
                          '${program.days.length} أيام • ${program.lessonCount} وحدة • ${DateFormat('yyyy/MM/dd').format(program.start)}',
                        ),
                        onTap: () => Navigator.pop(context, program),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
    if (mounted && program != null) setState(() => _program = program);
  });

  Future<void> _move(CivilLesson lesson) async {
    final program = _program;
    if (_busy || program == null) return;
    final target = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('نقل الدرس إلى يوم آخر'),
        children: [
          for (var day = 0; day < program.days.length; day++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, day),
              child: Text(
                'اليوم ${day + 1} • ${DateFormat('yyyy/MM/dd').format(program.dateFor(day))}',
              ),
            ),
        ],
      ),
    );
    if (mounted && target != null) {
      setState(() => _program = program.move(lesson.id, target));
    }
  }

  Widget _number(String label, TextEditingController controller) => SizedBox(
    width: 175,
    child: TextField(
      controller: controller,
      enabled: !_busy,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  Widget _section(String title, List<Widget> children) => Card(
    margin: const EdgeInsets.only(bottom: 14),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final visible = _trainings.where((row) {
      if (!_levels.contains(_level(row))) return false;
      if (_searchQuery.isEmpty) return true;
      final title = (row['title'] ?? '').toString().toLowerCase();
      return title.contains(_searchQuery.toLowerCase());
    }).toList();

    final program = _program;
    final overloaded =
        program?.days
            .where(
              (day) =>
                  day.fold(0, (sum, row) => sum + row.minutes) >
                  program.dailyMinutes,
            )
            .length ??
        0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ScrollAwareScaffold(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('مُخطِّط البرامج والدورات التدريبية'),
            actions: [
              IconButton(
                tooltip: 'تحديث التدريبات',
                onPressed: _busy || _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1050),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(22),
                              margin: const EdgeInsets.only(bottom: 16),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(22),
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF10283D),
                                    Color(0xFF125E5A),
                                  ],
                                ),
                              ),
                              child: const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'تخطيط المنهاج الكامل إلى جدول يومي',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 23,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'اختر المستويات والتدريبات (بما يشمل كامل المنهاج) وحدد مدة الدورة (أسبوع، 10 أيام، شهر...) لتوزيعها تلقائياً مع إمكانية التعديل والحفظ والطباعة A4.',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      height: 1.6,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            if (_busy) const LinearProgressIndicator(),
                            _section('1. إعداد البرنامج والمدة الزمنية', [
                              TextField(
                                controller: _name,
                                enabled: !_busy,
                                maxLength: 120,
                                decoration: const InputDecoration(
                                  labelText: 'اسم البرنامج أو الدورة',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 10,
                                runSpacing: 12,
                                children: [
                                  _number('عدد الأيام', _days),
                                  _number(
                                    'مدة الدرس التقديرية (دقيقة)',
                                    _minutes,
                                  ),
                                  _number('الحد اليومي (دقيقة)', _dailyLimit),
                                  OutlinedButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () async {
                                            final picked = await showDatePicker(
                                              context: context,
                                              initialDate: _start,
                                              firstDate: DateTime(2020),
                                              lastDate: DateTime(2100),
                                            );
                                            if (mounted && picked != null) {
                                              setState(() => _start = picked);
                                            }
                                          },
                                    icon: const Icon(
                                      Icons.calendar_today_outlined,
                                    ),
                                    label: Text(
                                      'البداية: ${DateFormat('yyyy/MM/dd').format(_start)}',
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final count in [7, 10, 15, 30])
                                    ActionChip(
                                      label: Text(
                                        count == 30
                                            ? 'شهر (30 يوماً)'
                                            : count == 7
                                            ? 'أسبوع (7 أيام)'
                                            : '$count أيام',
                                      ),
                                      onPressed: _busy
                                          ? null
                                          : () => setState(
                                              () =>
                                                  _days.text = count.toString(),
                                            ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                  'تفكيك كل خطوة فرعية كحصة مستقلة',
                                ),
                                subtitle: const Text(
                                  'عند الإيقاف (موصى به): يُجدول كل تدريب كوحدة متكاملة وتظهر خطواته بداخله.',
                                ),
                                value: _expandSteps,
                                onChanged: _busy
                                    ? null
                                    : (v) => setState(() => _expandSteps = v),
                              ),
                            ]),
                            _section('2. المستويات والتدريبات المشمولة', [
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (var level = 1; level <= 3; level++)
                                    FilterChip(
                                      label: Text('المستوى $level'),
                                      selected: _levels.contains(level),
                                      onSelected: _busy
                                          ? null
                                          : (selected) => setState(() {
                                              if (selected) {
                                                _levels.add(level);
                                                _selected.addAll(
                                                  _trainings
                                                      .where(
                                                        (r) =>
                                                            _level(r) == level,
                                                      )
                                                      .map(
                                                        (r) =>
                                                            r['id'] as String,
                                                      ),
                                                );
                                              } else {
                                                _levels.remove(level);
                                                _selected.removeWhere(
                                                  (id) => _trainings.any(
                                                    (row) =>
                                                        row['id'] == id &&
                                                        _level(row) == level,
                                                  ),
                                                );
                                              }
                                            }),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => setState(() {
                                            _selected.addAll(
                                              visible.map(
                                                (row) => row['id'] as String,
                                              ),
                                            );
                                          }),
                                    icon: const Icon(Icons.select_all),
                                    label: const Text('تحديد الكل الظاهر'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => setState(() {
                                            _selected.removeAll(
                                              visible.map(
                                                (row) => row['id'] as String,
                                              ),
                                            );
                                          }),
                                    icon: const Icon(Icons.deselect),
                                    label: const Text('إلغاء تحديد الظاهر'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                onChanged: (v) =>
                                    setState(() => _searchQuery = v.trim()),
                                decoration: const InputDecoration(
                                  hintText: 'ابحث باسم التدريب...',
                                  prefixIcon: Icon(Icons.search),
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'المختار حالياً: ${_selected.length} من أصل ${_trainings.length} تدريب',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 320,
                                child: visible.isEmpty
                                    ? const Center(
                                        child: Text(
                                          'لا توجد تدريبات مطابقة للفلتر الحالي.',
                                        ),
                                      )
                                    : ListView.builder(
                                        itemCount: visible.length,
                                        itemBuilder: (context, index) {
                                          final row = visible[index];
                                          final id = row['id'] as String;
                                          final topic = classifyTrainingTopic(
                                            row,
                                            const [],
                                          );
                                          return CheckboxListTile(
                                            dense: true,
                                            title: Text(
                                              row['title']?.toString() ?? '',
                                            ),
                                            subtitle: Text(
                                              'المستوى ${_level(row)} • الترتيب ${(row['order'] ?? 0) + 1} • $topic',
                                            ),
                                            value: _selected.contains(id),
                                            onChanged: _busy
                                                ? null
                                                : (value) => setState(() {
                                                    value == true
                                                        ? _selected.add(id)
                                                        : _selected.remove(id);
                                                  }),
                                          );
                                        },
                                      ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: _busy || _selected.isEmpty
                                    ? null
                                    : _generate,
                                icon: const Icon(Icons.auto_awesome_outlined),
                                label: const Text(
                                  'توليد الجدول اليومي الكامل',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ]),
                            _section('البرامج المحفوظة سابقاً', [
                              Wrap(
                                spacing: 10,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _saved(false),
                                    icon: const Icon(Icons.devices),
                                    label: const Text('المحفوظة على الجهاز'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _saved(true),
                                    icon: const Icon(Icons.cloud_outlined),
                                    label: const Text('المحفوظة في Firebase'),
                                  ),
                                ],
                              ),
                            ]),
                            if (program != null)
                              _section('3. معاينة الجدول اليومي والحفظ والطباعة', [
                                Text(
                                  program.name,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                Text(
                                  '${program.days.length} أيام • ${program.lessonCount} وحدة تدريبية • ${program.totalMinutes} دقيقة إجمالية',
                                ),
                                if (overloaded > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      'تنبيه: $overloaded أيام تتجاوز الحد اليومي (${program.dailyMinutes} دقيقة). يمكنك زيادة عدد الأيام أو تعديل مدة الدرس.',
                                      style: const TextStyle(
                                        color: Colors.orange,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    FilledButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _run(
                                              () => _repository.saveLocal(
                                                program,
                                              ),
                                              success:
                                                  'حُفظ البرنامج على الجهاز بنجاح.',
                                            ),
                                      icon: const Icon(Icons.save_outlined),
                                      label: const Text('حفظ على الجهاز'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _run(
                                              () => _repository.saveCloud(
                                                program,
                                              ),
                                              success:
                                                  'حُفظ البرنامج في Firebase بنجاح.',
                                            ),
                                      icon: const Icon(
                                        Icons.cloud_upload_outlined,
                                      ),
                                      label: const Text('حفظ في Firebase'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _run(
                                              () =>
                                                  _repository.download(program),
                                            ),
                                      icon: const Icon(Icons.download_outlined),
                                      label: const Text('تصدير ملف JSON'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _run(
                                              () => CivilProgramPdf.print(
                                                program,
                                              ),
                                            ),
                                      icon: const Icon(Icons.print_outlined),
                                      label: const Text('طباعة A4'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: _busy
                                          ? null
                                          : () => _run(
                                              () => CivilProgramPdf.print(
                                                program,
                                                download: true,
                                              ),
                                            ),
                                      icon: const Icon(
                                        Icons.picture_as_pdf_outlined,
                                      ),
                                      label: const Text('تصدير PDF A4'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                for (
                                  var day = 0;
                                  day < program.days.length;
                                  day++
                                )
                                  ExpansionTile(
                                    key: ValueKey('${program.id}-$day'),
                                    title: Text(
                                      'اليوم ${day + 1} • ${DateFormat('yyyy/MM/dd').format(program.dateFor(day))}',
                                    ),
                                    subtitle: Text(
                                      '${program.days[day].length} دروس • ${program.days[day].fold(0, (sum, row) => sum + row.minutes)} دقيقة',
                                    ),
                                    children: [
                                      if (program.days[day].isEmpty)
                                        const ListTile(
                                          title: Text(
                                            'يوم مراجعة وتقييم عملي ونظري',
                                          ),
                                        ),
                                      for (final lesson in program.days[day])
                                        ListTile(
                                          title: Text(lesson.title),
                                          subtitle: Text(
                                            'المستوى ${lesson.level} • ${lesson.minutes} دقيقة'
                                            '${lesson.steps.isNotEmpty ? '\nالمحاور: ${lesson.steps.join(' • ')}' : ''}',
                                          ),
                                          trailing: IconButton(
                                            tooltip: 'نقل الدرس ليوم آخر',
                                            onPressed: _busy
                                                ? null
                                                : () => _move(lesson),
                                            icon: const Icon(
                                              Icons.drive_file_move_outline,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                              ]),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

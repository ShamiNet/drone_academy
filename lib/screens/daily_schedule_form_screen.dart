import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/models/daily_schedule_model.dart';
import 'package:drone_academy/models/field_services_model.dart';
import 'package:drone_academy/utils/app_notifications.dart';

class DailyScheduleFormScreen extends StatefulWidget {
  final DateTime date;
  final DailyScheduleItem? existingItem;
  final List<Map<String, String>> affiliations;
  final List<Map<String, String>> levels;
  final List<Map<String, String>> roles;
  final List<Map<String, dynamic>> reminderOptions;
  final List<Map<String, dynamic>> allUsers;
  final DutyScheduleDay? currentDuty;
  final GuardScheduleDay? currentGuard;

  const DailyScheduleFormScreen({
    super.key,
    required this.date,
    this.existingItem,
    required this.affiliations,
    required this.levels,
    required this.roles,
    required this.reminderOptions,
    required this.allUsers,
    this.currentDuty,
    this.currentGuard,
  });

  @override
  State<DailyScheduleFormScreen> createState() =>
      _DailyScheduleFormScreenState();
}

class _DailyScheduleFormScreenState extends State<DailyScheduleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleCtrl;
  late TextEditingController _locationCtrl;
  late TextEditingController _traineeNotesCtrl;
  late TextEditingController _trainerNotesCtrl;
  late TextEditingController _customDaysCtrl;

  late TimeOfDay _sTime;
  late TimeOfDay _eTime;
  late String _category;
  late String _targetType;
  late String _targetValue;
  late int _remindMins;

  String _repeatType = 'day';
  final int _customDaysCount = 3;
  bool _skipFridays = true;

  late List<String> _dishwashing;
  late List<String> _bathrooms;
  late List<String> _kitchenFridge;
  late List<String> _hallwayPrayer;

  late List<GuardShift> _guardShifts;

  List<String> _selectedInstructors = [];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final item = widget.existingItem;
    _titleCtrl = TextEditingController(text: item?.title ?? '');
    _locationCtrl = TextEditingController(
      text: item?.location ?? 'المقر الرئيسي',
    );
    _traineeNotesCtrl = TextEditingController(text: item?.traineeNotes ?? '');
    _trainerNotesCtrl = TextEditingController(text: item?.trainerNotes ?? '');
    _customDaysCtrl = TextEditingController(text: '3');

    _sTime = const TimeOfDay(hour: 8, minute: 0);
    _eTime = const TimeOfDay(hour: 9, minute: 30);

    if (item != null) {
      final sMins = DailyScheduleItem.parseTimeToMinutes(item.startTime);
      final eMins = DailyScheduleItem.parseTimeToMinutes(item.endTime);
      _sTime = TimeOfDay(hour: sMins ~/ 60, minute: sMins % 60);
      _eTime = TimeOfDay(hour: eMins ~/ 60, minute: eMins % 60);

      if (item.instructorName.isNotEmpty) {
        _selectedInstructors = item.instructorName
            .split('،')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
    }

    _category = item?.category ?? 'lesson';
    _targetType = item?.targetType ?? 'all';
    _targetValue = item?.targetValue ?? '';
    _remindMins = item?.remindMinutesBefore ?? 10;

    if (_targetType == 'affiliation' && _targetValue.isEmpty) {
      _targetValue = widget.affiliations.first['key']!;
    }
    if (_targetType == 'level' && _targetValue.isEmpty) {
      _targetValue = '1';
    }
    if (_targetType == 'role' && _targetValue.isEmpty) {
      _targetValue = 'trainee';
    }

    _dishwashing = List<String>.from(widget.currentDuty?.dishwashing ?? []);
    _bathrooms = List<String>.from(widget.currentDuty?.bathrooms ?? []);
    _kitchenFridge = List<String>.from(widget.currentDuty?.kitchenFridge ?? []);
    _hallwayPrayer = List<String>.from(widget.currentDuty?.hallwayPrayer ?? []);

    _guardShifts = widget.currentGuard?.shifts.isNotEmpty == true
        ? widget.currentGuard!.shifts
              .map(
                (s) => GuardShift(
                  shiftIndex: s.shiftIndex,
                  startTime: s.startTime,
                  endTime: s.endTime,
                  guards: List<String>.from(s.guards),
                ),
              )
              .toList()
        : [
            GuardShift(
              shiftIndex: 1,
              startTime: "12:00 ص",
              endTime: "01:30 ص",
              guards: [],
            ),
            GuardShift(
              shiftIndex: 2,
              startTime: "01:30 ص",
              endTime: "03:00 ص",
              guards: [],
            ),
            GuardShift(
              shiftIndex: 3,
              startTime: "03:00 ص",
              endTime: "04:30 ص",
              guards: [],
            ),
          ];
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _traineeNotesCtrl.dispose();
    _trainerNotesCtrl.dispose();
    _customDaysCtrl.dispose();
    super.dispose();
  }

  String _formatTimeOfDay(TimeOfDay t) {
    final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final m = t.minute.toString().padLeft(2, '0');
    final p = t.period == DayPeriod.am ? 'ص' : 'م';
    return '$h:$m $p';
  }

  List<String> _calculateTargetDates() {
    final List<String> dates = [];
    int totalDays = 1;

    if (widget.existingItem != null) {
      return [DateFormat('yyyy-MM-dd').format(widget.date)];
    }

    if (_repeatType == 'day') totalDays = 1;
    if (_repeatType == 'week') totalDays = 7;
    if (_repeatType == 'month') totalDays = 30;
    if (_repeatType == 'custom') {
      totalDays = int.tryParse(_customDaysCtrl.text.trim()) ?? _customDaysCount;
      if (totalDays < 1) totalDays = 1;
      if (totalDays > 90) totalDays = 90;
    }

    DateTime cur = widget.date;
    int added = 0;
    while (added < totalDays) {
      if (!(_skipFridays && cur.weekday == DateTime.friday)) {
        dates.add(DateFormat('yyyy-MM-dd').format(cur));
        added++;
      }
      cur = cur.add(const Duration(days: 1));
    }
    return dates;
  }

  InputDecoration _inputDecoration(String label, {IconData? icon}) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white70, fontSize: 13),
      prefixIcon: icon != null
          ? Icon(icon, color: Colors.tealAccent, size: 20)
          : null,
      filled: true,
      fillColor: const Color(0xFF1E293B),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.tealAccent, width: 1.5),
      ),
    );
  }

  void _showUserPicker(Function(String) onSelected) {
    String search = "";
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1E2230),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setMState) {
          final filtered = widget.allUsers.where((u) {
            final name = (u['displayName'] ?? u['email'] ?? '')
                .toString()
                .toLowerCase();
            return search.isEmpty || name.contains(search.toLowerCase());
          }).toList();

          return Container(
            height: MediaQuery.of(context).size.height * 0.75,
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: "بحث عن اسم متدرب أو مسؤول...",
                    hintStyle: const TextStyle(color: Colors.white38),
                    prefixIcon: const Icon(
                      Icons.search,
                      color: Colors.tealAccent,
                    ),
                    filled: true,
                    fillColor: const Color(0xFF0F172A),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onChanged: (v) => setMState(() => search = v),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final name =
                          (filtered[i]['displayName'] ??
                                  filtered[i]['email'] ??
                                  '')
                              .toString();
                      final aff = (filtered[i]['affiliation'] ?? '').toString();
                      final role = (filtered[i]['role'] ?? '').toString();
                      return ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Colors.teal,
                          child: Icon(Icons.person, color: Colors.white),
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: Text(
                          "$aff | $role",
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                          ),
                        ),
                        onTap: () {
                          onSelected(name);
                          Navigator.pop(ctx);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSectorFormBox(
    String title,
    Color color,
    List<String> list,
    Function(String) onAdd,
    Function(String) onRemove,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.add, size: 16, color: Colors.tealAccent),
                label: const Text(
                  "إسناد اسم",
                  style: TextStyle(color: Colors.tealAccent, fontSize: 12),
                ),
                onPressed: () => _showUserPicker(onAdd),
              ),
            ],
          ),
          if (list.isEmpty)
            const Text(
              "لم يتم تعيين مكلفين بعد",
              style: TextStyle(color: Colors.white38, fontSize: 11),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: list
                  .map(
                    (name) => Chip(
                      backgroundColor: color.withValues(alpha: 0.15),
                      side: BorderSide(color: color),
                      label: Text(
                        name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                      ),
                      deleteIcon: const Icon(
                        Icons.close,
                        size: 13,
                        color: Colors.white70,
                      ),
                      onDeleted: () => onRemove(name),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Future<void> _submitForm() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    final startTimeStr = _formatTimeOfDay(_sTime);
    final endTimeStr = _formatTimeOfDay(_eTime);
    final dateStr = DateFormat('yyyy-MM-dd').format(widget.date);
    final calculatedDates = _calculateTargetDates();

    final payload = {
      'title': _titleCtrl.text.trim(),
      'category': _category,
      'date': dateStr,
      'dates': calculatedDates,
      'startTime': startTimeStr,
      'endTime': endTimeStr,
      'location': _locationCtrl.text.trim(),
      'targetType': _targetType,
      'targetValue': _targetValue.trim(),
      'instructorName': _selectedInstructors.join('، '),
      'traineeNotes': _traineeNotesCtrl.text.trim(),
      'trainerNotes': _trainerNotesCtrl.text.trim(),
      'remindMinutesBefore': _remindMins,
      'repeatDuration': _repeatType,
    };

    if (widget.existingItem != null) {
      await ApiService().updateDailyScheduleItem(
        widget.existingItem!.id,
        payload,
      );
    } else {
      await ApiService().addDailyScheduleItem(payload);
    }

    if (_category == 'duty') {
      await ApiService().saveDutyScheduleDay({
        'date': dateStr,
        'dishwashing': _dishwashing,
        'bathrooms': _bathrooms,
        'kitchenFridge': _kitchenFridge,
        'hallwayPrayer': _hallwayPrayer,
        'generalNotes': _traineeNotesCtrl.text.isNotEmpty
            ? _traineeNotesCtrl.text
            : 'المحافظة على نظافة المكان بشكل عام',
      });
    }

    if (_category == 'guard') {
      await ApiService().saveGuardScheduleDay({
        'date': dateStr,
        'shifts': _guardShifts.map((s) => s.toJson()).toList(),
        'generalNotes': _traineeNotesCtrl.text.isNotEmpty
            ? _traineeNotesCtrl.text
            : 'الرباط بالسلاح الكامل، وعدم الجلوس أثناء الرباط.',
      });
    }

    if (mounted) {
      setState(() => _isSaving = false);
      AppNotifications.showSuccess(
        context,
        widget.existingItem != null
            ? "تم تعديل الموعد بنجاح"
            : "تم تثبيت الموعد والخدمات بنجاح",
      );
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datesList = _calculateTargetDates();

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          title: Text(
            widget.existingItem == null
                ? "إضافة موعد / خدمة للبرنامج"
                : "تعديل الموعد الميداني",
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          backgroundColor: const Color(0xFF1E293B),
          elevation: 0,
        ),
        body: _isSaving
            ? const Center(
                child: CircularProgressIndicator(color: Colors.tealAccent),
              )
            : Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    TextFormField(
                      controller: _titleCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: _inputDecoration(
                        "عنوان الحصة / النشاط / الخدمة",
                        icon: Icons.title,
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? "يرجى كتابة العنوان"
                          : null,
                    ),
                    const SizedBox(height: 16),

                    DropdownButtonFormField<String>(
                      initialValue: _category,
                      isExpanded: true,
                      dropdownColor: const Color(0xFF1E293B),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: _inputDecoration(
                        "نوع النشاط الميداني",
                        icon: Icons.category,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'lesson',
                          child: Text("📚 محاضرة نظرية"),
                        ),
                        DropdownMenuItem(
                          value: 'practical',
                          child: Text("🎮 تدريب عملي (نهاري / حراري)"),
                        ),
                        DropdownMenuItem(
                          value: 'physical',
                          child: Text("🏃 لياقة وتدريب بدني"),
                        ),
                        DropdownMenuItem(
                          value: 'meal',
                          child: Text("🍽️ وجبة طعام"),
                        ),
                        DropdownMenuItem(
                          value: 'briefing',
                          child: Text("🎯 إيجاز تكتيكي"),
                        ),
                        DropdownMenuItem(
                          value: 'rest',
                          child: Text("☕ استراحة ومصلى"),
                        ),
                        DropdownMenuItem(
                          value: 'duty',
                          child: Text("🧹 خدمة ونظافة دورية"),
                        ),
                        DropdownMenuItem(
                          value: 'guard',
                          child: Text("🛡️ نوبة رباط وحراسة"),
                        ),
                      ],
                      onChanged: (val) {
                        setState(() {
                          _category = val!;
                          if (_category == 'duty' && _titleCtrl.text.isEmpty) {
                            _titleCtrl.text = "خدمة ونظافة دورية";
                          }
                          if (_category == 'guard' && _titleCtrl.text.isEmpty) {
                            _titleCtrl.text = "نوبات رباط وحراسة ليلية";
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 16),

                    if (_category == 'duty') ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.cyanAccent),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.cleaning_services,
                                  color: Colors.cyanAccent,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  "توزيع مكلفي قطاعات النظافة والخدمة",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _buildSectorFormBox(
                              "🍽️ قطاع الجلاء",
                              Colors.cyanAccent,
                              _dishwashing,
                              (n) => setState(() => _dishwashing.add(n)),
                              (n) => setState(() => _dishwashing.remove(n)),
                            ),
                            _buildSectorFormBox(
                              "🚿 قطاع الحمامات",
                              Colors.orangeAccent,
                              _bathrooms,
                              (n) => setState(() => _bathrooms.add(n)),
                              (n) => setState(() => _bathrooms.remove(n)),
                            ),
                            _buildSectorFormBox(
                              "🍳 مطبخ + براد",
                              Colors.greenAccent,
                              _kitchenFridge,
                              (n) => setState(() => _kitchenFridge.add(n)),
                              (n) => setState(() => _kitchenFridge.remove(n)),
                            ),
                            _buildSectorFormBox(
                              "🕌 ممر + مصلى",
                              Colors.purpleAccent,
                              _hallwayPrayer,
                              (n) => setState(() => _hallwayPrayer.add(n)),
                              (n) => setState(() => _hallwayPrayer.remove(n)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (_category == 'guard') ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.redAccent),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.shield, color: Colors.redAccent),
                                SizedBox(width: 8),
                                Text(
                                  "تعيين المرابطين في الورديات الليلية",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ..._guardShifts.map((s) {
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F172A),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          "الوردية ${s.shiftIndex} (${s.startTime} 🠄 ${s.endTime})",
                                          style: const TextStyle(
                                            color: Colors.redAccent,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                        TextButton.icon(
                                          icon: const Icon(
                                            Icons.add,
                                            size: 15,
                                            color: Colors.tealAccent,
                                          ),
                                          label: const Text(
                                            "إضافة مرابط",
                                            style: TextStyle(
                                              color: Colors.tealAccent,
                                              fontSize: 11,
                                            ),
                                          ),
                                          onPressed: () => _showUserPicker(
                                            (n) =>
                                                setState(() => s.guards.add(n)),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (s.guards.isEmpty)
                                      const Text(
                                        "لم يتم تعيين مرابطين",
                                        style: TextStyle(
                                          color: Colors.white38,
                                          fontSize: 11,
                                        ),
                                      )
                                    else
                                      Wrap(
                                        spacing: 4,
                                        runSpacing: 4,
                                        children: s.guards
                                            .map(
                                              (name) => Chip(
                                                backgroundColor: Colors
                                                    .redAccent
                                                    .withValues(alpha: 0.2),
                                                side: const BorderSide(
                                                  color: Colors.redAccent,
                                                ),
                                                label: Text(
                                                  name,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11,
                                                  ),
                                                ),
                                                deleteIcon: const Icon(
                                                  Icons.close,
                                                  size: 13,
                                                  color: Colors.redAccent,
                                                ),
                                                onDeleted: () => setState(
                                                  () => s.guards.remove(name),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (widget.existingItem == null) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.tealAccent.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.repeat,
                                  color: Colors.tealAccent,
                                  size: 20,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  "تكرار البرنامج وعدد الأيام",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                _buildRepeatChoiceChip('day', 'يوم واحد'),
                                const SizedBox(width: 6),
                                _buildRepeatChoiceChip(
                                  'week',
                                  'أسبوع (7 أيام)',
                                ),
                                const SizedBox(width: 6),
                                _buildRepeatChoiceChip('month', 'شهر (30 يوم)'),
                                const SizedBox(width: 6),
                                _buildRepeatChoiceChip('custom', 'مخصص'),
                              ],
                            ),
                            if (_repeatType == 'custom') ...[
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _customDaysCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                  color: Colors.tealAccent,
                                  fontWeight: FontWeight.bold,
                                ),
                                decoration: _inputDecoration(
                                  "عدد الأيام المخصصة",
                                  icon: Icons.calendar_view_day,
                                ),
                                onChanged: (v) => setState(() {}),
                              ),
                            ],
                            if (_repeatType != 'day') ...[
                              const SizedBox(height: 8),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                activeThumbColor: Colors.tealAccent,
                                title: const Text(
                                  "استثناء عطلة يوم الجمعة",
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                                value: _skipFridays,
                                onChanged: (val) =>
                                    setState(() => _skipFridays = val),
                              ),
                            ],
                            const Divider(color: Colors.white12),
                            Text(
                              "📅 سيتم إنشاء الموعد لـ (${datesList.length}) يوم تلقائياً ابتداءً من (${DateFormat('yyyy/MM/dd').format(widget.date)})",
                              style: const TextStyle(
                                color: Colors.amberAccent,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              foregroundColor: Colors.tealAccent,
                              side: const BorderSide(color: Colors.tealAccent),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.access_time),
                            onPressed: () async {
                              final t = await showTimePicker(
                                context: context,
                                initialTime: _sTime,
                              );
                              if (t != null) setState(() => _sTime = t);
                            },
                            label: Text("من: ${_formatTimeOfDay(_sTime)}"),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              foregroundColor: Colors.tealAccent,
                              side: const BorderSide(color: Colors.tealAccent),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(Icons.access_time_filled),
                            onPressed: () async {
                              final t = await showTimePicker(
                                context: context,
                                initialTime: _eTime,
                              );
                              if (t != null) setState(() => _eTime = t);
                            },
                            label: Text("إلى: ${_formatTimeOfDay(_eTime)}"),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    DropdownButtonFormField<String>(
                      initialValue: _targetType,
                      isExpanded: true,
                      dropdownColor: const Color(0xFF1E293B),
                      style: const TextStyle(color: Colors.white),
                      decoration: _inputDecoration(
                        "توجيه البرنامج حسب",
                        icon: Icons.filter_alt,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'all',
                          child: Text("🌐 الجميع بلا استثناء"),
                        ),
                        DropdownMenuItem(
                          value: 'affiliation',
                          child: Text("🏢 لواء / تشكيل محدد"),
                        ),
                        DropdownMenuItem(
                          value: 'level',
                          child: Text("🎖️ مستوى تدريبي محدد"),
                        ),
                        DropdownMenuItem(
                          value: 'role',
                          child: Text("👥 تصنيف / صلاحية"),
                        ),
                      ],
                      onChanged: (val) {
                        setState(() {
                          _targetType = val!;
                          if (_targetType == 'affiliation') {
                            _targetValue = widget.affiliations.first['key']!;
                          }
                          if (_targetType == 'level') _targetValue = '1';
                          if (_targetType == 'role') _targetValue = 'trainee';
                        });
                      },
                    ),
                    const SizedBox(height: 12),

                    if (_targetType == 'affiliation')
                      DropdownButtonFormField<String>(
                        initialValue:
                            widget.affiliations.any(
                              (a) => a['key'] == _targetValue,
                            )
                            ? _targetValue
                            : widget.affiliations.first['key'],
                        isExpanded: true,
                        dropdownColor: const Color(0xFF1E293B),
                        style: const TextStyle(
                          color: Colors.tealAccent,
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: _inputDecoration(
                          "اختر اللواء / التشكيل",
                          icon: Icons.shield,
                        ),
                        items: widget.affiliations
                            .map(
                              (a) => DropdownMenuItem(
                                value: a['key'],
                                child: Text(a['label']!),
                              ),
                            )
                            .toList(),
                        onChanged: (val) => setState(() => _targetValue = val!),
                      ),

                    if (_targetType == 'level')
                      DropdownButtonFormField<String>(
                        initialValue:
                            widget.levels.any((l) => l['val'] == _targetValue)
                            ? _targetValue
                            : '1',
                        isExpanded: true,
                        dropdownColor: const Color(0xFF1E293B),
                        style: const TextStyle(
                          color: Colors.tealAccent,
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: _inputDecoration(
                          "اختر المستوى التدريبي",
                          icon: Icons.military_tech,
                        ),
                        items: widget.levels
                            .map(
                              (l) => DropdownMenuItem(
                                value: l['val'],
                                child: Text(l['label']!),
                              ),
                            )
                            .toList(),
                        onChanged: (val) => setState(() => _targetValue = val!),
                      ),

                    if (_targetType == 'role')
                      DropdownButtonFormField<String>(
                        initialValue:
                            widget.roles.any((r) => r['val'] == _targetValue)
                            ? _targetValue
                            : 'trainee',
                        isExpanded: true,
                        dropdownColor: const Color(0xFF1E293B),
                        style: const TextStyle(
                          color: Colors.tealAccent,
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: _inputDecoration(
                          "اختر الصفة / الصلاحية",
                          icon: Icons.admin_panel_settings,
                        ),
                        items: widget.roles
                            .map(
                              (r) => DropdownMenuItem(
                                value: r['val'],
                                child: Text(r['label']!),
                              ),
                            )
                            .toList(),
                        onChanged: (val) => setState(() => _targetValue = val!),
                      ),

                    const SizedBox(height: 16),

                    DropdownButtonFormField<int>(
                      initialValue: _remindMins,
                      isExpanded: true,
                      dropdownColor: const Color(0xFF1E293B),
                      style: const TextStyle(
                        color: Colors.amberAccent,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: _inputDecoration(
                        "وقت التنبيه المسبق (رنين وإشعار)",
                        icon: Icons.alarm,
                      ),
                      items: widget.reminderOptions
                          .map(
                            (opt) => DropdownMenuItem<int>(
                              value: opt['val'] as int,
                              child: Text(opt['label'].toString()),
                            ),
                          )
                          .toList(),
                      onChanged: (val) =>
                          setState(() => _remindMins = val ?? 10),
                    ),
                    const SizedBox(height: 16),

                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkWell(
                          onTap: () => _showUserPicker((name) {
                            if (!_selectedInstructors.contains(name)) {
                              setState(() => _selectedInstructors.add(name));
                            }
                          }),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _selectedInstructors.isEmpty
                                    ? Colors.white.withValues(alpha: 0.1)
                                    : Colors.tealAccent,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.person_search,
                                  color: Colors.tealAccent,
                                  size: 22,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _selectedInstructors.isEmpty
                                        ? "اضغط لاختيار المدربين والمسؤولين"
                                        : "تم اختيار (${_selectedInstructors.length}) مدرب ومسؤول",
                                    style: TextStyle(
                                      color: _selectedInstructors.isEmpty
                                          ? Colors.white54
                                          : Colors.white,
                                      fontSize: 13,
                                      fontWeight: _selectedInstructors.isEmpty
                                          ? FontWeight.normal
                                          : FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.add_circle_outline,
                                  color: Colors.tealAccent,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_selectedInstructors.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: _selectedInstructors
                                .map(
                                  (name) => Chip(
                                    backgroundColor: Colors.teal.withValues(
                                      alpha: 0.2,
                                    ),
                                    side: const BorderSide(color: Colors.teal),
                                    label: Text(
                                      name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                      ),
                                    ),
                                    deleteIcon: const Icon(
                                      Icons.close,
                                      size: 14,
                                      color: Colors.tealAccent,
                                    ),
                                    onDeleted: () => setState(
                                      () => _selectedInstructors.remove(name),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _locationCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: _inputDecoration(
                        "الموقع / القاعة / الميدان",
                        icon: Icons.location_on,
                      ),
                    ),
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _traineeNotesCtrl,
                      maxLines: 2,
                      style: const TextStyle(color: Colors.white),
                      decoration: _inputDecoration(
                        "ملاحظات وتوجيهات للمتدربين",
                        icon: Icons.notes,
                      ),
                    ),
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _trainerNotesCtrl,
                      maxLines: 2,
                      style: const TextStyle(color: Colors.amberAccent),
                      decoration: _inputDecoration(
                        "🔒 توجيهات خاصة بالمدربين (سرية)",
                        icon: Icons.lock,
                      ),
                    ),
                    const SizedBox(height: 24),

                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.teal,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.check_circle_outline),
                      label: Text(
                        widget.existingItem != null
                            ? "حفظ التعديلات"
                            : "حفظ وتثبيت الموعد والخدمات (${datesList.length} يوم)",
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      onPressed: _submitForm,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildRepeatChoiceChip(String type, String label) {
    final isSelected = _repeatType == type;
    return Expanded(
      child: ChoiceChip(
        label: Center(
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : Colors.white70,
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
        selected: isSelected,
        selectedColor: Colors.teal,
        backgroundColor: const Color(0xFF0F172A),
        onSelected: (selected) {
          if (selected) setState(() => _repeatType = type);
        },
      ),
    );
  }
}

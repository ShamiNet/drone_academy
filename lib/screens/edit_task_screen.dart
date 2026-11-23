import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
// lib/screens/edit_task_screen.dart
//
// شاشة إنشاء/تعديل واجب يومي: النوع، الاستهداف، التكرار، الموعد النهائي،
// الأولوية، التذكير، وسياسة إرفاق الصورة.

import 'package:drone_academy/models/task_model.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class EditTaskScreen extends StatefulWidget {
  final TaskModel? task;
  final Map<String, dynamic>? duplicateFrom;

  const EditTaskScreen({super.key, this.task, this.duplicateFrom});

  @override
  State<EditTaskScreen> createState() => _EditTaskScreenState();
}

class _EditTaskScreenState extends State<EditTaskScreen> {
  final ApiService _apiService = ApiService();
  final _formKey = GlobalKey<FormState>();

  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _targetValueController = TextEditingController();
  final _unitController = TextEditingController();
  final _newChecklistItemController = TextEditingController();
  final _userSearchController = TextEditingController();

  String _type = 'counter';
  List<TaskChecklistItem> _checklistItems = [];

  String _assignMode = 'all';
  String _assignRole = 'trainee';
  final Set<String> _selectedUserIds = {};
  List<dynamic> _allUsers = [];
  bool _isLoadingUsers = false;
  String _userSearchQuery = '';

  String _recurrence = 'once';
  final Set<int> _daysOfWeek = {};
  DateTime? _startDate;
  DateTime? _endDate;
  TimeOfDay _dailyDeadlineTime = const TimeOfDay(hour: 23, minute: 59);

  String _priority = 'medium';
  bool _reminderEnabled = true;
  String _photoRequirement = 'optional';
  bool _isActive = true;

  bool _isSaving = false;

  bool get _isEditing => widget.task != null;

  final Color _bgColor = const Color(0xFF111318);
  final Color _cardColor = const Color(0xFF1E2230);
  final Color _primaryColor = const Color(0xFFFF9800);
  final Color _accentColor = const Color(0xFF3F51B5);

  static const List<String> _roleOptions = ['trainee', 'trainer', 'admin'];
  static const Map<String, String> _roleLabels = {
    'trainee': 'متدرب',
    'trainer': 'مدرب',
    'admin': 'مدير',
  };

  @override
  void initState() {
    super.initState();
    final source = widget.task?.toPayload() ?? widget.duplicateFrom;
    if (source != null) {
      final model = TaskModel.fromMap(source);
      _titleController.text = model.title;
      _descriptionController.text = model.description;
      _type = model.type;
      _targetValueController.text = model.targetValue > 0
          ? model.targetValue.toString()
          : '';
      _unitController.text = model.unit;
      _checklistItems = List.of(model.checklistItems);
      _assignMode = model.assignMode;
      _assignRole = model.assignRole.isNotEmpty ? model.assignRole : 'trainee';
      _selectedUserIds.addAll(model.assignUserIds);
      _recurrence = model.recurrence;
      _daysOfWeek.addAll(model.daysOfWeek);
      _startDate = model.startDate;
      _endDate = model.endDate;
      final parts = model.dailyDeadlineTime.split(':');
      if (parts.length == 2) {
        _dailyDeadlineTime = TimeOfDay(
          hour: int.tryParse(parts[0]) ?? 23,
          minute: int.tryParse(parts[1]) ?? 59,
        );
      }
      _priority = model.priority;
      _reminderEnabled = model.reminderEnabled;
      _photoRequirement = model.photoRequirement;
      _isActive = model.isActive;
    }

    if (_assignMode == 'users') {
      _loadUsers();
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _targetValueController.dispose();
    _unitController.dispose();
    _newChecklistItemController.dispose();
    _userSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    if (_allUsers.isNotEmpty || _isLoadingUsers) return;
    setState(() => _isLoadingUsers = true);
    final users = await _apiService.getUsers();
    if (!mounted) return;
    setState(() {
      _allUsers = users;
      _isLoadingUsers = false;
    });
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial =
        (isStart ? _startDate : _endDate) ??
        DateTime.now().add(Duration(days: isStart ? 0 : 7));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (picked != null && mounted) {
      TimeOfDay? startTime;
      if (isStart) {
        startTime = await showTimePicker(
          context: context,
          initialTime: TimeOfDay.fromDateTime(_startDate ?? DateTime.now()),
        );
        if (startTime == null || !mounted) return;
      }
      setState(() {
        if (isStart) {
          _startDate = DateTime(
            picked.year,
            picked.month,
            picked.day,
            startTime!.hour,
            startTime.minute,
          );
        } else {
          _endDate = picked;
        }
      });
    }
  }

  Future<void> _pickDeadlineTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _dailyDeadlineTime,
    );
    if (picked != null) setState(() => _dailyDeadlineTime = picked);
  }

  void _addChecklistItem() {
    final text = _newChecklistItemController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _checklistItems.add(
        TaskChecklistItem(
          id: 'item_${DateTime.now().microsecondsSinceEpoch}',
          text: text,
        ),
      );
      _newChecklistItemController.clear();
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    if (_type == 'counter' &&
        (int.tryParse(_targetValueController.text) ?? 0) <= 0) {
      AppNotifications.showError(context, 'أدخل هدفاً رقمياً أكبر من صفر');
      return;
    }
    if (_type == 'checklist' && _checklistItems.isEmpty) {
      AppNotifications.showError(
        context,
        'أضف عنصراً واحداً على الأقل للقائمة',
      );
      return;
    }
    if (_assignMode == 'users' && _selectedUserIds.isEmpty) {
      AppNotifications.showError(context, 'اختر مستخدماً واحداً على الأقل');
      return;
    }
    if (_recurrence == 'weekly' && _daysOfWeek.isEmpty) {
      AppNotifications.showError(
        context,
        'اختر يوماً واحداً على الأقل للتكرار',
      );
      return;
    }

    setState(() => _isSaving = true);

    final deadlineTimeStr =
        '${_dailyDeadlineTime.hour.toString().padLeft(2, '0')}:${_dailyDeadlineTime.minute.toString().padLeft(2, '0')}';

    final payload = <String, dynamic>{
      'title': _titleController.text.trim(),
      'description': _descriptionController.text.trim(),
      'type': _type,
      'targetValue': int.tryParse(_targetValueController.text) ?? 0,
      'unit': _unitController.text.trim(),
      'checklistItems': _checklistItems.map((e) => e.toMap()).toList(),
      'assignMode': _assignMode,
      'assignRole': _assignMode == 'role' ? _assignRole : '',
      'assignUserIds': _assignMode == 'users' ? _selectedUserIds.toList() : [],
      'recurrence': _recurrence,
      'daysOfWeek': _recurrence == 'weekly' ? _daysOfWeek.toList() : [],
      'startDate': _startDate?.toIso8601String(),
      'startAtMillis': _startDate?.millisecondsSinceEpoch,
      if (_endDate != null) 'endDate': _endDate!.toIso8601String(),
      'dailyDeadlineTime': deadlineTimeStr,
      'priority': _priority,
      'reminderEnabled': _reminderEnabled,
      'photoRequirement': _photoRequirement,
      if (_isEditing) 'isActive': _isActive,
    };

    final success = _isEditing
        ? await _apiService.updateTask(widget.task!.id, payload)
        : await _apiService.addTask(payload);

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (success) {
      AppNotifications.showSuccess(
        context,
        _isEditing ? 'تم تحديث الواجب بنجاح' : 'تم إنشاء الواجب بنجاح',
      );
      Navigator.pop(context);
    } else {
      AppNotifications.showError(context, 'فشل حفظ الواجب، حاول مرة أخرى');
    }
  }

  Widget _sectionCard({required String title, required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: _primaryColor,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _choiceChipsRow<T>({
    required List<T> values,
    required T selected,
    required String Function(T) labelBuilder,
    required void Function(T) onSelected,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: values.map((value) {
        final isSelected = value == selected;
        return ChoiceChip(
          label: Text(labelBuilder(value)),
          selected: isSelected,
          onSelected: (_) => onSelected(value),
          selectedColor: _primaryColor,
          backgroundColor: _bgColor,
          labelStyle: TextStyle(
            color: isSelected ? Colors.black : Colors.white70,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          backgroundColor: _bgColor,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          title: Text(
            _isEditing ? 'تعديل الواجب' : 'إنشاء واجب جديد',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          centerTitle: true,
        ),
        body: _isSaving
            ? Center(child: CircularProgressIndicator(color: _primaryColor))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // العنوان والوصف
                      _sectionCard(
                        title: 'تفاصيل الواجب',
                        child: Column(
                          children: [
                            TextFormField(
                              controller: _titleController,
                              style: const TextStyle(color: Colors.white),
                              decoration: const InputDecoration(
                                labelText: 'عنوان الواجب',
                                labelStyle: TextStyle(color: Colors.grey),
                                border: OutlineInputBorder(),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? 'مطلوب'
                                  : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _descriptionController,
                              style: const TextStyle(color: Colors.white),
                              maxLines: 3,
                              decoration: const InputDecoration(
                                labelText: 'الوصف (اختياري)',
                                labelStyle: TextStyle(color: Colors.grey),
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // نوع الواجب
                      _sectionCard(
                        title: 'نوع الواجب',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _choiceChipsRow<String>(
                              values: const ['counter', 'checklist', 'boolean'],
                              selected: _type,
                              labelBuilder: (v) => v == 'counter'
                                  ? 'رقمي (هدف تراكمي)'
                                  : v == 'checklist'
                                  ? 'قائمة خطوات'
                                  : 'إتمام بسيط',
                              onSelected: (v) => setState(() => _type = v),
                            ),
                            const SizedBox(height: 12),
                            if (_type == 'counter')
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _targetValueController,
                                      keyboardType: TextInputType.number,
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                      decoration: const InputDecoration(
                                        labelText: 'الهدف (مثال: 100)',
                                        labelStyle: TextStyle(
                                          color: Colors.grey,
                                        ),
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _unitController,
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                      decoration: const InputDecoration(
                                        labelText: 'الوحدة (مثال: ضغطة)',
                                        labelStyle: TextStyle(
                                          color: Colors.grey,
                                        ),
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            if (_type == 'checklist')
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextFormField(
                                          controller:
                                              _newChecklistItemController,
                                          style: const TextStyle(
                                            color: Colors.white,
                                          ),
                                          decoration: const InputDecoration(
                                            labelText: 'عنصر جديد',
                                            labelStyle: TextStyle(
                                              color: Colors.grey,
                                            ),
                                            border: OutlineInputBorder(),
                                          ),
                                          onFieldSubmitted: (_) =>
                                              _addChecklistItem(),
                                        ),
                                      ),
                                      IconButton(
                                        icon: Icon(
                                          Icons.add_circle,
                                          color: _primaryColor,
                                        ),
                                        onPressed: _addChecklistItem,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  ..._checklistItems.map(
                                    (item) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: const Icon(
                                        Icons.check_box_outline_blank,
                                        color: Colors.white54,
                                        size: 18,
                                      ),
                                      title: Text(
                                        item.text,
                                        style: const TextStyle(
                                          color: Colors.white,
                                        ),
                                      ),
                                      trailing: IconButton(
                                        icon: const Icon(
                                          Icons.close,
                                          color: Colors.red,
                                          size: 18,
                                        ),
                                        onPressed: () => setState(
                                          () => _checklistItems.remove(item),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            if (_type == 'boolean')
                              const Text(
                                'المستخدم سيحدد هذا الواجب كـ "تم الإنجاز" مباشرة.',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),

                      // الاستهداف
                      _sectionCard(
                        title: 'من هو المستهدف بهذا الواجب؟',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _choiceChipsRow<String>(
                              values: const ['all', 'role', 'users'],
                              selected: _assignMode,
                              labelBuilder: (v) => v == 'all'
                                  ? 'جميع المستخدمين'
                                  : v == 'role'
                                  ? 'دور محدد'
                                  : 'مستخدمون محددون',
                              onSelected: (v) {
                                setState(() => _assignMode = v);
                                if (v == 'users') _loadUsers();
                              },
                            ),
                            const SizedBox(height: 12),
                            if (_assignMode == 'role')
                              _choiceChipsRow<String>(
                                values: _roleOptions,
                                selected: _assignRole,
                                labelBuilder: (v) => _roleLabels[v] ?? v,
                                onSelected: (v) =>
                                    setState(() => _assignRole = v),
                              ),
                            if (_assignMode == 'users') _buildUserPicker(),
                          ],
                        ),
                      ),

                      // التكرار
                      _sectionCard(
                        title: 'تكرار الواجب',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _choiceChipsRow<String>(
                              values: const ['once', 'weekly'],
                              selected: _recurrence,
                              labelBuilder: (v) =>
                                  v == 'once' ? 'مرة واحدة' : 'أسبوعي',
                              onSelected: (v) =>
                                  setState(() => _recurrence = v),
                            ),
                            const SizedBox(height: 12),
                            if (_recurrence == 'weekly')
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: List.generate(7, (i) {
                                  final day = i + 1;
                                  final isSelected = _daysOfWeek.contains(day);
                                  return FilterChip(
                                    label: Text(TaskModel.weekdayLabels[day]),
                                    selected: isSelected,
                                    onSelected: (v) {
                                      setState(() {
                                        if (v) {
                                          _daysOfWeek.add(day);
                                        } else {
                                          _daysOfWeek.remove(day);
                                        }
                                      });
                                    },
                                    selectedColor: _accentColor,
                                    backgroundColor: _bgColor,
                                    labelStyle: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : Colors.white70,
                                    ),
                                  );
                                }),
                              ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _pickDate(isStart: true),
                                    icon: const Icon(
                                      Icons.calendar_today,
                                      size: 16,
                                    ),
                                    label: Text(
                                      _startDate == null
                                          ? 'تاريخ ووقت البدء'
                                          : DateFormat(
                                              'yyyy-MM-dd HH:mm',
                                            ).format(_startDate!),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () => _pickDate(isStart: false),
                                    icon: const Icon(
                                      Icons.event_busy,
                                      size: 16,
                                    ),
                                    label: Text(
                                      _endDate == null
                                          ? 'تاريخ الانتهاء'
                                          : DateFormat(
                                              'yyyy-MM-dd',
                                            ).format(_endDate!),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _pickDeadlineTime,
                              icon: const Icon(Icons.access_time, size: 16),
                              label: Text(
                                'الموعد النهائي اليومي: ${_dailyDeadlineTime.format(context)}',
                              ),
                            ),
                          ],
                        ),
                      ),

                      // الأولوية والتذكير والصورة
                      _sectionCard(
                        title: 'إعدادات إضافية',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'الأولوية',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _choiceChipsRow<String>(
                              values: const ['low', 'medium', 'high'],
                              selected: _priority,
                              labelBuilder: (v) => v == 'low'
                                  ? 'منخفضة'
                                  : v == 'high'
                                  ? 'عالية'
                                  : 'متوسطة',
                              onSelected: (v) => setState(() => _priority = v),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'سياسة إرفاق الصورة',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _choiceChipsRow<String>(
                              values: const ['off', 'optional', 'required'],
                              selected: _photoRequirement,
                              labelBuilder: (v) => v == 'off'
                                  ? 'بدون صورة'
                                  : v == 'required'
                                  ? 'إلزامية'
                                  : 'اختيارية',
                              onSelected: (v) =>
                                  setState(() => _photoRequirement = v),
                            ),
                            const SizedBox(height: 8),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: _reminderEnabled,
                              activeThumbColor: _primaryColor,
                              title: const Text(
                                'تفعيل تذكير المستخدم عند التأخر',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                              onChanged: (v) =>
                                  setState(() => _reminderEnabled = v),
                            ),
                            if (_isEditing)
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                value: _isActive,
                                activeThumbColor: Colors.green,
                                title: const Text(
                                  'الواجب نشط',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                  ),
                                ),
                                onChanged: (v) => setState(() => _isActive = v),
                              ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton.icon(
                          onPressed: _save,
                          icon: const Icon(Icons.save, color: Colors.black),
                          label: Text(
                            _isEditing ? 'حفظ التعديلات' : 'إنشاء الواجب',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 30),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildUserPicker() {
    if (_isLoadingUsers) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final filteredUsers = _allUsers.where((u) {
      final name = (u['displayName'] ?? u['email'] ?? '').toString();
      return name.toLowerCase().contains(_userSearchQuery.toLowerCase());
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_selectedUserIds.length} مستخدم محدد',
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _userSearchController,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'بحث عن مستخدم...',
            hintStyle: const TextStyle(color: Colors.grey),
            prefixIcon: const Icon(Icons.search, color: Colors.grey, size: 18),
            filled: true,
            fillColor: _bgColor,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
          ),
          onChanged: (v) => setState(() => _userSearchQuery = v),
        ),
        const SizedBox(height: 8),
        Container(
          constraints: const BoxConstraints(maxHeight: 260),
          decoration: BoxDecoration(
            color: _bgColor,
            borderRadius: BorderRadius.circular(10),
          ),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: filteredUsers.length,
            itemBuilder: (context, index) {
              final user = filteredUsers[index];
              final uid = (user['uid'] ?? user['id']).toString();
              final name = (user['displayName'] ?? user['email'] ?? uid)
                  .toString();
              final isSelected = _selectedUserIds.contains(uid);
              return CheckboxListTile(
                dense: true,
                value: isSelected,
                activeColor: _primaryColor,
                title: Text(name, style: const TextStyle(color: Colors.white)),
                subtitle: Text(
                  (user['role'] ?? '').toString(),
                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                ),
                onChanged: (v) {
                  setState(() {
                    if (v == true) {
                      _selectedUserIds.add(uid);
                    } else {
                      _selectedUserIds.remove(uid);
                    }
                  });
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

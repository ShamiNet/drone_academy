import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'dart:async';
// lib/screens/task_progress_screen.dart
//
// شاشة تنفيذ الواجب من طرف المستخدم: إدخال القيمة/العناصر المنجزة أو تأكيد
// الإتمام، ملاحظة اختيارية، صورة إثبات (Cloudinary)، وسجل التحديثات السابقة.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:drone_academy/models/task_model.dart';
import 'package:drone_academy/models/task_progress_model.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

class TaskProgressScreen extends StatefulWidget {
  final TaskModel task;
  final TaskProgressModel progress;
  final ApiService? apiService;

  const TaskProgressScreen({
    super.key,
    required this.task,
    required this.progress,
    this.apiService,
  });

  @override
  State<TaskProgressScreen> createState() => _TaskProgressScreenState();
}

class _TaskProgressScreenState extends State<TaskProgressScreen> {
  ApiService get _apiService => widget.apiService ?? ApiService();
  final _valueController = TextEditingController();
  final _noteController = TextEditingController();

  late Set<String> _checkedItemIds;
  late bool _isDoneLocal;
  late int _currentValueLocal;

  Timer? _startTimer;
  bool get _locked => !widget.task.hasStarted(DateTime.now());
  String? _photoUrl;
  bool _isUploadingPhoto = false;
  bool _isSaving = false;

  List<TaskProgressUpdateEntry> _history = [];
  bool _isLoadingHistory = true;

  final Color _bgColor = const Color(0xFF111318);
  final Color _cardColor = const Color(0xFF1E2230);
  final Color _primaryColor = const Color(0xFFFF9800);

  @override
  void initState() {
    super.initState();
    _currentValueLocal = widget.progress.currentValue;
    _valueController.text = _currentValueLocal.toString();
    _checkedItemIds = Set.of(widget.progress.checkedItemIds);
    _isDoneLocal = widget.progress.isDone;
    _loadHistory();
    final start = widget.task.startDate;
    if (start != null && start.isAfter(DateTime.now())) {
      _startTimer = Timer(
        start.difference(DateTime.now()) + const Duration(milliseconds: 100),
        () {
          if (mounted) setState(() {});
        },
      );
    }
  }

  @override
  void dispose() {
    _startTimer?.cancel();
    _valueController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final raw = await _apiService.fetchTaskProgressUpdates(widget.progress.id);
    if (!mounted) return;
    setState(() {
      _history = raw
          .map(
            (m) =>
                TaskProgressUpdateEntry.fromMap(Map<String, dynamic>.from(m)),
          )
          .toList();
      _isLoadingHistory = false;
    });
  }

  Future<void> _pickAndUploadPhoto() async {
    if (_locked) return;
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
    );
    if (picked == null) return;

    setState(() => _isUploadingPhoto = true);
    try {
      final bytes = await picked.readAsBytes();
      final cloudinary = CloudinaryPublic('dvocrpapc', 'ml_default');
      final response = await cloudinary.uploadFile(
        CloudinaryFile.fromBytesData(
          bytes,
          identifier: 'task_${DateTime.now().millisecondsSinceEpoch}',
          resourceType: CloudinaryResourceType.Image,
        ),
      );
      if (!mounted) return;
      setState(() {
        _photoUrl = response.secureUrl;
        _isUploadingPhoto = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingPhoto = false);
      AppNotifications.showError(context, 'فشل رفع الصورة، حاول مرة أخرى');
    }
  }

  int _computeLocalPercent() {
    final task = widget.task;
    if (task.isCounter) {
      final target = task.targetValue > 0 ? task.targetValue : 1;
      return ((_currentValueLocal / target) * 100).clamp(0, 100).round();
    }
    if (task.isChecklist) {
      final total = task.checklistItems.length;
      if (total == 0) return 0;
      return ((_checkedItemIds.length / total) * 100).clamp(0, 100).round();
    }
    return _isDoneLocal ? 100 : 0;
  }

  Future<void> _submit() async {
    if (_locked) {
      AppNotifications.showError(context, 'لم يحن موعد بدء الواجب بعد.');
      return;
    }
    final task = widget.task;

    if (task.photoRequirement == 'required' &&
        (_photoUrl == null || _photoUrl!.isEmpty)) {
      AppNotifications.showError(context, 'يجب إرفاق صورة لإثبات الإنجاز');
      return;
    }

    final payload = <String, dynamic>{
      'progressId': widget.progress.id,
      'taskId': task.id,
      'occurrenceKey': widget.progress.occurrenceKey,
      'note': _noteController.text.trim(),
      if (_photoUrl != null) 'photoUrl': _photoUrl,
    };

    if (task.isCounter) {
      final entered = int.tryParse(_valueController.text.trim());
      if (entered == null || entered < 0) {
        AppNotifications.showError(context, 'أدخل قيمة رقمية صحيحة');
        return;
      }
      _currentValueLocal = entered;
      payload['absoluteValue'] = entered;
    } else if (task.isChecklist) {
      payload['checkedItemIds'] = _checkedItemIds.toList();
    } else {
      payload['isDone'] = _isDoneLocal;
    }

    setState(() => _isSaving = true);
    final status = await _apiService
        .submitTaskProgressUpdateWithOfflineFallback(payload);
    if (!mounted) return;
    setState(() => _isSaving = false);

    switch (status) {
      case OfflineSubmitStatus.synced:
        AppNotifications.showSuccess(context, 'تم حفظ تقدمك بنجاح');
        _noteController.clear();
        setState(() => _photoUrl = null);
        _loadHistory();
        break;
      case OfflineSubmitStatus.queued:
        AppNotifications.showInfo(
          context,
          'لا يوجد اتصال حالياً، تم حفظ تحديثك محلياً وستتم المزامنة تلقائياً',
        );
        break;
      case OfflineSubmitStatus.failed:
        AppNotifications.showError(context, 'فشل حفظ التقدم، حاول مرة أخرى');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final percent = _computeLocalPercent();
    if (_locked) {
      return ScrollAwareScaffold(
        child: Scaffold(
          backgroundColor: _bgColor,
          appBar: AppBar(title: Text(task.title)),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.lock_clock_outlined,
                    size: 56,
                    color: Colors.amber,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'لم يحن موعد بدء الواجب بعد',
                    style: TextStyle(fontSize: 20, color: Colors.white),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'متاح ابتداءً من ${DateFormat('yyyy-MM-dd HH:mm').format(task.startDate!)}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          backgroundColor: _bgColor,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          title: Text(
            task.title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (task.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    task.description,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),

              // نسبة التقدم
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _cardColor,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 90,
                          height: 90,
                          child: CircularProgressIndicator(
                            value: percent / 100,
                            strokeWidth: 8,
                            backgroundColor: Colors.white12,
                            color: percent >= 100
                                ? Colors.green
                                : _primaryColor,
                          ),
                        ),
                        Text(
                          '$percent%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.progress.deadlineAt != null
                          ? 'الموعد النهائي: ${DateFormat('yyyy-MM-dd HH:mm').format(widget.progress.deadlineAt!)}'
                          : 'بدون موعد نهائي محدد',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // حقل الإدخال بحسب نوع الواجب
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _cardColor,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: _buildInputSection(task),
                ),
              ),
              const SizedBox(height: 16),

              // الملاحظة
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _cardColor,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TextField(
                  controller: _noteController,
                  style: const TextStyle(color: Colors.white),
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظة (اختياري)',
                    labelStyle: TextStyle(color: Colors.grey),
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // الصورة
              if (task.photoRequirement != 'off')
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _cardColor,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.photoRequirement == 'required'
                            ? 'إرفاق صورة (إلزامي)'
                            : 'إرفاق صورة (اختياري)',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_photoUrl != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: CachedNetworkImage(
                            imageUrl: _photoUrl!,
                            height: 150,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => const Center(
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _isUploadingPhoto
                            ? null
                            : _pickAndUploadPhoto,
                        icon: _isUploadingPhoto
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.camera_alt, size: 16),
                        label: Text(
                          _photoUrl == null ? 'اختيار صورة' : 'تغيير الصورة',
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _submit,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : const Icon(Icons.check_circle, color: Colors.black),
                  label: const Text(
                    'حفظ التقدم',
                    style: TextStyle(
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
              const SizedBox(height: 24),

              const Text(
                'سجل التحديثات السابقة',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              if (_isLoadingHistory)
                const Center(child: CircularProgressIndicator())
              else if (_history.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'لا يوجد سجل تحديثات بعد',
                    style: TextStyle(color: Colors.white38),
                  ),
                )
              else
                ..._history.map(
                  (update) => Card(
                    color: _cardColor,
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: update.photoUrl.isNotEmpty
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: CachedNetworkImage(
                                imageUrl: update.photoUrl,
                                width: 44,
                                height: 44,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => const Center(
                                  child: Icon(Icons.broken_image_outlined),
                                ),
                              ),
                            )
                          : const CircleAvatar(child: Icon(Icons.update)),
                      title: Text(
                        '${update.value} (${update.percent}%)',
                        style: const TextStyle(color: Colors.white),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (update.note.isNotEmpty)
                            Text(
                              update.note,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            ),
                          if (update.createdAt != null)
                            Text(
                              DateFormat(
                                'yyyy-MM-dd HH:mm',
                              ).format(update.createdAt!),
                              style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 10,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputSection(TaskModel task) {
    if (task.isCounter) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'الهدف: ${task.targetValue} ${task.unit}',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.remove_circle, color: Colors.redAccent),
                onPressed: () {
                  final current = int.tryParse(_valueController.text) ?? 0;
                  if (current > 0) {
                    _valueController.text = (current - 1).toString();
                    setState(() {});
                  }
                },
              ),
              Expanded(
                child: TextField(
                  controller: _valueController,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: const InputDecoration(border: InputBorder.none),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              IconButton(
                icon: Icon(Icons.add_circle, color: _primaryColor),
                onPressed: () {
                  final current = int.tryParse(_valueController.text) ?? 0;
                  _valueController.text = (current + 1).toString();
                  setState(() {});
                },
              ),
            ],
          ),
        ],
      );
    }

    if (task.isChecklist) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: task.checklistItems.map((item) {
          final isChecked = _checkedItemIds.contains(item.id);
          return CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: isChecked,
            activeColor: _primaryColor,
            title: Text(item.text, style: const TextStyle(color: Colors.white)),
            onChanged: (v) {
              setState(() {
                if (v == true) {
                  _checkedItemIds.add(item.id);
                } else {
                  _checkedItemIds.remove(item.id);
                }
              });
            },
          );
        }).toList(),
      );
    }

    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: _isDoneLocal,
      activeThumbColor: Colors.green,
      title: const Text(
        'تم إنجاز هذا الواجب',
        style: TextStyle(color: Colors.white),
      ),
      onChanged: (v) => setState(() => _isDoneLocal = v),
    );
  }
}

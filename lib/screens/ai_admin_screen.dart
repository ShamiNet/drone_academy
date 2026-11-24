import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../widgets/ai_rich_response.dart';
import '../utils/ai_markdown_text.dart';
import 'dart:async';
import '../utils/admin_access.dart';
import 'package:drone_academy/services/ai_report_pdf_service.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/snackbar_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

class AiAdminScreen extends StatefulWidget {
  const AiAdminScreen({super.key, this.api});
  final ApiService? api;

  @override
  State<AiAdminScreen> createState() => _AiAdminScreenState();
}

class _AiAdminScreenState extends State<AiAdminScreen> {
  final _questionController = TextEditingController();
  late final ApiService _apiService = widget.api ?? ApiService();

  bool _includeUsers = false;
  bool _includeTrainings = false;
  bool _includeResults = false;
  bool _includeNotes = false;
  bool _includeEquipment = false;
  bool _includeCompetitions = false;
  bool _includeSchedule = false;
  bool _includeAppReleaseLog = false;
  bool _includeAppControlPanel = false;

  bool _isLoading = false;
  String? _answer;
  String _answeredQuestion = '';
  String _coverage = '';
  String _model = '';
  String? _error;
  String _mode = 'general';
  int _credential = 0;
  int? _usedCredential;
  int _limit = 50; // ⚡ حد افتراضي للبيانات المجلوبة
  bool _isCached = false; // ⚡ لعرض إشعار عند استخدام الذاكرة المؤقتة
  bool _canUseAI =
      false; // فحص البريد الإلكتروني للسماح باستخدام الذكاء الاصطناعي
  String _editId = ''; // ID للتعديل
  String _trainingId = ''; // ID للتدريب عند إضافة/تعديل خطوات
  List<Map<String, dynamic>> _trainings = []; // قائمة التدريبات للاختيار
  List<Map<String, dynamic>> _competitions = []; // قائمة المنافسات للاختيار
  List<Map<String, dynamic>> _equipment = []; // قائمة المعدات للاختيار

  @override
  void initState() {
    super.initState();
    _checkAIAccess();
    _loadTrainings();
  }

  // فحص ما إذا كان المستخدم له صلاحية استخدام الذكاء الاصطناعي
  void _checkAIAccess() {
    final user = ApiService.currentUser;
    final hasAccess = AdminAccess.isOwner(user);
    setState(() {
      _canUseAI = hasAccess;
    });
  }

  // جلب قائمة التدريبات والمنافسات والمعدات للاختيار
  Future<void> _loadTrainings() async {
    try {
      final trainings = await _apiService.getTrainings();
      final competitions = await _apiService.getCompetitions();
      final equipment = await _apiService.getEquipment();
      if (!mounted) return;
      setState(() {
        _trainings = trainings.cast<Map<String, dynamic>>();
        _competitions = competitions.cast<Map<String, dynamic>>();
        _equipment = equipment.cast<Map<String, dynamic>>();
      });
    } catch (e) {
      // في حالة الخطأ، يمكن ترك القوائم فارغة
      debugPrint('Failed to load trainings/competitions/equipment: $e');
    }
  }

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  Future<void> _sendQuery() async {
    if (_isLoading || !_canUseAI) return;
    final question = _questionController.text.trim();
    if (question.isEmpty) {
      showCustomSnackBar(context, 'الرجاء كتابة السؤال أو الطلب.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _answer = null;
      _isCached = false;
    });

    final scope = {
      'users': _includeUsers,
      'trainings': _includeTrainings,
      'results': _includeResults,
      'dailyNotes': _includeNotes,
      'equipment': _includeEquipment,
      'competitions': _includeCompetitions,
      'schedule': _includeSchedule,
      'appReleaseLog': _includeAppReleaseLog,
      'appControlPanel': _includeAppControlPanel,
    };

    try {
      final response = await _apiService.aiAdminQuery(
        question: question,
        scope: scope,
        mode: _mode,
        limit: _limit,
        editId: _editId,
        trainingId: _trainingId,
        credential: _credential,
      );
      if (!mounted) return;
      setState(() {
        _answer = response['answer']?.toString().trim();
        _answeredQuestion = question;
        _model = response['model']?.toString() ?? '';
        _usedCredential = (response['credentialSlot'] as num?)?.toInt();
        final sources = response['sources'] as List? ?? [];
        _coverage = sources.isEmpty
            ? 'طلب عام دون إرفاق سجلات من الأكاديمية'
            : sources
                  .map(
                    (s) =>
                        '${_scopeName(s['scope'].toString())}: ${s['returned']} من ${s['total']}${s['truncated'] == true ? ' (عينة)' : ''}',
                  )
                  .join(' • ');
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error.toString().replaceFirst('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _scopeName(String key) =>
      const {
        'users': 'المستخدمون',
        'trainings': 'التدريبات',
        'results': 'النتائج',
        'dailyNotes': 'الملاحظات',
        'equipment': 'المعدات',
        'competitions': 'المسابقات',
        'schedule': 'الجدول',
        'appReleaseLog': 'سجل الإصدار',
        'appControlPanel': 'الإعدادات',
      }[key] ??
      key;

  /// نسخ النتيجة إلى الحافظة
  void _copyToClipboard() {
    if (_answer != null) {
      Clipboard.setData(ClipboardData(text: AiMarkdownText.plain(_answer!)));
      showCustomSnackBar(context, '✅ تم نسخ النتيجة بنجاح');
    }
  }

  /// مشاركة النتيجة
  void _shareResult() {
    if (_answer != null) {
      final question = _answeredQuestion;
      final shareText =
          '''
السؤال: $question

الإجابة:
${AiMarkdownText.plain(_answer!)}

___________
تم إنشاؤها بواسطة مساعد الذكاء الاصطناعي - Drone Academy
''';
      SharePlus.instance.share(
        ShareParams(text: shareText, subject: 'نتيجة استعلام الذكاء الاصطناعي'),
      );
    }
  }

  /// تصدير النتيجة إلى PDF
  Future<void> _exportToPdf() async {
    if (_answer == null) return;
    try {
      final question = _answeredQuestion;
      await AiReportPdfService.exportQueryToPdf(
        question: question,
        answer: _answer!,
      );
      if (mounted) {
        showCustomSnackBar(context, '✅ تم تصدير التقرير بنجاح');
      }
    } catch (e) {
      if (mounted) {
        showCustomSnackBar(context, '❌ فشل تصدير PDF: $e');
      }
    }
  }

  Widget _buildScopeSwitch({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      value: value,
      onChanged: _isLoading ? null : onChanged,
      title: Text(label),
    );
  }

  // 2. دالة لفتح نافذة (Dialog) لاختيار المستوى وتفاصيل الاختبار
  // 1. الدالة المحدثة التي ترسل كافة التفاصيل للسيرفر
  // ✅ الدالة المحدثة تستقبل 4 متغيرات الآن (المستوى، الملاحظات، عدد الأسئلة، والوقت)
  Future<void> _requestQuizGeneration(
    int level,
    String notes,
    int questionsCount,
    int timeLimit,
  ) async {
    if (_isLoading || !_canUseAI) return;
    setState(() => _isLoading = true);
    // صياغة السؤال مع المتغيرات الجديدة بشكل صارم
    final String question =
        "قم بإنشاء اختبار نظري للمستوى $level يتكون بالضبط من $questionsCount أسئلة، والوقت المخصص للإجابة عليه هو $timeLimit دقيقة. ركز في الأسئلة على: $notes. تأكد من تنويع أنواع الأسئلة (صح وخطأ، خيارات متعددة، وأسئلة كتابية مقالية) وعدم وضع الإجابة الصحيحة في الخيار الأول دائماً.";

    final navigator = Navigator.of(context, rootNavigator: true);
    final loadingRoute = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: Colors.purpleAccent),
      ),
    );
    unawaited(navigator.push(loadingRoute));
    void closeLoading() {
      if (navigator.mounted && loadingRoute.isActive) {
        navigator.removeRoute(loadingRoute);
      }
    }

    try {
      final response = await _apiService.sendAiAdminQuery(
        question: question,
        mode: 'add_quiz',
        scope: {'trainings': _includeTrainings},
      );

      closeLoading();
      if (!mounted) return;

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text(
            'مسودة اختبار للمراجعة',
            style: TextStyle(color: Colors.greenAccent),
          ),
          content: SingleChildScrollView(
            child: AiRichResponse(
              response['answer']?.toString() ?? 'لم تصل مسودة صالحة.',
              darkBackground: true,
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('حسناً'),
            ),
          ],
        ),
      );
    } catch (e) {
      closeLoading();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("حدث خطأ: $e"), backgroundColor: Colors.red),
      );
    } finally {
      closeLoading();
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // 2. النافذة المحدثة بواجهة متطورة (UI)
  void _showQuizGeneratorWizard() {
    int selectedLevel = 1;
    int selectedQuestionsCount = 7; // القيمة الافتراضية
    int selectedTimeLimit = 15; // القيمة الافتراضية للوقت
    final TextEditingController notesController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
              title: const Row(
                children: [
                  Icon(Icons.auto_awesome, color: Colors.purpleAccent),
                  SizedBox(width: 10),
                  Text(
                    'صانع الاختبارات الذكي',
                    style: TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // --- اختيار المستوى ---
                    const Text(
                      'المستوى التدريبي:',
                      style: TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: selectedLevel,
                          dropdownColor: const Color(0xFF0F172A),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                          isExpanded: true,
                          items: [1, 2, 3, 4, 5]
                              .map(
                                (e) => DropdownMenuItem(
                                  value: e,
                                  child: Text('متدربي المستوى $e'),
                                ),
                              )
                              .toList(),
                          onChanged: (val) =>
                              setDialogState(() => selectedLevel = val!),
                        ),
                      ),
                    ),
                    const SizedBox(height: 15),

                    // --- اختيار العدد والوقت في صف واحد ---
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'عدد الأسئلة:',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F172A),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<int>(
                                    value: selectedQuestionsCount,
                                    dropdownColor: const Color(0xFF0F172A),
                                    style: const TextStyle(
                                      color: Colors.purpleAccent,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    isExpanded: true,
                                    items: [5, 7, 10, 15, 20]
                                        .map(
                                          (e) => DropdownMenuItem(
                                            value: e,
                                            child: Text('$e أسئلة'),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (val) => setDialogState(
                                      () => selectedQuestionsCount = val!,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'الوقت المخصص:',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F172A),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<int>(
                                    value: selectedTimeLimit,
                                    dropdownColor: const Color(0xFF0F172A),
                                    style: const TextStyle(
                                      color: Colors.orangeAccent,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    isExpanded: true,
                                    items: [5, 10, 15, 20, 30, 45, 60]
                                        .map(
                                          (e) => DropdownMenuItem(
                                            value: e,
                                            child: Text('$e دقيقة'),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (val) => setDialogState(
                                      () => selectedTimeLimit = val!,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),

                    // --- نقاط التركيز ---
                    const Text(
                      'نقاط التركيز (اختياري):',
                      style: TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: notesController,
                      style: const TextStyle(color: Colors.white),
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'مثال: ركز على الهبوط الاضطراري...',
                        hintStyle: const TextStyle(
                          color: Colors.white38,
                          fontSize: 12,
                        ),
                        filled: true,
                        fillColor: const Color(0xFF0F172A),
                        border: OutlineInputBorder(
                          borderSide: BorderSide.none,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text(
                    'إلغاء',
                    style: TextStyle(color: Colors.white54),
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.purpleAccent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.memory, size: 18),
                  label: const Text(
                    'توليد الاختبار',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _requestQuizGeneration(
                      selectedLevel,
                      notesController.text.trim().isNotEmpty
                          ? notesController.text.trim()
                          : 'المواضيع التدريبية الأساسية',
                      selectedQuestionsCount,
                      selectedTimeLimit,
                    );
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        appBar: AppBar(title: const Text('مساعد الذكاء الاصطناعي')),
        // ✅ أضف الزر العائم هنا
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _isLoading || !_canUseAI ? null : _showQuizGeneratorWizard,
          backgroundColor: Colors.purpleAccent.shade700,
          icon: const Icon(Icons.quiz_outlined, color: Colors.white),
          label: const Text(
            'مسودة اختبار (AI)',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
        body: !_canUseAI
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.lock_outline,
                      size: 64,
                      color: Colors.orange,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'ميزة الذكاء الاصطناعي غير متاحة',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'عذراً، هذه الميزة متاحة فقط للحسابات المصرح لها.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'اسأل المساعد أو اطلب مسودة للمراجعة. تُرسل الأقسام المحددة إلى Google دون كلمات مرور أو رموز دخول. المساعد لا يحفظ تعديلات أو يعتمد درجات تلقائيًا.',
                    style: TextStyle(fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int>(
                    initialValue: _credential,
                    decoration: const InputDecoration(
                      labelText: 'مفتاح خدمة Google',
                      helperText:
                          'عند تعذر الاتصال ينتقل إلى مفتاح احتياطي تلقائيًا.',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('تلقائي')),
                      DropdownMenuItem(value: 1, child: Text('المفتاح الأول')),
                      DropdownMenuItem(value: 2, child: Text('المفتاح الثاني')),
                      DropdownMenuItem(value: 3, child: Text('المفتاح الثالث')),
                    ],
                    onChanged: _isLoading
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _credential = value);
                            }
                          },
                  ),
                  if (_usedCredential != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('مفتاح آخر إجابة: $_usedCredential'),
                    ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _questionController,
                    enabled: !_isLoading,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: 'السؤال أو الطلب',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: 'مسح النص',
                        onPressed: () {
                          _questionController.clear();
                          setState(() {});
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _mode,
                    decoration: const InputDecoration(
                      labelText: 'نوع الطلب',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'general',
                        child: Text('طلب عام'),
                      ),
                      DropdownMenuItem(value: 'summary', child: Text('ملخصات')),
                      DropdownMenuItem(value: 'qa', child: Text('سؤال وجواب')),
                      DropdownMenuItem(
                        value: 'compare',
                        child: Text('تقارير مقارنة'),
                      ),
                      DropdownMenuItem(
                        value: 'recommend',
                        child: Text('توصيات تدريب'),
                      ),
                      DropdownMenuItem(
                        value: 'add_training',
                        child: Text('اقتراح تدريب جديد'),
                      ),
                      DropdownMenuItem(
                        value: 'edit_training',
                        child: Text('تعديل تدريب موجود'),
                      ),
                      DropdownMenuItem(
                        value: 'add_competition',
                        child: Text('إضافة مسابقة جديدة'),
                      ),
                      DropdownMenuItem(
                        value: 'edit_competition',
                        child: Text('تعديل مسابقة موجودة'),
                      ),
                      DropdownMenuItem(
                        value: 'add_equipment',
                        child: Text('إضافة معدات جديدة'),
                      ),
                      DropdownMenuItem(
                        value: 'edit_equipment',
                        child: Text('تعديل معدات موجودة'),
                      ),
                      DropdownMenuItem(
                        value: 'add_training_steps',
                        child: Text('اقتراح خطوات تدريب'),
                      ),
                      DropdownMenuItem(
                        value: 'edit_training_steps',
                        child: Text('اقتراح تعديل خطوات'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null || _isLoading) return;
                      setState(() => _mode = value);
                    },
                  ),
                  if (_mode.startsWith('edit_'))
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: _mode == 'edit_training'
                          ? DropdownButtonFormField<String>(
                              initialValue: _editId.isNotEmpty ? _editId : null,
                              decoration: const InputDecoration(
                                labelText: 'اختر التدريب للتعديل',
                                border: OutlineInputBorder(),
                              ),
                              items: _trainings.map((training) {
                                return DropdownMenuItem<String>(
                                  value: training['id'],
                                  child: Text(
                                    training['title'] ?? 'تدريب بدون اسم',
                                  ),
                                );
                              }).toList(),
                              onChanged: (value) {
                                setState(() => _editId = value ?? '');
                              },
                            )
                          : _mode == 'edit_competition'
                          ? DropdownButtonFormField<String>(
                              initialValue: _editId.isNotEmpty ? _editId : null,
                              decoration: const InputDecoration(
                                labelText: 'اختر المسابقة للتعديل',
                                border: OutlineInputBorder(),
                              ),
                              items: _competitions.map((competition) {
                                return DropdownMenuItem<String>(
                                  value: competition['id'],
                                  child: Text(
                                    competition['title'] ?? 'مسابقة بدون اسم',
                                  ),
                                );
                              }).toList(),
                              onChanged: (value) {
                                setState(() => _editId = value ?? '');
                              },
                            )
                          : _mode == 'edit_equipment'
                          ? DropdownButtonFormField<String>(
                              initialValue: _editId.isNotEmpty ? _editId : null,
                              decoration: const InputDecoration(
                                labelText: 'اختر المعدات للتعديل',
                                border: OutlineInputBorder(),
                              ),
                              items: _equipment.map((item) {
                                return DropdownMenuItem<String>(
                                  value: item['id'],
                                  child: Text(item['name'] ?? 'معدات بدون اسم'),
                                );
                              }).toList(),
                              onChanged: (value) {
                                setState(() => _editId = value ?? '');
                              },
                            )
                          : TextField(
                              decoration: InputDecoration(
                                labelText: 'معرف العنصر المراد تعديله (ID)',
                                border: const OutlineInputBorder(),
                              ),
                              onChanged: (value) => _editId = value,
                            ),
                    ),
                  if (_mode.contains('training_steps'))
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: DropdownButtonFormField<String>(
                        initialValue: _trainingId.isNotEmpty
                            ? _trainingId
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'اختر التدريب',
                          border: OutlineInputBorder(),
                        ),
                        items: _trainings.map((training) {
                          return DropdownMenuItem<String>(
                            value: training['id'],
                            child: Text(training['title'] ?? 'تدريب بدون اسم'),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() => _trainingId = value ?? '');
                        },
                      ),
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    'نطاق البيانات المسموح بها:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  _buildScopeSwitch(
                    label: 'المستخدمون',
                    value: _includeUsers,
                    onChanged: (v) => setState(() => _includeUsers = v),
                  ),
                  _buildScopeSwitch(
                    label: 'التدريبات',
                    value: _includeTrainings,
                    onChanged: (v) => setState(() => _includeTrainings = v),
                  ),
                  _buildScopeSwitch(
                    label: 'النتائج',
                    value: _includeResults,
                    onChanged: (v) => setState(() => _includeResults = v),
                  ),
                  _buildScopeSwitch(
                    label: 'الملاحظات اليومية',
                    value: _includeNotes,
                    onChanged: (v) => setState(() => _includeNotes = v),
                  ),
                  _buildScopeSwitch(
                    label: 'المعدات والمخزون',
                    value: _includeEquipment,
                    onChanged: (v) => setState(() => _includeEquipment = v),
                  ),
                  _buildScopeSwitch(
                    label: 'المسابقات',
                    value: _includeCompetitions,
                    onChanged: (v) => setState(() => _includeCompetitions = v),
                  ),
                  _buildScopeSwitch(
                    label: 'الجدول',
                    value: _includeSchedule,
                    onChanged: (v) => setState(() => _includeSchedule = v),
                  ),
                  _buildScopeSwitch(
                    label: 'سجل إصدار التطبيق',
                    value: _includeAppReleaseLog,
                    onChanged: (v) => setState(() => _includeAppReleaseLog = v),
                  ),
                  _buildScopeSwitch(
                    label: 'لوحة تحكم التطبيق',
                    value: _includeAppControlPanel,
                    onChanged: (v) =>
                        setState(() => _includeAppControlPanel = v),
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  // ⚡ إضافة تحكم في عدد السجلات المجلوبة
                  const Text(
                    'حد البيانات (توفير الحصص):',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Slider(
                          value: _limit.toDouble(),
                          min: 10,
                          max: 100,
                          divisions: 19,
                          label: '$_limit سجل',
                          onChanged: (value) {
                            setState(() => _limit = value.toInt());
                          },
                        ),
                      ),
                      Text('$_limit', style: const TextStyle(fontSize: 16)),
                    ],
                  ),
                  const Text(
                    'كلما قلّ العدد، قلّ استهلاك حصص Firebase',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _isLoading ? null : _sendQuery,
                    icon: const Icon(Icons.auto_awesome),
                    label: Text(_isLoading ? 'جاري التحليل...' : 'إرسال'),
                  ),
                  const SizedBox(height: 8),
                  // ⚡ زر لمسح الذاكرة المؤقتة
                  TextButton.icon(
                    onPressed: () {
                      if (_isLoading) return;
                      setState(() {
                        _answer = null;
                        _error = null;
                        _coverage = '';
                        _model = '';
                      });
                      showCustomSnackBar(context, 'تم مسح النتيجة الحالية');
                    },
                    icon: const Icon(Icons.delete_sweep, size: 18),
                    label: const Text('مسح النتيجة الحالية'),
                  ),
                  const SizedBox(height: 16),
                  if (_answer != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Google Gemini • $_model\n$_coverage',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.tealAccent,
                        ),
                      ),
                    ),
                  if (_error != null)
                    Text(
                      _error!,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  // ⚡ إشعار عند استخدام البيانات من الذاكرة المؤقتة
                  if (_isCached)
                    Container(
                      padding: const EdgeInsets.all(8),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.blue.shade200),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.cached, color: Colors.blue, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'هذه النتيجة من الذاكرة المؤقتة (لم يتم استهلاك حصص)',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.blue,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (_answer != null)
                    Card(
                      elevation: 3,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // رأس البطاقة مع أزرار الإجراءات
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(12),
                                topRight: Radius.circular(12),
                              ),
                              border: Border(
                                bottom: BorderSide(
                                  color: Colors.green.shade200,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.auto_awesome,
                                  color: Colors.green,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'الإجابة:',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: Colors.green,
                                    ),
                                  ),
                                ),
                                // زر النسخ
                                IconButton(
                                  icon: const Icon(Icons.copy, size: 20),
                                  tooltip: 'نسخ النتيجة',
                                  color: Colors.green.shade700,
                                  onPressed: _copyToClipboard,
                                ),
                                // زر المشاركة
                                IconButton(
                                  icon: const Icon(Icons.share, size: 20),
                                  tooltip: 'مشاركة النتيجة',
                                  color: Colors.green.shade700,
                                  onPressed: _shareResult,
                                ),
                                // زر تصدير PDF
                                IconButton(
                                  icon: const Icon(
                                    Icons.picture_as_pdf,
                                    size: 20,
                                  ),
                                  tooltip: 'تصدير PDF',
                                  color: Colors.green.shade700,
                                  onPressed: _exportToPdf,
                                ),
                              ],
                            ),
                          ),
                          // محتوى النتيجة (قابل للتحديد والنسخ)
                          Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: AiRichResponse(_answer!),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

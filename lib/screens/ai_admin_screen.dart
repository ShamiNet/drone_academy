import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/snackbar_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class AiAdminScreen extends StatefulWidget {
  const AiAdminScreen({super.key});

  @override
  State<AiAdminScreen> createState() => _AiAdminScreenState();
}

class _AiAdminScreenState extends State<AiAdminScreen> {
  final _questionController = TextEditingController();
  final ApiService _apiService = ApiService();

  bool _includeUsers = true;
  bool _includeTrainings = true;
  bool _includeResults = true;
  bool _includeNotes = true;
  bool _includeEquipment = false;
  bool _includeCompetitions = false;
  bool _includeSchedule = false;
  bool _includeAppReleaseLog = false;
  bool _includeAppControlPanel = false;

  bool _isLoading = false;
  String? _answer;
  String? _error;
  String _mode = 'general';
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
    final hasAccess = user?['email'] == 'kloklop8@gmail.com';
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
      setState(() {
        _trainings = trainings.cast<Map<String, dynamic>>();
        _competitions = competitions.cast<Map<String, dynamic>>();
        _equipment = equipment.cast<Map<String, dynamic>>();
      });
    } catch (e) {
      // في حالة الخطأ، يمكن ترك القوائم فارغة
      print('Failed to load trainings/competitions/equipment: $e');
    }
  }

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  Future<void> _sendQuery() async {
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

    final response = await _apiService.aiAdminQuery(
      question: question,
      scope: scope,
      mode: _mode,
      limit: _limit, // ⚡ تمرير الحد للـ API
      editId: _editId, // إرسال ID للتعديل
      trainingId: _trainingId, // إرسال ID للتدريب
    );

    if (!mounted) return;

    setState(() {
      _isLoading = false;
      if (response['success'] == true) {
        _answer = response['answer']?.toString().trim();
        _isCached =
            response['cached'] == true; // ⚡ كشف إذا كانت من الذاكرة المؤقتة
      } else {
        _error = response['error']?.toString() ?? 'حدث خطأ غير معروف.';
      }
    });
  }

  /// نسخ النتيجة إلى الحافظة
  void _copyToClipboard() {
    if (_answer != null) {
      Clipboard.setData(ClipboardData(text: _answer!));
      showCustomSnackBar(context, '✅ تم نسخ النتيجة بنجاح');
    }
  }

  /// مشاركة النتيجة
  void _shareResult() {
    if (_answer != null) {
      final question = _questionController.text.trim();
      final shareText =
          '''
السؤال: $question

الإجابة:
$_answer

___________
تم إنشاؤها بواسطة مساعد الذكاء الاصطناعي - Drone Academy
''';
      Share.share(shareText, subject: 'نتيجة استعلام الذكاء الاصطناعي');
    }
  }

  /// تصدير النتيجة إلى PDF
  Future<void> _exportToPdf() async {
    if (_answer == null) return;

    try {
      final question = _questionController.text.trim();

      // تحميل خط عربي من الأصول
      final arabicFont = await PdfGoogleFonts.cairoRegular();
      final arabicBoldFont = await PdfGoogleFonts.cairoBold();

      final pdf = pw.Document();

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          textDirection: pw.TextDirection.rtl,
          theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicBoldFont),
          build: (context) => [
            // الترويسة
            pw.Header(
              level: 0,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'تقرير الذكاء الاصطناعي',
                    style: pw.TextStyle(
                      fontSize: 24,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'Drone Academy',
                    style: const pw.TextStyle(
                      fontSize: 14,
                      color: PdfColors.grey,
                    ),
                  ),
                  pw.Divider(thickness: 2),
                ],
              ),
            ),
            pw.SizedBox(height: 16),
            // السؤال
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.blue50,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'السؤال:',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 8),
                  pw.Text(question, style: const pw.TextStyle(fontSize: 14)),
                ],
              ),
            ),
            pw.SizedBox(height: 20),
            // الإجابة
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.green50,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'الإجابة:',
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 8),
                  pw.Text(
                    _answer!,
                    style: const pw.TextStyle(fontSize: 13, lineSpacing: 1.5),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 30),
            // التذييل
            pw.Text(
              'تاريخ التوليد: ${DateTime.now().toString().substring(0, 16)}',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey),
            ),
          ],
        ),
      );

      // حفظ ومشاركة PDF
      await Printing.sharePdf(
        bytes: await pdf.save(),
        filename: 'AI_Report_${DateTime.now().millisecondsSinceEpoch}.pdf',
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
      onChanged: onChanged,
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
    // صياغة السؤال مع المتغيرات الجديدة بشكل صارم
    final String question =
        "قم بإنشاء اختبار نظري للمستوى $level يتكون بالضبط من $questionsCount أسئلة، والوقت المخصص للإجابة عليه هو $timeLimit دقيقة. ركز في الأسئلة على: $notes. تأكد من تنويع أنواع الأسئلة (صح وخطأ، خيارات متعددة، وأسئلة كتابية مقالية) وعدم وضع الإجابة الصحيحة في الخيار الأول دائماً.";

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(
        child: CircularProgressIndicator(color: Colors.purpleAccent),
      ),
    );

    try {
      final response = await ApiService().sendAiAdminQuery(
        question: question,
        mode: 'add_quiz',
        scope: {'trainings': true},
      );

      Navigator.pop(context); // إغلاق التحميل

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text(
            'نجاح العملية 🚀',
            style: TextStyle(color: Colors.greenAccent),
          ),
          content: Text(
            response['answer'] ?? 'تم إنشاء الاختبار بنجاح.',
            style: const TextStyle(color: Colors.white, height: 1.5),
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
      Navigator.pop(context); // إغلاق التحميل
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("حدث خطأ: $e"), backgroundColor: Colors.red),
      );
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
    return Scaffold(
      appBar: AppBar(title: const Text('مساعد الذكاء الاصطناعي')),
      // ✅ أضف الزر العائم هنا
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showQuizGeneratorWizard,
        backgroundColor: Colors.purpleAccent.shade700,
        icon: const Icon(Icons.quiz_outlined, color: Colors.white),
        label: const Text(
          'صنع اختبار (AI)',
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
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
                  'اكتب طلبك وسيقوم النظام بتحليل البيانات المطلوبة والرد عليك.',
                  style: TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _questionController,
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
                    DropdownMenuItem(value: 'general', child: Text('طلب عام')),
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
                      child: Text('إضافة تدريب جديد'),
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
                      child: Text('إضافة خطوات تدريب'),
                    ),
                    DropdownMenuItem(
                      value: 'edit_training_steps',
                      child: Text('تعديل خطوات تدريب'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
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
                      initialValue: _trainingId.isNotEmpty ? _trainingId : null,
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
                  onChanged: (v) => setState(() => _includeAppControlPanel = v),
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
                        max: 200,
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
                    _apiService.clearAllCache();
                    showCustomSnackBar(
                      context,
                      '✅ تم مسح الذاكرة المؤقتة بنجاح',
                    );
                  },
                  icon: const Icon(Icons.delete_sweep, size: 18),
                  label: const Text('مسح الذاكرة المؤقتة (توفير المساحة)'),
                ),
                const SizedBox(height: 16),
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
                            style: TextStyle(fontSize: 12, color: Colors.blue),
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
                              bottom: BorderSide(color: Colors.green.shade200),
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
                          child: SelectableText(
                            _answer!,
                            style: const TextStyle(height: 1.6, fontSize: 15),
                            textDirection: TextDirection.rtl,
                            textAlign: TextAlign.start,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

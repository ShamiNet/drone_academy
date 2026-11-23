import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../widgets/ai_rich_response.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class AdminReviewResultsScreen extends StatefulWidget {
  const AdminReviewResultsScreen({super.key});

  @override
  State<AdminReviewResultsScreen> createState() =>
      _AdminReviewResultsScreenState();
}

class _AdminReviewResultsScreenState extends State<AdminReviewResultsScreen> {
  bool _isLoading = true;
  List<dynamic> _results = [];

  final TextEditingController _feedbackController = TextEditingController();
  final Map<int, TextEditingController> _scoreControllers = {};

  final Color bgDark = const Color(0xFF0F172A);
  final Color cardDark = const Color(0xFF1E293B);
  final Color accentColor = const Color(0xFF38BDF8);
  final Color successColor = const Color(0xFF10B981);
  final Color errorColor = const Color(0xFFEF4444);

  @override
  void initState() {
    super.initState();
    _loadAllResults();
  }

  @override
  void dispose() {
    _feedbackController.dispose();
    for (var controller in _scoreControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadAllResults() async {
    setState(() => _isLoading = true);
    try {
      final results = await ApiService().fetchAllQuizResults();
      setState(() {
        _results = results;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      _showSnackBar('خطأ في جلب البيانات: $e', isError: true);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? errorColor : successColor,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _confirmDeleteAll() {
    if (_results.isEmpty) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: errorColor, size: 28),
            const SizedBox(width: 10),
            Text(
              'تحذير أمني',
              style: TextStyle(color: errorColor, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: const Text(
          'هل أنت متأكد من رغبتك في مسح كامل سجل نتائج المتدربين؟\nلا يمكن التراجع عن هذا الإجراء وسيتم حذف جميع البيانات بشكل نهائي.',
          style: TextStyle(color: Colors.white, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: errorColor),
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isLoading = true);
              bool success = await ApiService().deleteAllQuizResults();
              if (success) {
                _showSnackBar('تم مسح قاعدة بيانات النتائج بالكامل');
                _loadAllResults();
              } else {
                _showSnackBar('حدث خطأ أثناء المسح الشامل', isError: true);
                setState(() => _isLoading = false);
              }
            },
            child: const Text(
              'نعم، امسح السجل',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmDeleteSingleResult(Map<String, dynamic> result) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: const Text(
          'حذف تقرير المتدرب',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'هل تريد حذف نتيجة المتدرب: ${result['traineeName']}؟',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'حذف التقرير',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      bool success = await ApiService().deleteQuizResult(result['id']);
      if (success) {
        _showSnackBar('تم حذف التقرير بنجاح');
        return true;
      } else {
        _showSnackBar('تعذر حذف التقرير، حاول مجدداً', isError: true);
        return false;
      }
    }
    return false;
  }

  // ✅ حساب "علامة الأتمتة" الصافية ديناميكياً لتجنب التراكم الخاطئ للدرجات
  int _getAutoGradedScore(Map<String, dynamic> result) {
    int score = 0;
    final quizData = result['quizData'];
    if (quizData == null) return 0;

    final questions = quizData['questions'] as List? ?? [];
    final userAnswers = result['answers'] as List? ?? [];

    for (int i = 0; i < questions.length; i++) {
      if (i < userAnswers.length) {
        final q = questions[i];
        final uAns = userAnswers[i];
        final correctIdx = q['correctOptionIndex'];
        final points = q['points'] ?? 10;

        // احتساب علامات الأسئلة المؤتمتة فقط (متعددة الخيارات)
        if (uAns is int && correctIdx is int && uAns == correctIdx) {
          score += (points as int);
        }
      }
    }
    return score;
  }

  // =========================================================================
  // 📄 معالج التقارير المتقدم (Report Wizard)
  // =========================================================================

  // =========================================================================
  // 📄 معالج التقارير المتقدم (Report Wizard) - مع ميزة التحديد الفردي
  // =========================================================================

  Future<void> _openReportWizard() async {
    if (_results.isEmpty) {
      _showSnackBar('لا توجد تقارير حالية لطباعتها', isError: true);
      return;
    }

    String filterStatus = 'all'; // all, passed, failed
    bool includeStats = true;

    // 1. استخراج أسماء ومعرفات المتدربين الفريدين من النتائج
    Map<String, String> uniqueTrainees = {};
    for (var r in _results) {
      final uid = r['traineeUid']?.toString() ?? '';
      if (uid.isNotEmpty) {
        uniqueTrainees[uid] = r['traineeName'] ?? 'مجهول';
      }
    }

    // 2. تفعيل التحديد الافتراضي للجميع
    Set<String> selectedTrainees = uniqueTrainees.keys.toSet();

    await showModalBottomSheet(
      context: context,
      backgroundColor: bgDark,
      isScrollControlled: true, // يسمح بتمدد النافذة لتسع القائمة
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                top: 24.0,
                left: 24.0,
                right: 24.0,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24.0,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.analytics_outlined, color: accentColor),
                      const SizedBox(width: 10),
                      const Text(
                        'إعدادات التقرير الشامل',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: Colors.white10, height: 30),

                  const Text(
                    'تصفية النتائج المستهدفة:',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: filterStatus,
                    dropdownColor: cardDark,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'all',
                        child: Text('جميع الحالات (الكل)'),
                      ),
                      DropdownMenuItem(
                        value: 'passed',
                        child: Text('المجتازين فقط (50% وأعلى)'),
                      ),
                      DropdownMenuItem(
                        value: 'failed',
                        child: Text('غير المجتازين (إعادة)'),
                      ),
                    ],
                    onChanged: (v) => setModalState(() => filterStatus = v!),
                  ),

                  const SizedBox(height: 15),

                  // 👇 القسم الجديد لاختيار متدربين محددين
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'تحديد المتدربين للإدراج:',
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                      TextButton(
                        onPressed: () {
                          setModalState(() {
                            if (selectedTrainees.length ==
                                uniqueTrainees.length) {
                              selectedTrainees.clear(); // إلغاء الكل
                            } else {
                              selectedTrainees.addAll(
                                uniqueTrainees.keys,
                              ); // تحديد الكل
                            }
                          });
                        },
                        child: Text(
                          selectedTrainees.length == uniqueTrainees.length
                              ? 'إلغاء الكل'
                              : 'تحديد الكل',
                          style: TextStyle(
                            color: accentColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    height: 150, // ارتفاع ثابت للقائمة لكي لا تملأ الشاشة
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      children: uniqueTrainees.entries.map((entry) {
                        return CheckboxListTile(
                          title: Text(
                            entry.value,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                          ),
                          value: selectedTrainees.contains(entry.key),
                          activeColor: accentColor,
                          checkColor: Colors.black,
                          dense: true,
                          side: const BorderSide(color: Colors.white54),
                          onChanged: (bool? val) {
                            setModalState(() {
                              if (val == true) {
                                selectedTrainees.add(entry.key);
                              } else {
                                selectedTrainees.remove(entry.key);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ),

                  const SizedBox(height: 15),

                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'تضمين لوحة الإحصائيات',
                      style: TextStyle(color: Colors.white),
                    ),
                    subtitle: const Text(
                      'يعرض متوسط الدرجات للأسماء المحددة أعلاه',
                      style: TextStyle(color: Colors.white38, fontSize: 12),
                    ),
                    activeThumbColor: accentColor,
                    value: includeStats,
                    onChanged: (v) => setModalState(() => includeStats = v),
                  ),

                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: accentColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(
                        Icons.picture_as_pdf,
                        color: Colors.black,
                      ),
                      label: const Text(
                        'إصدار التقرير النهائي',
                        style: TextStyle(
                          color: Colors.black,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () {
                        if (selectedTrainees.isEmpty) {
                          _showSnackBar(
                            'يجب تحديد متدرب واحد على الأقل',
                            isError: true,
                          );
                          return;
                        }
                        Navigator.pop(ctx);
                        _generateAdvancedPdfReport(
                          filterStatus,
                          includeStats,
                          selectedTrainees,
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ✅ دالة التوليد تم تحديثها لتستقبل قائمة المحددين
  Future<void> _generateAdvancedPdfReport(
    String filterStatus,
    bool includeStats,
    Set<String> selectedTrainees,
  ) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final loadingRoute = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          Center(child: CircularProgressIndicator(color: accentColor)),
    );
    unawaited(navigator.push(loadingRoute));
    void closeLoading() {
      if (navigator.mounted && loadingRoute.isActive) {
        navigator.removeRoute(loadingRoute);
      }
    }

    try {
      // 1. معالجة وتصفية البيانات بناءً على اختيارك
      List<Map<String, dynamic>> filteredResults = [];
      int totalScores = 0;
      int passedCount = 0;

      for (var r in _results) {
        final uid = r['traineeUid']?.toString() ?? '';

        // ⛔ تخطي المتدرب إذا لم تقم أنت بتحديده
        if (!selectedTrainees.contains(uid)) continue;

        int score = (r['earnedScore'] as num?)?.toInt() ?? 0;
        int total = (r['totalScore'] as num?)?.toInt() ?? 100;
        int percent = total > 0 ? ((score / total) * 100).toInt() : 0;
        bool isPassed = percent >= 50;

        if (filterStatus == 'passed' && !isPassed) continue;
        if (filterStatus == 'failed' && isPassed) continue;

        filteredResults.add(r);
        totalScores += percent;
        if (isPassed) passedCount++;
      }

      if (filteredResults.isEmpty) {
        Navigator.pop(context);
        _showSnackBar(
          'لا يوجد متدربين يطابقون خيارات التصفية والتحديد',
          isError: true,
        );
        return;
      }

      // الإحصائيات
      final int avgScore = filteredResults.isNotEmpty
          ? (totalScores / filteredResults.length).toInt()
          : 0;
      final int passRate = filteredResults.isNotEmpty
          ? ((passedCount / filteredResults.length) * 100).toInt()
          : 0;

      // 2. تجهيز الـ PDF
      final pdf = pw.Document();
      final font = await PdfGoogleFonts.cairoRegular();
      final boldFont = await PdfGoogleFonts.cairoBold();
      final emojiFont = await PdfGoogleFonts.notoColorEmoji(); // خط الإيموجي

      pdf.addPage(
        pw.MultiPage(
          theme: pw.ThemeData.withFont(
            base: font,
            bold: boldFont,
            fontFallback: [emojiFont], // دمج خط الإيموجي
          ),
          textDirection: pw.TextDirection.rtl,
          margin: const pw.EdgeInsets.all(30),
          build: (pw.Context context) {
            return [
              // الترويسة
              pw.Header(
                level: 0,
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'أكاديمية الدرون المتقدمة',
                          style: pw.TextStyle(
                            fontSize: 22,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromInt(0xFF0F172A),
                          ),
                        ),
                        pw.Text(
                          'السجل الاستراتيجي لنتائج المتدربين',
                          style: pw.TextStyle(
                            fontSize: 14,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ),
                    pw.Text(
                      'تاريخ الإصدار:\n${DateFormat('yyyy/MM/dd').format(DateTime.now())}',
                      textAlign: pw.TextAlign.left,
                      style: const pw.TextStyle(
                        fontSize: 10,
                        color: PdfColors.grey600,
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),

              // لوحة الإحصائيات (إذا تم تفعيلها)
              if (includeStats) ...[
                pw.Container(
                  padding: const pw.EdgeInsets.all(15),
                  decoration: pw.BoxDecoration(
                    color: PdfColor.fromInt(0xFFF1F5F9),
                    borderRadius: const pw.BorderRadius.all(
                      pw.Radius.circular(10),
                    ),
                    border: pw.Border.all(color: PdfColors.grey300),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                    children: [
                      _buildPdfStatBox(
                        'إجمالي السجلات',
                        '${filteredResults.length}',
                        PdfColors.blue800,
                      ),
                      _buildPdfStatBox(
                        'متوسط الدرجات',
                        '$avgScore%',
                        PdfColors.orange800,
                      ),
                      _buildPdfStatBox(
                        'نسبة الاجتياز',
                        '$passRate%',
                        passRate >= 50 ? PdfColors.green800 : PdfColors.red800,
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 20),
              ],

              // جدول النتائج المتقدم
              pw.TableHelper.fromTextArray(
                context: context,
                border: pw.TableBorder.all(
                  color: PdfColors.grey300,
                  width: 0.5,
                ),
                headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColor.fromInt(0xFF1E293B),
                ),
                cellAlignment: pw.Alignment.center,
                cellStyle: const pw.TextStyle(fontSize: 11),
                oddRowDecoration: const pw.BoxDecoration(
                  color: PdfColor.fromInt(0xFFF8FAFC),
                ), // تلوين الصفوف الفردية
                headers: [
                  'م',
                  'الاسم',
                  'المهمة/الاختبار',
                  'النتيجة',
                  'النسبة',
                  'التقييم',
                ],
                data: List<List<String>>.generate(filteredResults.length, (
                  index,
                ) {
                  final r = filteredResults[index];
                  int score = (r['earnedScore'] as num?)?.toInt() ?? 0;
                  int total = (r['totalScore'] as num?)?.toInt() ?? 100;
                  int percent = total > 0 ? ((score / total) * 100).toInt() : 0;
                  String status = percent >= 50
                      ? '✅ مجتاز'
                      : '❌ إعادة'; // عادت الرموز لتعمل

                  return [
                    '${index + 1}',
                    r['traineeName'] ?? 'مجهول',
                    r['quizTitle'] ?? 'غير معروف',
                    '$score / $total',
                    '$percent%',
                    status,
                  ];
                }),
              ),

              pw.SizedBox(height: 40),
              // التذييل الرسمي
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'اعتماد الإدارة العليا:',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text('توقيع المدرب المختص: .........................'),
                ],
              ),
            ];
          },
        ),
      );

      closeLoading();
      if (!mounted) return;

      // فتح نافذة الطباعة التفاعلية
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdf.save(),
        name: 'Strategic_Report_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
    } catch (e) {
      closeLoading();
      if (!mounted) return;
      _showSnackBar('حدث خطأ أثناء معالجة التقرير المتقدم: $e', isError: true);
    } finally {
      closeLoading();
    }
  }

  // دالة مساعدة لرسم مربعات الإحصائيات داخل الـ PDF
  pw.Widget _buildPdfStatBox(String title, String value, PdfColor color) {
    return pw.Column(
      children: [
        pw.Text(
          title,
          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 18,
            fontWeight: pw.FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: bgDark,
        appBar: AppBar(
          title: const Text(
            'سجل تقارير المتدربين',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          backgroundColor: bgDark,
          elevation: 0,
          centerTitle: true,
          actions: [
            // ✅ زر طباعة التقرير الجديد
            IconButton(
              icon: const Icon(
                Icons.picture_as_pdf_outlined,
                color: Colors.white,
              ),
              tooltip: 'معالج التقارير المتقدم',
              onPressed: _openReportWizard, // تم تغيير الدالة هنا
            ),
            if (_results.isNotEmpty)
              IconButton(
                icon: Icon(
                  Icons.delete_sweep,
                  color: errorColor.withValues(alpha: 0.8),
                ),
                tooltip: 'مسح السجل بالكامل',
                onPressed: _confirmDeleteAll,
              ),
          ],
        ),
        body: _isLoading
            ? Center(child: CircularProgressIndicator(color: accentColor))
            : _results.isEmpty
            ? _buildEmptyState()
            : RefreshIndicator(
                onRefresh: _loadAllResults,
                color: accentColor,
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _results.length,
                  itemBuilder: (context, index) =>
                      _buildResultReportCard(_results[index]),
                ),
              ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.analytics_outlined,
            size: 80,
            color: accentColor.withValues(alpha: 0.1),
          ),
          const SizedBox(height: 16),
          const Text(
            'لا توجد تقارير بانتظار المراجعة',
            style: TextStyle(color: Colors.white30, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildResultReportCard(Map<String, dynamic> result) {
    int score = result['earnedScore'] ?? 0;
    int total = result['totalScore'] ?? 100;
    double percent = total > 0 ? (score / total) * 100 : 0;
    bool isPassed = percent >= 50;

    String dateStr = 'وقت غير متوفر';
    if (result['date'] != null) {
      DateTime dt = DateTime.parse(result['date']).toLocal();
      dateStr = DateFormat('yyyy/MM/dd | hh:mm a').format(dt);
    }

    return Dismissible(
      key: Key(result['id'] ?? UniqueKey().toString()),
      direction: DismissDirection.endToStart,
      confirmDismiss: (direction) async {
        return await _confirmDeleteSingleResult(result);
      },
      onDismissed: (direction) {
        setState(() {
          _results.removeWhere((item) => item['id'] == result['id']);
        });
      },
      background: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: errorColor.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 30),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: cardDark,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
        ),
        child: InkWell(
          onTap: () {
            var feedbackData = result['feedback'];
            String finalFeedback = '';

            if (feedbackData is String) {
              finalFeedback = feedbackData;
            } else if (feedbackData is List) {
              if (feedbackData.isNotEmpty && feedbackData.first is String) {
                finalFeedback = feedbackData.join('\n');
              } else {
                finalFeedback = '';
              }
            }

            _feedbackController.text = finalFeedback;
            _scoreControllers.clear();
            _showDetailsModal(result);
          },
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: (isPassed ? successColor : errorColor).withValues(
                      alpha: 0.1,
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: (isPassed ? successColor : errorColor).withValues(
                        alpha: 0.3,
                      ),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      '${percent.toInt()}%',
                      style: TextStyle(
                        color: isPassed ? successColor : errorColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        result['traineeName'] ?? 'متدرب غير معروف',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        result['quizTitle'] ??
                            (result['quizData'] != null
                                ? result['quizData']['title']
                                : 'اختبار غير معروف'),
                        style: TextStyle(color: accentColor, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        dateStr,
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.swipe_left, size: 18, color: Colors.white24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDetailsModal(Map<String, dynamic> result) {
    final quizData = result['quizData'];
    final questions = quizData != null ? quizData['questions'] as List : [];
    final userAnswers = (result['answers'] as List?) ?? [];

    bool isSavingModal = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: bgDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => DraggableScrollableSheet(
          initialChildSize: 0.9,
          maxChildSize: 0.95,
          minChildSize: 0.6,
          expand: false,
          builder: (context, scrollController) => Column(
            children: [
              _buildModalHeader(result),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  itemCount: questions.length + 1,
                  itemBuilder: (context, index) {
                    if (index < questions.length) {
                      final q = questions[index];
                      final uAns = userAnswers.length > index
                          ? userAnswers[index]
                          : null;
                      final correctIdx = q['correctOptionIndex'];
                      // ✅ تم تمرير التابع setModalState لتحديث الكارت من الداخل فور الاعتماد
                      return _buildQuestionReviewBlock(
                        index,
                        q,
                        uAns,
                        correctIdx,
                        result,
                        setModalState,
                      );
                    } else {
                      return _buildAdminFeedbackSection(
                        result,
                        isSavingModal,
                        setModalState,
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModalHeader(Map<String, dynamic> result) {
    int score = result['earnedScore'] ?? 0;
    int total = result['totalScore'] ?? 100;

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result['traineeName'] ?? 'متدرب',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    result['quizTitle'] ?? 'الاختبار',
                    style: TextStyle(color: accentColor, fontSize: 14),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: successColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$score / $total',
                  style: TextStyle(
                    color: successColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(color: Colors.white10),
        ],
      ),
    );
  }

  Widget _buildQuestionReviewBlock(
    int index,
    dynamic q,
    dynamic uAns,
    dynamic correctIdx,
    Map<String, dynamic> result,
    StateSetter setModalState, // ✅ إضافة الـ StateSetter لدعم التقييم التفاعلي
  ) {
    bool isWritten = uAns is String;
    String questionText = q['questionText'] ?? 'بدون نص';
    String? imageUrl = q['imageUrl'];
    int points = q['points'] ?? 10;

    // ✅ جلب العلامات اليدوية السابقة من قاعدة البيانات لتهيئة الحقل
    final manualScores = result['manualScores'] as Map<String, dynamic>? ?? {};

    if (isWritten && !_scoreControllers.containsKey(index)) {
      _scoreControllers[index] = TextEditingController(
        text: manualScores[index.toString()]?.toString() ?? '0',
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'السؤال ${index + 1}',
                style: TextStyle(
                  color: accentColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              if (isWritten)
                const Icon(
                  Icons.edit_note,
                  color: Colors.orangeAccent,
                  size: 18,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            questionText,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              height: 1.4,
            ),
          ),
          if (imageUrl != null && imageUrl.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  imageUrl,
                  width: double.infinity,
                  height: 180,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      const SizedBox.shrink(),
                ),
              ),
            ),
          const SizedBox(height: 16),
          if (!isWritten) ...[
            ...List.generate(4, (optIdx) {
              final options = q['options'] as List?;
              if (options == null || options.length <= optIdx) {
                return const SizedBox();
              }
              final optText = options[optIdx].toString();
              if (optText.trim().isEmpty) return const SizedBox();

              bool isStudentPick = uAns == optIdx;
              bool isCorrectAnswer = correctIdx == optIdx;

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isCorrectAnswer
                      ? successColor.withValues(alpha: 0.1)
                      : (isStudentPick
                            ? errorColor.withValues(alpha: 0.1)
                            : cardDark),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isCorrectAnswer
                        ? successColor
                        : (isStudentPick
                              ? errorColor
                              : Colors.white.withValues(alpha: 0.05)),
                    width: isCorrectAnswer || isStudentPick ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isCorrectAnswer
                          ? Icons.check_circle
                          : (isStudentPick
                                ? Icons.cancel
                                : Icons.circle_outlined),
                      size: 16,
                      color: isCorrectAnswer
                          ? successColor
                          : (isStudentPick ? errorColor : Colors.white10),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        optText,
                        style: TextStyle(
                          color: isCorrectAnswer || isStudentPick
                              ? Colors.white
                              : Colors.white60,
                        ),
                      ),
                    ),
                    if (isStudentPick)
                      Text(
                        ' (إجابة المتدرب)',
                        style: TextStyle(
                          color: isCorrectAnswer ? successColor : errorColor,
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              );
            }),
          ] else ...[
            const Text(
              'إجابة المتدرب المكتوبة:',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white10),
              ),
              child: Text(
                uAns.isEmpty ? 'لم يكتب إجابة' : uAns,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.5,
                ),
              ),
            ),
            // 🤖 [المكان الثاني]: هنا يتم دمج كارت المساعد الذكي تحت إجابة الطالب مباشرة
            AiGradingCard(
              questionText: questionText,
              traineeAnswer: uAns,
              maxPoints: points,
              onGradeAccepted: (score, feedback) {
                // ميكنة إدخال البيانات تلقائياً في التكست فيلد وصندوق التعليقات العام
                setModalState(() {
                  _scoreControllers[index]?.text = score.toString();
                  _feedbackController.text = feedback;
                });
                _showSnackBar(
                  'تم تطبيق درجة الذكاء الاصطناعي والملاحظات في الخانات بنجاح',
                );
              },
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Text(
                  'علامة السؤال:',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: _scoreControllers[index],
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: accentColor,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      suffixText: '/ $points',
                      suffixStyle: const TextStyle(
                        color: Colors.white38,
                        fontSize: 12,
                      ),
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      filled: true,
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Colors.white10),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(color: accentColor),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAdminFeedbackSection(
    Map<String, dynamic> result,
    bool isSavingModal,
    StateSetter setModalState,
  ) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardDark,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: accentColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.rate_review, color: accentColor, size: 20),
              const SizedBox(width: 10),
              const Text(
                'ملاحظات المصحح وتقييمه',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          TextField(
            controller: _feedbackController,
            maxLines: 3,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'اكتب ملاحظاتك للمتدرب هنا لتظهر في نتيجته...',
              hintStyle: const TextStyle(color: Colors.white24),
              fillColor: bgDark,
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 15),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                padding: const EdgeInsets.all(15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: isSavingModal
                  ? null
                  : () async {
                      if (_feedbackController.text.trim().isEmpty) {
                        _showSnackBar(
                          'يرجى كتابة ملاحظة قبل الحفظ',
                          isError: true,
                        );
                        return;
                      }

                      setModalState(() => isSavingModal = true);

                      // ✅ 1. الاعتماد على علامة الأتمتة الصافية كعلامة أساسية
                      int baseScore = _getAutoGradedScore(result);

                      // ✅ 2. حساب علامة الأسئلة اليدوية وحفظ تفاصيلها
                      int manualPoints = 0;
                      Map<String, dynamic> manualScoresToSave = {};

                      _scoreControllers.forEach((key, controller) {
                        int val = int.tryParse(controller.text) ?? 0;
                        manualPoints += val;
                        manualScoresToSave[key.toString()] = val;
                      });

                      // ✅ 3. المجموع النهائي هو الآلي + اليدوي (بحيث لا يتراكم بشكل خاطئ)
                      int finalScore = baseScore + manualPoints;

                      // تأمين ضد الأخطاء: تأكد أن العلامة لا تتجاوز المجموع الكلي
                      int totalScore = result['totalScore'] ?? 100;
                      if (finalScore > totalScore) finalScore = totalScore;

                      bool success = await ApiService().updateQuizResult(
                        result['id'],
                        finalScore,
                        _feedbackController.text,
                        manualScores:
                            manualScoresToSave, // إرسال التفاصيل للسيرفر
                      );

                      if (!mounted || !context.mounted) return;
                      setModalState(() => isSavingModal = false);

                      if (success) {
                        _showSnackBar(
                          'تم اعتماد النتيجة النهائية: $finalScore بنجاح',
                        );
                        Navigator.pop(context);
                        _loadAllResults();
                      } else {
                        _showSnackBar(
                          'حدث خطأ أثناء حفظ التقييم',
                          isError: true,
                        );
                      }
                    },
              child: isSavingModal
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        color: Colors.black,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text(
                      'حفظ التقييم واعتماد النتيجة',
                      style: TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
// =========================================================================
// 🤖 [المكان الأول]: تعريف الـ Component كـ Widget منفصل في نهاية الملف تماماً
// =========================================================================

class AiGradingCard extends StatefulWidget {
  final String questionText;
  final String traineeAnswer;
  final int maxPoints;
  final Function(int score, String feedback) onGradeAccepted;

  const AiGradingCard({
    super.key,
    required this.questionText,
    required this.traineeAnswer,
    required this.maxPoints,
    required this.onGradeAccepted,
  });

  @override
  State<AiGradingCard> createState() => _AiGradingCardState();
}

class _AiGradingCardState extends State<AiGradingCard> {
  bool _isAnalyzing = false;
  int? _suggestedScore;
  String? _aiJustification;

  Future<void> _runAiGrading() async {
    // 1️⃣ فحص سريع: إذا كانت الإجابة فارغة، لا تتعب السيرفر وأظهر رسالة واضحة للمدير
    if (widget.traineeAnswer.trim().isEmpty) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text(
            'عذراً ⚠️',
            style: TextStyle(color: Colors.orangeAccent),
          ),
          content: const Text(
            'لا يمكن للذكاء الاصطناعي تقييم سؤال لم يكتب المتدرب إجابة عليه أصلاً!',
            style: TextStyle(color: Colors.white, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'حسناً',
                style: TextStyle(color: Colors.white54),
              ),
            ),
          ],
        ),
      );
      return; // إيقاف العملية
    }

    setState(() => _isAnalyzing = true);
    try {
      final result = await ApiService().getAiGradingForText(
        questionText: widget.questionText,
        traineeAnswer: widget.traineeAnswer,
        maxPoints: widget.maxPoints,
      );

      if (!mounted) return;
      setState(() {
        _suggestedScore = result['suggestedScore'];
        _aiJustification = result['aiJustification'];
        _isAnalyzing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAnalyzing = false);
      // 2️⃣ إظهار الخطأ في نافذة تنبيه أمامية (Dialog) بدلاً من السناك بار المخفي
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text(
            'خطأ في الاتصال 🚨',
            style: TextStyle(color: Colors.redAccent),
          ),
          content: Text(
            e.toString().replaceAll("Exception: ", ""),
            style: const TextStyle(color: Colors.white, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'إغلاق',
                style: TextStyle(color: Colors.white54),
              ),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.purpleAccent.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.psychology_outlined,
                color: Colors.purpleAccent,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                "المصحح التكتيكي الذكي",
                style: TextStyle(
                  color: Colors.purpleAccent.shade100,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const Divider(color: Colors.white10, height: 20),

          if (_suggestedScore == null)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purpleAccent.shade700,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: _isAnalyzing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(
                        Icons.auto_awesome,
                        color: Colors.white,
                        size: 16,
                      ),
                label: Text(
                  _isAnalyzing
                      ? "جاري قراءة وتحليل الإجابة..."
                      : "استشارة المصحح الذكي 🤖",
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
                onPressed: _isAnalyzing ? null : _runAiGrading,
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.purple.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "الدرجة المقترحة: $_suggestedScore / ${widget.maxPoints}",
                        style: const TextStyle(
                          color: Colors.greenAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const Icon(
                        Icons.verified_user_outlined,
                        color: Colors.greenAccent,
                        size: 18,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  AiRichResponse(
                    '**تبرير المساعد:**\n\n$_aiJustification',
                    darkBackground: true,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade700,
                      ),
                      child: const Text(
                        "اعتماد هذه الدرجة والتبرير تلقائياً",
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: () => widget.onGradeAccepted(
                        _suggestedScore!,
                        _aiJustification!,
                      ),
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

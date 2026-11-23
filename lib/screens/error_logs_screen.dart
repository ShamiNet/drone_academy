import '../utils/error_log_presentation.dart';
import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart'; // للنسخ

class ErrorLogsScreen extends StatefulWidget {
  const ErrorLogsScreen({super.key});

  @override
  State<ErrorLogsScreen> createState() => _ErrorLogsScreenState();
}

class _ErrorLogsScreenState extends State<ErrorLogsScreen> {
  late Future<List<dynamic>> _errorsFuture;
  bool _clearingLogs = false;

  @override
  void initState() {
    super.initState();
    final ApiService apiService = ApiService();
    _errorsFuture = apiService.fetchSystemErrors();
  }

  Future<void> _onRefresh() async {
    final ApiService apiService = ApiService();
    setState(() {
      _errorsFuture = apiService.fetchSystemErrors();
    });
  }

  // --- دالة المساعدة لتحليل الخطأ وتبسيطه ---
  String _getSimpleExplanation(String error) {
    final specific = ErrorLogPresentation.explanation(error);
    if (specific != null) return specific;
    final e = error.toLowerCase();

    if (e.contains('socketexception') ||
        e.contains('connection refused') ||
        e.contains('clientexception')) {
      return "🌐 مشكلة في الاتصال: التطبيق لا يستطيع الوصول للسيرفر. تأكد من الإنترنت أو تشغيل السيرفر.";
    }
    if (e.contains('null check operator') || e.contains('null value')) {
      return "⚠️ قيمة فارغة: الكود يحاول استخدام متغير قيمته (Null) في مكان غير مسموح.";
    }
    if (e.contains('login_fail') ||
        e.contains('status: 400') ||
        e.contains('status: 403')) {
      return "🔐 فشل دخول: بيانات الدخول خاطئة أو الحساب محظور.";
    }
    if (e.contains('status: 404')) {
      return "❌ غير موجود: الرابط المطلوب غير موجود في السيرفر (Endpoint Not Found).";
    }
    if (e.contains('status: 500')) {
      return "🔥 خطأ سيرفر داخلي: حدثت مشكلة في كود السيرفر (Backend) نفسه.";
    }
    if (e.contains('formatexception')) {
      return "📄 خطأ في التنسيق: البيانات القادمة (JSON) ليست بالشكل المتوقع.";
    }
    if (e.contains('timeout')) {
      return "⏳ انتهى الوقت: السيرفر استغرق وقتاً طويلاً جداً للرد.";
    }

    return "❓ خطأ برمجي عام: يفضل نسخ الكود وتحليله.";
  }

  // --- دالة إظهار نافذة تأكيد حذف جميع السجلات ---
  Future<void> _showDeleteAllConfirmation(BuildContext context) async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            SizedBox(width: 8),
            Text("تأكيد الحذف", style: TextStyle(color: Colors.white)),
          ],
        ),
        content: const Text(
          "هل أنت متأكد أنك تريد حذف جميع سجلات الأخطاء نهائياً؟ لا يمكن التراجع عن هذا الإجراء.",
          style: TextStyle(color: Colors.grey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("إلغاء", style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              setState(() => _clearingLogs = true);
              Navigator.pop(context);
              final ApiService apiService = ApiService();

              try {
                // استدعاء دالة الحذف الشامل من السيرفر
                await apiService.deleteAllErrorLogs();

                // تحديث الواجهة بعد الحذف
                if (mounted) await _onRefresh();

                if (mounted) {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    const SnackBar(
                      content: Text("تم حذف جميع السجلات بنجاح"),
                      backgroundColor: Colors.green,
                      duration: Duration(seconds: 2),
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    SnackBar(
                      content: Text(
                        "تعذّر إكمال الحذف. قد تكون بعض الدفعات حُذفت: $e",
                      ),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              } finally {
                if (mounted) setState(() => _clearingLogs = false);
              }
            },
            child: const Text("حذف الكل"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ApiService apiService = ApiService();
    const bgColor = Color(0xFF111318);

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          title: const Text(
            "سجل الأخطاء البرمجية",
            style: TextStyle(color: Colors.white),
          ),
          backgroundColor: bgColor,
          iconTheme: const IconThemeData(color: Colors.white),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              tooltip: "تحديث السجل",
              onPressed: _onRefresh,
            ),
            IconButton(
              icon: const Icon(Icons.bug_report, color: Colors.orange),
              tooltip: "تجربة خطأ وهمي",
              onPressed: () {
                throw Exception(
                  "هذا اختبار للنظام! خطأ تجريبي تم توليده يدوياً.",
                );
              },
            ),
            // 🟢 الزر الجديد: لحذف جميع السجلات
            IconButton(
              icon: const Icon(Icons.delete_sweep, color: Colors.redAccent),
              tooltip: "مسح كل الأخطاء",
              onPressed: _clearingLogs
                  ? null
                  : () => _showDeleteAllConfirmation(context),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _onRefresh,
          child: FutureBuilder<List<dynamic>>(
            future: _errorsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'خطأ: ${snapshot.error}',
                    style: const TextStyle(color: Colors.white),
                  ),
                );
              }

              final errors = snapshot.data ?? [];

              if (errors.isEmpty) {
                return const Center(
                  child: Text(
                    "النظام سليم! لا توجد أخطاء مسجلة.",
                    style: TextStyle(color: Colors.green, fontSize: 16),
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: errors.length,
                itemBuilder: (context, index) {
                  final errorLog = errors[index];
                  final String logId = errorLog['id'] ?? UniqueKey().toString();

                  DateTime date;
                  try {
                    if (errorLog['timestamp'] != null) {
                      final value = errorLog['timestamp'];
                      date = value is Timestamp
                          ? value.toDate().toLocal()
                          : DateTime.parse(value.toString()).toLocal();
                    } else {
                      date = DateTime.now();
                    }
                  } catch (e) {
                    date = DateTime.now();
                  }

                  final String errorMsg = errorLog['error'] ?? 'Unknown Error';
                  final String explanation = _getSimpleExplanation(errorMsg);

                  return Dismissible(
                    key: Key(logId),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: Colors.red.shade900,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: AlignmentDirectional.centerEnd,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            "حذف",
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(Icons.delete, color: Colors.white),
                        ],
                      ),
                    ),
                    onDismissed: (direction) async {
                      setState(
                        () => _errorsFuture = Future.value(
                          errors.where((e) => e['id'] != logId).toList(),
                        ),
                      );
                      try {
                        await apiService.deleteErrorLog(logId);
                        if (!mounted) return;
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          const SnackBar(
                            content: Text('تم حذف السجل من السيرفر'),
                          ),
                        );
                      } catch (error) {
                        if (!mounted) return;
                        await _onRefresh();
                        if (!mounted) return;
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          SnackBar(content: Text('تعذر حذف السجل: $error')),
                        );
                      }
                    },
                    child: Card(
                      color: const Color(0xFF1E2230),
                      margin: const EdgeInsets.only(bottom: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: Colors.white10),
                      ),
                      child: ExpansionTile(
                        collapsedIconColor: Colors.grey,
                        iconColor: Colors.orange,
                        leading: const Icon(
                          Icons.error_outline,
                          color: Colors.redAccent,
                        ),
                        title: Text(
                          ErrorLogPresentation.title(errorMsg),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(
                              "${ErrorLogPresentation.time(date)} • ${ErrorLogPresentation.name(Map<String, dynamic>.from(errorLog))}",
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.amber.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.info_outline,
                                    size: 14,
                                    color: Colors.amber,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      explanation,
                                      style: const TextStyle(
                                        color: Colors.amber,
                                        fontSize: 12,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            color: Colors.black38,
                            width: double.infinity,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'نص الخطأ الكامل:',
                                  style: TextStyle(
                                    color: Colors.grey,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SelectableText(
                                  errorMsg,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  "التفاصيل البرمجية (Stack Trace):",
                                  style: TextStyle(
                                    color: Colors.grey,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                SelectableText(
                                  errorLog['stackTrace'] ?? 'No stack trace',
                                  style: const TextStyle(
                                    color: Colors.greenAccent,
                                    fontFamily: 'Courier',
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  icon: const Icon(Icons.copy, size: 18),
                                  label: const Text("نسخ للذكاء الاصطناعي"),
                                  onPressed: () {
                                    final textToCopy =
                                        "Error Context: $explanation\n\nFull Error: ${errorLog['error']}\n\nStack Trace:\n${errorLog['stackTrace']}";
                                    Clipboard.setData(
                                      ClipboardData(text: textToCopy),
                                    );
                                    ScaffoldMessenger.of(
                                      this.context,
                                    ).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          "تم النسخ! ألصقه في الشات.",
                                        ),
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

// lib/widgets/trainee_report_wizard.dart

import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/pdf_generator.dart'; // استهلاك محرك الـ PDF المشيد مسبقاً[cite: 4]
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:printing/printing.dart';

class TraineeReportWizard {
  static final ApiService _apiService = ApiService();

  /// فتح نافذة معالج التقارير المتقدم لمتدرب محدد
  static Future<void> openReportWizard({
    required BuildContext context,
    required String traineeUid,
    required String traineeName,
  }) async {
    String selectedLanguage = 'ar'; // ar, en, ru
    bool showWatermark = true;
    bool isGenerating = false;

    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E2230),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.picture_as_pdf,
                        color: Color(0xFFFF9800),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'معالج التقارير الفردية: $traineeName',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: Colors.white10, height: 30),

                  // 1. اختيار لغة التقرير مع دعم الترجمة التلقائية للمحرك
                  const Text(
                    'لغة إصدار التقرير الرسمية:',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: selectedLanguage,
                    dropdownColor: const Color(0xFF1E2230),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: Colors.black12,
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
                        value: 'ar',
                        child: Text('العربية (اللغة الأصلية)'),
                      ),
                      DropdownMenuItem(
                        value: 'en',
                        child: Text('English (ترجمة آلية)'),
                      ),
                      DropdownMenuItem(
                        value: 'ru',
                        child: Text('Русский (ترجمة آلية)'),
                      ),
                    ],
                    onChanged: (v) =>
                        setModalState(() => selectedLanguage = v!),
                  ),

                  const SizedBox(height: 12),

                  // 2. تفعيل العلامة المائية الأمنية لحماية البيانات للـ PDF
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'تضمين علامة مائية أمنية خلفية',
                      style: TextStyle(color: Colors.white, fontSize: 14),
                    ),
                    subtitle: const Text(
                      'طباعة شعار الأكاديمية النصي بشكل شفاف لحماية الوثيقة',
                      style: TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                    activeThumbColor: const Color(0xFFFF9800),
                    value: showWatermark,
                    onChanged: (v) => setModalState(() => showWatermark = v),
                  ),

                  const SizedBox(height: 24),

                  // 3. زر التوليد والطباعة التفاعلية
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF9800),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: isGenerating
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.black,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.print, color: Colors.black),
                      label: Text(
                        isGenerating
                            ? 'جاري معالجة وترجمة البيانات...'
                            : 'إصدار وطباعة التقرير',
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onPressed: isGenerating
                          ? null
                          : () async {
                              setModalState(() => isGenerating = true);

                              try {
                                // جلب سجلات التدريبات الحية للمحمد لمتدرب معين
                                final results = await _apiService
                                    .fetchTraineeQuizResults(traineeUid);
                                // جلب سجل الملاحظات اليومية للمتدرب
                                final notes = await _apiService.fetchDailyNotes(
                                  traineeUid: traineeUid,
                                );

                                // استدعاء دالة التوليد الرسمية المصلحة والمطابقة لملف المحرك الأساسي
                                final pdfDoc = await createPdfDocument(
                                  traineeName: traineeName,
                                  creatorName:
                                      ApiService.currentUser?['displayName'] ??
                                      'إدارة الأكاديمية',
                                  showWatermark: showWatermark,
                                  results: results,
                                  notes: notes,
                                  language:
                                      selectedLanguage, // استخدام المعامل الصحيح المتوقع برمجياً
                                );

                                // إرسال المستند مباشرة إلى نظام الطباعة التفاعلي للهاتف
                                await Printing.layoutPdf(
                                  onLayout: (format) async => pdfDoc.save(),
                                  name:
                                      'Performance_Report_${traineeName}_$selectedLanguage.pdf',
                                );

                                if (context.mounted) Navigator.pop(context);
                              } catch (e) {
                                setModalState(() => isGenerating = false);
                                if (context.mounted) {
                                  AppNotifications.showError(
                                    context,
                                    'حدث خطأ أثناء إصدار التقرير: $e',
                                  );
                                }
                              }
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
}

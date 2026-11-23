import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:collection/collection.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/models/pdf_report_data.dart';
import 'package:drone_academy/services/ai_analyzer_service.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/pdf_generator.dart'; // استهلاك محرك التوليد المصلح الشامل للغات[cite: 4]
import 'package:drone_academy/utils/snackbar_helper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:printing/printing.dart';
import 'package:pdf/widgets.dart' as pw;

final ApiService _apiService = ApiService();

// --- 1. دالة البدء ---
Future<void> generateAllTraineesReport(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  debugPrint('═══════════════════════════════════════════════════════════');
  debugPrint('🔵 بدء عملية إنشاء التقرير الشامل');
  debugPrint('═══════════════════════════════════════════════════════════');

  try {
    debugPrint('📥 جاري جلب قائمة المتدربين...');
    final allUsers = await _apiService.getUsers();
    final trainees = allUsers.where((u) {
      final role = (u['role'] ?? '').toString().toLowerCase();
      return role == 'trainee';
    }).toList();
    debugPrint('✅ تم جلب ${trainees.length} متدرب');

    if (context.mounted) {
      final selectedTraineeIds = await _showTraineeSelectionDialog(
        context,
        trainees,
      );

      if (selectedTraineeIds != null && selectedTraineeIds.isNotEmpty) {
        debugPrint('✅ تم تحديد ${selectedTraineeIds.length} متدرب للتقرير');
        if (context.mounted) {
          await _showReportOptionsDialog(context, selectedTraineeIds);
        }
      } else {
        debugPrint('⚠️ لم يتم تحديد أي متدرب');
      }
    }
  } catch (e) {
    debugPrint('❌ خطأ أثناء جلب بيانات المتدربين: $e');
    if (context.mounted) {
      showCustomSnackBar(context, '${l10n.failed}: $e');
    }
  }
}

// --- 2. نافذة اختيار المتدربين ---
Future<List<String>?> _showTraineeSelectionDialog(
  BuildContext context,
  List<dynamic> trainees,
) async {
  final selectedIds = <String>{};
  final searchController = TextEditingController();
  final l10n = AppLocalizations.of(context)!;

  return showDialog<List<String>>(
    context: context,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          final searchQuery = searchController.text.toLowerCase();
          final filteredTrainees = trainees.where((trainee) {
            final name = (trainee['displayName'] as String? ?? '')
                .toLowerCase();
            return name.contains(searchQuery);
          }).toList();

          return AlertDialog(
            backgroundColor: const Color(0xFF1E2230),
            title: Text(
              l10n.selectTrainee,
              style: const TextStyle(color: Colors.white),
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: searchController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: l10n.searchTrainee,
                      labelStyle: const TextStyle(color: Colors.grey),
                      prefixIcon: const Icon(Icons.search, color: Colors.grey),
                      enabledBorder: const UnderlineInputBorder(
                        borderSide: BorderSide(color: Colors.grey),
                      ),
                    ),
                    onChanged: (value) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      TextButton(
                        child: const Text("تحديد الكل"),
                        onPressed: () {
                          setDialogState(() {
                            selectedIds.clear();
                            for (var t in trainees) {
                              final uid = t['uid'] ?? t['id'];
                              if (uid != null) selectedIds.add(uid);
                            }
                          });
                        },
                      ),
                      TextButton(
                        child: const Text("إلغاء الكل"),
                        onPressed: () {
                          setDialogState(() {
                            selectedIds.clear();
                          });
                        },
                      ),
                    ],
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filteredTrainees.length,
                      itemBuilder: (context, index) {
                        final trainee = filteredTrainees[index];
                        final uid = trainee['uid'] ?? trainee['id'];
                        final isSelected = selectedIds.contains(uid);
                        return CheckboxListTile(
                          title: Text(
                            trainee['displayName'] ?? 'Unknown',
                            style: const TextStyle(color: Colors.white),
                          ),
                          value: isSelected,
                          activeColor: const Color(0xFF8FA1B4),
                          checkColor: Colors.black,
                          onChanged: (bool? value) {
                            setDialogState(() {
                              if (value == true) {
                                selectedIds.add(uid);
                              } else {
                                selectedIds.remove(uid);
                              }
                            });
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  l10n.cancel,
                  style: const TextStyle(color: Colors.grey),
                ),
              ),
              ElevatedButton(
                onPressed: selectedIds.isEmpty
                    ? null
                    : () => Navigator.of(context).pop(selectedIds.toList()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF8FA1B4),
                  foregroundColor: Colors.black,
                ),
                child: Text(l10n.ok),
              ),
            ],
          );
        },
      );
    },
  );
}

// --- 3. نافذة الخيارات ---
Future<void> _showReportOptionsDialog(
  BuildContext context,
  List<String> selectedTraineeIds,
) async {
  final l10n = AppLocalizations.of(context)!;
  bool includeAi = false;
  bool showWatermark = true;
  String selectedLanguage = 'ar'; // اللغة الافتراضية

  return showDialog<void>(
    context: context,
    builder: (BuildContext dialogContext) {
      return StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1E2230),
            title: const Text(
              'خيارات التقرير',
              style: TextStyle(color: Colors.white),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // اختيار اللغة الموحدة
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2A3142),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF8FA1B4).withValues(alpha: 0.3),
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedLanguage,
                      isExpanded: true,
                      dropdownColor: const Color(0xFF2A3142),
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      icon: const Icon(
                        Icons.arrow_drop_down,
                        color: Color(0xFF8FA1B4),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'ar',
                          child: Text('🇸🇦 العربية'),
                        ),
                        DropdownMenuItem(
                          value: 'en',
                          child: Text('🇬🇧 English'),
                        ),
                        DropdownMenuItem(
                          value: 'ru',
                          child: Text('🇷🇺 Русский'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => selectedLanguage = value);
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  title: Text(
                    l10n.includeAiAnalysis,
                    style: const TextStyle(color: Colors.white),
                  ),
                  subtitle: const Text(
                    'قد يستغرق وقتاً أطول',
                    style: TextStyle(color: Colors.grey, fontSize: 10),
                  ),
                  value: includeAi,
                  activeThumbColor: const Color(0xFF8FA1B4),
                  onChanged: (val) => setState(() => includeAi = val),
                ),
                SwitchListTile(
                  title: const Text(
                    'إظهار العلامة المائية',
                    style: TextStyle(color: Colors.white),
                  ),
                  value: showWatermark,
                  activeThumbColor: const Color(0xFF8FA1B4),
                  onChanged: (val) => setState(() => showWatermark = val),
                ),
              ],
            ),
            actions: <Widget>[
              TextButton(
                child: Text(
                  l10n.cancel,
                  style: const TextStyle(color: Colors.grey),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF8FA1B4),
                  foregroundColor: Colors.black,
                ),
                child: const Text('إنشاء'),
                onPressed: () {
                  debugPrint('🎯 تم اختيار اللغة: $selectedLanguage');
                  debugPrint('🤖 تضمين الذكاء الاصطناعي: $includeAi');
                  debugPrint('💧 العلامة المائية: $showWatermark');
                  Navigator.of(dialogContext).pop();
                  _processAndShowSuccessDialog(
                    context,
                    selectedTraineeIds,
                    includeAiAnalysis: includeAi,
                    showWatermark: showWatermark,
                    selectedLanguage: selectedLanguage,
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

// --- 4. المعالجة والإنشاء ---
Future<void> _processAndShowSuccessDialog(
  BuildContext context,
  List<String> selectedTraineeIds, {
  required bool includeAiAnalysis,
  required bool showWatermark,
  required String selectedLanguage,
}) async {
  final currentUser = FirebaseAuth.instance.currentUser;
  final creatorName = currentUser?.displayName ?? 'Admin';

  debugPrint('═══════════════════════════════════════════════════════════');
  debugPrint('⚙️ بدء معالجة التقرير الشامل');
  debugPrint('   عدد المتدربين: ${selectedTraineeIds.length}');
  debugPrint('   اللغة: $selectedLanguage');
  debugPrint('   منشئ التقرير: $creatorName');
  debugPrint('═══════════════════════════════════════════════════════════');

  late NavigatorState navigator;
  late BuildContext safeContext;

  try {
    navigator = Navigator.of(context, rootNavigator: true);
    safeContext = context;
    debugPrint('✅ تم الحصول على Navigator و context بنجاح');
  } catch (e) {
    debugPrint('⚠️ خطأ في الحصول على Navigator: $e');
    return;
  }

  debugPrint('🔍 عرض dialog التحميل...');
  showDialog(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (ctx) {
      debugPrint('🎬 بناء محتوى dialog التحميل');
      return Center(
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF1E2230),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const CircularProgressIndicator(color: Color(0xFF8FA1B4)),
        ),
      );
    },
  );
  debugPrint('✅ تم عرض dialog التحميل');

  try {
    debugPrint('📊 جاري جلب البيانات الأساسية...');
    final initialData = await Future.wait([
      _apiService.getTrainings(),
      _apiService.getUsers(),
      _apiService.getResults(),
      _apiService.getDailyNotes(),
    ]).timeout(const Duration(seconds: 90));

    final allTrainings = initialData[0];
    final allUsers = initialData[1];
    final allResults = initialData[2];
    final allNotes = initialData[3];

    debugPrint('✅ تم جلب البيانات');

    final traineeDocs = allUsers.where((u) {
      final uid = u['uid'] ?? u['id'];
      return selectedTraineeIds.contains(uid);
    }).toList();

    final resultsByTrainee = groupBy(allResults, (doc) => doc['traineeUid']);
    final notesByTrainee = groupBy(allNotes, (doc) => doc['traineeUid']);

    Map<String, String> aiSummaries = {};
    if (includeAiAnalysis) {
      debugPrint('🤖 جاري تحليل الملاحظات بالذكاء الاصطناعي...');
      final notesForAiAnalysis = <String, List<String>>{};
      for (var trainee in traineeDocs) {
        final uid = trainee['uid'] ?? trainee['id'];
        final notes = notesByTrainee[uid] ?? [];
        final notesList = notes.map((doc) => doc['note'] as String).toList();
        if (notesList.isNotEmpty) {
          notesForAiAnalysis[uid] = notesList;
        }
      }

      if (notesForAiAnalysis.isNotEmpty) {
        try {
          aiSummaries = await AiAnalyzerService.summarizeAllTraineesNotes(
            notesForAiAnalysis,
          ).timeout(const Duration(seconds: 60));
        } catch (e) {
          debugPrint('⚠️ خطأ في تحليل الذكاء الاصطناعي: $e');
        }
      }
    }

    debugPrint('📋 جاري معالجة بيانات المتدربين...');
    List<PdfReportData> allTraineesData = [];
    for (var i = 0; i < traineeDocs.length; i++) {
      final trainee = traineeDocs[i];
      final traineeId = trainee['uid'] ?? trainee['id'];
      final traineeName = trainee['displayName'] ?? 'Unknown';

      final myResults = resultsByTrainee[traineeId] ?? [];
      final myNotes = notesByTrainee[traineeId] ?? [];

      myResults.sort((a, b) {
        DateTime dateA = DateTime.tryParse(a['date'] ?? '') ?? DateTime(2000);
        DateTime dateB = DateTime.tryParse(b['date'] ?? '') ?? DateTime(2000);
        return dateB.compareTo(dateA);
      });

      final processedResults = myResults.map((doc) {
        final data = Map<String, dynamic>.from(doc);
        data['masteryPercentage'] ??= 0;
        data['trainingTitle'] ??= 'تدريب';
        return data;
      }).toList();

      final processedNotes = myNotes.map((doc) {
        return Map<String, dynamic>.from(doc);
      }).toList();

      double? averageMastery;
      if (processedResults.isNotEmpty) {
        double total = processedResults.fold(
          0,
          (sum, res) => sum + ((res['masteryPercentage'] as num?) ?? 0),
        );
        averageMastery = total / processedResults.length;
      }

      LevelProgress? levelProgress;
      if (allTrainings.isNotEmpty) {
        final completedTrainingIds = processedResults
            .map((doc) => doc['trainingId'] as String)
            .toSet();
        int highestLevel = 0;
        for (var training in allTrainings) {
          final tId = training['id'] ?? training['_id'];
          if (completedTrainingIds.contains(tId)) {
            final lvl = int.tryParse(training['level'].toString()) ?? 0;
            if (lvl > highestLevel) highestLevel = lvl;
          }
        }
        if (highestLevel > 0) {
          final trainingsInLevel = allTrainings
              .where(
                (t) =>
                    (int.tryParse(t['level'].toString()) ?? 0) == highestLevel,
              )
              .toList();
          int completedInLevel = trainingsInLevel.where((t) {
            final tId = t['id'] ?? t['_id'];
            return completedTrainingIds.contains(tId);
          }).length;
          levelProgress = LevelProgress(
            level: highestLevel,
            completedTrainings: completedInLevel,
            totalTrainingsInLevel: trainingsInLevel.length,
          );
        }
      }

      allTraineesData.add(
        PdfReportData(
          traineeName: traineeName,
          results: processedResults,
          notes: processedNotes,
          aiSummary: aiSummaries[traineeId],
          levelProgress: levelProgress,
          averageMastery: averageMastery,
        ),
      );
    }

    // استدعاء دالة التوليد الموحدة لجميع المتدربين دفعة واحدة بنجاح[cite: 4]
    final pdfDoc = await createAllTraineesPdfDocument(
      allTraineesData,
      creatorName: creatorName,
      showWatermark: showWatermark,
      languageCode: selectedLanguage,
    );

    try {
      navigator.pop();
    } catch (e) {
      debugPrint('⚠️ خطأ في إغلاق dialog: $e');
    }

    await Future.delayed(const Duration(milliseconds: 500));

    // ignore: unawaited_futures
    Future.delayed(Duration.zero).then((_) {
      try {
        if (safeContext.mounted) {
          showReportReadyDialog(safeContext, pdfDoc);
        } else {
          navigator.push(
            MaterialPageRoute(
              builder: (ctx) => _ReportReadyPage(pdfDoc: pdfDoc),
              fullscreenDialog: true,
            ),
          );
        }
      } catch (e) {
        debugPrint('❌ خطأ في عرض نافذة النجاح: $e');
      }
    });
  } catch (e) {
    if (context.mounted) {
      navigator.pop();
      showCustomSnackBar(context, 'خطأ أثناء إنشاء التقرير: $e');
    }
  }
}

void showReportReadyDialog(BuildContext context, pw.Document pdfDoc) {
  final l10n = AppLocalizations.of(context)!;
  try {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return Dialog(
          backgroundColor: const Color(0xFF1E2230),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.reportReadyTitle,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.reportReadyContent,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey, fontSize: 14),
                ),
                const SizedBox(height: 30),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      await Printing.layoutPdf(
                        onLayout: (format) async => await pdfDoc.save(),
                      );
                    },
                    icon: const Icon(Icons.print),
                    label: Text(l10n.previewAndPrint),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFB3C5FF),
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextButton.icon(
                  onPressed: () async {
                    await savePdfToDownloads(context, pdfDoc);
                  },
                  icon: const Icon(Icons.download),
                  label: Text(l10n.saveToDownloads),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF8FA1B4),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  } catch (e) {
    debugPrint('❌ خطأ في showReportReadyDialog: $e');
  }
}

Future<void> savePdfToDownloads(
  BuildContext context,
  pw.Document pdfDoc,
) async {
  final l10n = AppLocalizations.of(context)!;
  try {
    if (kIsWeb) {
      await FilePicker.saveFile(
        fileName: 'Drone_Report_${DateTime.now().millisecondsSinceEpoch}.pdf',
        bytes: await pdfDoc.save(),
        mimeType: 'application/pdf',
      );
      if (context.mounted) Navigator.pop(context);
      return;
    }
    var status = await Permission.storage.request();
    if (!status.isGranted) {
      status = await Permission.manageExternalStorage.request();
    }
    final directory = await getDownloadsDirectory();
    if (directory != null) {
      final fileName =
          'Drone_Report_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = File('${directory.path}/$fileName');
      final bytes = await pdfDoc.save();
      await file.writeAsBytes(bytes);
      if (context.mounted) {
        Navigator.pop(context);
        showCustomSnackBar(
          context,
          l10n.reportSavedSuccessfully,
          isError: false,
        );
      }
    }
  } catch (e) {
    if (context.mounted) showCustomSnackBar(context, '${l10n.failed}: $e');
  }
}

class _ReportReadyPage extends StatelessWidget {
  final pw.Document pdfDoc;

  const _ReportReadyPage({required this.pdfDoc});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Dialog(
      backgroundColor: const Color(0xFF1E2230),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.reportReadyTitle,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.reportReadyContent,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey, fontSize: 14),
            ),
            const SizedBox(height: 30),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: () async {
                  await Printing.layoutPdf(
                    onLayout: (format) async => await pdfDoc.save(),
                  );
                },
                icon: const Icon(Icons.print),
                label: Text(l10n.previewAndPrint),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFB3C5FF),
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () async {
                await savePdfToDownloads(context, pdfDoc);
              },
              icon: const Icon(Icons.download),
              label: Text(l10n.saveToDownloads),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF8FA1B4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

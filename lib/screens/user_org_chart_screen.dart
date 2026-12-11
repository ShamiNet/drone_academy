import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/add_user_screen.dart';
import 'package:drone_academy/screens/user_details_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/snackbar_helper.dart';
import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, rootBundle;
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/organization_tree.dart';
import '../services/org_personnel_table_pdf.dart';
import '../services/organization_repository.dart';
import '../services/report_arabic_font.dart';
import '../utils/admin_access.dart';
import '../utils/organization_capture.dart';
import '../widgets/organization_cluster_canvas.dart';
import '../widgets/organization_move_dialog.dart';
import '../widgets/safe_image_avatar.dart';
import 'personnel_reports_screen.dart';

class UserOrgChartScreen extends StatefulWidget {
  const UserOrgChartScreen({super.key});

  @override
  State<UserOrgChartScreen> createState() => _UserOrgChartScreenState();
}

class _UserOrgChartScreenState extends State<UserOrgChartScreen> {
  static const Color _defaultBgColor = Color(0xFF0D1725);
  static const Color _defaultCardColor = Color(0xFF1D3046);
  static const String _bgPrefKey = 'user_org_chart_bg_color';
  static const String _cardPrefKey = 'user_org_chart_card_color';

  final ApiService _apiService = ApiService();
  final TransformationController _transformationController =
      TransformationController();
  late AppLocalizations l10n;
  final GlobalKey _chartKey = GlobalKey();
  final GlobalKey _viewportKey = GlobalKey();
  final GlobalKey _graphViewKey = GlobalKey();

  String? _highlightedUserId;
  late Future<List<dynamic>> _futureUsers;

  final _canvasKey = GlobalKey<OrganizationClusterCanvasState>();
  Color _bgColor = _defaultBgColor;
  Color _cardColor = _defaultCardColor;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _refreshChart();
    _loadSavedColors();
  }

  Future<void> _loadSavedColors() async {
    final prefs = await SharedPreferences.getInstance();
    final savedBg = prefs.getInt(_bgPrefKey);
    final savedCard = prefs.getInt(_cardPrefKey);
    if (!mounted) return;
    setState(() {
      if (savedBg != null) _bgColor = Color(savedBg);
      if (savedCard != null) _cardColor = Color(savedCard);
    });
  }

  Future<void> _updateBackgroundColor(Color newColor) async {
    setState(() => _bgColor = newColor);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_bgPrefKey, newColor.toARGB32());
  }

  Future<void> _updateCardColor(Color newColor) async {
    setState(() => _cardColor = newColor);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_cardPrefKey, newColor.toARGB32());
  }

  Future<void> _resetColors() async {
    setState(() {
      _bgColor = _defaultBgColor;
      _cardColor = _defaultCardColor;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_bgPrefKey);
    await prefs.remove(_cardPrefKey);
  }

  void _refreshChart() {
    setState(() {
      _futureUsers = _apiService.getUsers(forceRefresh: true);
    });
  }

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    l10n = AppLocalizations.of(context)!;
  }

  void _fitToScreen({double? customScale}) {
    if (customScale == null) {
      _canvasKey.currentState?.fit();
      return;
    }
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox) return;
    final center = _transformationController.toScene(
      viewport.size.center(Offset.zero),
    );
    _transformationController.value = Matrix4.identity()
      ..translateByDouble(
        viewport.size.width / 2 - center.dx * customScale,
        viewport.size.height / 2 - center.dy * customScale,
        0,
        1,
      )
      ..scaleByDouble(customScale, customScale, 1, 1);
  }

  Future<Uint8List> _captureHighResChart(
    GlobalKey key, {
    double targetPixelRatio = 3.0,
  }) async {
    final canvasState = _canvasKey.currentState;
    final prevMatrix = _transformationController.value.clone();
    canvasState?.setCapturing(true);
    _transformationController.value = Matrix4.identity();

    try {
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final renderObject = key.currentContext?.findRenderObject();
      if (renderObject is! RenderRepaintBoundary) {
        return captureOrganizationChart(key);
      }

      final size = renderObject.size;
      final maxDimension = size.width > size.height ? size.width : size.height;
      final maxTextureLimit = kIsWeb ? 7600.0 : 14000.0;
      double safeRatio = targetPixelRatio;
      if (maxDimension > 0) {
        final maxAllowedRatio = maxTextureLimit / maxDimension;
        if (maxAllowedRatio < safeRatio) {
          safeRatio = maxAllowedRatio.clamp(0.35, targetPixelRatio);
        }
      }

      final ui.Image image = await renderObject.toImage(pixelRatio: safeRatio);
      try {
        final ByteData? byteData = await image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (byteData == null) {
          return captureOrganizationChart(key);
        }
        return byteData.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      _transformationController.value = prevMatrix;
      canvasState?.setCapturing(false);
    }
  }

  Future<void> _copyBranchHierarchyText(String rootId) async {
    final tree = _canvasKey.currentState?.tree;
    if (tree == null || !tree.entries.containsKey(rootId)) return;

    final buffer = StringBuffer();
    void walk(String id, int depth) {
      final entry = tree.entries[id];
      if (entry == null) return;
      final indent = depth == 0 ? '👑 ' : '${'   ' * depth}↳ ';
      final role = entry.subtitle.isNotEmpty ? ' (${entry.subtitle})' : '';
      buffer.writeln('$indent${entry.label}$role');
      final children = tree.children[id] ?? const [];
      for (final childId in children) {
        walk(childId, depth + 1);
      }
    }

    walk(rootId, 0);
    final total = tree.subtreeSizes[rootId] ?? 1;
    buffer.writeln('\nإجمالي أفراد الفرع: $total');

    await Clipboard.setData(ClipboardData(text: buffer.toString().trim()));
    if (mounted) {
      showCustomSnackBar(
        context,
        'تم نسخ الهيكل النصي للفرع ($total عضو) إلى الحافظة!',
        isError: false,
      );
    }
  }

  Future<Uint8List> _buildProfessionalChartPdf({
    required Uint8List pngBytes,
    required String reportTitle,
    required String subtitleInfo,
    required Size layoutSize,
  }) async {
    final doc = pw.Document();
    final pdfImage = pw.MemoryImage(pngBytes);
    final arabicFont = ReportArabicFont(
      await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
    );

    final isLandscape = layoutSize.width >= layoutSize.height * 0.85;
    final pageFormat =
        isLandscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;

    final now = DateTime.now();
    final timestamp =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    final baseStyle = pw.TextStyle(
      font: arabicFont,
      fontSize: 10,
      color: PdfColors.grey800,
    );
    final titleStyle = pw.TextStyle(
      font: arabicFont,
      fontSize: 15,
      color: PdfColors.blueGrey900,
    );

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.all(20),
        build: (pw.Context pdfContext) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Directionality(
                textDirection: pw.TextDirection.rtl,
                child: pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.blueGrey50,
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: PdfColors.blueGrey200),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(reportTitle, style: titleStyle),
                          pw.SizedBox(height: 3),
                          pw.Text(subtitleInfo, style: baseStyle),
                        ],
                      ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Text(
                            'Drone Academy',
                            style: pw.TextStyle(
                              font: arabicFont,
                              fontSize: 12,
                              color: PdfColors.teal800,
                            ),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            'تاريخ الاستخراج: $timestamp',
                            style: baseStyle,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 12),
              pw.Expanded(
                child: pw.Container(
                  decoration: pw.BoxDecoration(
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: PdfColors.grey300),
                  ),
                  padding: const pw.EdgeInsets.all(6),
                  child: pw.Center(
                    child: pw.Image(pdfImage, fit: pw.BoxFit.contain),
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Directionality(
                textDirection: pw.TextDirection.rtl,
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'مستند إداري صادر من نظام Drone Academy',
                      style: baseStyle.copyWith(fontSize: 8),
                    ),
                    pw.Text(
                      'مدير عام (ذهبي) • مدير (أحمر) • مدرب (أزرق) • متدرب (أخضر)',
                      style: baseStyle.copyWith(fontSize: 8),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  Future<void> _captureAndSaveImage() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final pngBytes = await _captureHighResChart(
        _chartKey,
        targetPixelRatio: 3.0,
      );
      if (kIsWeb) {
        await FilePicker.saveFile(
          fileName: 'org_chart_HD_${DateTime.now().millisecondsSinceEpoch}.png',
          bytes: pngBytes,
          mimeType: 'image/png',
        );
        return;
      }
      final tempDir = await getTemporaryDirectory();
      final file = await File(
        '${tempDir.path}/org_chart_HD_${DateTime.now().millisecondsSinceEpoch}.png',
      ).create();
      await file.writeAsBytes(pngBytes);

      await Gal.putImage(file.path, album: 'Drone Academy');
      if (mounted) {
        showCustomSnackBar(
          context,
          'تم حفظ الصورة عالية الدقة في المعرض!',
          isError: false,
        );
      }
    } catch (e) {
      if (mounted) showCustomSnackBar(context, 'فشل حفظ الصورة: $e');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _captureAndSharePdf() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final canvasState = _canvasKey.currentState;
      final totalCount = canvasState?.tree.entries.length ?? 0;
      final layoutSize =
          canvasState?.currentLayoutSize ?? const Size(1200, 800);
      final pngBytes = await _captureHighResChart(
        _chartKey,
        targetPixelRatio: 3.0,
      );

      final pdfBytes = await _buildProfessionalChartPdf(
        pngBytes: pngBytes,
        reportTitle: 'الهيكل التنظيمي العام للأكاديمية',
        subtitleInfo: 'إجمالي البطاقات المدرجة: $totalCount عنصر',
        layoutSize: layoutSize,
      );

      await Printing.layoutPdf(
        name: 'academy-organization-full',
        onLayout: (PdfPageFormat format) async => pdfBytes,
      );
    } catch (e) {
      if (mounted) showCustomSnackBar(context, 'فشل إنشاء PDF: $e');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<OrganizationEntry?> _pickBranchRootDialog() async {
    final tree = _canvasKey.currentState?.tree;
    if (tree == null) return null;

    final candidates = tree.entries.values.toList()
      ..sort(
        (a, b) => (tree.subtreeSizes[b.id] ?? 1).compareTo(
          tree.subtreeSizes[a.id] ?? 1,
        ),
      );

    final searchCtrl = TextEditingController();
    try {
      return await showDialog<OrganizationEntry>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final filtered = candidates
                .where((e) => e.matches(searchCtrl.text))
                .toList();
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                backgroundColor: const Color(0xFF1E2230),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: const Row(
                  children: [
                    Icon(Icons.account_tree_rounded, color: Color(0xFF52D9BE)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'اختر رأس الفرع المطلوب استخراجه',
                        style: TextStyle(color: Colors.white, fontSize: 16),
                      ),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 440,
                  height: 430,
                  child: Column(
                    children: [
                      TextField(
                        controller: searchCtrl,
                        autofocus: true,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'ابحث باسم المسؤول أو الصفة...',
                          hintStyle: const TextStyle(color: Colors.grey),
                          prefixIcon: const Icon(
                            Icons.search,
                            color: Colors.grey,
                          ),
                          filled: true,
                          fillColor: const Color(0xFF141824),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const Divider(color: Colors.white10, height: 1),
                          itemBuilder: (_, idx) {
                            final entry = filtered[idx];
                            final directCount =
                                tree.children[entry.id]?.length ?? 0;
                            final totalSub =
                                (tree.subtreeSizes[entry.id] ?? 1) - 1;
                            return ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFF26334D),
                                child: Icon(
                                  entry.owner
                                      ? Icons.workspace_premium
                                      : Icons.person_outline,
                                  color: entry.owner
                                      ? const Color(0xFFFFD166)
                                      : const Color(0xFF52D9BE),
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                entry.label,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${entry.subtitle.isEmpty ? "عضو" : entry.subtitle} • $directCount مباشر ($totalSub إجمالي التابعين)',
                                style: const TextStyle(
                                  color: Colors.grey,
                                  fontSize: 11,
                                ),
                              ),
                              trailing: const Icon(
                                Icons.chevron_left,
                                color: Colors.white54,
                              ),
                              onTap: () => Navigator.pop(ctx, entry),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(l10n.cancel),
                  ),
                ],
              ),
            );
          },
        ),
      );
    } finally {
      searchCtrl.dispose();
    }
  }

  Future<void> _exportSingleBranch({
    required String branchId,
    required String branchName,
    String? branchSubtitle,
    required bool asPdf,
  }) async {
    final canvasState = _canvasKey.currentState;
    if (canvasState == null || _isExporting) return;

    setState(() => _isExporting = true);
    try {
      final totalSubordinates =
          (canvasState.tree.subtreeSizes[branchId] ?? 1) - 1;

      await canvasState.focusBranch(branchId);

      final layoutSize = canvasState.currentLayoutSize;
      final pngBytes = await _captureHighResChart(
        _chartKey,
        targetPixelRatio: 4.0,
      );
      final safeName = branchName.trim().replaceAll(
        RegExp(r'[^\w\u0600-\u06FF]+'),
        '_',
      );

      if (asPdf) {
        final roleLabel = (branchSubtitle != null && branchSubtitle.isNotEmpty)
            ? ' ($branchSubtitle)'
            : '';
        final pdfBytes = await _buildProfessionalChartPdf(
          pngBytes: pngBytes,
          reportTitle: 'الهيكل التنظيمي لفرع: $branchName$roleLabel',
          subtitleInfo:
              'إجمالي بطاقات الفرع: ${totalSubordinates + 1} (رأس الفرع + $totalSubordinates تابع)',
          layoutSize: layoutSize,
        );

        await Printing.layoutPdf(
          name: 'branch_$safeName',
          onLayout: (PdfPageFormat format) async => pdfBytes,
        );
      } else {
        if (kIsWeb) {
          await FilePicker.saveFile(
            fileName:
                'branch_${safeName}_HD_${DateTime.now().millisecondsSinceEpoch}.png',
            bytes: pngBytes,
            mimeType: 'image/png',
          );
        } else {
          final tempDir = await getTemporaryDirectory();
          final file = await File(
            '${tempDir.path}/branch_${safeName}_HD_${DateTime.now().millisecondsSinceEpoch}.png',
          ).create();
          await file.writeAsBytes(pngBytes);
          await Gal.putImage(file.path, album: 'Drone Academy');
          if (mounted) {
            showCustomSnackBar(
              context,
              'تم حفظ صورة فرع ($branchName) عالية الدقة في المعرض!',
              isError: false,
            );
          }
        }
      }
    } catch (e) {
      if (mounted) showCustomSnackBar(context, 'فشل تصدير الفرع: $e');
    } finally {
      await canvasState.focusBranch(null);
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _openThemeColorPicker() {
    final bgColors = [
      const Color(0xFF0D1725),
      const Color(0xFF0F172A),
      const Color(0xFF1E293B),
      const Color(0xFF064E3B),
      const Color(0xFF1E3A8A),
      const Color(0xFF3B0764),
      const Color(0xFF18181B),
      const Color(0xFFF1F5F9),
      const Color(0xFFFFFFFF),
    ];

    final cardColors = [
      const Color(0xFF1D3046),
      const Color(0xFF1E293B),
      const Color(0xFF0F2922),
      const Color(0xFF172554),
      const Color(0xFF2E1065),
      const Color(0xFF27272A),
      const Color(0xFFFFFFFF),
      const Color(0xFFE2E8F0),
      const Color(0xFFFEF3C7),
    ];

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setModalState) {
          Widget buildPalette(
            List<Color> palette,
            Color selected,
            Future<void> Function(Color) onSelect,
          ) {
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: palette.map((color) {
                final isSelected = color.toARGB32() == selected.toARGB32();
                final isLight =
                    ThemeData.estimateBrightnessForColor(color) ==
                    Brightness.light;
                return GestureDetector(
                  onTap: () async {
                    await onSelect(color);
                    setModalState(() {});
                  },
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? Colors.amber : Colors.grey.shade500,
                        width: isSelected ? 3 : 1,
                      ),
                    ),
                    child: isSelected
                        ? Icon(
                            Icons.check,
                            size: 18,
                            color: isLight ? Colors.black87 : Colors.white,
                          )
                        : null,
                  ),
                );
              }).toList(),
            );
          }

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'تخصيص ألوان الهيكل التنظيمي',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          await _resetColors();
                          setModalState(() {});
                        },
                        icon: const Icon(Icons.restore, size: 18),
                        label: const Text('استعادة الافتراضي'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'لون الخلفية',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  buildPalette(bgColors, _bgColor, _updateBackgroundColor),
                  const SizedBox(height: 16),
                  const Text(
                    'لون البطاقات',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  buildPalette(cardColors, _cardColor, _updateCardColor),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          title: Text(l10n.usersOrgChart),
          backgroundColor: const Color(0xFF111318),
          elevation: 0,
          actions: [
            if (_isExporting)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            if (AdminAccess.isAdmin(ApiService.currentUser))
              IconButton(
                tooltip: 'إحصاءات وتقارير المستخدمين',
                icon: const Icon(Icons.bar_chart_rounded),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PersonnelReportsScreen(),
                  ),
                ),
              ),
            if (AdminAccess.isAdmin(ApiService.currentUser))
              IconButton(
                icon: const Icon(Icons.color_lens_outlined),
                tooltip: 'تخصيص ألوان الخلفية والبطاقات',
                onPressed: _openThemeColorPicker,
              ),
            IconButton(
              tooltip: 'قائمة الهيكل ومراجعته',
              icon: const Icon(Icons.view_list_outlined),
              onPressed: () =>
                  Navigator.pushNamed(context, '/organization_workspace'),
            ),
            IconButton(
              tooltip: 'بحث في الخريطة',
              icon: const Icon(Icons.search),
              onPressed: () => _canvasKey.currentState?.openSearch(),
            ),
            PopupMenuButton<String>(
              tooltip: 'الطباعة والتصدير والتحديث',
              enabled: !_isExporting,
              onSelected: (value) async {
                if (value == 'pdf') await _captureAndSharePdf();
                if (value == 'image') await _captureAndSaveImage();
                if (value == 'branch_pdf') {
                  final entry = await _pickBranchRootDialog();
                  if (entry != null) {
                    await _exportSingleBranch(
                      branchId: entry.id,
                      branchName: entry.label,
                      branchSubtitle: entry.subtitle,
                      asPdf: true,
                    );
                  }
                }
                if (value == 'branch_image') {
                  final entry = await _pickBranchRootDialog();
                  if (entry != null) {
                    await _exportSingleBranch(
                      branchId: entry.id,
                      branchName: entry.label,
                      branchSubtitle: entry.subtitle,
                      asPdf: false,
                    );
                  }
                }
                if (value == 'table_pdf') {
                  try {
                    final users = await _futureUsers;
                    if (!mounted) return;
                    final userList =
                        users.map((e) => UserMap.from(e as Map)).toList();
                    await OrgPersonnelTablePdfService.openPrintWizard(
                      context: this.context,
                      users: userList,
                      reportTitle: 'التقرير الجدولي الشامل لأفراد الأكاديمية',
                      subtitle: 'بيانات الملفات الشخصية والمهنية الكاملة',
                      tree: _canvasKey.currentState?.tree,
                    );
                  } catch (e) {
                    if (mounted) {
                      showCustomSnackBar(this.context, 'تعذر فتح الجدول: $e');
                    }
                  }
                }
                if (value == 'refresh') _refreshChart();
              },
              itemBuilder: (menuContext) => const [
                PopupMenuItem(
                  value: 'pdf',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.picture_as_pdf,
                      color: Colors.redAccent,
                    ),
                    title: Text('طباعة الهيكل كاملًا (PDF)'),
                  ),
                ),
                PopupMenuItem(
                  value: 'branch_pdf',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.account_tree_outlined,
                      color: Colors.orangeAccent,
                    ),
                    title: Text('طباعة فرع محدد (PDF)'),
                  ),
                ),
                PopupMenuItem(
                  value: 'table_pdf',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.table_chart_outlined,
                      color: Color(0xFF52D9BE),
                    ),
                    title: Text('تقرير جدول الأفراد الشامل (PDF)'),
                  ),
                ),
                PopupMenuDivider(),
                PopupMenuItem(
                  value: 'image',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.image_outlined, color: Colors.blue),
                    title: Text('حفظ صورة كاملة (HD)'),
                  ),
                ),
                PopupMenuItem(
                  value: 'branch_image',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.crop_free_rounded,
                      color: Colors.tealAccent,
                    ),
                    title: Text('حفظ صورة لفرع محدد (HD)'),
                  ),
                ),
                PopupMenuDivider(),
                PopupMenuItem(
                  value: 'refresh',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.refresh),
                    title: Text('تحديث البيانات'),
                  ),
                ),
              ],
            ),
          ],
        ),
        floatingActionButton: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            FloatingActionButton(
              mini: true,
              heroTag: 'centerBtn',
              backgroundColor: Colors.grey.shade800,
              onPressed: () => _fitToScreen(customScale: null),
              tooltip: l10n.recenterView,
              child: const Icon(Icons.center_focus_strong, color: Colors.white),
            ),
            const SizedBox(height: 10),
            FloatingActionButton(
              heroTag: 'addBtn',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddUserScreen()),
              ).then((_) => _refreshChart()),
              tooltip: l10n.addUser,
              backgroundColor: const Color(0xFFFF9800),
              child: const Icon(Icons.add, color: Colors.black),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: FutureBuilder<List<dynamic>>(
                future: _futureUsers,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: TextButton(
                        onPressed: _refreshChart,
                        child: const Text('تعذر تحميل الهيكل • إعادة المحاولة'),
                      ),
                    );
                  }
                  if (!snapshot.hasData || snapshot.data!.isEmpty) {
                    return Center(
                      child: Text(
                        l10n.noUsersFound,
                        style: const TextStyle(color: Colors.white),
                      ),
                    );
                  }

                  final allUsers = snapshot.data!;
                  return OrganizationClusterCanvas(
                    key: _canvasKey,
                    records: allUsers
                        .map((r) => UserMap.from(r as Map))
                        .toList(),
                    people: true,
                    controller: _transformationController,
                    captureKey: _chartKey,
                    contentKey: _graphViewKey,
                    viewportKey: _viewportKey,
                    highlightedId: _highlightedUserId,
                    canvasBackgroundColor: _bgColor,
                    nodeCardColor: _cardColor,
                    layoutKey:
                        'ORG_CANVAS_V1_${ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id'] ?? 'session'}_people',
                    onNodeTap: (entry) =>
                        _showNodeOptionsDialog(entry.data, allUsers),
                    onReparent: (tree, entry, parent) async {
                      final changed = await showOrganizationMove(
                        context,
                        tree: tree,
                        entry: entry,
                        repository: OrganizationRepository(),
                        proposedParentId: parent,
                        startAtPreview: true,
                      );
                      if (changed && mounted) _refreshChart();
                      return changed;
                    },
                  );
                },
              ),
            ),
            Container(
              color: const Color(0xFF1E2230),
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildLegendItem('مدير عام', const Color(0xFFFFD700)),
                  _buildLegendItem('مدير', const Color(0xFFFF5252)),
                  _buildLegendItem('مدرب', const Color(0xFF448AFF)),
                  _buildLegendItem('متدرب', const Color(0xFF69F0AE)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 10)),
      ],
    );
  }

  void _showNodeOptionsDialog(UserMap user, List<dynamic> allUsers) {
    final userId = (user['id'] ?? user['uid']).toString();
    final userName = (user['displayName'] ?? 'فرع').toString();
    final userRole = (user['role'] ?? '').toString();

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E2230),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Wrap(
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.person_search, color: Colors.blue),
                title: Text(
                  l10n.editProfile,
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => UserDetailsScreen(userData: user),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.picture_as_pdf,
                  color: Colors.orangeAccent,
                ),
                title: const Text(
                  'طباعة / تصدير هذا الفرع (PDF)',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _exportSingleBranch(
                    branchId: userId,
                    branchName: userName,
                    branchSubtitle: userRole,
                    asPdf: true,
                  );
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.table_rows_rounded,
                  color: Color(0xFF52D9BE),
                ),
                title: const Text(
                  'تقرير جدول بيانات أفراد هذا الفرع (PDF)',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  final tree = _canvasKey.currentState?.tree;
                  final branchUsers = <UserMap>[];

                  if (tree != null && tree.entries.containsKey(userId)) {
                    final ids = <String>{};
                    void collect(String id) {
                      if (!ids.add(id)) return;
                      for (final child
                          in (tree.children[id] ?? const <String>[])) {
                        collect(child);
                      }
                    }

                    collect(userId);
                    for (final u in allUsers) {
                      final map = UserMap.from(u as Map);
                      if (ids.contains((map['id'] ?? map['uid']).toString())) {
                        branchUsers.add(map);
                      }
                    }
                  } else {
                    branchUsers.add(UserMap.from(user));
                  }

                  if (!mounted) return;
                  await OrgPersonnelTablePdfService.openPrintWizard(
                    context: context,
                    users: branchUsers,
                    reportTitle: 'كشف البيانات الشامل لفرع: $userName',
                    subtitle: userRole.isNotEmpty
                        ? 'الصفة / الدور: $userRole'
                        : null,
                    tree: tree,
                    branchRootId: userId,
                  );
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.hd_outlined,
                  color: Colors.tealAccent,
                ),
                title: const Text(
                  'حفظ صورة عالية الدقة لهذا الفرع',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _exportSingleBranch(
                    branchId: userId,
                    branchName: userName,
                    branchSubtitle: userRole,
                    asPdf: false,
                  );
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.copy_all_rounded,
                  color: Colors.purpleAccent,
                ),
                title: const Text(
                  'نسخ شجرة الفرع نصياً (للمشاركة)',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _copyBranchHierarchyText(userId);
                },
              ),
              ListTile(
                leading: const Icon(Icons.edit, color: Colors.amber),
                title: const Text(
                  'نقل التبعية الإدارية',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showEditUserDialog(user, allUsers);
                },
              ),
              ListTile(
                leading: const Icon(Icons.add_link, color: Colors.green),
                title: Text(
                  l10n.addNodeBelow,
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showSelectSubordinateDialog(user, allUsers);
                },
              ),
              if (user['role'] != 'owner')
                ListTile(
                  leading: const Icon(Icons.delete, color: Colors.red),
                  title: const Text(
                    'فك الارتباط الإداري',
                    style: TextStyle(color: Colors.red),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showDeleteUserDialog(user);
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  void _showEditUserDialog(UserMap user, List<dynamic> allUsers) async {
    final tree = OrganizationTree(
      allUsers.map((u) => UserMap.from(u as Map)),
      people: true,
    );
    final entry = tree.entries[(user['id'] ?? user['uid']).toString()];
    if (entry == null || entry.owner) return;
    if (await showOrganizationMove(
          context,
          tree: tree,
          entry: entry,
          repository: OrganizationRepository(),
        ) &&
        mounted) {
      _refreshChart();
    }
  }

  Future<void> _showSelectSubordinateDialog(
    UserMap parentUser,
    List<dynamic> allUsers,
  ) async {
    final parentId = (parentUser['id'] ?? parentUser['uid']).toString();
    final safeTree = OrganizationTree(
      allUsers.map((u) => UserMap.from(u as Map)),
      people: true,
    );
    final potentialSubordinates = allUsers
        .where(
          (u) => safeTree.canMove(
            (u['id'] ?? u['uid']).toString(),
            parentId,
          ),
        )
        .toList()
      ..sort(
        (a, b) => (a['displayName'] ?? '').toString().compareTo(
          (b['displayName'] ?? '').toString(),
        ),
      );

    final searchCtrl = TextEditingController();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final filtered = potentialSubordinates.where((u) {
              final name = (u['displayName'] ?? '').toString().toLowerCase();
              return name.contains(searchCtrl.text.toLowerCase());
            }).toList();

            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                backgroundColor: const Color(0xFF1E2230),
                title: Text(
                  l10n.addNodeBelow,
                  style: const TextStyle(color: Colors.white),
                ),
                content: SizedBox(
                  width: double.maxFinite,
                  height: 400,
                  child: Column(
                    children: [
                      TextField(
                        controller: searchCtrl,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                          hintText: 'بحث...',
                          hintStyle: TextStyle(color: Colors.grey),
                          prefixIcon: Icon(Icons.search, color: Colors.grey),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (_, idx) {
                            final u = filtered[idx];
                            final currentParentId =
                                (u['parentId'] ?? '').toString();
                            String info = (u['role'] ?? '').toString();
                            if (currentParentId.isNotEmpty) {
                              final p = allUsers.firstWhere(
                                (user) =>
                                    (user['id'] ?? user['uid']).toString() ==
                                    currentParentId,
                                orElse: () => null,
                              );
                              if (p is Map && p['displayName'] != null) {
                                info += ' | حالياً مع: ${p['displayName']}';
                              }
                            }

                            return ListTile(
                              leading: SafeImageAvatar(
                                image:
                                    (u['photoUrl'] != null &&
                                            u['photoUrl'] != '')
                                        ? CachedNetworkImageProvider(
                                            u['photoUrl'].toString(),
                                          )
                                        : null,
                                radius: 16,
                                placeholder: const Icon(Icons.person, size: 16),
                              ),
                              title: Text(
                                (u['displayName'] ?? 'Unknown').toString(),
                                style: const TextStyle(color: Colors.white),
                              ),
                              subtitle: Text(
                                info,
                                style: const TextStyle(
                                  color: Colors.grey,
                                  fontSize: 10,
                                ),
                              ),
                              onTap: () async {
                                final rootNavigator = Navigator.of(
                                  dialogCtx,
                                  rootNavigator: true,
                                );
                                try {
                                  await OrganizationRepository().move(
                                    people: true,
                                    id: (u['id'] ?? u['uid']).toString(),
                                    parentId: parentId,
                                    expectedParentId: currentParentId,
                                  );
                                  if (!mounted) return;
                                  if (rootNavigator.canPop()) {
                                    rootNavigator.pop();
                                  }
                                  showCustomSnackBar(
                                    context,
                                    'تم النقل بنجاح',
                                    isError: false,
                                  );
                                  _refreshChart();
                                } catch (_) {
                                  if (!mounted) return;
                                  showCustomSnackBar(
                                    context,
                                    'فشل نقل المستخدم',
                                    isError: true,
                                  );
                                }
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    } finally {
      searchCtrl.dispose();
    }
  }

  void _showDeleteUserDialog(UserMap user) {
    final userId = (user['id'] ?? user['uid']).toString();
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: const Color(0xFF1E2230),
          title: const Text(
            'فك الارتباط الإداري',
            style: TextStyle(color: Colors.white),
          ),
          content: Text(
            "إعادة ${user['displayName']} إلى المستوى الرئيسي؟ تبقى بيانات الحساب وصلاحياته محفوظة.",
            style: const TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                final rootNavigator = Navigator.of(
                  dialogCtx,
                  rootNavigator: true,
                );
                try {
                  await OrganizationRepository().move(
                    people: true,
                    id: userId,
                    parentId: '',
                    expectedParentId: (user['parentId'] ?? '').toString(),
                  );
                  if (!mounted) return;
                  if (rootNavigator.canPop()) {
                    rootNavigator.pop();
                  }
                  _refreshChart();
                } catch (_) {
                  if (!mounted) return;
                  showCustomSnackBar(
                    context,
                    'تعذر فك الارتباط الإداري',
                    isError: true,
                  );
                }
              },
              child: const Text('تأكيد فك الارتباط'),
            ),
          ],
        ),
      ),
    );
  }
}
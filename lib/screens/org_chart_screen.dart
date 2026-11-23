import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'personnel_reports_screen.dart';
import '../utils/admin_access.dart';
import '../widgets/organization_cluster_canvas.dart';
import '../models/organization_tree.dart';
import '../services/organization_repository.dart';
import '../widgets/organization_move_dialog.dart';
import '../utils/organization_capture.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/snackbar_helper.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class OrgChartScreen extends StatefulWidget {
  const OrgChartScreen({super.key});

  @override
  State<OrgChartScreen> createState() => _OrgChartScreenState();
}

class _OrgChartScreenState extends State<OrgChartScreen> {
  final ApiService _apiService = ApiService();
  final TransformationController _transformationController =
      TransformationController();
  late AppLocalizations l10n;
  final GlobalKey _chartKey = GlobalKey();
  final GlobalKey _viewportKey = GlobalKey();
  final GlobalKey _graphViewKey = GlobalKey();

  late Future<List<dynamic>> _nodesFuture;
  String? _highlightedNodeId;

  final _canvasKey = GlobalKey<OrganizationClusterCanvasState>();

  // الألوان
  final Color _defaultColor = const Color(0xFF2196F3);
  final List<Color> _colorPalette = [
    const Color(0xFF2196F3),
    const Color(0xFFE91E63),
    const Color(0xFF9C27B0),
    const Color(0xFF673AB7),
    const Color(0xFF009688),
    const Color(0xFF4CAF50),
    const Color(0xFFFFC107),
    const Color(0xFFFF5722),
    const Color(0xFF795548),
    const Color(0xFF607D8B),
  ];

  @override
  void initState() {
    super.initState();
    _refreshNodes();
  }

  void _refreshNodes() {
    setState(() {
      _nodesFuture = _apiService.fetchOrgNodes();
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

  Future<void> _captureAndSaveImage() async {
    try {
      ScaffoldMessenger.of(
        context,
      ).hideCurrentSnackBar(); // إخفاء أي رسالة سابقة
      final pngBytes = await captureOrganizationChart(_chartKey);
      if (kIsWeb) {
        await FilePicker.saveFile(
          fileName: 'org_chart_${DateTime.now().millisecondsSinceEpoch}.png',
          bytes: pngBytes,
          mimeType: 'image/png',
        );
        return;
      }
      final tempDir = await getTemporaryDirectory();
      final file = await File(
        '${tempDir.path}/org_chart_${DateTime.now().millisecondsSinceEpoch}.png',
      ).create();
      await file.writeAsBytes(pngBytes);
      await Gal.putImage(file.path, album: 'Drone Academy');
      if (mounted) {
        showCustomSnackBar(context, 'تم حفظ الصورة!', isError: false);
      }
    } catch (e) {
      if (mounted) showCustomSnackBar(context, 'فشل الحفظ: $e');
    }
  }

  Future<void> _captureAndSharePdf() async {
    try {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      final pngBytes = await captureOrganizationChart(_chartKey);
      final doc = pw.Document();
      final pdfImage = pw.MemoryImage(pngBytes);
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          build: (pw.Context context) => pw.Center(child: pw.Image(pdfImage)),
        ),
      );
      await Printing.layoutPdf(
        name: 'academy-organization-a4',
        format: PdfPageFormat.a4.landscape,
        onLayout: (PdfPageFormat format) async => doc.save(),
      );
    } catch (e) {
      if (mounted) showCustomSnackBar(context, 'فشل PDF: $e');
    }
  }

  void _showSearchDialog(List<dynamic> records) {
    _canvasKey.currentState?.openSearch();
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF111318),
        appBar: AppBar(
          title: Text(l10n.organizationalStructure),
          backgroundColor: const Color(0xFF111318),
          elevation: 0,
          actions: [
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
            IconButton(
              tooltip: 'قائمة الهيكل ومراجعته',
              icon: const Icon(Icons.view_list_outlined),
              onPressed: () =>
                  Navigator.pushNamed(context, '/organization_workspace'),
            ),
            IconButton(
              tooltip: 'بحث في الخريطة',
              icon: const Icon(Icons.search),
              onPressed: () => _showSearchDialog(const []),
            ),
            PopupMenuButton<String>(
              tooltip: 'التصدير والتحديث',
              onSelected: (value) {
                if (value == 'pdf') _captureAndSharePdf();
                if (value == 'image') _captureAndSaveImage();
                if (value == 'refresh') _refreshNodes();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'pdf', child: Text('طباعة الهيكل A4')),
                PopupMenuItem(value: 'image', child: Text('حفظ صورة')),
                PopupMenuItem(value: 'refresh', child: Text('تحديث البيانات')),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: FutureBuilder<List<dynamic>>(
                future: _nodesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: TextButton(
                        onPressed: _refreshNodes,
                        child: const Text('تعذر تحميل الهيكل • إعادة المحاولة'),
                      ),
                    );
                  }
                  if (!snapshot.hasData || snapshot.data!.isEmpty) {
                    return Center(
                      child: ElevatedButton(
                        onPressed: () =>
                            _showEditOrAddNodeDialog(parentNodeId: ''),
                        child: Text(l10n.addRootNode),
                      ),
                    );
                  }

                  final nodes = snapshot.data!;
                  return OrganizationClusterCanvas(
                    key: _canvasKey,
                    records: nodes
                        .map((r) => Map<String, dynamic>.from(r))
                        .toList(),
                    people: false,
                    controller: _transformationController,
                    captureKey: _chartKey,
                    contentKey: _graphViewKey,
                    viewportKey: _viewportKey,
                    highlightedId: _highlightedNodeId,
                    layoutKey:
                        'ORG_CANVAS_V1_${ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id'] ?? 'session'}_units',
                    onNodeTap: (entry) => _showNodeOptionsDialog(entry.data),
                    onReparent: (tree, entry, parent) async {
                      final changed = await showOrganizationMove(
                        context,
                        tree: tree,
                        entry: entry,
                        repository: OrganizationRepository(),
                        proposedParentId: parent,
                        startAtPreview: true,
                      );
                      if (changed && mounted) _refreshNodes();
                      return changed;
                    },
                  );
                },
              ),
            ),
            Container(
              color: const Color(0xFF1E2230),
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _defaultColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    "قسم / وحدة",
                    style: TextStyle(color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
        floatingActionButton: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          // [تعديل هام] إضافة mainAxisSize.min لإصلاح خطأ SnackBar
          mainAxisSize: MainAxisSize.min,
          children: [
            FloatingActionButton(
              mini: true,
              heroTag: "center",
              backgroundColor: Colors.grey[800],
              child: const Icon(Icons.center_focus_strong, color: Colors.white),
              onPressed: () => _fitToScreen(),
            ),
            const SizedBox(height: 10),
            FloatingActionButton(
              heroTag: "add",
              backgroundColor: const Color(0xFFFF9800),
              child: const Icon(Icons.add, color: Colors.black),
              onPressed: () => _showEditOrAddNodeDialog(parentNodeId: ''),
            ),
          ],
        ),
      ),
    );
  }

  void _showNodeOptionsDialog(Map<String, dynamic> node) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E2230),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.edit, color: Colors.amber),
              title: Text(
                l10n.edit,
                style: const TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(context);
                _showEditOrAddNodeDialog(node: node);
              },
            ),
            ListTile(
              leading: const Icon(Icons.move_up, color: Colors.blue),
              title: Text(
                l10n.moveNode,
                style: const TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(context);
                _showChangeParentDialog(node);
              },
            ),
            ListTile(
              leading: const Icon(Icons.add_link, color: Colors.green),
              title: Text(
                l10n.addNodeBelow,
                style: const TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(context);
                _showEditOrAddNodeDialog(parentNodeId: node['id']);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: Text(
                l10n.deleteNode,
                style: const TextStyle(color: Colors.red),
              ),
              onTap: () {
                Navigator.pop(context);
                _showDeleteNodeDialog(node);
              },
            ),
          ],
        );
      },
    );
  }

  void _showEditOrAddNodeDialog({
    Map<String, dynamic>? node,
    String? parentNodeId,
  }) {
    final isEditing = node != null;
    final nameCtrl = TextEditingController(text: isEditing ? node['name'] : '');
    final roleCtrl = TextEditingController(text: isEditing ? node['role'] : '');
    int? selectedColorValue = isEditing ? node['nodeColor'] : null;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSt) => AlertDialog(
          backgroundColor: const Color(0xFF1E2230),
          title: Text(
            isEditing ? l10n.editNode : l10n.addNewNode,
            style: const TextStyle(color: Colors.white),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: l10n.name,
                    labelStyle: const TextStyle(color: Colors.grey),
                    enabledBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.grey),
                    ),
                  ),
                ),
                TextField(
                  controller: roleCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: l10n.role,
                    labelStyle: const TextStyle(color: Colors.grey),
                    enabledBorder: const UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.grey),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    "لون البطاقة",
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    GestureDetector(
                      onTap: () => setSt(() => selectedColorValue = null),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.grey, width: 2),
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 16,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                    ..._colorPalette.map(
                      (color) => GestureDetector(
                        onTap: () =>
                            setSt(() => selectedColorValue = color.toARGB32()),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: selectedColorValue == color.toARGB32()
                                ? Border.all(color: Colors.white, width: 2)
                                : null,
                          ),
                          child: selectedColorValue == color.toARGB32()
                              ? const Icon(
                                  Icons.check,
                                  size: 16,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.isNotEmpty) {
                  final data = {
                    'name': nameCtrl.text,
                    'role': roleCtrl.text,
                    'nodeColor': selectedColorValue,
                  };
                  if (isEditing) {
                    await _apiService.updateOrgNode(node['id'], data);
                  } else {
                    data['parentId'] = parentNodeId;
                    await _apiService.addOrgNode(data);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (!mounted) return;
                  _refreshNodes();
                }
              },
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteNodeDialog(Map<String, dynamic> node) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        title: Text(
          l10n.confirmDeletion,
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          "${l10n.areYouSureDelete} (${node['name']})?",
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await _apiService.deleteOrgNode(node['id']);
              if (ctx.mounted) Navigator.pop(ctx);
              if (!mounted) return;
              _refreshNodes();
            },
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
  }

  void _showChangeParentDialog(Map<String, dynamic> nodeToMove) async {
    final nodes = await _apiService.fetchOrgNodes();
    if (!mounted) return;
    final tree = OrganizationTree(
      nodes.map((u) => Map<String, dynamic>.from(u)),
      people: false,
    );
    final entry = tree.entries[nodeToMove['id'].toString()];
    if (entry != null &&
        await showOrganizationMove(
          context,
          tree: tree,
          entry: entry,
          repository: OrganizationRepository(),
        ) &&
        mounted) {
      _refreshNodes();
    }
  }
}

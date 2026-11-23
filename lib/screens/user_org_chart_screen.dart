import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'personnel_reports_screen.dart';
import '../utils/admin_access.dart';
import '../widgets/safe_image_avatar.dart';
import '../widgets/organization_cluster_canvas.dart';
import '../models/organization_tree.dart';
import '../services/organization_repository.dart';
import '../widgets/organization_move_dialog.dart';
import '../utils/organization_capture.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/add_user_screen.dart';
import 'package:drone_academy/screens/user_details_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/snackbar_helper.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class UserOrgChartScreen extends StatefulWidget {
  const UserOrgChartScreen({super.key});

  @override
  State<UserOrgChartScreen> createState() => _UserOrgChartScreenState();
}

class _UserOrgChartScreenState extends State<UserOrgChartScreen> {
  final ApiService _apiService = ApiService();
  final TransformationController _transformationController =
      TransformationController();
  late AppLocalizations l10n;
  final GlobalKey _chartKey = GlobalKey();
  final GlobalKey _viewportKey = GlobalKey();

  // مفتاح للـ GraphView لحساب حجم المحتوى
  final GlobalKey _graphViewKey = GlobalKey();

  String? _highlightedUserId;
  late Future<List<dynamic>> _futureUsers;

  final _canvasKey = GlobalKey<OrganizationClusterCanvasState>();

  @override
  void initState() {
    super.initState();
    _refreshChart();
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

  // --- دالة "احتواء الشاشة" المحسنة ---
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
        showCustomSnackBar(context, 'تم حفظ الصورة في المعرض!', isError: false);
      }
    } catch (e) {
      if (mounted) showCustomSnackBar(context, 'فشل حفظ الصورة: $e');
    }
  }

  Future<void> _captureAndSharePdf() async {
    try {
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
      if (mounted) showCustomSnackBar(context, 'فشل إنشاء PDF: $e');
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
          title: Text(l10n.usersOrgChart),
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
                if (value == 'refresh') _refreshChart();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'pdf', child: Text('طباعة الهيكل A4')),
                PopupMenuItem(value: 'image', child: Text('حفظ صورة')),
                PopupMenuItem(value: 'refresh', child: Text('تحديث البيانات')),
              ],
            ),
          ],
        ),
        floatingActionButton: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            FloatingActionButton(
              mini: true,
              heroTag: "centerBtn",
              backgroundColor: Colors.grey.shade800,
              onPressed: () =>
                  _fitToScreen(customScale: null), // إعادة التوسيط التلقائي
              tooltip: l10n.recenterView,
              child: const Icon(Icons.center_focus_strong, color: Colors.white),
            ),
            const SizedBox(height: 10),
            FloatingActionButton(
              heroTag: "addBtn",
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AddUserScreen()),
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
                        .map((r) => Map<String, dynamic>.from(r))
                        .toList(),
                    people: true,
                    controller: _transformationController,
                    captureKey: _chartKey,
                    contentKey: _graphViewKey,
                    viewportKey: _viewportKey,
                    highlightedId: _highlightedUserId,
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
            // مفتاح الألوان (Legend)
            Container(
              color: const Color(0xFF1E2230),
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildLegendItem("مدير عام", const Color(0xFFFFD700)),
                  _buildLegendItem("مدير", const Color(0xFFFF5252)),
                  _buildLegendItem("مدرب", const Color(0xFF448AFF)),
                  _buildLegendItem("متدرب", const Color(0xFF69F0AE)),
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

  void _showNodeOptionsDialog(
    Map<String, dynamic> user,
    List<dynamic> allUsers,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E2230),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Wrap(
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.person_search, color: Colors.blue),
              title: Text(
                l10n.editProfile,
                style: const TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => UserDetailsScreen(userData: user),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit, color: Colors.amber),
              title: Text(
                'نقل التبعية الإدارية',
                style: const TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(context);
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
                Navigator.pop(context);
                _showSelectSubordinateDialog(user, allUsers);
              },
            ),
            if (user['role'] != 'owner')
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.red),
                title: Text(
                  'فك الارتباط الإداري',
                  style: const TextStyle(color: Colors.red),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _showDeleteUserDialog(user);
                },
              ),
          ],
        );
      },
    );
  }

  void _showEditUserDialog(
    Map<String, dynamic> user,
    List<dynamic> allUsers,
  ) async {
    final tree = OrganizationTree(
      allUsers.map((u) => Map<String, dynamic>.from(u)),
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

  void _showSelectSubordinateDialog(
    Map<String, dynamic> parentUser,
    List<dynamic> allUsers,
  ) {
    final parentId = parentUser['id'] ?? parentUser['uid'];

    final safeTree = OrganizationTree(
      allUsers.map((u) => Map<String, dynamic>.from(u)),
      people: true,
    );
    // Prevent moving an ancestor underneath a descendant.
    final potentialSubordinates = allUsers
        .where(
          (u) => safeTree.canMove(
            (u['id'] ?? u['uid']).toString(),
            parentId.toString(),
          ),
        )
        .toList();
    potentialSubordinates.sort(
      (a, b) => (a['displayName'] ?? '').compareTo(b['displayName'] ?? ''),
    );

    TextEditingController searchCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final filtered = potentialSubordinates.where((u) {
            final name = (u['displayName'] ?? '').toString().toLowerCase();
            return name.contains(searchCtrl.text.toLowerCase());
          }).toList();

          return AlertDialog(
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
                      hintText: "بحث...",
                      hintStyle: TextStyle(color: Colors.grey),
                      prefixIcon: Icon(Icons.search, color: Colors.grey),
                    ),
                    onChanged: (v) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (ctx, idx) {
                        final u = filtered[idx];
                        final currentParentId = u['parentId'];
                        String info = u['role'] ?? '';
                        if (currentParentId != null &&
                            currentParentId.toString().isNotEmpty) {
                          final p = allUsers.firstWhere(
                            (user) =>
                                (user['id'] ?? user['uid']) == currentParentId,
                            orElse: () => <String, dynamic>{},
                          );
                          if (p != null) {
                            info += " | حالياً مع: ${p['displayName']}";
                          }
                        }

                        return ListTile(
                          leading: SafeImageAvatar(
                            image:
                                (u['photoUrl'] != null && u['photoUrl'] != '')
                                ? CachedNetworkImageProvider(u['photoUrl'])
                                : null,
                            radius: 16,
                            placeholder: const Icon(Icons.person, size: 16),
                          ),
                          title: Text(
                            u['displayName'] ?? 'Unknown',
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
                            final dialogContext = context;
                            final rootNavigator = Navigator.of(
                              dialogContext,
                              rootNavigator: true,
                            );
                            try {
                              await OrganizationRepository().move(
                                people: true,
                                id: (u['id'] ?? u['uid']).toString(),
                                parentId: parentId.toString(),
                                expectedParentId: (u['parentId'] ?? '')
                                    .toString(),
                              );
                              if (!mounted) return;
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!mounted) return;
                                if (rootNavigator.canPop()) {
                                  rootNavigator.pop();
                                }
                                showCustomSnackBar(
                                  context,
                                  "تم النقل بنجاح",
                                  isError: false,
                                );
                                _refreshChart();
                              });
                            } catch (_) {
                              if (mounted) {
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (!mounted) return;
                                  showCustomSnackBar(
                                    context,
                                    "فشل نقل المستخدم",
                                    isError: true,
                                  );
                                });
                              }
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showDeleteUserDialog(Map<String, dynamic> user) {
    final userId = user['id'] ?? user['uid'];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        title: Text(
          'فك الارتباط الإداري',
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          "إعادة ${user['displayName']} إلى المستوى الرئيسي؟ تبقى بيانات الحساب وصلاحياته محفوظة.",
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
              final dialogContext = ctx;
              try {
                await OrganizationRepository().move(
                  people: true,
                  id: userId.toString(),
                  parentId: '',
                  expectedParentId: (user['parentId'] ?? '').toString(),
                );
                if (!mounted) return;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  if (Navigator.of(
                    dialogContext,
                    rootNavigator: true,
                  ).canPop()) {
                    Navigator.of(dialogContext, rootNavigator: true).pop();
                  }
                  _refreshChart();
                });
              } catch (_) {
                if (mounted) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    showCustomSnackBar(
                      context,
                      'تعذر فك الارتباط الإداري',
                      isError: true,
                    );
                  });
                }
              }
            },
            child: const Text('تأكيد فك الارتباط'),
          ),
        ],
      ),
    );
  }
}

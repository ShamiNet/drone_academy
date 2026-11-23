import '../utils/admin_access.dart';
import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/trainee_quizzes_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_permissions.dart';
import 'package:drone_academy/widgets/empty_state_widget.dart';
import 'package:drone_academy/widgets/permission_gate.dart';
import 'package:drone_academy/widgets/training_card.dart';
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

class TraineeDashboard extends StatefulWidget {
  const TraineeDashboard({super.key});
  @override
  State<TraineeDashboard> createState() => _TraineeDashboardState();
}

class _TraineeDashboardState extends State<TraineeDashboard> {
  final ApiService _apiService = ApiService();

  // متغير لحفظ المستوى الحالي (الافتراضي 1)
  int _userLevel = 1;
  late Future<List<dynamic>> _trainingsFuture;
  int _pendingTasksCount = 0;
  bool get _canReadTrainings =>
      AdminAccess.isAdmin(ApiService.currentUser) ||
      AppPermissions.has(AppPermissions.viewTrainings);

  @override
  void initState() {
    super.initState();
    _trainingsFuture = _canReadTrainings
        ? _apiService.getTrainings()
        : Future.value([]);
    _refreshUserData();
    _refreshTasksBadge();
  }

  // جلب عدد الواجبات المعلقة/المتأخرة لعرضها كشارة على أيقونة "واجباتي"
  Future<void> _refreshTasksBadge() async {
    if (!AdminAccess.isAdmin(ApiService.currentUser) &&
        !AppPermissions.has(AppPermissions.viewTasks)) {
      if (mounted) setState(() => _pendingTasksCount = 0);
      return;
    }
    try {
      final currentUid =
          ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id'];
      if (currentUid == null) return;
      final tasks = await _apiService.fetchMyTasks(currentUid);
      final count = tasks.where((t) {
        final status = (t['progress']?['status'] ?? '').toString();
        return status == 'pending' ||
            status == 'in_progress' ||
            status == 'overdue';
      }).length;
      if (mounted) setState(() => _pendingTasksCount = count);
    } catch (e) {
      debugPrint('Error refreshing tasks badge: $e');
    }
  }

  // دالة لجلب أحدث بيانات للمستخدم من السيرفر
  Future<void> _refreshUserData() async {
    try {
      final currentUid =
          ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id'];
      if (currentUid != null) {
        final userData = await _apiService.fetchUser(currentUid);
        if (userData != null && mounted) {
          setState(() {
            _userLevel = int.tryParse(userData['level'].toString()) ?? 1;
            ApiService.currentUser = userData;
          });
        }
      }
    } catch (e) {
      debugPrint('Error refreshing user data: $e');
    }
  }

  Future<void> _onRefresh() async {
    await _refreshUserData();
    if (!mounted) return;
    setState(
      () => _trainingsFuture = _canReadTrainings
          ? _apiService.getTrainings(forceRefresh: true)
          : Future.value([]),
    );
    await _refreshTasksBadge();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    const bgColor = Color(0xFF111318);

    final String userRole = (ApiService.currentUser?['role'] ?? 'trainee')
        .toString()
        .toLowerCase();
    final bool isStaff =
        userRole == 'owner' || userRole == 'admin' || userRole == 'trainer';

    final bool canViewTrainings = _canReadTrainings;
    final bool canViewQuizzes =
        isStaff || AppPermissions.has(AppPermissions.viewQuizzes);
    final bool canViewProgress =
        isStaff || AppPermissions.has(AppPermissions.viewProgress);

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: bgColor,
          title: Text(
            l10n.trainingsAvailableLevel(_userLevel.toString()),
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
          centerTitle: true,
          automaticallyImplyLeading: false,

          actions: [
            // زر التحديث (متاح دائماً)
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: _onRefresh,
            ),

            // زر "واجباتي" مع شارة عدد المعلق/المتأخر
            PermissionGate(
              permissionKey: AppPermissions.viewTasks,
              child: IconButton(
                icon: Badge(
                  label: Text('$_pendingTasksCount'),
                  isLabelVisible: _pendingTasksCount > 0,
                  backgroundColor: Colors.redAccent,
                  child: const Icon(
                    Icons.assignment_turned_in,
                    color: Colors.deepPurpleAccent,
                  ),
                ),
                tooltip: 'واجباتي',
                onPressed: () async {
                  await Navigator.pushNamed(context, '/my_tasks');
                  _refreshTasksBadge();
                },
              ),
            ),

            // زر سجل التدريبات (يظهر فقط إذا كانت الصلاحية true)
            if (canViewProgress)
              IconButton(
                icon: const Icon(Icons.trending_up, color: Colors.greenAccent),
                tooltip: 'سجل التدريبات',
                onPressed: () {
                  // التأكد من وجود مسار '/my_progress' في main.dart
                  Navigator.pushNamed(context, '/my_progress');
                },
              ),

            // زر الاختبارات النظرية (يظهر فقط إذا كانت الصلاحية true)
            if (canViewQuizzes)
              IconButton(
                icon: const Icon(Icons.quiz, color: Colors.orangeAccent),
                tooltip: 'الاختبارات النظرية',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => TraineeQuizzesScreen(
                        traineeUid:
                            ApiService.currentUser?['uid'] ??
                            ApiService.currentUser?['id'] ??
                            '',
                        currentLevel: ApiService.currentUser?['level'] ?? 1,
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
        floatingActionButton: PermissionGate(
          permissionKey: AppPermissions.viewTerminology,
          child: FloatingActionButton.extended(
            onPressed: () => Navigator.pushNamed(context, '/terminology'),
            backgroundColor: const Color(0xFFFF9800),
            foregroundColor: Colors.black,
            icon: const Icon(Icons.translate),
            label: const Text(
              'المصطلحات',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
        body: RefreshIndicator(
          onRefresh: _onRefresh,
          child: FutureBuilder<List<dynamic>>(
            future: _trainingsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Shimmer.fromColors(
                  baseColor: Colors.grey.shade800,
                  highlightColor: Colors.grey.shade700,
                  child: ListView.builder(
                    itemCount: 5,
                    itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 8.0,
                      ),
                      child: Container(
                        height: 70.0,
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(8.0),
                        ),
                      ),
                    ),
                  ),
                );
              }

              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'خطأ: ${snapshot.error}',
                    style: const TextStyle(color: Colors.white),
                  ),
                );
              }

              if (!canViewTrainings) {
                return const Center(
                  child: Text(
                    'ليس لديك صلاحية مشاهدة المنهاج والتدريبات العملية.',
                    style: TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                );
              }

              final allTrainings = snapshot.data ?? [];

              // 🔥 الفلترة: عرض التمارين التي مستواها <= مستوى المتدرب
              final filteredTrainings = allTrainings.where((training) {
                final trainingLevel =
                    int.tryParse(training['level'].toString()) ?? 1;
                return trainingLevel <= _userLevel;
              }).toList();

              if (filteredTrainings.isEmpty) {
                return EmptyStateWidget(
                  message: l10n.noTrainingsAvailable,
                  imagePath: 'assets/illustrations/no_data.svg',
                );
              }

              // تجميع التمارين حسب المستوى
              final Map<int, List<dynamic>> trainingsByLevel = {};
              for (var training in filteredTrainings) {
                final level = int.tryParse(training['level'].toString()) ?? 1;
                if (trainingsByLevel[level] == null) {
                  trainingsByLevel[level] = [];
                }
                trainingsByLevel[level]!.add(training);
              }
              final sortedLevels = trainingsByLevel.keys.toList()..sort();

              return ListView.builder(
                padding: const EdgeInsets.all(8.0),
                itemCount: sortedLevels.length,
                itemBuilder: (context, index) {
                  final level = sortedLevels[index];
                  final levelTrainings = trainingsByLevel[level]!;

                  // فتح المستوى الحالي تلقائياً
                  final bool isCurrentLevel = (level == _userLevel);

                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 8.0),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E2230),
                      borderRadius: BorderRadius.circular(10),
                      border: isCurrentLevel
                          ? Border.all(
                              color: const Color(
                                0xFF3F51B5,
                              ).withValues(alpha: 0.5),
                            )
                          : null,
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Theme(
                        data: Theme.of(
                          context,
                        ).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          title: Text(
                            '${l10n.level} $level', // عرض "المستوى X" حسب اللغة
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: isCurrentLevel
                                  ? const Color(0xFF64B5F6)
                                  : Colors.white,
                            ),
                          ),
                          leading: CircleAvatar(
                            backgroundColor: isCurrentLevel
                                ? const Color(0xFF3F51B5)
                                : Colors.grey.shade700,
                            child: Text(
                              '$level',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                          collapsedIconColor: Colors.grey,
                          iconColor: const Color(0xFF8FA1B4),
                          initiallyExpanded: isCurrentLevel,
                          children: levelTrainings.map((training) {
                            return TrainingCard(training: training);
                          }).toList(),
                        ),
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

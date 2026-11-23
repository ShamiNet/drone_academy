import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_permissions.dart';
import 'package:drone_academy/widgets/loading_view.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';

class MyProgressScreen extends StatefulWidget {
  const MyProgressScreen({super.key, this.apiService});

  final ApiService? apiService;

  @override
  State<MyProgressScreen> createState() => _MyProgressScreenState();
}

class _MyProgressScreenState extends State<MyProgressScreen> {
  late final ApiService _apiService = widget.apiService ?? ApiService();
  String? _loadError;
  double _progressPercentage = 0.0;
  int _completedTrainings = 0;
  int _totalTrainings = 0;
  bool _isLoading = true;
  List<dynamic> _results = [];
  List<dynamic> _competitionResults = [];

  String _formatCompetitionScore(dynamic score) {
    final milliseconds = (score as num?)?.toInt() ?? 0;
    final minutes = (milliseconds ~/ 60000).toString().padLeft(2, '0');
    final seconds = ((milliseconds % 60000) ~/ 1000).toString().padLeft(2, '0');
    final ms = (milliseconds % 1000).toString().padLeft(3, '0');
    return '$minutes:$seconds:$ms';
  }

  @override
  void initState() {
    super.initState();
    _loadProgressData();
  }

  bool _canRead(String permission, {bool trainer = true}) {
    final user = ApiService.currentUser;
    final role = user?['role']?.toString().toLowerCase();
    return role == 'admin' ||
        (trainer && role == 'trainer') ||
        AppPermissions.has(permission);
  }

  Future<void> _loadProgressData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    final uid = ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id'];
    bool sameSession() =>
        mounted &&
        uid != null &&
        (ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id']) ==
            uid;
    try {
      if (uid == null) return;
      // Resolve current permissions before issuing any section queries.
      final freshUser = await _apiService.fetchUser(uid.toString());
      if (!sameSession()) return;
      if (freshUser == null) throw StateError('Unable to refresh permissions');
      ApiService.currentUser = freshUser;
      final canProgress = _canRead(AppPermissions.viewProgress);
      final canCompetitions = _canRead(AppPermissions.viewCompetitions);
      final trainings =
          canProgress && _canRead(AppPermissions.viewTrainings, trainer: false)
          ? await _apiService.getTrainings()
          : <dynamic>[];
      if (!sameSession()) return;
      final results = canProgress
          ? await _apiService.getResults(traineeUid: uid.toString())
          : <dynamic>[];
      if (!sameSession()) return;
      final competitionResults = canCompetitions
          ? await _apiService.getCompetitionEntriesForTrainee(
              traineeUid: uid.toString(),
            )
          : <dynamic>[];
      if (!sameSession()) return;
      final uniqueCompletedIds = results
          .map((row) => row['trainingId'])
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toSet();
      setState(() {
        _totalTrainings = trainings.length;
        _completedTrainings = uniqueCompletedIds.length;
        _progressPercentage = _totalTrainings > 0
            ? (_completedTrainings / _totalTrainings).clamp(0.0, 1.0)
            : 0.0;
        _results = results;
        _competitionResults = competitionResults;
      });
    } catch (_) {
      if (sameSession()) {
        setState(
          () => _loadError =
              'تعذّر تحميل السجل والتحقق من الصلاحيات. أعد المحاولة.',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    // 🛡️ 1. الفحص الأمني المزدوج
    // 🛡️ 1. الفحص الأمني الموحد (جذر + كائن فرعي + استثناء الكادر)
    final user = ApiService.currentUser ?? {};
    final String role = (user['role'] ?? 'trainee').toString().toLowerCase();
    final bool isStaff =
        role == 'owner' || role == 'admin' || role == 'trainer';

    final bool canViewProg =
        isStaff || AppPermissions.has(AppPermissions.viewProgress);
    final bool canViewComp =
        isStaff || AppPermissions.has(AppPermissions.viewCompetitions);

    if (_isLoading) {
      return const LoadingView(message: 'جاري تحضير البيانات...');
    }
    if (_loadError != null) {
      return ScrollAwareScaffold(
        child: Scaffold(
          appBar: AppBar(title: Text(l10n.myProgress)),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_loadError!, textAlign: TextAlign.center),
                TextButton(
                  onPressed: _loadProgressData,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // إذا كان كلاهما محجوباً، نظهر شاشة الرفض الكاملة
    if (!canViewProg && !canViewComp) {
      return ScrollAwareScaffold(
        child: Scaffold(
          backgroundColor: const Color(0xFF0F172A),
          appBar: AppBar(
            backgroundColor: const Color(0xFF0F172A),
            elevation: 0,
            title: Text(
              l10n.myProgress,
              style: const TextStyle(color: Colors.white),
            ),
            centerTitle: true,
          ),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // استبدل السطر الذي يحتوي على الخطأ بهذا السطر:
                // تم استبدال الأيقونة هنا لتجنب الخطأ
                Icon(
                  Icons.lock_person_outlined,
                  size: 100,
                  color: Colors.redAccent.withValues(alpha: 0.5),
                ),
                const SizedBox(height: 20),
                const Text(
                  'السجل محجوب بالكامل',
                  style: TextStyle(
                    color: Colors.redAccent,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 40),
                  child: Text(
                    'نتائج التدريبات والمسابقات مخفية حالياً. يرجى مراجعة القائد (Owner) لفك التشفير عن سجلك.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 14),
                  ),
                ),
                const SizedBox(height: 30),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF38BDF8),
                    foregroundColor: Colors.black,
                  ),
                  icon: const Icon(Icons.refresh),
                  label: const Text('تحديث الحالة'),
                  onPressed: () async {
                    // 1. إظهار رسالة تحميل صغيرة (اختياري)
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('جاري التحقق من القيادة...'),
                        duration: Duration(seconds: 1),
                      ),
                    );

                    // 2. جلب أحدث بيانات وتصاريح للمتدرب من السيرفر مباشرة
                    final freshUser = await ApiService().fetchUser(
                      user['uid'] ?? user['id'],
                    );
                    if (freshUser != null) {
                      ApiService.currentUser =
                          freshUser; // تحديث الذاكرة المحلية بالتصاريح الجديدة
                    }

                    // 3. إعادة تحميل الشاشة بالتصاريح المحدثة
                    if (context.mounted) {
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const MyProgressScreen(),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF111318),
        appBar: AppBar(
          title: Text(l10n.myProgress),
          backgroundColor: const Color(0xFF1E2230),
        ),
        body: Column(
          children: [
            // 📊 عرض الرسم البياني للتدريبات فقط إذا كان مصرّحاً برؤية التدريبات
            if (canViewProg) ...[
              Padding(
                padding: const EdgeInsets.all(24.0),
                child: CircularPercentIndicator(
                  radius: 100.0,
                  lineWidth: 15.0,
                  animation: true,
                  percent: _progressPercentage,
                  center: Text(
                    '${(_progressPercentage * 100).toStringAsFixed(1)}%',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 32.0,
                      color: Colors.white,
                    ),
                  ),
                  footer: Padding(
                    padding: const EdgeInsets.only(top: 16.0),
                    child: Text(
                      'Completed $_completedTrainings of $_totalTrainings',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17.0,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                  circularStrokeCap: CircularStrokeCap.round,
                  progressColor: Colors.orange,
                  backgroundColor: Colors.white10,
                ),
              ),
              const Divider(thickness: 2, color: Colors.white10),
            ],

            Expanded(
              child: ListView(
                children: [
                  // 🚁 قسم التدريبات (يظهر فقط إذا كان مصرّحاً)
                  if (canViewProg) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(
                        'نتائج التدريبات',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (_results.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16.0),
                        child: Text(
                          'لا توجد نتائج تدريب مسجلة',
                          style: TextStyle(color: Colors.white38),
                        ),
                      ),
                    ..._results.map((result) {
                      DateTime date =
                          DateTime.tryParse(result['date'] ?? '') ??
                          DateTime.now();
                      return Card(
                        color: const Color(0xFF1E2230),
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: ListTile(
                          title: Text(
                            result['trainingTitle'] ?? '',
                            style: const TextStyle(color: Colors.white),
                          ),
                          subtitle: Text(
                            DateFormat.yMMMd().add_jm().format(date),
                            style: const TextStyle(color: Colors.white54),
                          ),
                          trailing: Text(
                            '${result['masteryPercentage']}%',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Colors.greenAccent,
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 20),
                  ],

                  // 🏆 قسم المسابقات (يظهر فقط إذا كان مصرّحاً)
                  if (canViewComp) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                      child: Text(
                        'نتائج المسابقات',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (_competitionResults.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16.0),
                        child: Text(
                          'لا توجد نتائج مسابقات مسجلة',
                          style: TextStyle(color: Colors.white38),
                        ),
                      ),
                    ..._competitionResults.map((result) {
                      DateTime date =
                          DateTime.tryParse(result['date'] ?? '') ??
                          DateTime.now();
                      return Card(
                        color: const Color(0xFF1E2230),
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: ListTile(
                          title: Text(
                            result['competitionTitle'] ?? 'مسابقة',
                            style: const TextStyle(color: Colors.white),
                          ),
                          subtitle: Text(
                            DateFormat.yMMMd().add_jm().format(date),
                            style: const TextStyle(color: Colors.white54),
                          ),
                          trailing: Text(
                            _formatCompetitionScore(result['score']),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              fontFamily: 'monospace',
                              color: Colors.amberAccent,
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

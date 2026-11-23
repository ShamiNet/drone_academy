import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';

enum ChallengeSortType {
  leaderboard, // الصدارة الشاملة (نقاط + دقة + أقصر وقت)
  highestScore, // النقاط الأعلى
  fastestTime, // الأسرع (أقصر وقت إنجاز)
  longestTime, // الأطول وقتاً في الجولة
  highestAccuracy, // الأعلى دقة
}

class OwnerChallengeReportsScreen extends StatefulWidget {
  const OwnerChallengeReportsScreen({super.key});

  @override
  State<OwnerChallengeReportsScreen> createState() =>
      _OwnerChallengeReportsScreenState();
}

class _OwnerChallengeReportsScreenState
    extends State<OwnerChallengeReportsScreen> {
  final ApiService _apiService = ApiService();
  bool _isLoading = true;
  int _selectedTab = 0; // 0: الاختبار الأخير, 1: الأرشيف التاريخي
  ChallengeSortType _currentSort = ChallengeSortType.leaderboard;

  Map<String, dynamic>? _currentSession;
  List<dynamic> _allReports = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final session = await _apiService.getCurrentChallengeSession();
      final reports = await _apiService.fetchOwnerAllChallenges();
      if (!mounted) return;
      setState(() {
        _currentSession = session;
        _allReports = reports;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppNotifications.showError(context, 'فشل تحميل التقارير: $e');
    }
  }

  // فرز السجلات بناءً على المعيار المختار
  List<dynamic> _applySort(List<dynamic> list) {
    final sorted = List<dynamic>.from(list);
    sorted.sort((a, b) {
      final scoreA = (a['score'] as num?)?.toDouble() ?? 0.0;
      final scoreB = (b['score'] as num?)?.toDouble() ?? 0.0;
      final accA = (a['accuracy'] as num?)?.toDouble() ?? 0.0;
      final accB = (b['accuracy'] as num?)?.toDouble() ?? 0.0;

      final timeA =
          (a['totalTimeSeconds'] as num?)?.toDouble() ??
          ((a['avgTimePerQuestionSeconds'] as num?)?.toDouble() ?? 9999.0);
      final timeB =
          (b['totalTimeSeconds'] as num?)?.toDouble() ??
          ((b['avgTimePerQuestionSeconds'] as num?)?.toDouble() ?? 9999.0);

      switch (_currentSort) {
        case ChallengeSortType.leaderboard:
          if (scoreB != scoreA) return scoreB.compareTo(scoreA);
          if (accB != accA) return accB.compareTo(accA);
          return timeA.compareTo(timeB);

        case ChallengeSortType.highestScore:
          if (scoreB != scoreA) return scoreB.compareTo(scoreA);
          return timeA.compareTo(timeB);

        case ChallengeSortType.fastestTime:
          if (timeA != timeB) return timeA.compareTo(timeB);
          return scoreB.compareTo(scoreA);

        case ChallengeSortType.longestTime:
          if (timeB != timeA) return timeB.compareTo(timeA);
          return scoreB.compareTo(scoreA);

        case ChallengeSortType.highestAccuracy:
          if (accB != accA) return accB.compareTo(accA);
          return scoreB.compareTo(scoreA);
      }
    });
    return sorted;
  }

  List<dynamic> get _currentSessionReports {
    final curSessId = _currentSession?['sessionId'];
    final raw = _allReports.where((r) {
      final isArchived = r['isArchived'] == true;
      final sessId = r['sessionId'];
      if (isArchived) return false;
      if (curSessId != null && sessId != null) {
        return sessId == curSessId;
      }
      return !isArchived;
    }).toList();
    return _applySort(raw);
  }

  Map<String, List<dynamic>> get _archivedGroupedReports {
    final Map<String, List<dynamic>> grouped = {};
    for (var r in _allReports) {
      final isArchived = r['isArchived'] == true;
      final curSessId = _currentSession?['sessionId'];
      final sessId = r['sessionId'];

      if (isArchived ||
          (curSessId != null && sessId != null && sessId != curSessId)) {
        final sessionTitle =
            (r['sessionName'] ?? r['sessionId'] ?? 'الجولات المؤرشفة السابقة')
                .toString();
        grouped.putIfAbsent(sessionTitle, () => []).add(r);
      }
    }
    grouped.forEach((key, list) {
      grouped[key] = _applySort(list);
    });
    return grouped;
  }

  Future<void> _startNewSessionDialog() async {
    final controller = TextEditingController(
      text: 'الجولة ${DateTime.now().month}/${DateTime.now().day}',
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.add_circle_outline, color: Color(0xFFFF9800)),
            SizedBox(width: 8),
            Text(
              'بدء اختبار جديد',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'سيتم نقل وتثبيت نتائج الجولة الحالية إلى الأرشيف التاريخي، وفتح جولة جديدة للمتسابقين.',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'عنوان الجولة الجديدة',
                labelStyle: const TextStyle(color: Colors.white54),
                filled: true,
                fillColor: const Color(0xFF0F172A),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF9800),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'بدء الجولة الآن',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isLoading = true);
      final ok = await _apiService.startNewChallengeSession(
        controller.text.trim(),
      );
      if (!mounted) return;
      if (ok) {
        AppNotifications.showSuccess(
          context,
          'تمت أرشفة الجولة وبدء الاختبار الجديد بنجاح',
        );
        await _loadData();
      } else {
        setState(() => _isLoading = false);
        AppNotifications.showError(context, 'فشل بدء الجولة الجديدة');
      }
    }
  }

  Future<void> _toggleSessionLock() async {
    setState(() => _isLoading = true);
    final ok = await _apiService.closeChallengeSession();
    if (!mounted) return;
    if (ok) {
      AppNotifications.showSuccess(context, 'تم تحديث حالة الجلسة');
      await _loadData();
    } else {
      setState(() => _isLoading = false);
      AppNotifications.showError(context, 'تعذر تحديث حالة الجلسة');
    }
  }

  Future<void> _deleteSingleRecord(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        title: const Text('تأكيد الحذف', style: TextStyle(color: Colors.white)),
        content: const Text(
          'هل أنت متأكد من حذف هذه النتيجة نهائياً؟',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final ok = await _apiService.deleteTerminologyChallenge(id);
      if (!mounted) return;
      if (ok) {
        AppNotifications.showSuccess(context, 'تم حذف النتيجة');
        await _loadData();
      } else {
        AppNotifications.showError(context, 'فشل حذف النتيجة');
      }
    }
  }

  Future<void> _clearArchiveDialog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        title: const Text(
          'تفريغ الأرشيف كاملاً',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'تحذير: سيتم حذف كافة السجلات القديمة المؤرشفة نهائياً من قاعدة البيانات.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تفريغ نهائي'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isLoading = true);
      final ok = await _apiService.clearArchivedChallenges();
      if (!mounted) return;
      if (ok) {
        AppNotifications.showSuccess(context, 'تم تفريغ الأرشيف بنجاح');
        await _loadData();
      } else {
        setState(() => _isLoading = false);
        AppNotifications.showError(context, 'فشل تفريغ الأرشيف');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOpen = _currentSession?['isOpen'] == true;
    final sessionName = _currentSession?['sessionName'] ?? 'الجولة الحالية';
    final currentList = _currentSessionReports;
    final archivedGroups = _archivedGroupedReports;
    int totalArchived = 0;
    archivedGroups.forEach((_, list) => totalArchived += list.length);

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1E2230),
          title: const Text(
            'إدارة وتقارير التحديات',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh, color: Color(0xFFFF9800)),
              onPressed: _loadData,
            ),
          ],
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFFFF9800)),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // بطاقة التحكم في الجلسة
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E2230),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Icon(
                                isOpen ? Icons.lock_open : Icons.lock,
                                color: isOpen
                                    ? Colors.greenAccent
                                    : Colors.redAccent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      sessionName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    Text(
                                      isOpen
                                          ? 'حالة الاختبار: متاح للمتدربين الآن'
                                          : 'حالة الاختبار: مقفل حالياً',
                                      style: TextStyle(
                                        color: isOpen
                                            ? Colors.greenAccent
                                            : Colors.redAccent,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isOpen
                                      ? Colors.red.withValues(alpha: 0.3)
                                      : Colors.green.withValues(alpha: 0.3),
                                  side: BorderSide(
                                    color: isOpen
                                        ? Colors.redAccent
                                        : Colors.greenAccent,
                                  ),
                                ),
                                icon: Icon(
                                  isOpen ? Icons.lock : Icons.lock_open,
                                  size: 16,
                                  color: Colors.white,
                                ),
                                label: Text(
                                  isOpen ? 'إقفال' : 'فتح',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                                onPressed: _toggleSessionLock,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: Color(0xFFFF9800),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(
                                Icons.playlist_add_check,
                                color: Color(0xFFFF9800),
                              ),
                              label: const Text(
                                'بدء اختبار جديد (أرشفة السابقة)',
                                style: TextStyle(
                                  color: Color(0xFFFF9800),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              onPressed: _startNewSessionDialog,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // أزرار التبويبات المتجاوبة
                    Row(
                      children: [
                        Expanded(
                          child: _buildTabButton(
                            'الاختبار الأخير (${currentList.length})',
                            0,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildTabButton(
                            'الأرشيف التاريخي ($totalArchived)',
                            1,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // شريط خيارات الفرز المتجاوب بالكامل
                    _buildSortingBar(),
                    const SizedBox(height: 14),

                    // عرض المحتوى بحسب التبويب المختار
                    if (_selectedTab == 0)
                      _buildCurrentSessionView(currentList)
                    else
                      _buildArchivedGroupedView(archivedGroups, totalArchived),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildSortingBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1F2C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          const Icon(Icons.tune_rounded, color: Color(0xFFFF9800), size: 18),
          const SizedBox(width: 6),
          const Text(
            'الترتيب:',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<ChallengeSortType>(
                value: _currentSort,
                isExpanded: true,
                dropdownColor: const Color(0xFF1E2230),
                icon: const Icon(
                  Icons.arrow_drop_down,
                  color: Color(0xFFFF9800),
                ),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
                onChanged: (ChallengeSortType? newVal) {
                  if (newVal != null) {
                    setState(() => _currentSort = newVal);
                  }
                },
                items: const [
                  DropdownMenuItem(
                    value: ChallengeSortType.leaderboard,
                    child: Text(
                      '🏆 الصدارة الشاملة',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: ChallengeSortType.highestScore,
                    child: Text(
                      '⭐ النقاط الأعلى',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: ChallengeSortType.fastestTime,
                    child: Text(
                      '⚡ الأسرع (أقل وقت)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: ChallengeSortType.longestTime,
                    child: Text(
                      '⏳ الأطول وقتاً',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: ChallengeSortType.highestAccuracy,
                    child: Text(
                      '🎯 الأعلى دقة (%)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton(String label, int index) {
    final isSelected = _selectedTab == index;
    return InkWell(
      onTap: () => setState(() => _selectedTab = index),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFFFF9800).withValues(alpha: 0.2)
              : const Color(0xFF1E2230),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? const Color(0xFFFF9800) : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isSelected)
              const Icon(Icons.check, size: 14, color: Color(0xFFFF9800)),
            if (isSelected) const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? const Color(0xFFFF9800) : Colors.white70,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentSessionView(List<dynamic> list) {
    if (list.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 60),
        child: Center(
          child: Text(
            'لا توجد مشاركات مسجلة في الاختبار الأخير حتى الآن.',
            style: TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ),
      );
    }
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: list.length,
      itemBuilder: (ctx, i) => _buildCard(list[i], i + 1),
    );
  }

  Widget _buildArchivedGroupedView(
    Map<String, List<dynamic>> groups,
    int totalArchived,
  ) {
    if (groups.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 60),
        child: Center(
          child: Text(
            'الأرشيف فارغ، لم يتم أرشفة أي جولات سابقة.',
            style: TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (totalArchived > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'الجولات المحفوظة',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.withValues(alpha: 0.2),
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                  icon: const Icon(
                    Icons.delete_sweep,
                    size: 16,
                    color: Colors.redAccent,
                  ),
                  label: const Text(
                    'تفريغ الأرشيف',
                    style: TextStyle(color: Colors.redAccent, fontSize: 12),
                  ),
                  onPressed: _clearArchiveDialog,
                ),
              ],
            ),
          ),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: groups.keys.length,
          itemBuilder: (ctx, i) {
            final sessionTitle = groups.keys.elementAt(i);
            final sessionRecords = groups[sessionTitle] ?? [];
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF1E2230),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Theme(
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: i == 0,
                  iconColor: const Color(0xFFFF9800),
                  collapsedIconColor: Colors.white54,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                  collapsedShape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                  title: Row(
                    children: [
                      const Icon(
                        Icons.folder_special,
                        color: Color(0xFFFF9800),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          sessionTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white10,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${sessionRecords.length} مشارك',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                  children: sessionRecords
                      .asMap()
                      .entries
                      .map((e) => _buildCard(e.value, e.key + 1))
                      .toList(),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildCard(dynamic r, int rank) {
    final name = (r['traineeName'] ?? 'متدرب').toString();
    final score = r['score'] ?? 0;
    final accuracy = r['accuracy'] ?? 0;
    final totalTime =
        (r['totalTimeSeconds'] as num?)?.toDouble() ??
        ((r['avgTimePerQuestionSeconds'] as num?)?.toDouble() ?? 0.0);
    final dateStr = (r['createdAt'] ?? r['timestamp'] ?? '').toString();

    Color rankBadgeColor = const Color(0xFF2A2E3D);
    Color rankTextColor = const Color(0xFFFF9800);
    if (rank == 1) {
      rankBadgeColor = const Color(0xFFFFD700).withValues(alpha: 0.2);
      rankTextColor = const Color(0xFFFFD700);
    } else if (rank == 2) {
      rankBadgeColor = const Color(0xFFC0C0C0).withValues(alpha: 0.2);
      rankTextColor = const Color(0xFFE0E0E0);
    } else if (rank == 3) {
      rankBadgeColor = const Color(0xFFCD7F32).withValues(alpha: 0.2);
      rankTextColor = const Color(0xFFCD7F32);
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF161922),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          if (rank > 0)
            Container(
              width: 34,
              height: 34,
              margin: const EdgeInsets.only(left: 8),
              decoration: BoxDecoration(
                color: rankBadgeColor,
                shape: BoxShape.circle,
                border: Border.all(color: rankTextColor.withValues(alpha: 0.5)),
              ),
              child: Center(
                child: Text(
                  '#$rank',
                  style: TextStyle(
                    color: rankTextColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    Text(
                      'النقاط: $score',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '•  الدقة: $accuracy%',
                      style: const TextStyle(
                        color: Colors.greenAccent,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      '•  الوقت: ${totalTime.toStringAsFixed(1)}ث',
                      style: const TextStyle(
                        color: Colors.cyanAccent,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                if (dateStr.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      dateStr.length > 16 ? dateStr.substring(0, 16) : dateStr,
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 10,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.delete_outline,
              color: Colors.redAccent,
              size: 20,
            ),
            onPressed: () => _deleteSingleRecord(r['id']),
          ),
        ],
      ),
    );
  }
}

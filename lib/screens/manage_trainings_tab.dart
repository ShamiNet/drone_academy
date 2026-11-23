import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../utils/admin_access.dart';
import '../widgets/context_actions.dart';
// lib/screens/manage_trainings_tab.dart

import 'package:cached_network_image/cached_network_image.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/screens/edit_training_screen.dart';
import 'package:drone_academy/screens/training_details_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:flutter/material.dart';

class ManageTrainingsTab extends StatefulWidget {
  const ManageTrainingsTab({super.key, this.apiService});
  final ApiService? apiService;

  @override
  State<ManageTrainingsTab> createState() => _ManageTrainingsTabState();
}

class _ManageTrainingsTabState extends State<ManageTrainingsTab> {
  ApiService get _apiService => widget.apiService ?? ApiService();

  List<dynamic> _trainings = [];
  final Set<int> _expandedLevels = <int>{};
  final Set<int> _savingLevels = <int>{};
  String _searchQuery = '';
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadTrainings();
  }

  int _trainingLevel(dynamic training) {
    if (training['level'] is int) return training['level'] as int;
    return int.tryParse(training['level']?.toString() ?? '') ?? 0;
  }

  int _trainingOrder(dynamic training) {
    if (training['order'] is int) return training['order'] as int;
    return int.tryParse(training['order']?.toString() ?? '') ?? 999999;
  }

  Future<void> _loadTrainings({bool forceRefresh = false}) async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final trainings = await _apiService.getTrainings(
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;

      setState(() {
        _trainings = trainings;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _onRefresh() async {
    await _loadTrainings(forceRefresh: true);
  }

  Future<void> _openEditTraining([Map<String, dynamic>? training]) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EditTrainingScreen(training: training)),
    );

    if (!mounted) return;
    await _loadTrainings(forceRefresh: true);
  }

  Future<void> _openTrainingDetails(Map<String, dynamic> training) async {
    final imageUrl = (training['imageUrl'] ?? '').toString();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            TrainingDetailsScreen(training: training, imageUrl: imageUrl),
      ),
    );
  }

  Future<void> _deleteTraining(Map<String, dynamic> training) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E2230),
        title: const Text('حذف التدريب', style: TextStyle(color: Colors.white)),
        content: Text(
          'هل أنت متأكد من رغبتك بحذف "${training['title'] ?? ''}"؟',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final success = await _apiService.deleteTraining(training['id']);
    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تم حذف التدريب بنجاح')));
      await _loadTrainings(forceRefresh: true);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تعذر حذف التدريب، حاول مرة أخرى')),
    );
  }

  Map<int, List<dynamic>> _groupTrainings(List<dynamic> trainings) {
    final grouped = <int, List<dynamic>>{};

    for (final training in trainings) {
      final level = _trainingLevel(training);
      grouped.putIfAbsent(level, () => []).add(training);
    }

    for (final entry in grouped.entries) {
      entry.value.sort((a, b) {
        final orderComparison = _trainingOrder(a).compareTo(_trainingOrder(b));
        if (orderComparison != 0) return orderComparison;
        return (a['title'] ?? '').toString().compareTo(
          (b['title'] ?? '').toString(),
        );
      });
    }

    return grouped;
  }

  Future<void> _reorderLevel(int level, int oldIndex, int newIndex) async {
    if (_savingLevels.contains(level)) return;

    final originalTrainings = _trainings
        .map((training) => Map<String, dynamic>.from(training as Map))
        .toList();

    final levelTrainings =
        originalTrainings
            .where((training) => _trainingLevel(training) == level)
            .toList()
          ..sort((a, b) {
            final orderComparison = _trainingOrder(
              a,
            ).compareTo(_trainingOrder(b));
            if (orderComparison != 0) return orderComparison;
            return (a['title'] ?? '').toString().compareTo(
              (b['title'] ?? '').toString(),
            );
          });

    final movedTraining = levelTrainings.removeAt(oldIndex);
    levelTrainings.insert(newIndex, movedTraining);

    for (var index = 0; index < levelTrainings.length; index++) {
      levelTrainings[index]['order'] = index;
    }

    final updatedById = {
      for (final training in levelTrainings) training['id']: training,
    };

    final nextTrainings = originalTrainings
        .map((training) => updatedById[training['id']] ?? training)
        .toList();

    setState(() {
      _savingLevels.add(level);
      _trainings = nextTrainings;
    });

    final success = await _apiService.updateTrainingOrders(levelTrainings);
    if (!mounted) return;

    if (success) {
      final refreshedTrainings = await _apiService.getTrainings(
        forceRefresh: true,
      );
      if (!mounted) return;

      setState(() {
        _savingLevels.remove(level);
        _trainings = refreshedTrainings;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تحديث ترتيب تدريبات المستوى $level')),
      );
      return;
    }

    setState(() {
      _savingLevels.remove(level);
      _trainings = originalTrainings;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('فشل حفظ الترتيب الجديد، تمت إعادة الوضع السابق'),
      ),
    );
  }

  // 💎 كارد تدريب أفقي متكامل واحترافي
  Widget _buildTrainingCard(
    Map<String, dynamic> training,
    int index, {
    bool canReorder = true,
  }) {
    final String title = (training['title'] ?? '').toString();
    final String? imageUrl = training['imageUrl'];
    final String description = (training['description'] ?? '')
        .toString()
        .trim();
    final orderValue = _trainingOrder(training);
    final String displayOrder = orderValue == 999999
        ? '#-'
        : '#${orderValue + 1}';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF151922),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onSecondaryTapUp: (details) =>
              showContextActions(context, details.globalPosition, [
                (
                  label: 'عرض التدريب',
                  icon: Icons.visibility_outlined,
                  run: () => _openTrainingDetails(training),
                ),
                (
                  label: 'تعديل التدريب',
                  icon: Icons.edit_outlined,
                  run: () => _openEditTraining(training),
                ),
                (
                  label: 'حذف التدريب',
                  icon: Icons.delete_outline,
                  run: () => _deleteTraining(training),
                ),
              ]),
          onTap: () => _openTrainingDetails(training),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                // 1. مقبض السحب لإعادة الترتيب
                if (canReorder)
                  ReorderableDragStartListener(
                    index: index,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      margin: const EdgeInsets.only(left: 6),
                      child: const Icon(
                        Icons.drag_indicator,
                        color: Colors.white30,
                        size: 20,
                      ),
                    ),
                  ),

                // 2. صورة التدريب أو الأيقونة الافتراضية
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 58,
                    height: 58,
                    color: const Color(0xFF111318),
                    child: (imageUrl != null && imageUrl.isNotEmpty)
                        ? CachedNetworkImage(
                            imageUrl: imageUrl,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => const Center(
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFFFF9800),
                                ),
                              ),
                            ),
                            errorWidget: (_, _, _) => const Icon(
                              Icons.flight,
                              color: Colors.white24,
                              size: 26,
                            ),
                          )
                        : const Icon(
                            Icons.flight_takeoff,
                            color: Colors.white24,
                            size: 26,
                          ),
                  ),
                ),
                const SizedBox(width: 12),

                // 3. المحتوى النصي والشارة
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFFF9800,
                              ).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              displayOrder,
                              style: const TextStyle(
                                color: Color(0xFFFF9800),
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                height: 1.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        description.isNotEmpty ? description : 'بدون وصف إضافي',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),

                // 4. أزرار التحكم (تعديل وحذف)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: Colors.blueAccent,
                        size: 19,
                      ),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                      tooltip: 'تعديل',
                      onPressed: () => _openEditTraining(training),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.redAccent,
                        size: 19,
                      ),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.all(4),
                      constraints: const BoxConstraints(),
                      tooltip: 'حذف',
                      onPressed: () => _deleteTraining(training),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    const bgColor = Color(0xFF111318);

    final filteredTrainings = _trainings
        .where(
          (training) => (training['title'] ?? '')
              .toString()
              .toLowerCase()
              .contains(_searchQuery.toLowerCase()),
        )
        .toList();

    final groupedTrainings = _groupTrainings(filteredTrainings);
    final sortedLevels = groupedTrainings.keys.toList()..sort();
    final canReorder = _searchQuery.trim().isEmpty;

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: bgColor,
        body: Column(
          children: [
            if (AdminAccess.isOwner(ApiService.currentUser))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () =>
                      Navigator.pushNamed(context, '/civil_training_planner'),
                  icon: const Icon(Icons.event_note_outlined),
                  label: const Text('تخطيط برنامج تدريبي مدني'),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'ابحث عن تدريب...',
                  hintStyle: const TextStyle(color: Colors.grey, fontSize: 13),
                  prefixIcon: const Icon(
                    Icons.search,
                    color: Colors.grey,
                    size: 20,
                  ),
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(
                            Icons.clear,
                            color: Colors.grey,
                            size: 18,
                          ),
                          onPressed: () => setState(() => _searchQuery = ''),
                        ),
                  filled: true,
                  fillColor: const Color(0xFF1E2230),
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 0,
                    horizontal: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (value) => setState(() => _searchQuery = value),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  canReorder
                      ? 'اسحب من مقبض الترتيب لتغيير تسلسل التدريبات داخل المستوى.'
                      : 'إعادة الترتيب تتوقف مؤقتاً أثناء البحث. امسح البحث لتفعيل السحب والإفلات.',
                  style: TextStyle(
                    color: canReorder ? Colors.white54 : Colors.amber,
                    fontSize: 11,
                  ),
                  textAlign: TextAlign.right,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _onRefresh,
                child: Builder(
                  builder: (context) {
                    if (_isLoading) {
                      return const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFFFF9800),
                        ),
                      );
                    }

                    if (_errorMessage != null) {
                      return Center(
                        child: Text(
                          'خطأ: $_errorMessage',
                          style: const TextStyle(color: Colors.white),
                        ),
                      );
                    }

                    if (_trainings.isEmpty) {
                      return Center(
                        child: Text(
                          l10n.noTrainingsAvailable,
                          style: const TextStyle(color: Colors.grey),
                        ),
                      );
                    }

                    if (filteredTrainings.isEmpty) {
                      return const Center(
                        child: Text(
                          'لا توجد نتائج مطابقة للبحث.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: sortedLevels.length,
                      itemBuilder: (context, index) {
                        final level = sortedLevels[index];
                        final trainingsInLevel = groupedTrainings[level]!;
                        final isSavingLevel = _savingLevels.contains(level);

                        return Card(
                          color: const Color(0xFF1E2230),
                          margin: const EdgeInsets.only(bottom: 12),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.05),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Theme(
                            data: Theme.of(
                              context,
                            ).copyWith(dividerColor: Colors.transparent),
                            child: ExpansionTile(
                              initiallyExpanded: _expandedLevels.contains(
                                level,
                              ),
                              onExpansionChanged: (expanded) {
                                setState(() {
                                  if (expanded) {
                                    _expandedLevels.add(level);
                                  } else {
                                    _expandedLevels.remove(level);
                                  }
                                });
                              },
                              collapsedIconColor: Colors.grey,
                              iconColor: const Color(0xFFFF9800),
                              leading: CircleAvatar(
                                radius: 18,
                                backgroundColor: const Color(0xFF3F51B5),
                                child: Text(
                                  '$level',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              title: Text(
                                'المستوى $level',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              subtitle: Text(
                                '${trainingsInLevel.length} تدريب متاح',
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 11,
                                ),
                              ),
                              children: [
                                if (isSavingLevel)
                                  const LinearProgressIndicator(
                                    minHeight: 2,
                                    color: Color(0xFFFF9800),
                                  ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    10,
                                    4,
                                    10,
                                    10,
                                  ),
                                  child: canReorder
                                      ? ReorderableListView.builder(
                                          shrinkWrap: true,
                                          buildDefaultDragHandles: false,
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          itemCount: trainingsInLevel.length,
                                          onReorderItem: (oldIndex, newIndex) =>
                                              _reorderLevel(
                                                level,
                                                oldIndex,
                                                newIndex,
                                              ),
                                          itemBuilder: (context, itemIndex) {
                                            final training =
                                                trainingsInLevel[itemIndex]
                                                    as Map<String, dynamic>;
                                            return Container(
                                              key: ValueKey(training['id']),
                                              child: _buildTrainingCard(
                                                training,
                                                itemIndex,
                                                canReorder: true,
                                              ),
                                            );
                                          },
                                        )
                                      : Column(
                                          children: trainingsInLevel
                                              .asMap()
                                              .entries
                                              .map(
                                                (entry) => _buildTrainingCard(
                                                  entry.value
                                                      as Map<String, dynamic>,
                                                  entry.key,
                                                  canReorder: false,
                                                ),
                                              )
                                              .toList(),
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
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => _openEditTraining(),
          backgroundColor: const Color(0xFFFF9800),
          child: const Icon(Icons.add, color: Colors.black, size: 28),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      ),
    );
  }
}

import 'package:drone_academy/models/organization_tree.dart';
import 'package:drone_academy/models/personnel_report_entry.dart';
import 'personnel_table_extractor.dart';
import 'personnel_table_models.dart';

class PersonnelTableFilterState {
  String searchQuery = '';
  PersonnelStatusFilter statusFilter = PersonnelStatusFilter.all;
  Set<String> selectedAlwiya = {};
  Set<String> selectedSaraya = {};
  Set<String> selectedUnits = {};
  Set<String> selectedGroups = {};
  Set<String> selectedSpecs = {};
  Set<String> selectedAttributes = {};
  Set<String> selectedJobs = {};
  Set<String> selectedLevels = {};
  Set<String> selectedRoles = {};
  Set<String> selectedLeaderIds = {};

  int get activeCount {
    int count = 0;
    if (searchQuery.trim().isNotEmpty) count++;
    if (statusFilter != PersonnelStatusFilter.all) count++;
    if (selectedAlwiya.isNotEmpty) count++;
    if (selectedSaraya.isNotEmpty) count++;
    if (selectedUnits.isNotEmpty) count++;
    if (selectedGroups.isNotEmpty) count++;
    if (selectedSpecs.isNotEmpty) count++;
    if (selectedAttributes.isNotEmpty) count++;
    if (selectedJobs.isNotEmpty) count++;
    if (selectedLevels.isNotEmpty) count++;
    if (selectedRoles.isNotEmpty) count++;
    if (selectedLeaderIds.isNotEmpty) count++;
    return count;
  }

  void clearAll() {
    searchQuery = '';
    statusFilter = PersonnelStatusFilter.all;
    selectedAlwiya.clear();
    selectedSaraya.clear();
    selectedUnits.clear();
    selectedGroups.clear();
    selectedSpecs.clear();
    selectedAttributes.clear();
    selectedJobs.clear();
    selectedLevels.clear();
    selectedRoles.clear();
    selectedLeaderIds.clear();
  }
}

class PersonnelTableFilterEngine {
  static Map<String, int> buildOptionCounts(
    List<UserMap> users,
    String? Function(UserMap u, PersonnelReportEntry entry) extractor, {
    int Function(String a, String b)? customComparator,
  }) {
    final counts = <String, int>{};
    for (final u in users) {
      final entry = PersonnelReportEntry(u);
      final key = extractor(u, entry);
      if (key == null) continue;
      final cleanKey = PersonnelTableExtractor.normalizeFilterText(key);
      counts[cleanKey] = (counts[cleanKey] ?? 0) + 1;
    }
    final sortedKeys = counts.keys.toList()
      ..sort((a, b) {
        if (customComparator != null) {
          final cmp = customComparator(a, b);
          if (cmp != 0) return cmp;
        }
        if (a == 'غير محدد') return 1;
        if (b == 'غير محدد') return -1;
        return (counts[b] ?? 0).compareTo(counts[a] ?? 0);
      });
    return {for (final k in sortedKeys) k: counts[k]!};
  }

  static Set<String> collectSubtreeUserIds(
    OrganizationTree? tree,
    Set<String> leaderIds,
  ) {
    if (tree == null || leaderIds.isEmpty) return {};
    final ids = <String>{};
    void dfs(String id) {
      if (!ids.add(id)) return;
      for (final child in (tree.children[id] ?? const <String>[])) {
        dfs(child);
      }
    }

    for (final rootId in leaderIds) {
      dfs(rootId);
    }
    return ids;
  }

  static List<UserMap> applyFilters({
    required List<UserMap> sortedUsers,
    required PersonnelTableFilterState state,
    OrganizationTree? tree,
  }) {
    final allowedIds = collectSubtreeUserIds(tree, state.selectedLeaderIds);

    return sortedUsers.where((u) {
      final uid = (u['id'] ?? u['uid']).toString();
      if (allowedIds.isNotEmpty && !allowedIds.contains(uid)) return false;

      final entry = PersonnelReportEntry(u);
      final brigade = PersonnelTableExtractor.extractBrigadeLabel(u, entry);
      final sariya = PersonnelTableExtractor.extractSariyaLabel(u, entry);

      if (state.selectedAlwiya.isNotEmpty &&
          (brigade == null || !state.selectedAlwiya.contains(brigade))) {
        return false;
      }
      if (state.selectedSaraya.isNotEmpty &&
          (sariya == null || !state.selectedSaraya.contains(sariya))) {
        return false;
      }
      if (state.selectedUnits.isNotEmpty &&
          !state.selectedUnits.contains(entry.unit)) {
        return false;
      }
      if (state.selectedGroups.isNotEmpty &&
          !state.selectedGroups.contains(
            PersonnelTableExtractor.normalizeFilterText(u['groupName']),
          )) {
        return false;
      }
      if (state.selectedSpecs.isNotEmpty &&
          !state.selectedSpecs.contains(
            PersonnelTableExtractor.normalizeFilterText(u['specialization']),
          )) {
        return false;
      }
      if (state.selectedAttributes.isNotEmpty &&
          !state.selectedAttributes.contains(
            PersonnelTableExtractor.normalizeFilterText(u['attribute']),
          )) {
        return false;
      }
      if (state.selectedJobs.isNotEmpty &&
          !state.selectedJobs.contains(
            PersonnelTableExtractor.normalizeFilterText(u['job']),
          )) {
        return false;
      }
      if (state.selectedLevels.isNotEmpty &&
          !state.selectedLevels.contains(entry.level)) {
        return false;
      }
      if (state.selectedRoles.isNotEmpty &&
          !state.selectedRoles.contains(entry.role)) {
        return false;
      }

      final milNum = (u['militaryNumber'] ?? '').toString().trim();
      switch (state.statusFilter) {
        case PersonnelStatusFilter.alwiyaOnly:
          if (brigade == null || brigade == 'المركزية') return false;
          break;
        case PersonnelStatusFilter.sarayaOnly:
          if (sariya == null) return false;
          break;
        case PersonnelStatusFilter.complete:
          if (entry.missingFields.isNotEmpty) return false;
          break;
        case PersonnelStatusFilter.incomplete:
          if (entry.missingFields.isEmpty) return false;
          break;
        case PersonnelStatusFilter.hasMilitaryId:
          if (milNum.isEmpty) return false;
          break;
        case PersonnelStatusFilter.noMilitaryId:
          if (milNum.isNotEmpty) return false;
          break;
        case PersonnelStatusFilter.all:
          break;
      }

      if (state.searchQuery.trim().isEmpty) return true;
      final q = state.searchQuery.trim().toLowerCase();
      final haystack = [
        entry.name,
        entry.unit,
        u['militaryNumber'] ?? '',
        u['nickname'] ?? '',
        u['specialization'] ?? '',
        u['attribute'] ?? '',
        u['job'] ?? '',
        u['groupName'] ?? '',
        u['phoneSyria'] ?? '',
        u['whatsapp'] ?? '',
      ].join(' ').toLowerCase();
      return haystack.contains(q);
    }).toList();
  }

  static String buildActiveFilterSummary(
    PersonnelTableFilterState state,
    OrganizationTree? tree,
  ) {
    final parts = <String>[];
    if (state.selectedLeaderIds.isNotEmpty && tree != null) {
      final names = state.selectedLeaderIds
          .map((id) => tree.entries[id]?.label ?? id)
          .join('، ');
      parts.add('الفرع ($names)');
    }
    if (state.selectedAlwiya.isNotEmpty) {
      parts.add('الألوية والمركزية (${state.selectedAlwiya.join('، ')})');
    }
    if (state.selectedSaraya.isNotEmpty) {
      parts.add('السرايا (${state.selectedSaraya.join('، ')})');
    }
    if (state.selectedUnits.isNotEmpty) {
      parts.add('الوحدة (${state.selectedUnits.join('، ')})');
    }
    if (state.selectedGroups.isNotEmpty) {
      parts.add('المجموعة (${state.selectedGroups.join('، ')})');
    }
    if (state.selectedSpecs.isNotEmpty) {
      parts.add('الاختصاص (${state.selectedSpecs.join('، ')})');
    }
    if (state.selectedAttributes.isNotEmpty) {
      parts.add('الصفة (${state.selectedAttributes.join('، ')})');
    }
    if (state.selectedJobs.isNotEmpty) {
      parts.add('العمل (${state.selectedJobs.join('، ')})');
    }
    if (state.selectedLevels.isNotEmpty) {
      parts.add('المستوى (${state.selectedLevels.join('، ')})');
    }
    if (state.selectedRoles.isNotEmpty) {
      parts.add('الدور (${state.selectedRoles.join('، ')})');
    }
    if (state.statusFilter != PersonnelStatusFilter.all) {
      parts.add('الحالة (${state.statusFilter.label})');
    }
    if (state.searchQuery.trim().isNotEmpty) {
      parts.add('بحث "${state.searchQuery.trim()}"');
    }
    return parts.join(' • ');
  }
}
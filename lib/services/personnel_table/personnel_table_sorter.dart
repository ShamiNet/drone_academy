import 'package:drone_academy/models/organization_tree.dart';
import 'package:drone_academy/models/personnel_report_entry.dart';
import 'personnel_table_extractor.dart';
import 'personnel_table_models.dart';

class PersonnelTableSorter {
  static int brigadeRank(String? brigade, {bool centralFirst = true}) {
    if (brigade == null) return 99;
    if (brigade == 'المركزية') return centralFirst ? 0 : 7;
    return switch (brigade) {
      'اللواء الأول' => 1,
      'اللواء الثاني' => 2,
      'اللواء الثالث' => 3,
      'اللواء الرابع' => 4,
      'المدفعية' => 5,
      'ألوية / غير محدد' => 6,
      _ => 10,
    };
  }

  static int sariyaRank(String? sariya) {
    if (sariya == null) return 99;
    return switch (sariya) {
      'السرية الأولى' => 1,
      'السرية الثانية' => 2,
      'السرية الثالثة' => 3,
      'السرية الرابعة' => 4,
      'إداري' => 5,
      'المركزية (عام)' => 8,
      _ => sariya.contains('سرية') ? 6 : 7,
    };
  }

  static int compareMilitaryNumber(UserMap a, UserMap b) {
    final sA = (a['militaryNumber'] ?? '').toString().trim();
    final sB = (b['militaryNumber'] ?? '').toString().trim();
    if (sA.isEmpty && sB.isEmpty) return 0;
    if (sA.isEmpty) return 1;
    if (sB.isEmpty) return -1;
    final digitsA = int.tryParse(sA.replaceAll(RegExp(r'[^0-9]'), ''));
    final digitsB = int.tryParse(sB.replaceAll(RegExp(r'[^0-9]'), ''));
    if (digitsA != null && digitsB != null && digitsA != digitsB) {
      return digitsA.compareTo(digitsB);
    }
    return sA.compareTo(sB);
  }

  static List<UserMap> sortUsers({
    required List<UserMap> users,
    required PersonnelSortOption sortOption,
    OrganizationTree? tree,
    String? branchRootId,
  }) {
    if (sortOption == PersonnelSortOption.hierarchy && tree != null) {
      return _sortByHierarchy(users, tree, branchRootId);
    }

    final copy = List<UserMap>.from(users);
    copy.sort((a, b) => _compareUsers(a, b, sortOption));
    return copy;
  }

  static List<UserMap> _sortByHierarchy(
    List<UserMap> users,
    OrganizationTree tree,
    String? branchRootId,
  ) {
    final userMap = <String, UserMap>{
      for (final u in users) (u['id'] ?? u['uid']).toString(): u,
    };
    final ordered = <UserMap>[];
    final visited = <String>{};

    void dfs(String id) {
      if (!visited.add(id)) return;
      final user = userMap[id];
      if (user != null) ordered.add(user);
      for (final childId in (tree.children[id] ?? const <String>[])) {
        dfs(childId);
      }
    }

    if (branchRootId != null && userMap.containsKey(branchRootId)) {
      dfs(branchRootId);
    } else {
      final allChildren = <String>{
        for (final list in tree.children.values) ...list,
      };
      final rootIds = tree.entries.keys
          .where((id) => !allChildren.contains(id))
          .toList();
      for (final rootId in rootIds) {
        dfs(rootId);
      }
    }

    for (final u in users) {
      final id = (u['id'] ?? u['uid']).toString();
      if (!visited.contains(id)) ordered.add(u);
    }
    return ordered;
  }

  static int _compareUsers(
    UserMap a,
    UserMap b,
    PersonnelSortOption sortOption,
  ) {
    final entryA = PersonnelReportEntry(a);
    final entryB = PersonnelReportEntry(b);

    switch (sortOption) {
      case PersonnelSortOption.levelDesc:
        final lvlCmp =
            (entryB.levelNumber ?? -1).compareTo(entryA.levelNumber ?? -1);
        return lvlCmp != 0 ? lvlCmp : _unitThenName(entryA, entryB);

      case PersonnelSortOption.levelAsc:
        final lvlCmp =
            (entryA.levelNumber ?? 999).compareTo(entryB.levelNumber ?? 999);
        return lvlCmp != 0 ? lvlCmp : _unitThenName(entryA, entryB);

      case PersonnelSortOption.saraya:
        final sarA = PersonnelTableExtractor.extractSariyaLabel(a, entryA);
        final sarB = PersonnelTableExtractor.extractSariyaLabel(b, entryB);
        final rCmp = sariyaRank(sarA).compareTo(sariyaRank(sarB));
        if (rCmp != 0) return rCmp;
        final lCmp = (sarA ?? 'ي').compareTo(sarB ?? 'ي');
        return lCmp != 0 ? lCmp : entryA.name.compareTo(entryB.name);

      case PersonnelSortOption.centralAndAlwiya:
      case PersonnelSortOption.alwiyaAndCentral:
        final centralFirst =
            sortOption == PersonnelSortOption.centralAndAlwiya;
        final brigA = PersonnelTableExtractor.extractBrigadeLabel(a, entryA);
        final brigB = PersonnelTableExtractor.extractBrigadeLabel(b, entryB);
        final rCmp = brigadeRank(brigA, centralFirst: centralFirst)
            .compareTo(brigadeRank(brigB, centralFirst: centralFirst));
        if (rCmp != 0) return rCmp;
        if (brigA == 'المركزية' && brigB == 'المركزية') {
          final sarA = PersonnelTableExtractor.extractSariyaLabel(a, entryA);
          final sarB = PersonnelTableExtractor.extractSariyaLabel(b, entryB);
          final sCmp = sariyaRank(sarA).compareTo(sariyaRank(sarB));
          if (sCmp != 0) return sCmp;
        }
        final lCmp = (brigA ?? entryA.unit).compareTo(brigB ?? entryB.unit);
        return lCmp != 0 ? lCmp : entryA.name.compareTo(entryB.name);

      case PersonnelSortOption.oldestFirst:
        return _compareByDate(a, b, entryA, entryB, ascending: true);

      case PersonnelSortOption.newestFirst:
        return _compareByDate(a, b, entryA, entryB, ascending: false);

      case PersonnelSortOption.hierarchy:
      case PersonnelSortOption.unitAndName:
        return _unitThenName(entryA, entryB);
    }
  }

  static int _unitThenName(
    PersonnelReportEntry a,
    PersonnelReportEntry b,
  ) {
    final unitCmp = a.unit.compareTo(b.unit);
    return unitCmp != 0 ? unitCmp : a.name.compareTo(b.name);
  }

  static int _compareByDate(
    UserMap a,
    UserMap b,
    PersonnelReportEntry entryA,
    PersonnelReportEntry entryB, {
    required bool ascending,
  }) {
    final dateA = PersonnelTableExtractor.parseCreatedAt(a);
    final dateB = PersonnelTableExtractor.parseCreatedAt(b);
    if (dateA != null && dateB != null) {
      final cmp = ascending ? dateA.compareTo(dateB) : dateB.compareTo(dateA);
      if (cmp != 0) return cmp;
    } else if (dateA != null) {
      return -1;
    } else if (dateB != null) {
      return 1;
    }
    final milCmp = ascending
        ? compareMilitaryNumber(a, b)
        : compareMilitaryNumber(b, a);
    return milCmp != 0 ? milCmp : entryA.name.compareTo(entryB.name);
  }
}
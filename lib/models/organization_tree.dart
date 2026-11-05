String organizationSearchKey(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class OrganizationIssue {
  const OrganizationIssue(this.id, this.message);
  final String id;
  final String message;
}

class OrganizationEntry {
  OrganizationEntry(this.id, this.data, {required this.people});
  final String id;
  final Map<String, dynamic> data;
  final bool people;
  String get name =>
      (data[people ? 'displayName' : 'name'] ?? '').toString().trim();
  String get label => name.isEmpty ? 'بلا اسم مسجّل' : name;
  String get parentId => (data['parentId'] ?? '').toString().trim();
  bool get blocked => people && data['isBlocked'] == true;
  bool get owner =>
      people &&
      (data['role'] == 'owner' ||
          data['email']?.toString().toLowerCase() == 'kloklop8@gmail.com');
  String get subtitle => people
      ? roleLabel(data['role']?.toString() ?? '')
      : (data['role'] ?? '').toString();
  static String roleLabel(String role) =>
      const {
        'owner': 'المالك',
        'admin': 'مدير',
        'trainer': 'مدرب',
        'trainee': 'متدرب',
      }[role] ??
      role;
  bool matches(String query) => organizationSearchKey(
    '$label ${data['email'] ?? ''} ${data['nickname'] ?? ''} $subtitle ${data['notes'] ?? ''}',
  ).contains(organizationSearchKey(query));
}

class OrganizationRow {
  const OrganizationRow(this.entry, this.depth);
  final OrganizationEntry entry;
  final int depth;
}

/// A read-only forest. Invalid links are detached for display, never persisted.
class OrganizationTree {
  OrganizationTree(
    Iterable<Map<String, dynamic>> records, {
    required this.people,
  }) {
    for (final data in records) {
      final id = (data['id'] ?? data['uid'] ?? '').toString().trim();
      if (id.isEmpty) {
        issues.add(const OrganizationIssue('', 'سجل بلا معرّف'));
        continue;
      }
      if (entries.containsKey(id)) {
        issues.add(OrganizationIssue(id, 'معرّف مكرر'));
        continue;
      }
      entries[id] = OrganizationEntry(
        id,
        Map.unmodifiable(data),
        people: people,
      );
    }
    for (final entry in entries.values) {
      if (entry.name.isEmpty) {
        issues.add(OrganizationIssue(entry.id, 'اسم غير مكتمل'));
      }
      final parent = entry.parentId;
      if (parent == entry.id) {
        issues.add(OrganizationIssue(entry.id, 'تبعية للنفس'));
        parents[entry.id] = '';
      } else if (parent.isNotEmpty && !entries.containsKey(parent)) {
        issues.add(
          OrganizationIssue(entry.id, 'المسؤول أو الوحدة الأعلى غير موجود'),
        );
        parents[entry.id] = '';
      } else {
        parents[entry.id] = parent;
      }
    }
    if (people) {
      for (final entry in entries.values) {
        if (entries[entry.parentId]?.blocked == true) {
          issues.add(OrganizationIssue(entry.id, 'المسؤول المباشر محظور'));
        }
        if (entry.owner && entry.parentId.isNotEmpty) {
          issues.add(
            OrganizationIssue(
              entry.id,
              'حساب مالك بتبعية مسجّلة؛ راجع المستوى الرئيسي',
            ),
          );
        }
      }
    }
    final done = <String>{};
    for (final start in entries.keys) {
      final path = <String>[];
      final positions = <String, int>{};
      var current = start;
      while (current.isNotEmpty && !done.contains(current)) {
        if (positions.containsKey(current)) {
          for (final id in path.sublist(positions[current]!)) {
            issues.add(OrganizationIssue(id, 'علاقة دائرية تحتاج مراجعة'));
          }
          parents[current] = '';
          break;
        }
        positions[current] = path.length;
        path.add(current);
        current = parents[current] ?? '';
      }
      done.addAll(path);
    }
    for (final id in entries.keys) {
      children.putIfAbsent(parents[id] ?? '', () => []).add(id);
    }
    for (final ids in children.values) {
      ids.sort((a, b) => entries[a]!.label.compareTo(entries[b]!.label));
    }
    final order = rows(expanded: entries.keys.toSet());
    for (final row in order.reversed) {
      subtreeSizes[row.entry.id] =
          1 +
          (children[row.entry.id] ?? []).fold(
            0,
            (sum, id) => sum + (subtreeSizes[id] ?? 1),
          );
    }
  }
  final bool people;
  final entries = <String, OrganizationEntry>{};
  final parents = <String, String>{};
  final children = <String, List<String>>{};
  final subtreeSizes = <String, int>{};
  final issues = <OrganizationIssue>[];
  List<String> get roots => children[''] ?? [];
  List<String> ancestors(String id) {
    final result = <String>[];
    final seen = <String>{};
    var next = parents[id] ?? '';
    while (next.isNotEmpty && seen.add(next)) {
      result.add(next);
      next = parents[next] ?? '';
    }
    return result.reversed.toList();
  }

  Set<String> descendants(String id) {
    final result = <String>{};
    final pending = [...?children[id]];
    while (pending.isNotEmpty) {
      final next = pending.removeLast();
      if (result.add(next)) pending.addAll(children[next] ?? []);
    }
    return result;
  }

  bool canMove(String id, String parent) =>
      entries.containsKey(id) &&
      (parent.isEmpty ||
          (entries.containsKey(parent) &&
              parent != id &&
              !descendants(id).contains(parent) &&
              !entries[parent]!.blocked)) &&
      !(people && entries[id]!.owner && parent.isNotEmpty);
  List<OrganizationRow> rows({
    required Set<String> expanded,
    String query = '',
    String? focus,
    bool unassignedOnly = false,
  }) {
    Set<String>? keep;
    if (query.trim().isNotEmpty || unassignedOnly) {
      keep = {};
      for (final entry in entries.values) {
        if (entry.matches(query) &&
            (!unassignedOnly || entry.parentId.isEmpty && !entry.owner)) {
          keep.add(entry.id);
          keep.addAll(ancestors(entry.id));
        }
      }
    }
    final start = focus != null && entries.containsKey(focus) ? [focus] : roots;
    final stack = <(String, int)>[for (final id in start.reversed) (id, 0)];
    final result = <OrganizationRow>[];
    final seen = <String>{};
    while (stack.isNotEmpty) {
      final (id, depth) = stack.removeLast();
      if (!seen.add(id) || keep != null && !keep.contains(id)) continue;
      result.add(OrganizationRow(entries[id]!, depth));
      if (expanded.contains(id) || keep != null) {
        for (final child in (children[id] ?? []).reversed) {
          stack.add((child, depth + 1));
        }
      }
    }
    return result;
  }
}

class OrganizationSnapshot {
  OrganizationSnapshot({
    required List<Map<String, dynamic>> units,
    required List<Map<String, dynamic>> people,
  }) : units = OrganizationTree(units, people: false),
       people = OrganizationTree(people, people: true),
       loadedAt = DateTime.now();
  final OrganizationTree units, people;
  final DateTime loadedAt;
}

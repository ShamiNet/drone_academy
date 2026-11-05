import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:drone_academy/models/organization_tree.dart';
import 'package:drone_academy/utils/organization_capture.dart';

void main() {
  test(
    'forest preserves all records and exposes malformed relationships without altering source',
    () {
      final records = <Map<String, dynamic>>[
        {'id': 'root', 'name': 'Root'},
        {'id': 'child', 'name': 'Child', 'parentId': 'root'},
        {'id': 'orphan', 'name': 'Orphan', 'parentId': 'missing'},
        {'id': 'self', 'name': 'Self', 'parentId': 'self'},
        {'id': 'x', 'name': 'X', 'parentId': 'y'},
        {'id': 'y', 'name': 'Y', 'parentId': 'x'},
      ];
      final tree = OrganizationTree(records, people: false);
      expect(
        tree
            .rows(expanded: tree.entries.keys.toSet())
            .map((r) => r.entry.id)
            .toSet(),
        records.map((r) => r['id']).toSet(),
      );
      expect(tree.issues.length, 4);
      expect(records[2]['parentId'], 'missing');
      expect(records[4]['parentId'], 'y');
      expect(tree.subtreeSizes['root'], 2);
      expect(tree.canMove('root', 'child'), false);
    },
  );
  test(
    'search is Arabic tolerant, retains ancestor context and opens only matching paths',
    () {
      final tree = OrganizationTree([
        {'id': 'a', 'name': 'Root'},
        {'id': 'b', 'name': 'إِدارة التَّدريب', 'parentId': 'a'},
        {'id': 'c', 'name': 'Other', 'parentId': 'a'},
      ], people: false);
      final rows = tree.rows(expanded: {}, query: 'اداره');
      expect(rows.map((r) => r.entry.id), ['a', 'b']);
      expect(tree.rows(expanded: {}, focus: 'b').single.entry.id, 'b');
    },
  );
  test(
    'deep hierarchies are traversed iteratively and counts remain correct',
    () {
      final tree = OrganizationTree([
        for (var i = 0; i < 4000; i++)
          {'id': '$i', 'name': 'Unit $i', 'parentId': i == 0 ? '' : '${i - 1}'},
      ], people: false);
      expect(tree.rows(expanded: tree.entries.keys.toSet()).length, 4000);
      expect(tree.subtreeSizes['0'], 4000);
      expect(tree.descendants('0').length, 3999);
      expect(tree.ancestors('3999').length, 3999);
    },
  );
  test(
    'owners cannot be moved below accounts and blocked supervisors are excluded',
    () {
      final tree = OrganizationTree([
        {'id': 'root', 'role': 'owner', 'displayName': 'Owner'},
        {'id': 'a', 'displayName': 'A'},
        {'id': 'b', 'displayName': 'B', 'isBlocked': true},
      ], people: true);
      expect(tree.canMove('root', 'a'), false);
      expect(tree.canMove('a', 'b'), false);
      expect(
        tree.rows(expanded: {}, unassignedOnly: true).map((r) => r.entry.id),
        containsAll(['a', 'b']),
      );
      expect(
        tree
            .rows(expanded: {}, unassignedOnly: true)
            .any((r) => r.entry.id == 'root'),
        false,
      );
    },
  );
  test(
    'image export bounds pixel budget and maximum dimensions for wide charts',
    () {
      for (final size in [
        const Size(800, 600),
        const Size(30000, 10000),
        const Size(1000000, 10),
      ]) {
        final ratio = organizationCaptureRatio(size);
        expect(
          size.width * size.height * ratio * ratio,
          lessThanOrEqualTo(12000001),
        );
        expect(size.width * ratio, lessThanOrEqualTo(16001));
        expect(ratio, lessThanOrEqualTo(2));
      }
    },
  );
}

import 'package:flutter_test/flutter_test.dart';
import 'package:graphview/GraphView.dart';
import 'package:drone_academy/models/organization_tree.dart';
import 'package:drone_academy/utils/organization_graph.dart';

void main() {
  test(
    'disconnected roots are connected for layout without adding real relationships',
    () {
      final records = <Map<String, dynamic>>[
        {'id': 'a', 'name': 'A'},
        {'id': 'b', 'name': 'B', 'parentId': 'a'},
        {'id': 'c', 'name': 'C'},
      ];
      final tree = OrganizationTree(records, people: false);
      final graph = Graph();
      final nodes = {for (final id in tree.entries.keys) id: Node.Id(id)};
      for (final node in nodes.values) {
        graph.addNode(node);
      }
      graph.addEdge(nodes['a']!, nodes['b']!);
      final anchor = connectOrganizationRoots(graph, nodes, tree.roots);
      expect(anchor, isNotNull);
      expect(graph.nodes.length, 4);
      expect(graph.edges.length, 3);
      expect(tree.entries.length, 3);
      expect(records.last.containsKey('parentId'), false);
      expect(nodes.length, 3);
    },
  );
  test('single-root layout does not introduce a redundant anchor', () {
    final graph = Graph();
    final node = Node.Id('root');
    graph.addNode(node);
    expect(connectOrganizationRoots(graph, {'root': node}, ['root']), isNull);
    expect(graph.nodes.length, 1);
    expect(graph.edges, isEmpty);
  });
}

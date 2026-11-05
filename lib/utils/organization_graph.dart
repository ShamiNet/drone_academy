import 'package:graphview/GraphView.dart';

/// Invisible layout anchor connects a forest for the graph algorithm only.
/// It is never included in organizational records or persisted relationships.
Node? connectOrganizationRoots(
  Graph graph,
  Map<String, Node> nodes,
  Iterable<String> rootIds,
) {
  final roots = rootIds.map((id) => nodes[id]).whereType<Node>().toList();
  if (roots.length < 2) return null;
  final anchor = Node.Id(Object());
  graph.addNode(anchor);
  for (final root in roots) {
    graph.addEdge(anchor, root);
  }
  return anchor;
}

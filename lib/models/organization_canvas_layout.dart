import 'dart:math' as math;
import 'dart:ui';
import 'organization_tree.dart';

class OrganizationCanvasLayout {
  OrganizationCanvasLayout(
    OrganizationTree tree, {
    Set<String> collapsed = const {},
    String? focus,
    bool horizontal = false,
    bool radial = false,
    bool indented = false,
    Map<String, Offset> offsets = const {},
    double cardWidth = 248,
    double cardHeight = 208,
  }) {
    cardSize = Size(cardWidth, cardHeight);
    final visible = tree.rows(
      expanded: tree.entries.keys
          .where((id) => !collapsed.contains(id))
          .toSet(),
      focus: focus,
    );
    final ids = visible.map((r) => r.entry.id).toSet();

    // الوضع الجديد: تدرج شجري متسلسل واضح (مطابق للتسلسل النصي)
    if (indented) {
      const margin = 48.0;
      const stepX = 110.0; // مقدار الإزاحة الأفقية لكل مستوى تبعية
      const gapY = 24.0; // المسافة الرأسية بين البطاقات

      final roots =
          visible
              .where((r) => !ids.contains(tree.parents[r.entry.id]))
              .map((r) => r.entry.id)
              .toList()
            ..sort((a, b) {
              final subCompare = (tree.subtreeSizes[b] ?? 1).compareTo(
                tree.subtreeSizes[a] ?? 1,
              );
              return subCompare != 0
                  ? subCompare
                  : tree.entries[a]!.label.compareTo(tree.entries[b]!.label);
            });

      double currentY = margin;
      double maxX = 400.0;

      void placeNode(String id, int depth) {
        if (!ids.contains(id)) return;
        final base = Offset(margin + depth * stepX, currentY);
        final offset = offsets[id] ?? Offset.zero;
        final pos = Offset(
          (base.dx + offset.dx).clamp(24, 30000).toDouble(),
          (base.dy + offset.dy).clamp(24, 30000).toDouble(),
        );
        positions[id] = pos;
        maxX = math.max(maxX, pos.dx + cardWidth + margin);
        currentY += cardHeight + gapY;

        final children = (tree.children[id] ?? <String>[])
            .where(ids.contains)
            .toList();
        for (final child in children) {
          placeNode(child, depth + 1);
        }
      }

      for (final root in roots) {
        placeNode(root, 0);
        currentY += 32.0; // فاصل إضافي بين كل جذر وآخر
      }

      size = Size(
        maxX,
        math.max(300.0, currentY + margin),
      );
      return;
    }

    final cross = horizontal ? cardHeight : cardWidth,
        depth = horizontal ? cardWidth : cardHeight;
    const gap = 36.0, levelGap = 88.0, margin = 48.0;
    final spans = <String, double>{}, levels = <String, int>{};
    for (final row in visible.reversed) {
      final children = (tree.children[row.entry.id] ?? [])
          .where(ids.contains)
          .toList();
      spans[row.entry.id] = math.max(
        cross,
        children.fold<double>(0, (sum, id) => sum + spans[id]!) +
            math.max(0, children.length - 1) * gap,
      );
      levels[row.entry.id] = children.isEmpty
          ? 0
          : 1 + children.map((id) => levels[id]!).reduce(math.max);
    }
    final roots =
        visible
            .where((r) => !ids.contains(tree.parents[r.entry.id]))
            .map((r) => r.entry.id)
            .toList()
          ..sort((a, b) {
            final width =
                (horizontal
                        ? (levels[b]! * (depth + levelGap) + depth)
                        : spans[b]!)
                    .compareTo(
                      horizontal
                          ? (levels[a]! * (depth + levelGap) + depth)
                          : spans[a]!,
                    );
            return width != 0
                ? width
                : tree.entries[a]!.label.compareTo(tree.entries[b]!.label);
          });
    if (radial) {
      final clusters = [];
      final extents = <double>[];
      final diagonal = math.sqrt(
        cardWidth * cardWidth + cardHeight * cardHeight,
      );
      for (final root in roots) {
        final rings = <List<String>>[
          [root],
        ];
        while (true) {
          final next = [
            for (final id in rings.last)
              ...?(tree.children[id]?.where(ids.contains)),
          ];
          if (next.isEmpty) break;
          rings.add(next);
        }
        final points = <String, Offset>{root: Offset.zero};
        double radius = 0;
        for (var level = 1; level < rings.length; level++) {
          final ring = rings[level];
          final separation = ring.length < 2
              ? 0.0
              : (diagonal + 36) / (2 * math.sin(math.pi / ring.length));
          radius = math.max(radius + diagonal + 64, separation);
          for (var index = 0; index < ring.length; index++) {
            final angle = -math.pi / 2 + 2 * math.pi * index / ring.length;
            points[ring[index]] = Offset(
              math.cos(angle) * radius,
              math.sin(angle) * radius,
            );
          }
        }
        clusters.add(points);
        extents.add(radius * 2 + math.max(cardWidth, cardHeight) + margin * 2);
      }
      final shelfWidth = math.max(
        extents.fold<double>(400, math.max),
        math.sqrt(extents.fold<double>(0, (sum, e) => sum + e * e)),
      );
      double shelfX = margin, shelfY = margin, rowHeight = 0;
      for (var index = 0; index < clusters.length; index++) {
        final extent = extents[index];
        if (shelfX > margin && shelfX + extent > shelfWidth + margin) {
          shelfX = margin;
          shelfY += rowHeight + 64;
          rowHeight = 0;
        }
        final center = Offset(shelfX + extent / 2, shelfY + extent / 2);
        shelfX += extent + 64;
        rowHeight = math.max(rowHeight, extent);
        for (final item in clusters[index].entries) {
          final point =
              center +
              item.value -
              Offset(cardWidth / 2, cardHeight / 2) +
              (offsets[item.key] ?? Offset.zero);
          positions[item.key] = Offset(
            math.max(24.0, point.dx),
            math.max(24.0, point.dy),
          );
        }
      }
      size = Size(
        positions.values.fold<double>(
          400,
          (v, p) => math.max(v, p.dx + cardWidth + margin),
        ),
        positions.values.fold<double>(
          300,
          (v, p) => math.max(v, p.dy + cardHeight + margin),
        ),
      );
      return;
    }
    final maxWidth = roots.fold<double>(
      0,
      (value, id) => math.max(
        value,
        horizontal ? levels[id]! * (depth + levelGap) + depth : spans[id]!,
      ),
    );
    final shelfWidth = math.max(1200.0, maxWidth);
    double shelfX = margin, shelfY = margin, rowHeight = 0;
    for (final root in roots) {
      final extent = levels[root]! * (depth + levelGap) + depth;
      final cluster = horizontal
          ? Size(extent, spans[root]!)
          : Size(spans[root]!, extent);
      if (shelfX > margin && shelfX + cluster.width > margin + shelfWidth) {
        shelfX = margin;
        shelfY += rowHeight + 96;
        rowHeight = 0;
      }
      final stack = <(String, double, int)>[(root, 0, 0)];
      while (stack.isNotEmpty) {
        final (id, left, level) = stack.removeLast();
        final crossPosition = left + (spans[id]! - cross) / 2,
            depthPosition = level * (depth + levelGap);
        final base = Offset(
          shelfX + (horizontal ? depthPosition : crossPosition),
          shelfY + (horizontal ? crossPosition : depthPosition),
        );
        final offset = offsets[id] ?? Offset.zero;
        positions[id] = Offset(
          (base.dx + offset.dx).clamp(24, 30000).toDouble(),
          (base.dy + offset.dy).clamp(24, 30000).toDouble(),
        );
        var childLeft = left;
        for (final child in tree.children[id] ?? <String>[]) {
          if (!ids.contains(child)) continue;
          stack.add((child, childLeft, level + 1));
          childLeft += spans[child]! + gap;
        }
      }
      shelfX += cluster.width + 96;
      rowHeight = math.max(rowHeight, cluster.height);
    }
    size = Size(
      positions.values.fold<double>(
        400,
        (v, p) => math.max(v, p.dx + cardWidth + margin),
      ),
      positions.values.fold<double>(
        300,
        (v, p) => math.max(v, p.dy + cardHeight + margin),
      ),
    );
  }
  final positions = <String, Offset>{};
  late final Size size, cardSize;
}
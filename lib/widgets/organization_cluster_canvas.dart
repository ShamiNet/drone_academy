import 'context_actions.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/organization_tree.dart';
import '../models/organization_canvas_layout.dart';

// typedef OrgRecord = Map<String, dynamic>;
enum ClusterInteraction { browse, arrange, reparent }

class OrganizationDrag {
  const OrganizationDrag(this.id, this.people, this.mode);
  final String id;
  final bool people;
  final ClusterInteraction mode;
}

class OrganizationClusterCanvas extends StatefulWidget {
  const OrganizationClusterCanvas({
    super.key,
    required this.records,
    required this.people,
    required this.controller,
    required this.captureKey,
    required this.contentKey,
    required this.viewportKey,
    required this.onNodeTap,
    required this.onReparent,
    this.layoutKey,
    this.highlightedId,
    this.autoFit = true,
    this.initialRadial = true,
    this.canvasBackgroundColor,
    this.nodeCardColor,
  });
  final List<Map<String, dynamic>> records;
  final bool people;
  final TransformationController controller;
  final GlobalKey captureKey, contentKey, viewportKey;
  final void Function(OrganizationEntry) onNodeTap;
  final Future<bool> Function(OrganizationTree, OrganizationEntry, String)
  onReparent;
  final String? layoutKey, highlightedId;
  final bool autoFit, initialRadial;
  final Color? canvasBackgroundColor;
  final Color? nodeCardColor;
  @override
  State<OrganizationClusterCanvas> createState() =>
      OrganizationClusterCanvasState();
}

class OrganizationClusterCanvasState extends State<OrganizationClusterCanvas>
    with TickerProviderStateMixin {
  late final AnimationController _camera;
  Animation<Matrix4>? _cameraFrames;
  late final Ticker _edgeTicker;
  Offset? _dragPointer;
  Duration _edgeElapsed = Duration.zero;
  late OrganizationTree _tree;
  late OrganizationCanvasLayout _layout;
  ClusterInteraction _mode = ClusterInteraction.browse;
  final _collapsed = <String>{};
  Map<String, Offset> _offsets = {};
  Offset _grabOffset = Offset.zero;
  int _revision = 0;
  final _history = <(bool, bool, bool, Map<String, Offset>)>[];
  String? _focus, _selected, _dragging;
  bool _radial = true;
  bool _indented = false;
  bool _light = false;
  bool _horizontal = false,
      _mini = true,
      _moveBranch = true,
      _dirty = false,
      _busy = false;
 bool _fitted = false, _saving = false, _capturing = false;

  OrganizationTree get tree => _tree;
  Size get currentLayoutSize => _layout.size;

  void setCapturing(bool value) {
    if (_capturing == value) return;
    _camera.stop();
    setState(() => _capturing = value);
  }

  @override
  void initState() {
    super.initState();
    _camera =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 240),
        )..addListener(() {
          if (_cameraFrames != null) {
            widget.controller.value = _cameraFrames!.value;
          }
        });
    _edgeTicker = createTicker(_panAtEdge);
    _tree = OrganizationTree(widget.records, people: widget.people);
    _radial = widget.initialRadial;
    _selected = widget.highlightedId;
    _loadLayout();
    _loadAppearance();
  }

  Future<void> _loadAppearance() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() => _light = prefs.getBool('organization_light') ?? false);
    }
  }

  Future<void> _toggleAppearance() async {
    final value = !_light;
    setState(() => _light = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('organization_light', value);
  }

  @override
  void dispose() {
    _camera.dispose();
    _edgeTicker.dispose();
    super.dispose();
  }

  void _animateTo(Matrix4 target) {
    if (_dragging != null) return;
    _camera.stop();
    _cameraFrames = Matrix4Tween(
      begin: widget.controller.value.clone(),
      end: target,
    ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(_camera);
    _camera.forward(from: 0);
  }

  void _panAtEdge(Duration elapsed) {
    final box = widget.viewportKey.currentContext?.findRenderObject();
    final pointer = _dragPointer;
    final seconds =
        (elapsed - _edgeElapsed).inMicroseconds.clamp(0, 32000) / 1000000;
    _edgeElapsed = elapsed;
    if (box is! RenderBox || pointer == null || _dragging == null) return;
    final local = box.globalToLocal(pointer);
    if (!(Offset.zero & box.size).contains(local)) return;
    double speed(double value, double extent) => value < 48
        ? (1 - value / 48) * 300
        : value > extent - 48
        ? -(1 - (extent - value) / 48) * 300
        : 0;
    final dx = speed(local.dx, box.size.width) * seconds;
    final dy = speed(local.dy, box.size.height) * seconds;
    if (dx == 0 && dy == 0) return;
    final matrix = widget.controller.value.clone();
    matrix.setEntry(0, 3, matrix.entry(0, 3) + dx);
    matrix.setEntry(1, 3, matrix.entry(1, 3) + dy);
    widget.controller.value = matrix;
  }

  void _readableView() {
    if (_layout.positions.isEmpty) return;
    final candidates = _layout.positions.keys.toList()
      ..sort(
        (a, b) =>
            (_tree.subtreeSizes[b] ?? 1).compareTo(_tree.subtreeSizes[a] ?? 1),
      );
    final id = _layout.positions.containsKey(_selected)
        ? _selected!
        : candidates.first;
    final box = widget.viewportKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return;
    _center(
      _layout.positions[id]! + _layout.cardSize.center(Offset.zero),
      scale: math
          .min(1.0, (box.size.width - 32) / _layout.cardSize.width)
          .clamp(.25, 1.0),
    );
  }

  @override
  void didUpdateWidget(covariant OrganizationClusterCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.records != widget.records) {
      _tree = OrganizationTree(widget.records, people: widget.people);
      _collapsed.removeWhere((id) => !_tree.entries.containsKey(id));
      if (!_tree.entries.containsKey(_focus)) _focus = null;
    }
    if (oldWidget.highlightedId != widget.highlightedId &&
        widget.highlightedId != null) {
      _focusNode(widget.highlightedId!);
    }
  }

  Future<void> _loadLayout() async {
    if (widget.layoutKey == null) return;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(
        widget.layoutKey!,
      );
      if (raw == null) return;
      final data = jsonDecode(raw);
      if (data is! Map || data['version'] != 1 || data['offsets'] is! Map) {
        return;
      }
      final offsets = <String, Offset>{};
      for (final item in (data['offsets'] as Map).entries.take(2000)) {
        final value = item.value;
        if (item.key is String &&
            _tree.entries.containsKey(item.key) &&
            value is List &&
            value.length == 2 &&
            value.every((v) => v is num && v.isFinite)) {
          offsets[item.key] = Offset(
            (value[0] as num).toDouble().clamp(-30000, 30000).toDouble(),
            (value[1] as num).toDouble().clamp(-30000, 30000).toDouble(),
          );
        }
      }
      if (!mounted || _dirty) return;
      setState(() {
        _offsets = data.containsKey('radial') ? offsets : {};
        _radial = data['radial'] != false;
        _horizontal = data['horizontal'] == true;
        _indented = data['indented'] == true;
      });
      if (widget.autoFit) _fitNextFrame(readable: true);
    } catch (_) {
      /* Invalid local view settings never alter organization records. */
    }
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _remember() {
    _revision++;
    _history.add((_horizontal, _radial, _indented, Map.of(_offsets)));
    if (_history.length > 20) _history.removeAt(0);
  }

  Future<void> _saveLayout() async {
    if (widget.layoutKey == null || _saving) return;
    setState(() => _saving = true);
    final revision = _revision;
    try {
      final data = jsonEncode({
        'version': 1,
        'horizontal': _horizontal,
        'radial': _radial,
        'indented': _indented,
        'offsets': {
          for (final e in _offsets.entries) e.key: [e.value.dx, e.value.dy],
        },
      });
      final saved = await (await SharedPreferences.getInstance()).setString(
        widget.layoutKey!,
        data,
      );
      if (!saved) throw StateError('not saved');
      if (mounted && revision == _revision) setState(() => _dirty = false);
      _notice('حُفظ التنسيق البصري على هذا الجهاز لحسابك فقط');
    } catch (_) {
      _notice('تعذر حفظ التنسيق. أعد المحاولة.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _fitNextFrame({bool readable = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        readable ? _readableView() : fit();
      }
    });
  }

  void fit() {
    final box = widget.viewportKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !_layout.size.isFinite) return;
    final scale =
        math.min(
          box.size.width / _layout.size.width,
          box.size.height / _layout.size.height,
        ) *
        .9;
    _animateTo(
      Matrix4.identity()
        ..translateByDouble(
          (box.size.width - _layout.size.width * scale) / 2,
          (box.size.height - _layout.size.height * scale) / 2,
          0,
          1,
        )
        ..scaleByDouble(scale, scale, 1, 1),
    );
  }

  void _center(Offset point, {double? scale}) {
    final box = widget.viewportKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return;
    final zoom = scale ?? widget.controller.value.entry(0, 0).abs();
    _animateTo(
      Matrix4.identity()
        ..translateByDouble(
          box.size.width / 2 - point.dx * zoom,
          box.size.height / 2 - point.dy * zoom,
          0,
          1,
        )
        ..scaleByDouble(zoom, zoom, 1, 1),
    );
  }

  void _zoom(double factor) {
    final box = widget.viewportKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return;
    _center(
      widget.controller.toScene(box.size.center(Offset.zero)),
      scale: (widget.controller.value.entry(0, 0).abs() * factor)
          .clamp(.005, 4)
          .toDouble(),
    );
  }

  void _focusNode(String id) {
    if (!_tree.entries.containsKey(id)) return;
    setState(() {
      _selected = id;
      _focus = null;
      _collapsed.removeAll(_tree.ancestors(id));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _layout.positions.containsKey(id)) {
        _center(
          _layout.positions[id]! + _layout.cardSize.center(Offset.zero),
          scale: .95,
        );
      }
    });
  }

  void _expandAll() {
    setState(() => _collapsed.clear());
    _fitNextFrame();
  }

  void _collapseAll() {
    setState(() {
      _collapsed.addAll(
        _tree.entries.keys.where(
          (id) => (_tree.children[id]?.isNotEmpty ?? false),
        ),
      );
    });
    _fitNextFrame();
  }

  /// عزل فرع محدد أو استعادة الخريطة الكاملة مع فتح كافة العناصر التابعة للطباعة
  Future<void> focusBranch(String? id) async {
    if (!mounted) return;
    setState(() {
      if (id != null && _tree.entries.containsKey(id)) {
        _focus = id;
        _selected = id;
        _collapsed.remove(id);
        _collapsed.removeAll(_tree.descendants(id));
      } else {
        _focus = null;
      }
    });
    await SchedulerBinding.instance.endOfFrame;
    if (mounted) fit();
    await Future.delayed(const Duration(milliseconds: 260));
  }

  Future<void> openSearch() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CanvasSearch(tree: _tree),
    );
    if (id != null && mounted) _focusNode(id);
  }

  bool _canDrop(OrganizationDrag? data, String parent) =>
      data != null &&
      !_busy &&
      data.mode == ClusterInteraction.reparent &&
      data.people == widget.people &&
      data.id != parent &&
      _tree.entries[data.id]?.parentId != parent &&
      _tree.canMove(data.id, parent);

  Future<void> _drop(OrganizationDrag data, String parent) async {
    if (!_canDrop(data, parent)) return;
    _edgeTicker.stop();
    _dragPointer = null;
    setState(() {
      _busy = true;
      _dragging = null;
    });
    try {
      await widget.onReparent(_tree, _tree.entries[data.id]!, parent);
    } catch (_) {
      _notice('تعذر فتح معاينة النقل. أعد المحاولة.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _finishDrag(
    OrganizationEntry entry,
    ClusterInteraction mode,
    DraggableDetails details,
  ) {
    _edgeTicker.stop();
    _dragPointer = null;
    if (!mounted) return;
    if (mode == ClusterInteraction.arrange) {
      final box = widget.captureKey.currentContext?.findRenderObject();
      if (box is RenderBox) {
        final target = box.globalToLocal(details.offset) - _grabOffset;
        final origin = _layout.positions[entry.id];
        if (origin != null) {
          final delta =
              Offset(
                target.dx.clamp(24, 30000).toDouble(),
                target.dy.clamp(24, 30000).toDouble(),
              ) -
              origin;
          _remember();
          setState(() {
            for (final id in {
              entry.id,
              if (_moveBranch) ..._tree.descendants(entry.id),
            }) {
              _offsets[id] = (_offsets[id] ?? Offset.zero) + delta;
            }
            _dirty = true;
          });
        }
      }
    }
    setState(() => _dragging = null);
  }

  Color _color(OrganizationEntry e) {
    if (e.owner) return const Color(0xFFFFD166);
    if (e.blocked) return Colors.grey;
    if (!e.people && e.data['nodeColor'] is int) {
      return Color(e.data['nodeColor']);
    }
    return e.people
        ? switch (e.data['role']) {
            'admin' => const Color(0xFFFF6B7A),
            'trainer' => const Color(0xFF65A8FF),
            _ => const Color(0xFF52D9BE),
          }
        : const Color(0xFF67BFFF);
  }

  Widget _card(
    OrganizationEntry entry, {
    bool hover = false,
    bool reject = false,
    bool feedback = false,
  }) {
    final color = reject
        ? Colors.redAccent
        : hover
        ? const Color(0xFF52D9BE)
        : _color(entry);
    final count = _tree.children[entry.id]?.length ?? 0;
    final issue = _tree.issues.any((i) => i.id == entry.id);
    final selected = _selected == entry.id;

    final customCard = widget.nodeCardColor;
    final cardColors = customCard != null
        ? [customCard, Color.lerp(customCard, Colors.black, 0.14) ?? customCard]
        : _light
        ? const [Color(0xFFFFFFFF), Color(0xFFE8F1FA)]
        : const [Color(0xFF1D3046), Color(0xFF122033)];
    final isCardLight = customCard != null
        ? ThemeData.estimateBrightnessForColor(customCard) == Brightness.light
        : _light;

    return Material(
      color: Colors.transparent,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: cardColors,
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          border: Border.all(
            color: color.withValues(
              alpha: hover || selected || reject ? 1 : .65,
            ),
            width: hover || selected ? 2.5 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: hover ? 0.25 : 0.08),
              blurRadius: 20,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: color.withValues(alpha: .14),
                    child:
                        entry.people &&
                            entry.data['photoUrl'] is String &&
                            entry.data['photoUrl'].toString().startsWith('http')
                        ? ClipOval(
                            child: CachedNetworkImage(
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                              imageUrl: entry.data['photoUrl'],
                              memCacheWidth: 144,
                              memCacheHeight: 144,
                              fadeInDuration: const Duration(milliseconds: 120),
                              placeholder: (_, _) =>
                                  Icon(Icons.person_outline, color: color),
                              errorWidget: (_, error, stack) => Icon(
                                Icons.person_outline,
                                color: color,
                                size: 21,
                              ),
                            ),
                          )
                        : Icon(
                            entry.people
                                ? entry.owner
                                      ? Icons.workspace_premium
                                      : Icons.person_outline
                                : Icons.apartment_rounded,
                            color: color,
                            size: 21,
                          ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      entry.subtitle.isEmpty ? 'وحدة تنظيمية' : entry.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: color,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (issue)
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.orangeAccent,
                      size: 17,
                    ),
                  if (_mode != ClusterInteraction.browse)
                    Icon(Icons.drag_indicator, size: 17, color: color),
                ],
              ),
              const SizedBox(height: 9),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    entry.label,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isCardLight
                          ? const Color(0xFF12263D)
                          : Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.blocked
                          ? 'الحساب محظور'
                          : count == 0
                          ? 'بدون فروع'
                          : '$count مباشر • ${(_tree.subtreeSizes[entry.id] ?? 1) - 1} تابع',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: isCardLight
                            ? const Color(0xFF435B74)
                            : const Color(0xFFB5C6DB),
                      ),
                    ),
                  ),
                  if (!feedback && count > 0)
                    SizedBox(
                      width: 30,
                      height: 30,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        tooltip: _collapsed.contains(entry.id)
                            ? 'توسيع الفرع'
                            : 'طي الفرع',
                        onPressed: () => setState(() {
                          if (!_collapsed.remove(entry.id)) {
                            _collapsed.add(entry.id);
                          }
                        }),
                        icon: Icon(
                          _collapsed.contains(entry.id)
                              ? Icons.add_circle_outline
                              : Icons.remove_circle_outline,
                          size: 19,
                          color: color,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _node(OrganizationEntry entry) {
    return DragTarget<OrganizationDrag>(
      onWillAcceptWithDetails: (d) => _canDrop(d.data, entry.id),
      onAcceptWithDetails: (d) => _drop(d.data, entry.id),
      builder: (context, candidates, rejected) {
        final card = GestureDetector(
          onDoubleTap: () => _focusNode(entry.id),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onSecondaryTapUp: _busy
                ? null
                : (details) =>
                      showContextActions(context, details.globalPosition, [
                        (
                          label: 'فتح العنصر',
                          icon: Icons.open_in_new,
                          run: () {
                            setState(() => _selected = entry.id);
                            widget.onNodeTap(entry);
                          },
                        ),
                        (
                          label: 'تركيز الخريطة هنا',
                          icon: Icons.center_focus_strong,
                          run: () => _focusNode(entry.id),
                        ),
                        (
                          label: 'عرض هذا الفرع فقط',
                          icon: Icons.filter_center_focus,
                          run: () => focusBranch(entry.id),
                        ),
                      ]),
            onTap: _busy
                ? null
                : () {
                    setState(() => _selected = entry.id);
                    widget.onNodeTap(entry);
                  },
            child: _card(
              entry,
              hover: candidates.isNotEmpty,
              reject:
                  rejected.isNotEmpty && _mode == ClusterInteraction.reparent,
            ),
          ),
        );
        if (_mode == ClusterInteraction.browse ||
            _busy ||
            _saving ||
            (_dragging != null && _dragging != entry.id) ||
            _mode == ClusterInteraction.reparent && entry.owner) {
          return card;
        }
        final mode = _mode;
        return LongPressDraggable<OrganizationDrag>(
          key: Key('cluster-drag-${entry.id}'),
          data: OrganizationDrag(entry.id, widget.people, mode),
          maxSimultaneousDrags: 1,
          dragAnchorStrategy: (draggable, context, position) {
            final board = widget.captureKey.currentContext?.findRenderObject();
            _grabOffset = board is RenderBox
                ? board.globalToLocal(position) - _layout.positions[entry.id]!
                : Offset.zero;
            return Offset.zero;
          },
          feedback: FractionalTranslation(
            translation: const Offset(.08, -1.1),
            child: SizedBox(
              width: 248,
              height: 208,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.2,
                child: _card(entry, feedback: true),
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: .25, child: card),
          onDragStarted: () {
            _camera.stop();
            _edgeElapsed = Duration.zero;
            _edgeTicker.start();
            setState(() => _dragging = entry.id);
          },
          onDragUpdate: (details) => _dragPointer = details.globalPosition,
          onDragEnd: (details) => _finishDrag(entry, mode, details),
          child: card,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    _layout = OrganizationCanvasLayout(
      _tree,
      collapsed: _collapsed,
      focus: _focus,
      horizontal: _horizontal,
      radial: _radial,
      indented: _indented,
      offsets: _offsets,
      cardHeight: 208 * textScale.clamp(1, 3),
    );
    if (!_fitted && widget.autoFit) {
      _fitted = true;
      _fitNextFrame(readable: true);
    }
    final path = _selected == null
        ? <String>{}
        : {_selected!, ..._tree.ancestors(_selected!)};
    final brightness = _light ? Brightness.light : Brightness.dark;
    final resolvedCanvasBg =
        widget.canvasBackgroundColor ??
        (_light ? const Color(0xFFF6F9FD) : const Color(0xFF0D1725));
    final resolvedOuterBg =
        widget.canvasBackgroundColor ??
        (_light ? const Color(0xFFE8EEF5) : const Color(0xFF111318));

    return Theme(
      data: ThemeData(
        brightness: brightness,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF187F79),
          brightness: brightness,
        ),
      ),
      child: LayoutBuilder(
        builder: (_, outer) => Column(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: outer.maxHeight * .48),
              child: SingleChildScrollView(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  decoration: BoxDecoration(
                    color: _light
                        ? const Color(0xFFF3F7FC)
                        : const Color(0xFF142237),
                    border: Border(
                      bottom: BorderSide(
                        color: _light
                            ? const Color(0xFFD2DDEA)
                            : const Color(0xFF263D57),
                      ),
                    ),
                  ),
                  child: Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ClusterInteraction>(
                          showSelectedIcon: false,
                          style: const ButtonStyle(
                            textStyle: WidgetStatePropertyAll(
                              TextStyle(fontSize: 11),
                            ),
                            padding: WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                            ),
                          ),
                          segments: const [
                            ButtonSegment(
                              value: ClusterInteraction.browse,
                              label: Text('استعراض'),
                              icon: Icon(Icons.pan_tool_alt_outlined),
                            ),
                            ButtonSegment(
                              value: ClusterInteraction.arrange,
                              label: Text('تنسيق'),
                              icon: Icon(Icons.open_with),
                            ),
                            ButtonSegment(
                              value: ClusterInteraction.reparent,
                              label: Text('ربط'),
                              icon: Icon(Icons.account_tree_outlined),
                            ),
                          ],
                          selected: {_mode},
                          onSelectionChanged: _busy || _dragging != null
                              ? null
                              : (v) => setState(() => _mode = v.first),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        switch (_mode) {
                          ClusterInteraction.browse =>
                            'اسحب المساحة للتنقل • كبّر بإصبعين • انقر مرتين للتركيز',
                          ClusterInteraction.arrange =>
                            'اضغط مطولًا واسحب البطاقة • التنسيق بصري على هذا الجهاز',
                          ClusterInteraction.reparent =>
                            'أفلت الفرع فوق المسؤول الجديد • الحفظ بعد المعاينة والتأكيد',
                        },
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: _light
                              ? const Color(0xFF435B74)
                              : const Color(0xFFBDCEE2),
                        ),
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: _light
                                  ? 'المظهر الداكن'
                                  : 'المظهر الفاتح',
                              onPressed: _toggleAppearance,
                              icon: Icon(
                                _light
                                    ? Icons.dark_mode_outlined
                                    : Icons.light_mode_outlined,
                              ),
                            ),
                            IconButton(
                              tooltip: 'بحث وتركيز',
                              onPressed: openSearch,
                              icon: const Icon(Icons.search),
                            ),
                            IconButton(
                              tooltip: 'تكبير',
                              onPressed: () => _zoom(1.3),
                              icon: const Icon(Icons.add_circle_outline),
                            ),
                            IconButton(
                              tooltip: 'تصغير',
                              onPressed: () => _zoom(1 / 1.3),
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                            IconButton(
                              tooltip: 'قراءة الأسماء',
                              onPressed: _readableView,
                              icon: const Icon(Icons.text_increase),
                            ),
                            IconButton(
                              tooltip: 'احتواء الخريطة',
                              onPressed: fit,
                              icon: const Icon(Icons.center_focus_strong),
                            ),
                            IconButton(
                              tooltip: 'توسيع جميع الفروع',
                              onPressed: _collapsed.isEmpty ? null : _expandAll,
                              icon: const Icon(Icons.unfold_more_rounded),
                            ),
                            IconButton(
                              tooltip: 'طي جميع الفروع',
                              onPressed: _collapseAll,
                              icon: const Icon(Icons.unfold_less_rounded),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'شكل توزيع الخريطة',
                              enabled: _dragging == null && !_busy,
                              initialValue: _indented
                                  ? 'indented'
                                  : (_radial
                                        ? 'radial'
                                        : (_horizontal
                                              ? 'horizontal'
                                              : 'vertical')),
                              onSelected: (value) {
                                _remember();
                                setState(() {
                                  _indented = value == 'indented';
                                  _radial = value == 'radial';
                                  _horizontal = value == 'horizontal';
                                  _offsets = {};
                                  _dirty = true;
                                });
                                _fitNextFrame();
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'indented',
                                  child: Text('تدرج متسلسل (مسار واضح)'),
                                ),
                                PopupMenuItem(
                                  value: 'radial',
                                  child: Text('عنقودي دائري'),
                                ),
                                PopupMenuItem(
                                  value: 'vertical',
                                  child: Text('هرمي عمودي'),
                                ),
                                PopupMenuItem(
                                  value: 'horizontal',
                                  child: Text('هرمي أفقي'),
                                ),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _indented
                                          ? Icons.format_indent_increase
                                          : (_radial
                                                ? Icons.hub_outlined
                                                : Icons.account_tree_outlined),
                                      size: 20,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _indented
                                          ? 'تدرج متسلسل'
                                          : (_radial
                                                ? 'عنقودي دائري'
                                                : (_horizontal
                                                      ? 'هرمي أفقي'
                                                      : 'هرمي عمودي')),
                                    ),
                                    const Icon(Icons.arrow_drop_down),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'إظهار الخريطة المصغرة',
                              onPressed: () => setState(() => _mini = !_mini),
                              icon: Icon(
                                _mini ? Icons.map : Icons.map_outlined,
                              ),
                            ),
                            if (_mode == ClusterInteraction.arrange) ...[
                              IconButton(
                                tooltip: 'تراجع عن التنسيق',
                                onPressed:
                                    _history.isEmpty ||
                                        _dragging != null ||
                                        _busy
                                    ? null
                                    : () {
                                        _revision++;
                                        final previous = _history.removeLast();
                                        setState(() {
                                          _horizontal = previous.$1;
                                          _radial = previous.$2;
                                          _indented = previous.$3;
                                          _offsets = previous.$4;
                                          _dirty = true;
                                        });
                                      },
                                icon: const Icon(Icons.undo),
                              ),
                              IconButton(
                                tooltip: 'إعادة الترتيب التلقائي',
                                onPressed: _dragging != null || _busy
                                    ? null
                                    : () {
                                        _remember();
                                        setState(() {
                                          _offsets = {};
                                          _dirty = true;
                                        });
                                        _fitNextFrame();
                                      },
                                icon: const Icon(Icons.auto_awesome_motion),
                              ),
                              IconButton(
                                tooltip: 'حفظ التنسيق على الجهاز',
                                onPressed: widget.layoutKey == null || _saving
                                    ? null
                                    : _saveLayout,
                                icon: Icon(
                                  _dirty ? Icons.save_outlined : Icons.save,
                                ),
                              ),
                              FilterChip(
                                label: const Text('تحريك الفرع كاملًا'),
                                selected: _moveBranch,
                                onSelected: (v) =>
                                    setState(() => _moveBranch = v),
                              ),
                            ],
                            if (_focus != null)
                              TextButton(
                                onPressed: () {
                                  setState(() => _focus = null);
                                  _fitNextFrame();
                                },
                                child: const Text('الخريطة كاملة'),
                              ),
                            if (_selected != null &&
                                _tree.entries.containsKey(_selected))
                              TextButton(
                                onPressed: () {
                                  setState(() => _focus = _selected);
                                  _fitNextFrame();
                                },
                                child: const Text('عرض الفرع فقط'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Stack(
                  clipBehavior: _capturing ? Clip.none : Clip.hardEdge,
                  children: [
                    Positioned.fill(child: ColoredBox(color: resolvedOuterBg)),
                    Positioned.fill(
                      child: ClipRect(
                        clipBehavior: _capturing ? Clip.none : Clip.hardEdge,
                        child: InteractiveViewer(
                          key: widget.viewportKey,
                          transformationController: widget.controller,
                          constrained: false,
                          alignment: Alignment.topLeft,
                          clipBehavior: Clip.none,
                          onInteractionStart: (_) => _camera.stop(),
                          panEnabled: _dragging == null,
                          scaleEnabled: _dragging == null,
                          minScale: .005,
                          maxScale: 4,
                          boundaryMargin: const EdgeInsets.all(1500),
                          child: RepaintBoundary(
                            key: widget.captureKey,
                            child: SizedBox(
                              key: widget.contentKey,
                              width: _layout.size.width,
                              height: _layout.size.height,
                              child: CustomPaint(
                                painter: _ClusterLinks(
                                  tree: _tree,
                                  layout: _layout,
                                  horizontal: _horizontal,
                                  radial: _radial,
                                  indented: _indented,
                                  path: path,
                                  light: _light,
                                  backgroundColor: resolvedCanvasBg,
                                ),
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    for (final item
                                        in _layout.positions.entries)
                                      Positioned(
                                        key: Key('cluster-node-${item.key}'),
                                        left: item.value.dx,
                                        top: item.value.dy,
                                        width: _layout.cardSize.width,
                                        height: _layout.cardSize.height,
                                        child: RepaintBoundary(
                                          child: _node(
                                            _tree.entries[item.key]!,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_mini && !_capturing)
                      PositionedDirectional(
                        end: 10,
                        top: 10,
                        child: ValueListenableBuilder<Matrix4>(
                          valueListenable: widget.controller,
                          builder: (context, matrix, _) => _ClusterMiniMap(
                            layout: _layout,
                            viewport: Size(
                              constraints.maxWidth,
                              constraints.maxHeight,
                            ),
                            controller: widget.controller,
                            onCenter: _center,
                            light: _light,
                          ),
                        ),
                      ),
                    if (!_capturing)
                      PositionedDirectional(
                        start: 12,
                        bottom: 10,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: _light
                                  ? const Color(0xFFF8FAFC)
                                  : const Color(0xE6122033),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: Text(
                                '${_layout.positions.length} / ${_tree.entries.length} بطاقة${_dirty ? ' • تنسيق غير محفوظ' : ''}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: _light
                                      ? const Color(0xFF435B74)
                                      : const Color(0xFFB9CDE2),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_mode == ClusterInteraction.reparent &&
                        _dragging != null)
                      Positioned(
                        left: 48,
                        right: 48,
                        bottom: 18,
                        child: DragTarget<OrganizationDrag>(
                          onWillAcceptWithDetails: (d) => _canDrop(d.data, ''),
                          onAcceptWithDetails: (d) => _drop(d.data, ''),
                          builder: (context, accepted, rejected) => Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: accepted.isNotEmpty
                                  ? const Color(0xFF256755)
                                  : const Color(0xF022354C),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFF68D7C1),
                              ),
                            ),
                            child: const Text(
                              'أفلت هنا لنقل الفرع إلى المستوى الرئيسي',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClusterLinks extends CustomPainter {
  const _ClusterLinks({
    required this.tree,
    required this.layout,
    required this.horizontal,
    required this.radial,
    required this.indented,
    required this.path,
    required this.light,
    required this.backgroundColor,
  });
  final OrganizationTree tree;
  final OrganizationCanvasLayout layout;
  final bool horizontal, radial, indented;
  final Set<String> path;
  final bool light;
  final Color backgroundColor;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = backgroundColor);
    final isBgLight =
        ThemeData.estimateBrightnessForColor(backgroundColor) ==
        Brightness.light;
    final gridColor = isBgLight
        ? Color.lerp(backgroundColor, Colors.black, 0.08)!
        : Color.lerp(backgroundColor, Colors.white, 0.08)!;
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = .7;
    for (double x = 0; x < size.width; x += 48) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 48) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (final child in layout.positions.keys) {
      final parent = tree.parents[child];
      if (!layout.positions.containsKey(parent)) continue;
      final p = layout.positions[parent]!, c = layout.positions[child]!;
      final start = horizontal
          ? p + Offset(layout.cardSize.width, layout.cardSize.height / 2)
          : p + Offset(layout.cardSize.width / 2, layout.cardSize.height);
      final end = horizontal
          ? c + Offset(0, layout.cardSize.height / 2)
          : c + Offset(layout.cardSize.width / 2, 0);
      final bend = horizontal
          ? math.max(40.0, (end.dx - start.dx).abs() / 2)
          : math.max(40.0, (end.dy - start.dy).abs() / 2);
      final first = horizontal
              ? start + Offset(bend, 0)
              : start + Offset(0, bend),
          last = horizontal ? end - Offset(bend, 0) : end - Offset(0, bend);
      final line = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(first.dx, first.dy, last.dx, last.dy, end.dx, end.dy);
      Offset endPoint = end;
      if (indented) {
        final startX = p.dx + 36;
        final startY = p.dy + layout.cardSize.height;
        final endX = c.dx;
        final endY = c.dy + layout.cardSize.height / 2;
        line.reset();
        line.moveTo(startX, startY);
        line.lineTo(startX, endY);
        line.lineTo(endX, endY);
        endPoint = Offset(endX, endY);
      } else if (radial) {
        line.reset();
        line.moveTo(
          p.dx + layout.cardSize.width / 2,
          p.dy + layout.cardSize.height / 2,
        );
        line.lineTo(
          c.dx + layout.cardSize.width / 2,
          c.dy + layout.cardSize.height / 2,
        );
        endPoint = Offset(
          c.dx + layout.cardSize.width / 2,
          c.dy + layout.cardSize.height / 2,
        );
      }
      final highlighted = path.contains(parent) && path.contains(child);
      canvas.drawPath(
        line,
        Paint()
          ..color = highlighted
              ? const Color(0xFFFFD166)
              : const Color(0xFF426B91)
          ..strokeWidth = highlighted ? 3 : 1.8
          ..style = PaintingStyle.stroke,
      );
      canvas.drawCircle(
        endPoint,
        3,
        Paint()
          ..color = highlighted
              ? const Color(0xFFFFD166)
              : const Color(0xFF719CBE),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ClusterLinks old) =>
      old.layout != layout ||
      old.horizontal != horizontal ||
      old.radial != radial ||
      old.indented != indented ||
      old.light != light ||
      old.backgroundColor != backgroundColor ||
      !setEquals(old.path, path);
}

class _ClusterMiniMap extends StatelessWidget {
  const _ClusterMiniMap({
    required this.layout,
    required this.viewport,
    required this.controller,
    required this.onCenter,
    required this.light,
  });
  final OrganizationCanvasLayout layout;
  final Size viewport;
  final TransformationController controller;
  final void Function(Offset) onCenter;
  final bool light;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'انقر للتنقل داخل الخريطة',
    child: GestureDetector(
      onTapDown: (d) {
        const size = Size(140, 95);
        final scale = math.min(
          (size.width - 12) / layout.size.width,
          (size.height - 12) / layout.size.height,
        );
        final origin = Offset(
          (size.width - layout.size.width * scale) / 2,
          (size.height - layout.size.height * scale) / 2,
        );
        onCenter(
          Offset(
            ((d.localPosition.dx - origin.dx) / scale)
                .clamp(0, layout.size.width)
                .toDouble(),
            ((d.localPosition.dy - origin.dy) / scale)
                .clamp(0, layout.size.height)
                .toDouble(),
          ),
        );
      },
      child: Container(
        width: 140,
        height: 95,
        decoration: BoxDecoration(
          color: light ? const Color(0xFFF8FAFC) : const Color(0xED13243A),
          border: Border.all(color: const Color(0xFF3A5C7E)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: CustomPaint(
          painter: _MiniMapPainter(
            layout,
            Rect.fromPoints(
              controller.toScene(Offset.zero),
              controller.toScene(Offset(viewport.width, viewport.height)),
            ),
          ),
        ),
      ),
    ),
  );
}

class _MiniMapPainter extends CustomPainter {
  const _MiniMapPainter(this.layout, this.visible);
  final OrganizationCanvasLayout layout;
  final Rect visible;
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(
      (size.width - 12) / layout.size.width,
      (size.height - 12) / layout.size.height,
    );
    final origin = Offset(
      (size.width - layout.size.width * scale) / 2,
      (size.height - layout.size.height * scale) / 2,
    );
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    for (final p in layout.positions.values) {
      canvas.drawRect(
        p & layout.cardSize,
        Paint()..color = const Color(0xFF77B4DE),
      );
    }
    final view = visible.intersect(Offset.zero & layout.size);
    if (!view.isEmpty) {
      canvas.drawRect(view, Paint()..color = const Color(0x4465D4C3));
      canvas.drawRect(
        view,
        Paint()
          ..color = const Color(0xFF65D4C3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 / scale,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MiniMapPainter old) =>
      old.layout != layout || old.visible != visible;
}

class _CanvasSearch extends StatefulWidget {
  const _CanvasSearch({required this.tree});
  final OrganizationTree tree;
  @override
  State<_CanvasSearch> createState() => _CanvasSearchState();
}

class _CanvasSearchState extends State<_CanvasSearch> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final entries = widget.tree.entries.values
        .where((e) => e.matches(query))
        .take(50)
        .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: 420,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  autofocus: true,
                  onChanged: (v) => setState(() => query = v),
                  decoration: const InputDecoration(
                    labelText: 'ابحث للانتقال إلى بطاقة',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    for (final entry in entries)
                      ListTile(
                        title: Text(entry.label),
                        subtitle: Text(entry.subtitle),
                        onTap: () => Navigator.pop(context, entry.id),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

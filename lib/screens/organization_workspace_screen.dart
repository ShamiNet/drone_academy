import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/organization_tree.dart';
import '../services/organization_repository.dart';
import '../widgets/organization_move_dialog.dart';
import 'org_chart_screen.dart';
import 'user_org_chart_screen.dart';

class OrganizationWorkspaceScreen extends StatefulWidget {
  const OrganizationWorkspaceScreen({
    super.key,
    this.initialPeople = false,
    this.repository,
  });
  final bool initialPeople;
  final OrganizationRepository? repository;
  @override
  State<OrganizationWorkspaceScreen> createState() =>
      _OrganizationWorkspaceScreenState();
}

class _OrganizationWorkspaceScreenState
    extends State<OrganizationWorkspaceScreen> {
  late final OrganizationRepository _repository =
      widget.repository ?? OrganizationRepository();
  late Future<OrganizationSnapshot> _future;
  late bool _people = widget.initialPeople;
  final _search = TextEditingController();
  final _expandedUnits = <String>{}, _expandedPeople = <String>{};
  String _query = '';
  String? _focus;
  bool _unassigned = false;
  @override
  void initState() {
    super.initState();
    _future = _repository.load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final future = _repository.load();
    setState(() {
      _future = future;
    });
    await future;
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _changeTab(bool people) {
    setState(() {
      _people = people;
      _focus = null;
      _query = '';
      _search.clear();
      _unassigned = false;
    });
  }

  Color _color(OrganizationEntry e) {
    if (e.owner) return Colors.amber;
    if (e.blocked) return Colors.redAccent;
    if (!e.people && e.data['nodeColor'] is int) {
      return Color(e.data['nodeColor']);
    }
    return e.people
        ? e.data['role'] == 'admin'
              ? Colors.deepPurpleAccent
              : e.data['role'] == 'trainer'
              ? Colors.tealAccent
              : Colors.lightBlueAccent
        : Colors.orangeAccent;
  }

  Future<void> _move(OrganizationTree tree, OrganizationEntry entry) async {
    final changed = await showOrganizationMove(
      context,
      tree: tree,
      entry: entry,
      repository: _repository,
    );
    if (changed && mounted) {
      try {
        await _reload();
        _notice('تم نقل الفرع وتحديث الهيكل');
      } catch (_) {
        _notice('حُفظ النقل، لكن تعذر تحديث العرض. أعد التحديث.');
      }
    }
  }

  Future<void> _editUnit({
    OrganizationEntry? entry,
    String parentId = '',
  }) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _UnitEditor(
        repository: _repository,
        entry: entry,
        parentId: parentId,
      ),
    );
    if (changed == true && mounted) {
      try {
        await _reload();
        _notice('تم حفظ الوحدة');
      } catch (_) {
        _notice('حُفظت الوحدة. أعد التحديث لتحميلها.');
      }
    }
  }

  void _focusOn(OrganizationTree tree, String id) {
    setState(() {
      _people = tree.people;
      _focus = id;
      _query = '';
      _search.clear();
      _unassigned = false;
      (_people ? _expandedPeople : _expandedUnits).add(id);
    });
  }

  void _details(OrganizationTree tree, OrganizationEntry entry) {
    final path = [...tree.ancestors(entry.id), entry.id];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(entry.label, style: Theme.of(context).textTheme.titleLarge),
              if (entry.subtitle.isNotEmpty) Text(entry.subtitle),
              const SizedBox(height: 16),
              const Text(
                'المسار التنظيمي',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final id in path)
                    ActionChip(
                      label: Text(tree.entries[id]!.label),
                      onPressed: () {
                        Navigator.pop(sheet);
                        _focusOn(tree, id);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'ارتباطات مباشرة: ${tree.children[entry.id]?.length ?? 0} • إجمالي التابعين: ${tree.descendants(entry.id).length}',
              ),
              if (entry.data['notes']?.toString().trim().isNotEmpty == true)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(entry.data['notes'].toString()),
                ),
              if (entry.blocked)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'الحساب محظور • التبعية لا تعيد صلاحياته',
                    style: TextStyle(color: Colors.redAccent),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheet);
                  _focusOn(tree, entry.id);
                },
                icon: const Icon(Icons.filter_center_focus),
                label: const Text('التركيز على هذا الفرع'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(
                      text: path
                          .map((id) => tree.entries[id]!.label)
                          .join(' ← '),
                    ),
                  );
                  if (sheet.mounted) Navigator.pop(sheet);
                  _notice('تم نسخ المسار');
                },
                icon: const Icon(Icons.copy),
                label: const Text('نسخ سلسلة التبعية'),
              ),
              if (!entry.owner || entry.parentId.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheet);
                    _move(tree, entry);
                  },
                  icon: const Icon(Icons.drive_file_move_outline),
                  label: const Text('نقل الفرع مع معاينة الأثر'),
                ),
              if (!tree.people) ...[
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(sheet);
                    _editUnit(entry: entry);
                  },
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('تعديل بيانات الوحدة'),
                ),
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(sheet);
                    _editUnit(parentId: entry.id);
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة وحدة تابعة'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _review(OrganizationSnapshot data) {
    final issues = [
      for (final tree in [data.units, data.people])
        for (final issue in tree.issues) (tree, issue),
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .72,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      'سلامة الهيكل',
                      style: Theme.of(sheet).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'هذه مراجعة للبيانات الحالية. لا يُصلح التطبيق أي علاقة أو يغيّر تبعية تلقائيًا.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: issues.isEmpty
                    ? const Center(
                        child: Text(
                          'لا توجد روابط مفقودة أو دائرية في الهيكل الحالي.',
                        ),
                      )
                    : ListView.builder(
                        itemCount: issues.length,
                        itemBuilder: (_, index) {
                          final (tree, issue) = issues[index];
                          return ListTile(
                            leading: const Icon(
                              Icons.link_off,
                              color: Colors.orange,
                            ),
                            title: Text(
                              tree.entries[issue.id]?.label ?? 'سجل غير مكتمل',
                            ),
                            subtitle: Text(
                              '${tree.people ? 'الأفراد' : 'الوحدات'} • ${issue.message}',
                            ),
                            trailing: tree.entries.containsKey(issue.id)
                                ? const Icon(Icons.chevron_left)
                                : null,
                            onTap: !tree.entries.containsKey(issue.id)
                                ? null
                                : () {
                                    Navigator.pop(sheet);
                                    _focusOn(tree, issue.id);
                                  },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _insights(OrganizationTree tree) {
    final ranked =
        tree.entries.values
            .where((e) => (tree.children[e.id]?.length ?? 0) > 0)
            .toList()
          ..sort(
            (a, b) => (tree.children[b.id]?.length ?? 0).compareTo(
              tree.children[a.id]?.length ?? 0,
            ),
          );
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(
                    'توازن الإشراف',
                    style: Theme.of(sheet).textTheme.titleLarge,
                  ),
                  const Text(
                    'ترتيب حسب عدد الارتباطات المباشرة، دون تقييم أو تغيير تلقائي للتوزيع.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            if (ranked.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('لم تُسجّل تبعيات مباشرة بعد.'),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final entry in ranked.take(12))
                    ListTile(
                      title: Text(entry.label),
                      subtitle: Text(
                        '${tree.children[entry.id]!.length} مباشر • ${tree.descendants(entry.id).length} في الفرع',
                      ),
                      trailing: const Icon(Icons.filter_center_focus),
                      onTap: () {
                        Navigator.pop(sheet);
                        _focusOn(tree, entry.id);
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _graph() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            _people ? const UserOrgChartScreen() : const OrgChartScreen(),
      ),
    );
    if (mounted) {
      try {
        await _reload();
      } catch (_) {
        _notice('تعذر تحديث الهيكل؛ أعد المحاولة.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => ScrollAwareScaffold(
    child: Scaffold(
      backgroundColor: const Color(0xFF101725),
      appBar: AppBar(
        title: const Text(
          'مركز الهيكل التنظيمي',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'تحديث الهيكل',
            onPressed: () async {
              try {
                await _reload();
              } catch (_) {}
            },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'الرسم الكامل والتصدير',
            onPressed: _graph,
            icon: const Icon(Icons.hub_outlined),
          ),
        ],
      ),
      body: FutureBuilder<OrganizationSnapshot>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off, size: 48),
                    const SizedBox(height: 12),
                    const Text(
                      'تعذر تحميل الهيكل. تحقق من الاتصال وصلاحية المالك.',
                    ),
                    TextButton(
                      onPressed: () async {
                        try {
                          await _reload();
                        } catch (_) {}
                      },
                      child: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
              ),
            );
          }
          final data = snapshot.data!,
              tree = _people ? data.people : data.units;
          final expanded = _people ? _expandedPeople : _expandedUnits;
          final rows = tree.rows(
            expanded: expanded,
            query: _query,
            focus: _focus,
            unassignedOnly: _unassigned,
          );
          final problems = data.units.issues.length + data.people.issues.length;
          final focus = tree.entries[_focus];
          return RefreshIndicator(
            onRefresh: _reload,
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _metric(
                                'الوحدات',
                                data.units.entries.length,
                                Icons.apartment,
                                () => _changeTab(false),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _metric(
                                'الأفراد',
                                data.people.entries.length,
                                Icons.groups_outlined,
                                () => _changeTab(true),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _metric(
                                'ملاحظات',
                                problems,
                                problems == 0
                                    ? Icons.verified_outlined
                                    : Icons.rule,
                                () => _review(data),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(
                                value: false,
                                label: Text('الوحدات'),
                                icon: Icon(Icons.account_tree_outlined),
                              ),
                              ButtonSegment(
                                value: true,
                                label: Text('الأفراد'),
                                icon: Icon(Icons.supervisor_account_outlined),
                              ),
                            ],
                            selected: {_people},
                            onSelectionChanged: (v) => _changeTab(v.first),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('organization-search'),
                          controller: _search,
                          onChanged: (v) => setState(() => _query = v),
                          decoration: InputDecoration(
                            hintText: _people
                                ? 'ابحث بالاسم أو البريد أو اللقب'
                                : 'ابحث عن وحدة أو اختصاص',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: _query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'مسح البحث',
                                    onPressed: () => setState(() {
                                      _query = '';
                                      _search.clear();
                                    }),
                                    icon: const Icon(Icons.close),
                                  ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              TextButton.icon(
                                onPressed: () => setState(
                                  () => expanded.addAll(tree.entries.keys),
                                ),
                                icon: const Icon(Icons.unfold_more),
                                label: const Text('توسيع الكل'),
                              ),
                              TextButton.icon(
                                onPressed: () =>
                                    setState(() => expanded.clear()),
                                icon: const Icon(Icons.unfold_less),
                                label: const Text('طي الكل'),
                              ),
                              TextButton.icon(
                                onPressed: () => _insights(tree),
                                icon: const Icon(Icons.insights_outlined),
                                label: const Text('توازن الإشراف'),
                              ),
                              if (_people)
                                FilterChip(
                                  label: const Text('دون مسؤول مسجّل'),
                                  selected: _unassigned,
                                  onSelected: (v) =>
                                      setState(() => _unassigned = v),
                                ),
                            ],
                          ),
                        ),
                        if (focus != null)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'فرع: ${focus.label}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              TextButton(
                                onPressed: () => setState(() => _focus = null),
                                child: const Text('عرض الهيكل كاملًا'),
                              ),
                            ],
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${rows.length} ظاهر من ${tree.entries.length} • ${tree.roots.length} مستوى رئيسي',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            if (!_people)
                              TextButton.icon(
                                onPressed: () => _editUnit(),
                                icon: const Icon(Icons.add),
                                label: const Text('وحدة جديدة'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                  sliver: SliverList(
                    key: const Key('organization-outline'),
                    delegate: SliverChildBuilderDelegate((_, index) {
                      if (rows.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(
                            child: Text(
                              'لا توجد نتائج مطابقة. غيّر البحث أو اعرض الهيكل كاملًا.',
                            ),
                          ),
                        );
                      }
                      final row = rows[index], entry = row.entry;
                      final childCount = tree.children[entry.id]?.length ?? 0;
                      final hasIssue = tree.issues.any((i) => i.id == entry.id);
                      return Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: (row.depth.clamp(0, 4) * 12).toDouble(),
                        ),
                        child: Card(
                          color: hasIssue
                              ? const Color(0xFF342A20)
                              : const Color(0xFF1A2639),
                          child: ListTile(
                            key: Key('organization-entry-${entry.id}'),
                            onTap: () => _details(tree, entry),
                            leading: childCount == 0
                                ? Icon(
                                    _people
                                        ? Icons.person_outline
                                        : Icons.apartment,
                                    color: _color(entry),
                                  )
                                : IconButton(
                                    tooltip: expanded.contains(entry.id)
                                        ? 'طي الفرع'
                                        : 'توسيع الفرع',
                                    onPressed: () => setState(() {
                                      if (!expanded.remove(entry.id)) {
                                        expanded.add(entry.id);
                                      }
                                    }),
                                    icon: Icon(
                                      expanded.contains(entry.id)
                                          ? Icons.expand_more
                                          : Icons.chevron_left,
                                      color: _color(entry),
                                    ),
                                  ),
                            title: Text(
                              entry.label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              [
                                if (row.depth > 4) 'عمق ${row.depth}',
                                if (entry.subtitle.isNotEmpty) entry.subtitle,
                                if (childCount > 0)
                                  '$childCount مباشر • ${(tree.subtreeSizes[entry.id] ?? 1) - 1} في الفرع',
                                if (entry.blocked) 'الحساب محظور',
                                if (hasIssue) 'تحتاج التبعية مراجعة',
                              ].join(' • '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Icon(
                              hasIssue
                                  ? Icons.warning_amber_rounded
                                  : Icons.more_horiz,
                              color: hasIssue ? Colors.orange : null,
                            ),
                          ),
                        ),
                      );
                    }, childCount: rows.isEmpty ? 1 : rows.length),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
  Widget _metric(String label, int count, IconData icon, VoidCallback onTap) =>
      Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            child: Column(
              children: [
                Icon(icon, color: Colors.orangeAccent),
                const SizedBox(height: 4),
                Text('$count', style: Theme.of(context).textTheme.titleLarge),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ),
      );
}

class _UnitEditor extends StatefulWidget {
  const _UnitEditor({
    required this.repository,
    this.entry,
    required this.parentId,
  });
  final OrganizationRepository repository;
  final OrganizationEntry? entry;
  final String parentId;
  @override
  State<_UnitEditor> createState() => _UnitEditorState();
}

class _UnitEditorState extends State<_UnitEditor> {
  late final _name = TextEditingController(text: widget.entry?.name ?? '');
  late final _role = TextEditingController(text: widget.entry?.subtitle ?? '');
  late final _notes = TextEditingController(
    text: widget.entry?.data['notes']?.toString() ?? '',
  );
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    _role.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.saveUnit(
        id: widget.entry?.id,
        name: _name.text,
        responsibility: _role.text,
        notes: _notes.text,
        parentId: widget.parentId,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e
              .toString()
              .replaceFirst('Bad state: ', '')
              .replaceFirst('Invalid argument(s): ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(
        widget.entry == null ? 'إضافة وحدة تنظيمية' : 'بيانات الوحدة',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              enabled: !_busy,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'اسم الوحدة'),
            ),
            TextField(
              controller: _role,
              enabled: !_busy,
              maxLength: 150,
              decoration: const InputDecoration(
                labelText: 'الاختصاص أو المسؤولية',
              ),
            ),
            TextField(
              controller: _notes,
              enabled: !_busy,
              maxLength: 1000,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'ملاحظات تنظيمية'),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'جارٍ الحفظ...' : 'حفظ الوحدة'),
        ),
      ],
    ),
  );
}

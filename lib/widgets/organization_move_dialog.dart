import 'package:flutter/material.dart';
import '../models/organization_tree.dart';
import '../services/organization_repository.dart';

Future<bool> showOrganizationMove(
  BuildContext context, {
  required OrganizationTree tree,
  required OrganizationEntry entry,
  required OrganizationRepository repository,
  String? proposedParentId,
  bool startAtPreview = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _MoveDialog(
        tree: tree,
        entry: entry,
        repository: repository,
        proposedParentId: proposedParentId,
        startAtPreview: startAtPreview,
      ),
    ) ??
    false;

class _MoveDialog extends StatefulWidget {
  const _MoveDialog({
    required this.tree,
    required this.entry,
    required this.repository,
    this.proposedParentId,
    this.startAtPreview = false,
  });
  final String? proposedParentId;
  final bool startAtPreview;
  final OrganizationTree tree;
  final OrganizationEntry entry;
  final OrganizationRepository repository;
  @override
  State<_MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<_MoveDialog> {
  String? _selected;
  String _query = '';
  bool _preview = false, _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _selected = widget.proposedParentId ?? widget.entry.parentId;
    _preview = widget.startAtPreview;
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.move(
        people: widget.tree.people,
        id: widget.entry.id,
        parentId: _selected ?? '',
        expectedParentId: widget.entry.parentId,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString().replaceFirst('Bad state: ', '');
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tree = widget.tree, entry = widget.entry;
    final excluded = {entry.id, ...tree.descendants(entry.id)};
    final choices =
        tree.entries.values
            .where(
              (p) =>
                  !entry.owner &&
                  !excluded.contains(p.id) &&
                  !p.blocked &&
                  p.matches(_query),
            )
            .toList()
          ..sort((a, b) => a.label.compareTo(b.label));
    final target = _selected == ''
        ? 'مستوى رئيسي'
        : tree.entries[_selected]?.label ?? 'اختر تبعية صالحة';
    final valid =
        _selected != null &&
        tree.canMove(entry.id, _selected!) &&
        _selected != entry.parentId;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(_preview ? 'معاينة النقل' : 'نقل ${entry.label}'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_preview) ...[
                Text(
                  'من: ${tree.entries[entry.parentId]?.label ?? (entry.parentId.isEmpty ? 'مستوى رئيسي' : 'ارتباط مفقود')}',
                ),
                const SizedBox(height: 12),
                Text(
                  'إلى: $target',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(
                  'يتبع هذا الفرع ${tree.descendants(entry.id).length} عنصرًا بحسب آخر تحديث. ستنتقل التبعية دون إعادة كتابة سجلات التابعين.',
                ),
                if (tree.people)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text('أدوار الحسابات وصلاحياتها لا تتغير بالنقل.'),
                  ),
              ] else ...[
                TextField(
                  key: const Key('org-parent-search'),
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    labelText: 'البحث عن تبعية جديدة',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                SizedBox(
                  height: 260,
                  child: ListView(
                    children: [
                      ListTile(
                        selected: _selected == '',
                        leading: Icon(
                          _selected == ''
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                        ),
                        title: const Text('مستوى رئيسي • دون تبعية'),
                        onTap: _busy
                            ? null
                            : () => setState(() => _selected = ''),
                      ),
                      for (final candidate in choices)
                        ListTile(
                          selected: _selected == candidate.id,
                          leading: Icon(
                            _selected == candidate.id
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                          ),
                          title: Text(
                            candidate.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(candidate.subtitle),
                          onTap: _busy
                              ? null
                              : () => setState(() => _selected = candidate.id),
                        ),
                    ],
                  ),
                ),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          if (_preview)
            TextButton(
              onPressed: _busy ? null : () => setState(() => _preview = false),
              child: const Text('تعديل الاختيار'),
            ),
          FilledButton(
            key: const Key('org-confirm-move'),
            onPressed: _busy || !valid
                ? null
                : _preview
                ? _save
                : () => setState(() => _preview = true),
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_preview ? 'تأكيد النقل' : 'معاينة الأثر'),
          ),
        ],
      ),
    );
  }
}

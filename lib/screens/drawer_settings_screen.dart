import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../utils/admin_access.dart';
import '../utils/drawer_catalog.dart';
import '../widgets/scroll_aware_scaffold.dart';

class DrawerSettingsScreen extends StatefulWidget {
  const DrawerSettingsScreen({super.key});
  @override
  State<DrawerSettingsScreen> createState() => _DrawerSettingsScreenState();
}

class _DrawerSettingsScreenState extends State<DrawerSettingsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true, _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final config = await ApiService().fetchAppConfig();
    if (mounted) {
      setState(() {
        _items = DrawerCatalog.parse(config['drawerItems']);
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AdminAccess.verify(ownerOnly: true);
      final saved = await ApiService().updateAppConfig({'drawerItems': _items});
      if (!saved) {
        throw StateError('تعذر حفظ القائمة. تحقق من الاتصال والصلاحيات.');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('حُفظت القائمة مع الحفاظ على صلاحيات الصفحات'),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _add() async {
    final available = DrawerCatalog.pages
        .where((page) => !_items.any((item) => item['route'] == page.route))
        .toList();
    final page = await showDialog<DrawerPage>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('إضافة صفحة إلى القائمة'),
        children: [
          for (final page in available)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, page),
              child: Text(page.title),
            ),
        ],
      ),
    );
    if (page != null && mounted) {
      setState(
        () => _items.add({
          'route': page.route,
          'label': page.title,
          'enabled': true,
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AdminAccess.isOwner(ApiService.currentUser)) {
      return const Scaffold(
        body: Center(child: Text('هذه الإعدادات للمالك فقط')),
      );
    }
    return ScrollAwareScaffold(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('تخصيص القائمة الجانبية'),
          actions: [
            IconButton(
              tooltip: 'استعادة القائمة الافتراضية',
              onPressed: _saving
                  ? null
                  : () => setState(() => _items = DrawerCatalog.defaults()),
              icon: const Icon(Icons.restore),
            ),
          ],
        ),
        floatingActionButton: _loading || _saving
            ? null
            : FloatingActionButton(
                onPressed: _add,
                tooltip: 'إضافة صفحة',
                child: const Icon(Icons.add),
              ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'عدّل الأسماء، اسحب لترتيب الأزرار، أو أضف أي صفحة متاحة. كل مستخدم يرى الصفحات المصرح له بها فقط. خط القائمة: Cairo.',
                      style: TextStyle(fontFamily: 'Cairo'),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.only(bottom: 90),
                      itemCount: _items.length,
                      onReorderItem: _saving
                          ? (_, _) {}
                          : (oldIndex, newIndex) => setState(() {
                              _items.insert(
                                newIndex,
                                _items.removeAt(oldIndex),
                              );
                            }),
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        return Card(
                          key: ValueKey(item['route']),
                          child: ListTile(
                            leading: Switch(
                              value: item['enabled'] == true,
                              onChanged: _saving
                                  ? null
                                  : (value) =>
                                        setState(() => item['enabled'] = value),
                            ),
                            title: TextFormField(
                              key: ValueKey(
                                '${item['route']}_${item['label']}_name',
                              ),
                              initialValue: item['label'],
                              maxLength: 60,
                              style: const TextStyle(fontFamily: 'Cairo'),
                              decoration: const InputDecoration(
                                labelText: 'اسم الزر',
                                counterText: '',
                              ),
                              onChanged: (value) =>
                                  item['label'] = value.trim().isEmpty
                                  ? DrawerCatalog.find(item['route'])!.title
                                  : value.trim(),
                            ),
                            subtitle: Text(
                              DrawerCatalog.find(item['route'])!.title,
                            ),
                            trailing: IconButton(
                              tooltip: 'إزالة من القائمة',
                              onPressed: _saving
                                  ? null
                                  : () =>
                                        setState(() => _items.removeAt(index)),
                              icon: const Icon(Icons.remove_circle_outline),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(_saving ? 'جارٍ الحفظ…' : 'حفظ القائمة'),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

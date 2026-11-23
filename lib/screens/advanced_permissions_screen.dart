import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'package:flutter/material.dart';
import '../models/permission_audience.dart';
import '../models/personnel_report_entry.dart';
import '../services/api_service.dart';
import '../utils/app_permissions.dart';

class AdvancedPermissionsScreen extends StatefulWidget {
  const AdvancedPermissionsScreen({super.key, this.apiService});
  final ApiService? apiService;
  @override
  State<AdvancedPermissionsScreen> createState() =>
      _AdvancedPermissionsScreenState();
}

class _AdvancedPermissionsScreenState extends State<AdvancedPermissionsScreen> {
  late final ApiService _api = widget.apiService ?? ApiService();
  List<Map<String, dynamic>> _users = [];
  String _permission = AppPermissions.viewTrainings;
  String _scope = 'liwa:third';
  String _status = 'all';
  bool _includeAdmins = false;
  bool _enable = true;
  bool _busy = true;
  String? _error;
  String? _result;

  AppPermissionItem get _item => AppPermissions.allPermissions.firstWhere(
    (item) => item.key == _permission,
  );
  List<Map<String, dynamic>> get _targets =>
      _users
          .where(
            (user) =>
                PermissionAudience.eligible(
                  user,
                  includeAdmins: _includeAdmins,
                ) &&
                PermissionAudience.matches(user, _scope),
          )
          .toList()
        ..sort(
          (a, b) => PersonnelReportEntry(
            a,
          ).name.compareTo(PersonnelReportEntry(b).name),
        );
  bool _enabled(Map<String, dynamic> user) =>
      PermissionAudience.enabled(user, _permission);
  List<Map<String, dynamic>> get _visible => _targets
      .where(
        (user) => _status == 'all' || (_status == 'enabled') == _enabled(user),
      )
      .toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final users = await _api.previewPermissionAudience();
      if (mounted) setState(() => _users = users);
    } catch (_) {
      if (mounted) {
        setState(() {
          _users = [];
          _error =
              'تعذّر تحميل الحسابات. تحقّق من الاتصال وصلاحية المالك ثم حدّث القائمة.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    final permission = _permission, scope = _scope;
    final enable = _enable, includeAdmins = _includeAdmins;
    final candidates = _targets
        .where((user) => _enabled(user) != enable)
        .toList();
    if (candidates.isEmpty || _busy) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(enable ? 'تأكيد تفعيل الصلاحية' : 'تأكيد تعطيل الصلاحية'),
        content: Text(
          'الصلاحية: ${_item.title}\nالجهة: ${PermissionAudience.scopes[scope]}\nعدد الحسابات المطلوب تغييرها: ${candidates.length}\n\nستتغير هذه الصلاحية فقط للحسابات المعروضة وقت المعاينة. بقية الصلاحيات والأدوار محفوظة، وحسابات المالك مستثناة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('تأكيد التطبيق'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final result = await _api.updateBulkPermissions(
        targetType: 'unit',
        targetValue: scope,
        includeAdmins: includeAdmins,
        permissions: {permission: enable},
        expectedUserIds: [for (final user in candidates) user['uid'] as String],
      );
      if (mounted) {
        setState(
          () => _result =
              'اكتمل التحديث: ${result['updatedCount']} حساب. الحسابات المطابقة مسبقًا أو التي تغيرت تبعيتها لم تُعدّل.',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      // Refresh even after a partial multi-batch failure; never display stale counts.
      try {
        final users = await _api.previewPermissionAudience();
        if (mounted) setState(() => _users = users);
      } catch (_) {
        if (mounted) {
          setState(() {
            _users = [];
            _error =
                '${_error ?? ''}\nتعذّر تحديث المعاينة. حدّث القائمة قبل أي عملية أخرى.';
          });
        }
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _section(String title, List<Widget> children) => Card(
    margin: const EdgeInsets.only(bottom: 16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final targets = _targets;
    final enabled = targets.where(_enabled).length;
    final visible = _visible;
    final changes = targets.where((user) => _enabled(user) != _enable).length;
    return ScrollAwareScaffold(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('إدارة الصلاحيات حسب الجهات'),
          actions: [
            IconButton(
              tooltip: 'تحديث الحسابات',
              onPressed: _busy ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF123348), Color(0xFF176D70)],
                      ),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.admin_panel_settings_outlined,
                          color: Color(0xFFFFCC70),
                          size: 36,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'صلاحية واحدة، تحكّم بكل الجهة',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 25,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'اختر الصلاحية ثم الوحدة، راجع الأعداد والأسماء، وطبّق التفعيل أو التعطيل دون تعديل الحسابات واحدًا واحدًا.',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  if (_busy) const LinearProgressIndicator(),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  if (_result != null)
                    Card(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(_result!),
                      ),
                    ),
                  _section('1. ما الصلاحية التي تريد ضبطها؟', [
                    DropdownButtonFormField<String>(
                      initialValue: _permission,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'الصلاحية',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final item in AppPermissions.allPermissions)
                          DropdownMenuItem(
                            value: item.key,
                            child: Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _busy
                          ? null
                          : (value) => setState(() {
                              _permission = value!;
                              _result = null;
                            }),
                    ),
                  ]),
                  _section('2. لمن تظهر هذه الصلاحية؟', [
                    Wrap(
                      spacing: 8,
                      runSpacing: 10,
                      children: [
                        for (final scope in PermissionAudience.scopes.entries)
                          ChoiceChip(
                            label: Text(
                              '${scope.value} (${_users.where((user) => PermissionAudience.eligible(user, includeAdmins: _includeAdmins) && PermissionAudience.matches(user, scope.key)).length})',
                            ),
                            selected: _scope == scope.key,
                            onSelected: _busy
                                ? null
                                : (_) => setState(() {
                                    _scope = scope.key;
                                    _result = null;
                                  }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('شمول حسابات المديرين أيضًا'),
                      subtitle: const Text(
                        'حسابات المالك مستثناة دائمًا. صلاحيات الإدارة الممنوحة بالدور لا تُلغى بهذا الخيار.',
                      ),
                      value: _includeAdmins,
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _includeAdmins = value),
                    ),
                  ]),
                  _section('3. معاينة الحالة الحالية', [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        Chip(
                          avatar: const Icon(Icons.people_outline),
                          label: Text('المستهدفون: ${targets.length}'),
                        ),
                        Chip(
                          avatar: const Icon(
                            Icons.check_circle_outline,
                            color: Colors.teal,
                          ),
                          label: Text('مفعّلة في الإعدادات: $enabled'),
                        ),
                        Chip(
                          avatar: const Icon(
                            Icons.block_outlined,
                            color: Colors.orange,
                          ),
                          label: Text(
                            'معطّلة في الإعدادات: ${targets.length - enabled}',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final status in {
                          'all': 'الكل',
                          'enabled': 'المفعّلة لديهم',
                          'disabled': 'المعطّلة لديهم',
                        }.entries)
                          ChoiceChip(
                            label: Text(status.value),
                            selected: _status == status.key,
                            onSelected: _busy
                                ? null
                                : (_) => setState(() => _status = status.key),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'المعاينة تعرض إعداد الصلاحية. قد يمنح دور المدير أو المدرب بعض الوصول بصرف النظر عن هذا الإعداد. فلتر المعاينة لا يغيّر نطاق التطبيق.',
                    ),
                    const SizedBox(height: 12),
                    if (visible.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('لا توجد حسابات مطابقة.'),
                      )
                    else
                      SizedBox(
                        height: 300,
                        child: ListView.builder(
                          itemCount: visible.length,
                          itemBuilder: (context, index) {
                            final user = visible[index],
                                entry = PersonnelReportEntry(visible[index]);
                            return ListTile(
                              leading: Icon(
                                _enabled(user)
                                    ? Icons.check_circle
                                    : Icons.remove_circle_outline,
                                color: _enabled(user)
                                    ? Colors.teal
                                    : Colors.orange,
                              ),
                              title: Text(entry.name),
                              subtitle: Text('${entry.unit} • ${entry.role}'),
                              trailing: Text(
                                _enabled(user) ? 'مفعّلة' : 'معطّلة',
                              ),
                            );
                          },
                        ),
                      ),
                  ]),
                  _section('4. اختر الإجراء وطبّقه', [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: true,
                          icon: Icon(Icons.check_circle_outline),
                          label: Text('تفعيل'),
                        ),
                        ButtonSegment(
                          value: false,
                          icon: Icon(Icons.block),
                          label: Text('تعطيل'),
                        ),
                      ],
                      selected: {_enable},
                      onSelectionChanged: _busy
                          ? null
                          : (values) => setState(() => _enable = values.single),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'سيُعدَّل $changes حساب من أصل ${targets.length} في ${PermissionAudience.scopes[_scope]}. الحسابات المطابقة مسبقًا لن تتغير.',
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'التطبيق جماعي على الحسابات الحالية فقط؛ الحسابات التي تُضاف مستقبلًا لا ترث هذا التعديل تلقائيًا. لا تتغير الأدوار أو حالة الحظر أو بقية الصلاحيات.',
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _busy || changes == 0 ? null : _apply,
                      icon: const Icon(Icons.verified_user_outlined),
                      label: Text(
                        '${_enable ? 'تفعيل' : 'تعطيل'} الصلاحية لـ $changes حساب',
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../utils/admin_access.dart';
import '../services/api_service.dart';
import '../services/device_identity.dart';
import '../widgets/block_confirmation_dialog.dart';
import 'package:flutter/material.dart';

class UserBlockingScreen extends StatefulWidget {
  const UserBlockingScreen({super.key, this.apiService});
  final ApiService? apiService;
  @override
  State<UserBlockingScreen> createState() => _UserBlockingScreenState();
}

typedef _BlockData = ({List<dynamic> users, Set<String> devices});

class _UserBlockingScreenState extends State<UserBlockingScreen> {
  late final ApiService _api = widget.apiService ?? ApiService();
  late Future<_BlockData> _data;
  final Set<String> _pending = {};
  final Set<String> _executing = {};
  int _filter = 0;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _data = _load();
  }

  Future<_BlockData> _load() async {
    final result = await Future.wait<dynamic>([
      _api.getUsers(forceRefresh: true),
      _api.blockedAcademyDeviceIds(),
    ]);
    return (
      users: result[0] as List<dynamic>,
      devices: result[1] as Set<String>,
    );
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _data = future);
    await future;
  }

  Future<void> _change(
    Map<String, dynamic> user,
    bool block, {
    bool device = false,
  }) async {
    if (AdminAccess.isOwner(user)) return;
    final uid = (user['uid'] ?? user['id'] ?? '').toString();
    final id = device ? user['lastDeviceId']?.toString() ?? '' : uid;
    final key = '${device ? 'device' : 'user'}:$id';
    if (id.isEmpty || _pending.contains(key)) return;
    setState(() => _pending.add(key));
    try {
      final reason = await confirmBlockAction(
        context,
        name: user['displayName']?.toString() ?? 'الحساب',
        block: block,
        device: device,
      );
      if (reason == null || !mounted) return;
      setState(() => _executing.add(key));
      if (device) {
        await _api.setDeviceBlocked(id, block, reason: reason);
      } else {
        await _api.setUserBlocked(uid, block, reason: reason);
      }
      if (!mounted) return;
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              block ? 'تم الحظر وتحديث القائمة' : 'تم فك الحظر وتحديث القائمة',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تعذر إتمام العملية: ${error.toString().replaceFirst('Bad state: ', '')}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _pending.remove(key);
          _executing.remove(key);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => ScrollAwareScaffold(
    child: Scaffold(
      backgroundColor: const Color(0xFF111318),
      appBar: AppBar(
        title: const Text('إدارة حظر المستخدمين'),
        actions: [
          IconButton(
            tooltip: 'تحديث القائمة',
            onPressed: _pending.isEmpty
                ? () async {
                    try {
                      await _refresh();
                    } catch (_) {}
                  }
                : null,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<_BlockData>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'تعذر تحميل الحسابات. تحقق من الاتصال وصلاحية المالك.',
                  ),
                  TextButton(
                    onPressed: () async {
                      try {
                        await _refresh();
                      } catch (_) {}
                    },
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            );
          }
          final data = snapshot.data!;
          final blocked = data.users
              .where(
                (u) =>
                    u['isBlocked'] == true &&
                    !AdminAccess.isOwner(Map<String, dynamic>.from(u)),
              )
              .length;
          final users = data.users
              .map((u) => Map<String, dynamic>.from(u))
              .where((u) {
                final isBlocked =
                    u['isBlocked'] == true && !AdminAccess.isOwner(u);
                final matchesFilter =
                    _filter == 0 || (_filter == 1 ? isBlocked : !isBlocked);
                final name = '${u['displayName'] ?? ''} ${u['email'] ?? ''}'
                    .toLowerCase();
                return matchesFilter && name.contains(_search.toLowerCase());
              })
              .toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      'حسابات محظورة: $blocked • أجهزة محظورة: ${data.devices.length}',
                      key: const Key('blocking-counts'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('blocking-search'),
                      onChanged: (v) => setState(() => _search = v.trim()),
                      decoration: const InputDecoration(
                        labelText: 'البحث بالاسم أو البريد',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (index, label) in [
                          'الكل',
                          'محظورون',
                          'نشطون',
                        ].indexed)
                          ChoiceChip(
                            label: Text(label),
                            selected: _filter == index,
                            onSelected: (_) => setState(() => _filter = index),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: users.isEmpty ? 1 : users.length,
                    itemBuilder: (context, index) {
                      if (users.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: Text('لا توجد حسابات مطابقة')),
                        );
                      }
                      final user = users[index];
                      final uid = (user['uid'] ?? user['id']).toString();
                      final device = user['lastDeviceId']?.toString() ?? '';
                      final protected = AdminAccess.isOwner(user);
                      final isBlocked = user['isBlocked'] == true && !protected;
                      final deviceBlocked = data.devices.contains(device);
                      final busy = _executing.contains('user:$uid');
                      final deviceBusy = _executing.contains('device:$device');
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(
                                protected
                                    ? Icons.verified_user
                                    : isBlocked
                                    ? Icons.block
                                    : Icons.person,
                                color: protected
                                    ? Colors.amber
                                    : isBlocked
                                    ? Colors.redAccent
                                    : Colors.green,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      user['displayName']?.toString() ??
                                          'حساب بلا اسم',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      user['email']?.toString() ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      protected
                                          ? 'مالك • محمي من الحظر'
                                          : isBlocked
                                          ? 'الحساب محظور'
                                          : 'الحساب نشط',
                                      style: TextStyle(
                                        color: isBlocked
                                            ? Colors.redAccent
                                            : Colors.green,
                                      ),
                                    ),
                                    if (deviceBlocked)
                                      const Text(
                                        'الجهاز محظور',
                                        style: TextStyle(color: Colors.orange),
                                      ),
                                  ],
                                ),
                              ),
                              if (busy)
                                const SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              else
                                Switch(
                                  key: Key('block-user-$uid'),
                                  value: !isBlocked,
                                  onChanged:
                                      protected ||
                                          _pending.contains('user:$uid')
                                      ? null
                                      : (enabled) => _change(user, !enabled),
                                ),
                              if (deviceBusy)
                                const SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              else
                                IconButton(
                                  key: Key('block-device-$uid'),
                                  tooltip: !DeviceIdentity.isScoped(device)
                                      ? 'يظهر الجهاز بعد دخول الحساب بالنسخة المحدثة'
                                      : deviceBlocked
                                      ? 'فك حظر الجهاز'
                                      : 'حظر الجهاز',
                                  onPressed:
                                      protected ||
                                          !DeviceIdentity.isScoped(device)
                                      ? null
                                      : () => _change(
                                          user,
                                          !deviceBlocked,
                                          device: true,
                                        ),
                                  icon: Icon(
                                    deviceBlocked
                                        ? Icons.phonelink_erase
                                        : Icons.phonelink_lock,
                                    color: deviceBlocked ? Colors.orange : null,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

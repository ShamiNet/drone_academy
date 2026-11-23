import 'package:flutter/material.dart';
import '../models/chat_audience.dart';
import '../models/permission_audience.dart';
import '../services/api_service.dart';
import '../services/chat_service.dart';
import '../widgets/scroll_aware_scaffold.dart';

class ChatPeoplePicker extends StatefulWidget {
  const ChatPeoplePicker({
    super.key,
    this.initial = const {},
    this.single = false,
    this.includeGroups = false,
    this.locked = const {},
    this.users,
  });
  final Set<String> initial, locked;
  final Future<List<dynamic>>? users;
  final bool single, includeGroups;
  @override
  State<ChatPeoplePicker> createState() => _ChatPeoplePickerState();
}

class _ChatPeoplePickerState extends State<ChatPeoplePicker> {
  late final Future<List<dynamic>> _users =
      widget.users ?? ApiService().getUsers();
  late final Set<String> _selected = {...widget.initial, ...widget.locked};
  final _filters = <String, String>{};
  String _scope = 'all', _search = '';
  static const _labels = {
    'role': 'صفة المستخدم',
    'rank': 'الرتبة / الصفة',
    'level': 'المستوى',
    'division': 'السرية / القسم',
    'affiliation': 'التبعية',
    'groupName': 'اسم المجموعة',
  };
  @override
  Widget build(BuildContext context) => ScrollAwareScaffold(
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.single ? 'محادثة فردية' : 'اختيار الأعضاء'),
        actions: [
          if (!widget.single)
            TextButton(
              onPressed: _selected.isEmpty
                  ? null
                  : () => Navigator.pop(context, _selected),
              child: Text('اعتماد (${_selected.length})'),
            ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _users,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text(
                'تعذر تحميل المستخدمين؛ تحقق من الاتصال وأعد فتح الصفحة.',
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snapshot.data!
              .whereType<Map>()
              .map((user) => Map<String, dynamic>.from(user))
              .where(ChatAudience.eligible)
              .where(
                (user) =>
                    !widget.single ||
                    ChatAudience.uid(user) !=
                        (ApiService.currentUser?['uid'] ??
                            ApiService.currentUser?['id']),
              )
              .toList();
          final filtered = all
              .where(
                (user) => ChatAudience.matches(
                  user,
                  scope: _scope,
                  filters: _filters,
                  search: _search,
                ),
              )
              .toList();
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    if (widget.includeGroups)
                      StreamBuilder(
                        stream: ChatService().inbox(),
                        builder: (context, snapshot) {
                          final groups =
                              snapshot.data?.docs
                                  .where((doc) => doc.data()['type'] == 'group')
                                  .toList() ??
                              [];
                          return Padding(
                            padding: const EdgeInsets.all(8),
                            child: DropdownButtonFormField<String>(
                              decoration: const InputDecoration(
                                labelText: 'أو اختيار أعضاء مجموعة دردشة',
                              ),
                              items: [
                                for (final group in groups)
                                  DropdownMenuItem(
                                    value: group.id,
                                    child: Text(
                                      group.data()['title'].toString(),
                                    ),
                                  ),
                              ],
                              onChanged: (id) {
                                if (id != null) {
                                  setState(
                                    () => _selected.addAll(
                                      List<String>.from(
                                        groups
                                            .firstWhere((doc) => doc.id == id)
                                            .data()['members'],
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          );
                        },
                      ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: TextField(
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'ابحث بالاسم أو اللقب أو البريد',
                        ),
                        onChanged: (value) => setState(() => _search = value),
                      ),
                    ),
                    ExpansionTile(
                      title: Text(
                        'تصفية الأعضاء · ${filtered.length} حساب مطابق',
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: DropdownButtonFormField<String>(
                            initialValue: _scope,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'اللواء / المركزية',
                            ),
                            items: [
                              for (final entry
                                  in PermissionAudience.scopes.entries)
                                DropdownMenuItem(
                                  value: entry.key,
                                  child: Text(entry.value),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => _scope = value ?? 'all'),
                          ),
                        ),
                        Wrap(
                          children: [
                            for (final field in _labels.entries)
                              SizedBox(
                                width: 180,
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    decoration: InputDecoration(
                                      labelText: field.value,
                                    ),
                                    initialValue: _filters[field.key] ?? '',
                                    items: [
                                      const DropdownMenuItem(
                                        value: '',
                                        child: Text('الكل'),
                                      ),
                                      for (final value
                                          in (all
                                              .map(
                                                (user) => ChatAudience.value(
                                                  user,
                                                  field.key,
                                                ),
                                              )
                                              .where(
                                                (value) => value.isNotEmpty,
                                              )
                                              .toSet()
                                              .toList()
                                            ..sort()))
                                        DropdownMenuItem(
                                          value: value,
                                          child: Text(
                                            value,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                    onChanged: (value) => setState(
                                      () => _filters[field.key] = value ?? '',
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    if (!widget.single)
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton(
                            onPressed: () => setState(
                              () => _selected.addAll(
                                filtered.map(ChatAudience.uid),
                              ),
                            ),
                            child: const Text('اختيار جميع المطابقين'),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _selected.clear();
                              _selected.addAll(widget.locked);
                            }),
                            child: const Text('إلغاء الاختيار'),
                          ),
                          Text('المحدد: ${_selected.length}'),
                        ],
                      ),
                    if (!widget.single && _selected.isNotEmpty)
                      SizedBox(
                        height: 44,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final id in _selected)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: InputChip(
                                  label: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 150,
                                    ),
                                    child: Text(
                                      snapshot.data!
                                              .whereType<Map>()
                                              .where(
                                                (user) =>
                                                    (user['uid'] ??
                                                        user['id']) ==
                                                    id,
                                              )
                                              .map(
                                                (user) =>
                                                    (user['displayName'] ??
                                                            user['email'] ??
                                                            id)
                                                        .toString(),
                                              )
                                              .firstOrNull ??
                                          id,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  onDeleted: widget.locked.contains(id)
                                      ? null
                                      : () => setState(
                                          () => _selected.remove(id),
                                        ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        'تُعتمد العضوية بالأسماء المحددة وقت الحفظ؛ تغيّر بيانات الحساب لاحقًا لا يغيّر عضويته تلقائيًا.',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
              SliverList.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final user = filtered[index], id = ChatAudience.uid(user);
                  final name =
                      (user['displayName'] ?? user['email'] ?? 'مستخدم')
                          .toString();
                  if (widget.single) {
                    return ListTile(
                      title: Text(name),
                      subtitle: Text(
                        PermissionAudience.scopes[PermissionAudience.unitKey(
                              user,
                            )] ??
                            '',
                      ),
                      onTap: () => Navigator.pop(context, {id}),
                    );
                  }
                  return CheckboxListTile(
                    value: _selected.contains(id),
                    title: Text(name),
                    subtitle: Text(
                      '${PermissionAudience.scopes[PermissionAudience.unitKey(user)] ?? ''} · المستوى ${user['level'] ?? 'غير محدد'}',
                    ),
                    onChanged: widget.locked.contains(id)
                        ? null
                        : (checked) => setState(() {
                            if (checked == true) {
                              _selected.add(id);
                            } else {
                              _selected.remove(id);
                            }
                          }),
                  );
                },
              ),
            ],
          );
        },
      ),
    ),
  );
}

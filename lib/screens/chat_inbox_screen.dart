import '../widgets/chat_text_dialog.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/chat_service.dart';
import '../utils/admin_access.dart';
import '../widgets/scroll_aware_scaffold.dart';
import 'chat_people_picker.dart';
import 'chat_room_screen.dart';
import 'urgent_call_screen.dart';

class ChatInboxScreen extends StatefulWidget {
  const ChatInboxScreen({super.key});
  @override
  State<ChatInboxScreen> createState() => _ChatInboxScreenState();
}

class _ChatInboxScreenState extends State<ChatInboxScreen> {
  late final _chat = ChatService();
  late final _inbox = _chat.inbox();
  late final _users = ApiService().getUsers();
  String _search = '';
  Future<void> _create(bool group) async {
    final selected = await Navigator.push<Set<String>>(
      context,
      MaterialPageRoute(builder: (_) => ChatPeoplePicker(single: !group)),
    );
    if (selected == null || selected.isEmpty || !mounted) return;
    String? title;
    if (group) {
      title = await showDialog<String>(
        context: context,
        builder: (_) => ChatTextDialog(
          title: 'اسم المجموعة',
          maxLength: 80,
          helper: '${selected.length} عضو محدد، ويُضاف منشئ المجموعة تلقائيًا',
        ),
      );
      if (title == null || title.isEmpty || !mounted) return;
    }
    try {
      final id = group
          ? await _chat.group(title!, selected.toList())
          : await _chat.direct(selected.single);
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ChatRoomScreen(chatId: id)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('تعذر إنشاء المحادثة: $e')));
      }
    }
  }

  String _chatTitle(Map<String, dynamic> data, Map<String, String> names) {
    if (data['type'] == 'group') return data['title'].toString();
    final peer = List<String>.from(
      data['members'],
    ).firstWhere((id) => id != _chat.uid, orElse: () => _chat.uid);
    final fresh = names[peer]?.trim();
    if (fresh != null && fresh.isNotEmpty) return fresh;
    return (data['memberNames'] as Map?)?[peer]?.toString() ?? 'محادثة فردية';
  }

  @override
  Widget build(BuildContext context) {
    final owner = AdminAccess.isOwner(ApiService.currentUser);
    return ScrollAwareScaffold(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('دردشة الأكاديمية'),
          actions: [
            if (owner)
              IconButton(
                tooltip: 'نداء عاجل',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const UrgentCallScreen()),
                ),
                icon: const Icon(Icons.campaign_outlined),
              ),
            if (owner)
              IconButton(
                tooltip: 'إنشاء مجموعة',
                onPressed: () => _create(true),
                icon: const Icon(Icons.group_add_outlined),
              ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: 'محادثة فردية جديدة',
          onPressed: () => _create(false),
          child: const Icon(Icons.add_comment_outlined),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                onChanged: (value) => setState(() => _search = value),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'ابحث عن محادثة',
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<dynamic>>(
                future: _users,
                builder: (context, users) {
                  final names = <String, String>{
                    for (final user in users.data ?? [])
                      (user['uid'] ?? user['id']).toString():
                          (user['displayName'] ?? user['email'] ?? 'مستخدم')
                              .toString(),
                  };
                  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _inbox,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text(
                            'تعذر تحميل الدردشة. تحقق من الاتصال وصلاحية الحساب.',
                          ),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final docs = snapshot.data!.docs.toList()
                        ..sort(
                          (a, b) =>
                              ((b.data()['updatedAt'] as Timestamp?)
                                          ?.millisecondsSinceEpoch ??
                                      0)
                                  .compareTo(
                                    (a.data()['updatedAt'] as Timestamp?)
                                            ?.millisecondsSinceEpoch ??
                                        0,
                                  ),
                        );
                      final filtered = docs.where((doc) {
                        final data = doc.data();
                        final title = _chatTitle(data, names);
                        return title.toLowerCase().contains(
                          _search.toLowerCase(),
                        );
                      }).toList();
                      if (filtered.isEmpty) {
                        return const Center(
                          child: Text(
                            'لا توجد محادثات بعد. ابدأ محادثة فردية، أو اطلب من المشرف إضافتك إلى مجموعة.',
                          ),
                        );
                      }
                      return ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final doc = filtered[index], data = doc.data();
                          final group = data['type'] == 'group';
                          final title = _chatTitle(data, names);
                          return ListTile(
                            leading: CircleAvatar(
                              child: Icon(
                                group
                                    ? Icons.groups_outlined
                                    : Icons.person_outline,
                              ),
                            ),
                            title: Text(title),
                            subtitle: Text(
                              data['lastMessage']?.toString() ??
                                  (group
                                      ? '${(data['members'] as List).length} أعضاء'
                                      : 'ابدأ المحادثة'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ChatRoomScreen(
                                  chatId: doc.id,
                                  directTitle: title,
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

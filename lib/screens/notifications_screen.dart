import 'chat_room_screen.dart';
import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import '../widgets/context_actions.dart';
// lib/screens/notifications_screen.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../widgets/browser_push_menu.dart';
import 'package:drone_academy/screens/manage_tasks_screen.dart';
import 'package:drone_academy/screens/my_tasks_screen.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:drone_academy/utils/app_notifications.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final Color _bgColor = const Color(0xFF0F172A);
  final Color _cardColor = const Color(0xFF1E2230);
  final Color _primaryColor = const Color(0xFFFF9800);

  String? get _uid =>
      (ApiService.currentUser?['uid'] ?? ApiService.currentUser?['id'])
          ?.toString();

  IconData _iconForType(String type) {
    switch (type) {
      case 'new_task':
        return Icons.assignment_add;
      case 'task_progress':
        return Icons.trending_up;
      case 'task_completed':
        return Icons.celebration;
      case 'task_overdue':
      case 'user_overdue':
        return Icons.warning_amber_rounded;
      case 'broadcast':
        return Icons.campaign;
      default:
        return Icons.notifications;
    }
  }

  Color _colorForType(String type) {
    switch (type) {
      case 'new_task':
        return Colors.blueAccent;
      case 'task_progress':
        return Colors.cyanAccent;
      case 'task_completed':
        return Colors.green;
      case 'task_overdue':
      case 'user_overdue':
        return Colors.redAccent;
      case 'broadcast':
        return _primaryColor;
      default:
        return Colors.white70;
    }
  }

  Future<void> _markAsRead(DocumentSnapshot doc) async {
    if (doc.get('isRead') == true) return;
    await doc.reference.update({'isRead': true});
  }

  Future<void> _markAllAsRead(List<QueryDocumentSnapshot> docs) async {
    final unread = docs.where((d) => d.get('isRead') != true).toList();
    if (unread.isEmpty) return;
    final batch = FirebaseFirestore.instance.batch();
    for (final doc in unread) {
      batch.update(doc.reference, {'isRead': true});
    }
    await batch.commit();
  }

  Future<void> _deleteAllNotifications(List<QueryDocumentSnapshot> docs) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _cardColor,
        title: const Text(
          'مسح الإشعارات',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'هل أنت متأكد من حذف كافة الإشعارات الخاصة بك؟',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'تأكيد الحذف',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
      if (mounted) {
        AppNotifications.showSuccess(context, 'تم حذف كافة الإشعارات');
      }
    }
  }

  void _handleNotificationTap(Map<String, dynamic> data) {
    final notifData = Map<String, dynamic>.from(data['data'] ?? {});
    if (notifData['type'] == 'academy_chat') {
      final id = notifData['chatId'];
      if (id is String && id.isNotEmpty && !id.contains('/')) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ChatRoomScreen(chatId: id)),
        );
      }
      return;
    }
    if (notifData['type'] == 'academy_call') {
      Navigator.pushNamed(context, '/chats');
      return;
    }
    final taskId = notifData['taskId'];
    if (taskId == null) return;

    final role = (ApiService.currentUser?['role'] ?? '').toString();
    if (role == 'owner' || role == 'admin') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const ManageTasksScreen()),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const MyTasksScreen()),
      );
    }
  }

  String _formatTime(Timestamp? timestamp) {
    if (timestamp == null) return '';
    final date = timestamp.toDate();
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    if (diff.inDays < 7) return 'منذ ${diff.inDays} يوم';
    return DateFormat('yyyy-MM-dd HH:mm').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          title: const Text(
            'مركز الإشعارات',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          backgroundColor: _cardColor,
          iconTheme: const IconThemeData(color: Colors.white),
          actions: [
            if (kIsWeb && uid != null) const BrowserPushMenu(),
            if (uid != null)
              StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('user_notifications')
                    .where('uid', isEqualTo: uid)
                    .snapshots(),
                builder: (context, snapshot) {
                  final docs = snapshot.data?.docs ?? [];
                  if (docs.isEmpty) return const SizedBox();
                  return Row(
                    children: [
                      IconButton(
                        tooltip: 'تعليم الكل كمقروء',
                        icon: const Icon(Icons.done_all, color: Colors.white70),
                        onPressed: () => _markAllAsRead(docs),
                      ),
                      IconButton(
                        tooltip: 'حذف جميع الإشعارات',
                        icon: const Icon(
                          Icons.delete_sweep,
                          color: Colors.redAccent,
                        ),
                        onPressed: () => _deleteAllNotifications(docs),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
        body: uid == null
            ? const Center(
                child: Text(
                  'يجب تسجيل الدخول لعرض الإشعارات',
                  style: TextStyle(color: Colors.white70),
                ),
              )
            : StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('user_notifications')
                    .where('uid', isEqualTo: uid)
                    .orderBy('createdAt', descending: true)
                    .limit(100)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return Center(
                      child: CircularProgressIndicator(color: _primaryColor),
                    );
                  }

                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'خطأ في تحميل الإشعارات: ${snapshot.error}',
                        style: const TextStyle(color: Colors.white70),
                        textAlign: TextAlign.center,
                      ),
                    );
                  }

                  final docs = snapshot.data?.docs ?? [];

                  if (docs.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.notifications_off_outlined,
                            size: 80,
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'لا توجد إشعارات حالياً',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 18,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final doc = docs[index];
                      final data = doc.data() as Map<String, dynamic>;
                      final type = (data['data']?['type'] ?? '').toString();
                      final isRead = data['isRead'] == true;

                      return Dismissible(
                        key: Key(doc.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.only(left: 20),
                          decoration: BoxDecoration(
                            color: Colors.red.shade900,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.delete, color: Colors.white),
                        ),
                        onDismissed: (_) => doc.reference.delete(),
                        child: Card(
                          color: isRead
                              ? _cardColor
                              : _cardColor.withValues(alpha: 0.85),
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: isRead
                                ? BorderSide.none
                                : BorderSide(
                                    color: _primaryColor.withValues(alpha: 0.4),
                                  ),
                          ),
                          child: GestureDetector(
                            onSecondaryTapUp: (details) => showContextActions(
                              context,
                              details.globalPosition,
                              [
                                (
                                  label: 'فتح الإشعار',
                                  icon: Icons.open_in_new,
                                  run: () {
                                    _markAsRead(doc);
                                    _handleNotificationTap(data);
                                  },
                                ),
                                if (!isRead)
                                  (
                                    label: 'تعليم كمقروء',
                                    icon: Icons.done,
                                    run: () {
                                      _markAsRead(doc);
                                    },
                                  ),
                              ],
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: _colorForType(
                                  type,
                                ).withValues(alpha: 0.15),
                                child: Icon(
                                  _iconForType(type),
                                  color: _colorForType(type),
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                data['title']?.toString() ?? '',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: isRead
                                      ? FontWeight.normal
                                      : FontWeight.bold,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Text(
                                    data['body']?.toString() ?? '',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _formatTime(
                                      data['createdAt'] as Timestamp?,
                                    ),
                                    style: const TextStyle(
                                      color: Colors.white38,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                              trailing: isRead
                                  ? null
                                  : Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: _primaryColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                              onTap: () {
                                _markAsRead(doc);
                                _handleNotificationTap(data);
                              },
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}

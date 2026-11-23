import 'package:flutter/foundation.dart' show kIsWeb;
import '../widgets/chat_text_dialog.dart';
import '../widgets/chat_swipe_reply.dart';
import 'package:flutter/services.dart';
import '../widgets/context_actions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../services/chat_service.dart';
import '../utils/admin_access.dart';
import '../utils/error_log_presentation.dart';
import '../widgets/scroll_aware_scaffold.dart';
import 'chat_people_picker.dart';

class ChatRoomScreen extends StatefulWidget {
  const ChatRoomScreen({super.key, required this.chatId, this.directTitle});
  final String chatId;
  final String? directTitle;
  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  late final _chat = ChatService();
  late final _room = _chat.chats.doc(widget.chatId).snapshots();
  int _messageLimit = 60;
  late var _messages = _chat.messages(widget.chatId);
  final _text = TextEditingController();
  final _images = <String, Future<Uint8List>>{};
  final _profiles = <String, Future<Map<String, dynamic>?>>{};
  bool _mediaBusy = false;
  bool _canModerate = false;
  String? _replyToId;
  String _replyPreview = '';
  final _replyStreams =
      <String, Stream<DocumentSnapshot<Map<String, dynamic>>>>{};
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _error(Object error) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('تعذر الإرسال: $error')));
    }
  }

  Future<void> _sendText() async {
    final value = _text.text.trim();
    if (value.isEmpty) return;
    final reply = _replyToId;
    _text.clear();
    setState(() => _replyToId = null);
    try {
      await _chat.send(widget.chatId, text: value, replyToId: reply);
    } catch (e) {
      if (mounted) {
        if (_text.text.isEmpty) _text.text = value;
        _error(e);
      }
    }
  }

  Future<void> _sendAttachment({
    Uint8List? image,
    String? mime,
    Map<String, dynamic>? location,
  }) async {
    final reply = _replyToId;
    await _chat.send(
      widget.chatId,
      image: image,
      mime: mime,
      location: location,
      replyToId: reply,
    );
    if (mounted && _replyToId == reply) setState(() => _replyToId = null);
  }

  Future<void> _photo(ImageSource source) async {
    setState(() => _mediaBusy = true);
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 75,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        throw StateError('اختر صورة أصغر من 5 ميغابايت');
      }
      final mime = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8
          ? 'image/jpeg'
          : bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50
          ? 'image/png'
          : bytes.length > 12 &&
                String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP'
          ? 'image/webp'
          : null;
      if (mime == null) throw StateError('الصور المدعومة: JPEG وPNG وWebP');
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('إرسال الصورة إلى أعضاء المحادثة؟'),
          content: SizedBox(
            height: 220,
            child: Image.memory(bytes, cacheWidth: 600, fit: BoxFit.contain),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('إرسال الصورة'),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        await _sendAttachment(image: bytes, mime: mime);
      }
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  Future<void> _location() async {
    setState(() => _mediaBusy = true);
    try {
      if (!kIsWeb) {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          throw StateError('لم تسمح بالوصول إلى الموقع');
        }
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('مشاركة موقعك الحالي؟'),
          content: Text(
            'سيُرسل الموقع إلى أعضاء هذه المحادثة فقط. ليس تتبعًا مباشرًا.\n${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('إرسال الموقع'),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        await _sendAttachment(
          location: {
            'latitude': position.latitude,
            'longitude': position.longitude,
          },
        );
      }
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  Future<void> _members(Map<String, dynamic> room) async {
    final selected = await Navigator.push<Set<String>>(
      context,
      MaterialPageRoute(
        builder: (_) => ChatPeoplePicker(
          initial: Set<String>.from(room['members']),
          locked: {
            room['createdBy'].toString(),
            ...List<String>.from(room['moderators'] ?? []),
          },
        ),
      ),
    );
    if (selected != null) {
      try {
        await _chat.updateMembers(widget.chatId, selected.toList());
      } catch (e) {
        _error(e);
      }
    }
  }

  Future<void> _moderators(Map<String, dynamic> room) async {
    final users = await ApiService().getUsers();
    if (!mounted) return;
    final selected = Set<String>.from(room['moderators'] ?? []);
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('تعيين مشرفي المجموعة'),
          content: SizedBox(
            width: 380,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text(
                  'يستطيع مشرف المجموعة إضافة أعضائها وإزالتهم، ولا يستطيع إنشاء مجموعات أو تعيين مشرفين آخرين.',
                ),
                for (final user in users)
                  if ((room['members'] as List).contains(
                    user['uid'] ?? user['id'],
                  ))
                    CheckboxListTile(
                      title: Text(
                        (user['displayName'] ?? user['email'] ?? 'مستخدم')
                            .toString(),
                      ),
                      value: selected.contains(user['uid'] ?? user['id']),
                      onChanged: (value) => setDialog(() {
                        final id = (user['uid'] ?? user['id']).toString();
                        if (value == true) {
                          selected.add(id);
                        } else {
                          selected.remove(id);
                        }
                      }),
                    ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, selected),
              child: const Text('حفظ المشرفين'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      try {
        await _chat.setModerators(widget.chatId, result.toList());
      } catch (e) {
        _error(e);
      }
    }
  }

  void _reply(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    setState(() {
      _replyToId = doc.id;
      _replyPreview = _preview(doc.data());
    });
  }

  String _preview(Map<String, dynamic> data) => data['kind'] == 'deleted'
      ? 'حُذفت الرسالة'
      : data['kind'] == 'image'
      ? '📷 صورة'
      : data['kind'] == 'location'
      ? '📍 موقع'
      : (data['text'] ?? '').toString();
  Future<void> _edit(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => ChatTextDialog(
        title: 'تعديل الرسالة',
        initialValue: doc.data()['text'].toString(),
      ),
    );
    if (text != null) {
      try {
        await _chat.editMessage(widget.chatId, doc.id, text);
      } catch (e) {
        _error(e);
      }
    }
  }

  Future<void> _delete(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الرسالة للجميع؟'),
        content: const Text(
          'سيُزال المحتوى وتظهر عبارة «حُذفت الرسالة» مكانه.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف الرسالة'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await _chat.deleteMessage(widget.chatId, doc.id);
        _images.remove(doc.data()['imagePath']);
      } catch (e) {
        _error(e);
      }
    }
  }

  List<ContextMenuEntry> _actions(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    if (data['kind'] == 'deleted') return [];
    return [
      (label: 'رد', icon: Icons.reply, run: () => _reply(doc)),
      if (data['kind'] == 'text')
        (
          label: 'نسخ',
          icon: Icons.copy,
          run: () {
            Clipboard.setData(ClipboardData(text: data['text'].toString()));
          },
        ),
      if (data['senderId'] == _chat.uid &&
          data['kind'] == 'text' &&
          !doc.metadata.hasPendingWrites)
        (label: 'تعديل', icon: Icons.edit_outlined, run: () => _edit(doc)),
      if ((data['senderId'] == _chat.uid || _canModerate) &&
          !doc.metadata.hasPendingWrites)
        (
          label: 'حذف للجميع',
          icon: Icons.delete_outline,
          run: () => _delete(doc),
        ),
    ];
  }

  Widget _quoted(String id) =>
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _replyStreams.putIfAbsent(
          id,
          () => _chat.chats
              .doc(widget.chatId)
              .collection('messages')
              .doc(id)
              .snapshots(),
        ),
        builder: (context, snapshot) => Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.black26,
            borderRadius: BorderRadius.circular(8),
            border: const BorderDirectional(
              start: BorderSide(color: Colors.tealAccent, width: 3),
            ),
          ),
          child: Text(
            snapshot.hasError
                ? 'الرسالة الأصلية غير متاحة'
                : snapshot.data?.data() == null
                ? 'رد على رسالة'
                : _preview(snapshot.data!.data()!),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
      );
  Widget _image(String path) {
    if (!_images.containsKey(path)) {
      if (_images.length >= 8) _images.remove(_images.keys.first);
      _images[path] = _chat.image(path);
    }
    return FutureBuilder<Uint8List>(
      future: _images[path],
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return TextButton.icon(
            onPressed: () => setState(() => _images.remove(path)),
            icon: const Icon(Icons.refresh),
            label: const Text('تعذر عرض الصورة؛ إعادة المحاولة'),
          );
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 140,
            width: 220,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return Image.memory(
          snapshot.data!,
          width: 240,
          cacheWidth: 720,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Text('تعذر فك ترميز الصورة'),
        );
      },
    );
  }

  Widget _message(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data(), mine = data['senderId'] == _chat.uid;
    final stamp = (data['createdAt'] as Timestamp?)?.toDate().toLocal();
    final bubble = Align(
      alignment: mine
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width.clamp(240, 640) * .83,
        ),
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: mine ? const Color(0xFF174A50) : const Color(0xFF263344),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              (data['senderName'] ?? 'مستخدم').toString(),
              style: const TextStyle(
                color: Color(0xFF69F0AE),
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 5),
            if (data['replyToId'] is String) _quoted(data['replyToId']),
            if (data['kind'] == 'deleted')
              const Text(
                'حُذفت الرسالة',
                style: TextStyle(
                  color: Colors.white60,
                  fontStyle: FontStyle.italic,
                ),
              )
            else if (data['kind'] == 'image')
              doc.metadata.hasPendingWrites
                  ? const SizedBox(
                      width: 220,
                      height: 130,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _image(data['imagePath'].toString())
            else if (data['kind'] == 'location')
              OutlinedButton.icon(
                icon: const Icon(Icons.location_on),
                label: const Text('فتح الموقع على الخريطة'),
                onPressed: () async {
                  final location = Map<String, dynamic>.from(data['location']);
                  await launchUrl(
                    Uri.https('www.google.com', '/maps/search/', {
                      'api': '1',
                      'query':
                          '${location['latitude']},${location['longitude']}',
                    }),
                    mode: LaunchMode.externalApplication,
                  );
                },
              )
            else
              Text(
                (data['text'] ?? '').toString(),
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
            const SizedBox(height: 4),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                Text(
                  stamp == null
                      ? 'جارٍ الإرسال…'
                      : ErrorLogPresentation.time(stamp),
                  style: const TextStyle(color: Colors.white60, fontSize: 10),
                ),
                if (data['editedAt'] != null)
                  const Padding(
                    padding: EdgeInsets.only(left: 4),
                    child: Text(
                      'عُدّلت',
                      style: TextStyle(color: Colors.white60, fontSize: 10),
                    ),
                  ),
                if (_actions(doc).isNotEmpty)
                  PopupMenuButton<ContextMenuEntry>(
                    tooltip: 'خيارات الرسالة',
                    iconSize: 16,
                    padding: EdgeInsets.zero,
                    onSelected: (action) => action.run(),
                    itemBuilder: (_) => [
                      for (final action in _actions(doc))
                        PopupMenuItem(value: action, child: Text(action.label)),
                    ],
                  ),
                if (mine) ...[
                  const SizedBox(width: 5),
                  Icon(
                    doc.metadata.hasPendingWrites
                        ? Icons.schedule
                        : Icons.check,
                    size: 13,
                    color: Colors.white60,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
    if (data['kind'] == 'deleted') return bubble;
    return ChatSwipeReply(
      messageId: doc.id,
      onReply: () => _reply(doc),
      child: ContextActionRegion(
        actions: _actions(doc),
        child: GestureDetector(
          onLongPressStart: (details) => showContextActions(
            context,
            details.globalPosition,
            _actions(doc),
          ),
          child: bubble,
        ),
      ),
    );
  }

  Widget _title(Map<String, dynamic> room) {
    if (room['type'] == 'group') return Text(room['title'].toString());
    if (widget.directTitle != null) return Text(widget.directTitle!);
    final peer = List<String>.from(
      room['members'],
    ).firstWhere((id) => id != _chat.uid, orElse: () => _chat.uid);
    return FutureBuilder<Map<String, dynamic>?>(
      future: _profiles.putIfAbsent(peer, () => ApiService().fetchUser(peer)),
      builder: (context, snapshot) => Text(
        (snapshot.data?['displayName'] ??
                snapshot.data?['email'] ??
                (room['memberNames'] as Map?)?[peer] ??
                'محادثة فردية')
            .toString(),
      ),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _room,
    builder: (context, snapshot) {
      final room = snapshot.data?.data();
      if (snapshot.hasError || snapshot.hasData && room == null) {
        return Scaffold(
          appBar: AppBar(),
          body: const Center(
            child: Text('المحادثة غير متاحة أو لم تعد عضوًا فيها.'),
          ),
        );
      }
      if (room == null) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final owner = AdminAccess.isOwner(ApiService.currentUser),
          group = room['type'] == 'group';
      final manage =
          owner || (room['moderators'] as List? ?? []).contains(_chat.uid);
      _canModerate = owner || (group && manage);
      return ScrollAwareScaffold(
        child: Scaffold(
          appBar: AppBar(
            title: _title(room),
            actions: [
              if (group && manage)
                PopupMenuButton<String>(
                  onSelected: (action) {
                    if (action == 'members') {
                      _members(room);
                    } else {
                      _moderators(room);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'members',
                      child: Text('إدارة الأعضاء'),
                    ),
                    if (owner)
                      const PopupMenuItem(
                        value: 'moderators',
                        child: Text('تعيين مشرفين'),
                      ),
                  ],
                ),
            ],
          ),
          body: Column(
            children: [
              if (group)
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text(
                    '${(room['members'] as List).length} أعضاء · ${(room['moderators'] as List? ?? []).length} مشرفين',
                  ),
                ),
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _messages,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Center(
                        child: Text(
                          'تعذر عرض الرسائل؛ تحقق من الاتصال والعضوية.',
                        ),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.data!.docs.isEmpty) {
                      return const Center(
                        child: Text('ابدأ المحادثة برسالة 👋'),
                      );
                    }
                    return ListView.builder(
                      reverse: true,
                      itemCount:
                          snapshot.data!.docs.length +
                          (snapshot.data!.docs.length == _messageLimit ? 1 : 0),
                      itemBuilder: (_, index) {
                        if (index == snapshot.data!.docs.length) {
                          return TextButton(
                            onPressed: () => setState(() {
                              _messageLimit += 60;
                              _messages = _chat.messages(
                                widget.chatId,
                                limit: _messageLimit,
                              );
                            }),
                            child: const Text('عرض الرسائل الأقدم'),
                          );
                        }
                        return _message(snapshot.data!.docs[index]);
                      },
                    );
                  },
                ),
              ),
              if (_replyToId != null)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.reply),
                  title: const Text('رد على رسالة'),
                  subtitle: Text(
                    _replyPreview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    onPressed: () => setState(() => _replyToId = null),
                    icon: const Icon(Icons.close),
                  ),
                ),
              if (_mediaBusy) const LinearProgressIndicator(),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      PopupMenuButton<String>(
                        enabled: !_mediaBusy,
                        icon: const Icon(Icons.add_circle_outline),
                        onSelected: (action) {
                          if (action == 'location') {
                            _location();
                          } else {
                            _photo(
                              action == 'camera'
                                  ? ImageSource.camera
                                  : ImageSource.gallery,
                            );
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'gallery',
                            child: Text('📷 صورة من الجهاز'),
                          ),
                          PopupMenuItem(
                            value: 'camera',
                            child: Text('التقاط صورة'),
                          ),
                          PopupMenuItem(
                            value: 'location',
                            child: Text('📍 موقعي الحالي'),
                          ),
                        ],
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'وجوه تعبيرية',
                        icon: const Icon(Icons.emoji_emotions_outlined),
                        onSelected: (emoji) {
                          final value = _text.value, range = value.selection;
                          final start = range.isValid
                                  ? range.start
                                  : value.text.length,
                              end = range.isValid
                                  ? range.end
                                  : value.text.length;
                          _text.value = TextEditingValue(
                            text: value.text.replaceRange(start, end, emoji),
                            selection: TextSelection.collapsed(
                              offset: start + emoji.length,
                            ),
                          );
                        },
                        itemBuilder: (_) => [
                          for (final emoji in [
                            '👋',
                            '👍',
                            '✅',
                            '🙏',
                            '😊',
                            '❤️',
                            '🎉',
                            '👌',
                          ])
                            PopupMenuItem(
                              value: emoji,
                              child: Text(
                                emoji,
                                style: const TextStyle(fontSize: 24),
                              ),
                            ),
                        ],
                      ),
                      Expanded(
                        child: TextField(
                          controller: _text,
                          minLines: 1,
                          maxLines: 4,
                          maxLength: 4000,
                          decoration: const InputDecoration(
                            hintText: 'اكتب رسالة…',
                            counterText: '',
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'إرسال الرسالة',
                        onPressed: _sendText,
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

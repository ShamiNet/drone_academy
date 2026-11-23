import 'package:cloud_functions/cloud_functions.dart';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'api_service.dart';

class ChatService {
  ChatService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirebaseStorage? storage,
  }) : db = firestore ?? FirebaseFirestore.instance,
       auth = auth ?? FirebaseAuth.instance,
       storage = storage ?? FirebaseStorage.instance;
  final FirebaseFirestore db;
  final FirebaseAuth auth;
  final FirebaseStorage storage;
  String get uid =>
      auth.currentUser?.uid ?? (throw StateError('سجّل الدخول أولًا'));
  CollectionReference<Map<String, dynamic>> get chats =>
      db.collection('academy_chats');
  Stream<QuerySnapshot<Map<String, dynamic>>> inbox() =>
      chats.where('members', arrayContains: uid).snapshots();
  Stream<QuerySnapshot<Map<String, dynamic>>> messages(
    String id, {
    int limit = 60,
  }) => chats
      .doc(id)
      .collection('messages')
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots(includeMetadataChanges: true);
  Future<String> direct(String peer) async {
    if (peer == uid) throw StateError('اختر مستخدمًا آخر');
    final result = await FirebaseFunctions.instanceFor(
      region: 'us-central1',
    ).httpsCallable('academycreatedirectchat').call({'peerId': peer});
    return (result.data as Map)['chatId'].toString();
  }

  Future<String> group(String title, List<String> members) async {
    final ref = chats.doc();
    final ids = {...members, uid}.toList();
    if (ids.length < 2 || ids.length > 500 || title.trim().isEmpty) {
      throw StateError('اختر اسمًا وعضوين على الأقل');
    }
    await ref.set({
      'type': 'group',
      'title': title.trim(),
      'members': ids,
      'memberMap': {for (final id in ids) id: true},
      'moderators': <String>[],
      'createdBy': uid,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Future<void> updateMembers(String id, List<String> members) async {
    final ref = chats.doc(id);
    await db.runTransaction((tx) async {
      final data = (await tx.get(ref)).data();
      if (data == null) throw StateError('المجموعة غير موجودة');
      final ids = {
        ...members,
        data['createdBy'] as String,
        ...List<String>.from(data['moderators'] ?? []),
      }.toList();
      if (ids.length < 2 || ids.length > 500) {
        throw StateError('عدد أعضاء المجموعة غير صالح');
      }
      tx.update(ref, {
        'members': ids,
        'memberMap': {for (final id in ids) id: true},
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> setModerators(String id, List<String> moderators) =>
      chats.doc(id).update({
        'moderators': moderators,
        'updatedAt': FieldValue.serverTimestamp(),
      });
  Future<void> send(
    String id, {
    String text = '',
    Map<String, dynamic>? location,
    Uint8List? image,
    String? mime,
    String? replyToId,
  }) async {
    final ref = chats.doc(id);
    final message = ref.collection('messages').doc();
    final kind = image != null
        ? 'image'
        : location != null
        ? 'location'
        : 'text';
    if (kind == 'text' && (text.trim().isEmpty || text.length > 4000)) {
      throw StateError('اكتب رسالة لا تتجاوز 4000 حرف');
    }
    String? imagePath;
    if (image != null) {
      if (image.length > 5 * 1024 * 1024) {
        throw StateError('الصورة أكبر من 5 ميغابايت');
      }
      imagePath = 'academy_chat_media/$id/$uid/${message.id}';
      await storage
          .ref(imagePath)
          .putData(image, SettableMetadata(contentType: mime ?? 'image/jpeg'));
    }
    final senderName = (ApiService.currentUser?['displayName'] ?? 'مستخدم')
        .toString();
    final batch = db.batch();
    batch.set(message, {
      'senderId': uid,
      'senderName': senderName,
      'kind': kind,
      'text': text.trim(),
      'createdAt': FieldValue.serverTimestamp(),
      'imagePath': ?imagePath,
      'location': ?location,
      'replyToId': ?replyToId,
    });
    batch.update(ref, {
      'lastMessageId': message.id,
      'lastMessage': kind == 'image'
          ? '📷 صورة'
          : kind == 'location'
          ? '📍 موقع'
          : text.trim(),
      'lastSenderId': uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    try {
      await batch.commit();
    } catch (_) {
      if (imagePath != null) {
        try {
          await storage.ref(imagePath).delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> editMessage(String chatId, String messageId, String text) async {
    final value = text.trim();
    if (value.isEmpty || value.length > 4000) {
      throw StateError('اكتب رسالة من 1 إلى 4000 حرف');
    }
    final room = chats.doc(chatId),
        message = room.collection('messages').doc(messageId);
    await db.runTransaction((tx) async {
      final chat = (await tx.get(room)).data();
      final data = (await tx.get(message)).data();
      if (data == null || data['kind'] != 'text' || data['senderId'] != uid) {
        throw StateError('يمكنك تعديل رسائلك النصية فقط');
      }
      tx.update(message, {
        'text': value,
        'editedAt': FieldValue.serverTimestamp(),
      });
      if (chat?['lastMessageId'] == messageId) {
        tx.update(room, {
          'lastMessage': value,
          'lastSenderId': data['senderId'],
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  Future<void> deleteMessage(String chatId, String messageId) async {
    final room = chats.doc(chatId),
        message = room.collection('messages').doc(messageId);
    final imagePath = await db.runTransaction<String?>((tx) async {
      final chat = (await tx.get(room)).data();
      final data = (await tx.get(message)).data();
      if (data == null || data['kind'] == 'deleted') return null;
      tx.update(message, {
        'kind': 'deleted',
        'text': '',
        'imagePath': FieldValue.delete(),
        'location': FieldValue.delete(),
        'deleted': true,
        'deletedBy': uid,
        'deletedAt': FieldValue.serverTimestamp(),
      });
      if (chat?['lastMessageId'] == messageId) {
        tx.update(room, {
          'lastMessage': 'حُذفت الرسالة',
          'lastSenderId': data['senderId'],
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      return data['imagePath'] as String?;
    });
    if (imagePath != null) {
      try {
        await storage.ref(imagePath).delete();
      } catch (_) {}
    }
  }

  Future<Uint8List> image(String path) async =>
      await storage.ref(path).getData(5 * 1024 * 1024) ??
      (throw StateError('الصورة غير متاحة'));
}

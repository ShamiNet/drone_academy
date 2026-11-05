import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../utils/admin_access.dart';
import '../models/organization_tree.dart';
import 'api_service.dart';

class OrganizationRepository {
  OrganizationRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _firestore = firestore,
      _auth = auth;
  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  FirebaseFirestore get db => _firestore ?? FirebaseFirestore.instance;
  FirebaseAuth get auth => _auth ?? FirebaseAuth.instance;
  Future<Map<String, dynamic>> _verify() =>
      AdminAccess.verify(ownerOnly: true, firestore: db, auth: auth);
  Future<OrganizationSnapshot> load() async {
    await _verify();
    final results = await Future.wait([
      db.collection('org_nodes').get(const GetOptions(source: Source.server)),
      db
          .collection('academy_users')
          .get(const GetOptions(source: Source.server)),
    ]);
    List<Map<String, dynamic>> records(QuerySnapshot<Map<String, dynamic>> s) =>
        s.docs.map((d) => {...d.data(), 'id': d.id}).toList();
    return OrganizationSnapshot(
      units: records(results[0]),
      people: records(results[1]),
    );
  }

  /// Changes reporting only; account roles, permissions and Auth are untouched.
  Future<void> move({
    required bool people,
    required String id,
    required String parentId,
    required String expectedParentId,
  }) async {
    final actor = await _verify();
    if (id.isEmpty || id.contains('/') || parentId.contains('/')) {
      throw ArgumentError('معرّف تنظيمي غير صالح.');
    }
    final collection = db.collection(people ? 'academy_users' : 'org_nodes');
    final ref = collection.doc(id),
        audit = db.collection('academy_org_audit').doc();
    await db.runTransaction((tx) async {
      final current = await tx.get(ref);
      if (!current.exists) {
        throw StateError('العنصر لم يعد موجودًا. حدّث الهيكل.');
      }
      final oldParent = (current.data()?['parentId'] ?? '').toString().trim();
      if (oldParent != expectedParentId) {
        throw StateError(
          'تغيّرت التبعية منذ المعاينة؛ حدّث الهيكل وأعد المحاولة.',
        );
      }
      if (people &&
          parentId.isNotEmpty &&
          (AdminAccess.isOwner(current.data()) || id == actor['uid'])) {
        throw StateError('يبقى حساب المالك في المستوى الرئيسي.');
      }
      var next = parentId;
      final visited = <String>{};
      while (next.isNotEmpty) {
        if (next.contains('/')) {
          throw StateError('توجد تبعية غير صالحة في المسار. راجع الهيكل.');
        }
        if (next == id || !visited.add(next)) {
          throw StateError('هذا النقل ينشئ علاقة دائرية أو يربط بفرع دائري.');
        }
        if (visited.length > 128) {
          throw StateError('التسلسل عميق جدًا؛ راجع سلامة الهيكل أولًا.');
        }
        final parent = await tx.get(collection.doc(next));
        if (!parent.exists) {
          throw StateError('المسؤول أو الوحدة الأعلى لم يعد موجودًا.');
        }
        if (people && parent.data()?['isBlocked'] == true) {
          throw StateError('لا يمكن الربط بمسؤول محظور.');
        }
        next = (parent.data()?['parentId'] ?? '').toString().trim();
      }
      if (oldParent == parentId) return;
      tx.set(ref, {
        'parentId': parentId,
        'orgUpdatedAt': FieldValue.serverTimestamp(),
        'orgUpdatedBy': actor['uid'],
      }, SetOptions(merge: true));
      tx.set(audit, {
        'action': 'move',
        'kind': people ? 'people' : 'units',
        'targetId': id,
        'oldParentId': oldParent,
        'newParentId': parentId,
        'actorUid': actor['uid'],
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
    if (people) await ApiService().invalidateCacheKey('CACHE_ACADEMY_USERS_V1');
  }

  Future<void> saveUnit({
    String? id,
    required String name,
    required String responsibility,
    required String notes,
    String parentId = '',
  }) async {
    final actor = await _verify();
    if (name.trim().isEmpty || name.trim().length > 100) {
      throw ArgumentError('اسم الوحدة مطلوب وبحد أقصى 100 حرف.');
    }
    final ref = db.collection('org_nodes').doc(id);
    final audit = db.collection('academy_org_audit').doc();
    await db.runTransaction((tx) async {
      final existing = await tx.get(ref);
      if (id == null && existing.exists) {
        throw StateError('تعارض معرّف الوحدة؛ أعد المحاولة.');
      }
      if (id != null && !existing.exists) {
        throw StateError('الوحدة لم تعد موجودة.');
      }
      if (id == null && parentId.isNotEmpty) {
        if (!(await tx.get(db.collection('org_nodes').doc(parentId))).exists) {
          throw StateError('الوحدة الأعلى لم تعد موجودة.');
        }
      }
      tx.set(ref, {
        'name': name.trim(),
        'role': responsibility.trim(),
        'notes': notes.trim(),
        if (id == null) 'parentId': parentId,
        if (id == null) 'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': actor['uid'],
      }, SetOptions(merge: true));
      tx.set(audit, {
        'action': id == null ? 'create_unit' : 'edit_unit',
        'targetId': ref.id,
        'actorUid': actor['uid'],
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }
}

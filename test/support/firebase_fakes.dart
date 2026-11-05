// Test doubles intentionally implement the public Firestore interfaces.
// ignore_for_file: subtype_of_sealed_class

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

typedef Json = Map<String, dynamic>;

class TestUser extends Fake implements User {
  TestUser(this.uid, {this.email = 'u@example.com'});
  @override
  final String uid;
  @override
  final String email;
  @override
  String get displayName => 'Test User';
  bool refreshed = false;
  Object? tokenError;
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async {
    refreshed = forceRefresh;
    if (tokenError != null) throw tokenError!;
    return 'test-token';
  }
}

class TestCredential extends Fake implements UserCredential {
  TestCredential(this.user);
  @override
  final User? user;
}

class TestAuth extends Fake implements FirebaseAuth {
  @override
  User? currentUser;
  int signOutCalls = 0;
  Object? signOutError;
  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (signOutError != null) throw signOutError!;
    currentUser = null;
  }

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    currentUser = TestUser('u');
    return TestCredential(currentUser);
  }
}

// Isolated test double; production Firebase rules are not emulated.
class TestFirestore extends Fake implements FirebaseFirestore {
  final Map<String, Json> documents = {};
  final changes = StreamController<void>.broadcast(sync: true);
  final List<GetOptions?> reads = [];
  Object? error;
  bool failCommit = false;
  int sequence = 0;
  void check() {
    if (error != null) throw error!;
  }

  @override
  CollectionReference<Json> collection(String path) =>
      TestCollection(this, path);
  @override
  DocumentReference<Json> doc(String path) => TestDocument(this, path);
  @override
  WriteBatch batch() => TestBatch(this);
  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> handler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    check();
    final transaction = TestTransaction(this);
    final result = await handler(transaction);
    if (failCommit) throw StateError('commit failed');
    for (final write in transaction.writes) {
      write();
    }
    changes.add(null);
    return result;
  }

  void write(String path, Json data, SetOptions? options) {
    documents[path] = {
      if (options?.merge == true) ...?documents[path],
      ...data,
    };
  }
}

class TestCollection extends Fake implements CollectionReference<Json> {
  TestCollection(
    this.db,
    this.path, [
    this.predicates = const [],
    this._limit,
    this._after,
  ]);
  final TestFirestore db;
  @override
  final String path;
  final List<bool Function(Json)> predicates;
  final int? _limit;
  final String? _after;
  @override
  DocumentReference<Json> doc([String? path]) =>
      TestDocument(db, '${this.path}/${path ?? 'auto-${db.sequence++}'}');
  @override
  Future<DocumentReference<Json>> add(Json data) async {
    final ref = doc();
    await ref.set(data);
    return ref;
  }

  @override
  Query<Json> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => TestCollection(db, path, [
    ...predicates,
    (value) =>
        (isEqualTo == null || value[field] == isEqualTo) &&
        (isGreaterThan == null ||
            ((value[field] as num? ?? 0) > (isGreaterThan as num))),
  ]);
  @override
  Query<Json> orderBy(Object field, {bool descending = false}) => this;
  @override
  Query<Json> limit(int limit) =>
      TestCollection(db, path, predicates, limit, _after);

  @override
  Query<Json> startAfterDocument(DocumentSnapshot documentSnapshot) =>
      TestCollection(
        db,
        path,
        predicates,
        _limit,
        documentSnapshot.reference.path,
      );

  @override
  Future<QuerySnapshot<Json>> get([GetOptions? options]) async {
    db.check();
    return snapshot();
  }

  QuerySnapshot<Json> snapshot() {
    final entries =
        db.documents.entries
            .where(
              (e) =>
                  e.key.startsWith('$path/') &&
                  e.key.split('/').length == path.split('/').length + 1 &&
                  (_after == null || e.key.compareTo(_after) > 0) &&
                  predicates.every((test) => test(e.value)),
            )
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    return TestQuerySnapshot(
      entries
          .take(_limit ?? entries.length)
          .map((e) => TestQueryDocument(db, e.key, e.value))
          .toList(),
    );
  }

  @override
  Stream<QuerySnapshot<Json>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => Stream<QuerySnapshot<Json>>.multi((controller) {
    controller.add(snapshot());
    final subscription = db.changes.stream.listen(
      (_) => controller.add(snapshot()),
    );
    controller.onCancel = subscription.cancel;
  });
}

class TestDocument extends Fake implements DocumentReference<Json> {
  TestDocument(this.db, this.path);
  final TestFirestore db;
  @override
  final String path;
  @override
  String get id => path.split('/').last;
  @override
  CollectionReference<Json> collection(String collectionPath) =>
      TestCollection(db, '$path/$collectionPath');
  @override
  Future<DocumentSnapshot<Json>> get([GetOptions? options]) async {
    db.check();
    db.reads.add(options);
    return TestSnapshot(db.documents[path]);
  }

  @override
  Stream<DocumentSnapshot<Json>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => Stream<DocumentSnapshot<Json>>.multi((controller) {
    controller.add(TestSnapshot(db.documents[path]));
    final subscription = db.changes.stream.listen(
      (_) => controller.add(TestSnapshot(db.documents[path])),
    );
    controller.onCancel = subscription.cancel;
  });

  @override
  Future<void> set(Json data, [SetOptions? options]) async {
    db.check();
    db.write(path, data, options);
    db.changes.add(null);
  }

  @override
  Future<void> update(Map<Object, Object?> data) =>
      set(Map<String, dynamic>.from(data), SetOptions(merge: true));
  @override
  Future<void> delete() async {
    db.check();
    db.documents.remove(path);
    db.changes.add(null);
  }
}

class TestSnapshot extends Fake implements DocumentSnapshot<Json> {
  TestSnapshot(this.value);
  final Json? value;
  @override
  bool get exists => value != null;
  @override
  Json? data() => value == null ? null : Map.of(value!);
}

class TestQueryDocument extends TestSnapshot
    implements QueryDocumentSnapshot<Json> {
  TestQueryDocument(this.db, this.path, Json data) : super(data);
  final TestFirestore db;
  final String path;
  @override
  String get id => path.split('/').last;
  @override
  Json data() => Map.of(value!);
  @override
  DocumentReference<Json> get reference => TestDocument(db, path);
}

class TestQuerySnapshot extends Fake implements QuerySnapshot<Json> {
  TestQuerySnapshot(this.docs);
  @override
  final List<QueryDocumentSnapshot<Json>> docs;
}

class TestTransaction extends Fake implements Transaction {
  TestTransaction(this.db);
  final TestFirestore db;
  final List<void Function()> writes = [];
  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> ref,
  ) async =>
      await (ref as DocumentReference<Json>).get() as DocumentSnapshot<T>;
  @override
  Transaction delete(DocumentReference ref) {
    writes.add(() => db.documents.remove(ref.path));
    return this;
  }

  @override
  Transaction set<T>(DocumentReference<T> ref, T data, [SetOptions? options]) {
    writes.add(
      () => db.write(ref.path, Map<String, dynamic>.from(data as Map), options),
    );
    return this;
  }
}

class TestBatch extends Fake implements WriteBatch {
  TestBatch(this.db);
  final TestFirestore db;
  final List<void Function()> writes = [];
  @override
  void update<T>(DocumentReference<T> ref, T data) {
    writes.add(
      () => db.write(
        ref.path,
        Map<String, dynamic>.from(data as Map),
        SetOptions(merge: true),
      ),
    );
  }

  @override
  Future<void> commit() async {
    db.check();
    for (final write in writes) {
      write();
    }
    db.changes.add(null);
  }
}

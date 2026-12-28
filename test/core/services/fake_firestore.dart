// The Firestore reference types are @sealed so apps do not extend them; this
// read-only test double is the one exception.
// ignore_for_file: subtype_of_sealed_class

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

typedef Json = Map<String, dynamic>;

/// Listen-only [FirebaseFirestore] whose snapshot sources a test controls.
///
/// Like FlutterFire, every `snapshots()` call has its own broadcast source.
/// Anything the watch methods do not use throws [NoSuchMethodError].
class FakeFirestore implements FirebaseFirestore {
  /// One entry per `snapshots()` call, in order.
  final listens = <FakeListen>[];

  /// The `snapshots()` calls on [path], e.g. `users/uid-a/courses`.
  List<FakeListen> on(String path) => [
    for (final listen in listens)
      if (listen.path == path) listen,
  ];

  @override
  CollectionReference<Json> collection(String collectionPath) =>
      _FakeCollection(this, collectionPath, const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One `snapshots()` source: what was asked for, and whether the app still
/// listens to it.
class FakeListen {
  FakeListen(this.path, this.constraints);

  final String path;

  /// The query's filters and ordering, e.g. `isArchived == false`.
  final List<String> constraints;

  final _queries = StreamController<QuerySnapshot<Json>>.broadcast();
  final _documents = StreamController<DocumentSnapshot<Json>>.broadcast();

  bool get isActive => _queries.hasListener || _documents.hasListener;

  void emitDocs(Map<String, Json> docs) => _queries.add(
    _FakeQuerySnapshot([
      for (final MapEntry(:key, :value) in docs.entries)
        _FakeDocumentSnapshot(key, value),
    ]),
  );

  void emitError(Object error) {
    _queries.addError(error, StackTrace.current);
    _documents.addError(error, StackTrace.current);
  }
}

class _FakeCollection implements CollectionReference<Json> {
  _FakeCollection(this._db, this.path, this._constraints);

  final FakeFirestore _db;
  final List<String> _constraints;

  @override
  final String path;

  Query<Json> _with(String constraint) =>
      _FakeCollection(_db, path, [..._constraints, constraint]);

  @override
  DocumentReference<Json> doc([String? path]) =>
      _FakeDocument(_db, '${this.path}/$path');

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
  }) => _with(switch ((isEqualTo, isNull, isGreaterThanOrEqualTo, isLessThan)) {
    (final Object value, _, _, _) => '$field == $value',
    (_, true, _, _) => '$field is null',
    (_, _, final Object value, _) => '$field >= $value',
    (_, _, _, final Object value) => '$field < $value',
    _ => throw UnimplementedError('where($field)'),
  });

  @override
  Query<Json> orderBy(Object field, {bool descending = false}) =>
      _with('order by $field${descending ? ' desc' : ''}');

  @override
  Stream<QuerySnapshot<Json>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    final listen = FakeListen(path, _constraints);
    _db.listens.add(listen);
    return listen._queries.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDocument implements DocumentReference<Json> {
  _FakeDocument(this._db, this.path);

  final FakeFirestore _db;

  @override
  final String path;

  @override
  CollectionReference<Json> collection(String collectionPath) =>
      _FakeCollection(_db, '$path/$collectionPath', const []);

  @override
  Stream<DocumentSnapshot<Json>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    final listen = FakeListen(path, const []);
    _db.listens.add(listen);
    return listen._documents.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeQuerySnapshot implements QuerySnapshot<Json> {
  _FakeQuerySnapshot(this.docs);

  @override
  final List<QueryDocumentSnapshot<Json>> docs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDocumentSnapshot implements QueryDocumentSnapshot<Json> {
  _FakeDocumentSnapshot(this.id, this._data);

  final Json _data;

  @override
  final String id;

  @override
  Json data() => _data;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

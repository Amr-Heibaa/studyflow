// Test-only privileged fixture setup/teardown. Never use for the operation
// under test. Firestore rules intentionally deny historical or broken data
// writes by normal clients.
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:studyflow/core/services/firebase_environment.dart';

final class EmulatorFixtureBatch {
  final _writes = <Map<String, Object?>>[];

  void set(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, Object?> data,
  ) => _write(ref, data, merge: false);

  void update(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, Object?> data,
  ) => _write(ref, data, merge: true);

  void delete(DocumentReference<Map<String, dynamic>> ref) {
    _writes.add({'delete': _name(ref)});
  }

  void _write(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, Object?> data, {
    required bool merge,
  }) {
    _writes.add({
      'update': {
        'name': _name(ref),
        'fields': data.map((key, value) => MapEntry(key, _encode(value))),
      },
      if (merge) 'updateMask': {'fieldPaths': data.keys.toList()},
    });
  }

  static String _name(DocumentReference<Map<String, dynamic>> ref) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null ||
        !(ref.path == 'users/$uid' || ref.path.startsWith('users/$uid/'))) {
      throw StateError(
        'Fixtures must belong to the signed-in synthetic student.',
      );
    }
    return 'projects/${ref.firestore.app.options.projectId}/databases/(default)/documents/${ref.path}';
  }

  static Map<String, Object?> _encode(Object? value) => switch (value) {
    null => {'nullValue': null},
    bool v => {'booleanValue': v},
    int v => {'integerValue': v.toString()},
    double v => {'doubleValue': v},
    String v => {'stringValue': v},
    Timestamp v => {'timestampValue': v.toDate().toUtc().toIso8601String()},
    List v => {
      'arrayValue': {'values': v.map(_encode).toList()},
    },
    Map v => {
      'mapValue': {
        'fields': v.map((key, val) => MapEntry(key.toString(), _encode(val))),
      },
    },
    _ => throw ArgumentError(
      'Unsupported fixture value type: ${value.runtimeType}',
    ),
  };

  Future<void> commit() async {
    final environment = FirebaseEnvironment.fromBuild(isReleaseBuild: false);
    if (!environment.usesEmulator ||
        ![
          '127.0.0.1',
          'localhost',
          '10.0.2.2',
        ].contains(environment.emulatorHost)) {
      throw StateError(
        'Privileged fixtures require a local Firebase emulator.',
      );
    }
    final project = FirebaseFirestore.instance.app.options.projectId;
    final uri = Uri(
      scheme: 'http',
      host: environment.emulatorHost,
      port: FirebaseEnvironment.firestoreEmulatorPort,
      path: '/v1/projects/$project/databases/(default)/documents:commit',
    );
    final client = HttpClient();
    try {
      final request = await client.postUrl(uri);
      request.headers
        ..set('Authorization', 'Bearer owner')
        ..contentType = ContentType.json;
      request.write(jsonEncode({'writes': _writes}));
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw StateError(
          'Emulator fixture commit failed: ${response.statusCode} $body',
        );
      }
    } finally {
      client.close(force: true);
    }
  }
}

Future<void> deleteFixture(DocumentReference<Map<String, dynamic>> ref) async {
  final batch = EmulatorFixtureBatch()..delete(ref);
  await batch.commit();
}

Future<void> setFixture(
  DocumentReference<Map<String, dynamic>> ref,
  Map<String, Object?> data,
) async {
  final batch = EmulatorFixtureBatch()..set(ref, data);
  await batch.commit();
}

// SF-034 (SFP-38): Firebase is set up once, in one place, and test support
// never reaches the app.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Source by path, without comment lines (the generated options quote a call).
Map<String, String> _dartFiles(String folder) => {
  for (final file in Directory(folder).listSync(recursive: true))
    if (file is File && file.path.endsWith('.dart'))
      file.path.replaceAll(r'\', '/'): file
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n'),
};

void main() {
  const bootstrap = 'lib/core/services/firebase_bootstrap.dart';
  final lib = _dartFiles('lib');

  Map<String, int> uses(Pattern pattern) => {
    for (final MapEntry(key: path, value: source) in lib.entries)
      if (pattern.allMatches(source).isNotEmpty)
        path: pattern.allMatches(source).length,
  };

  test('only the bootstrap initializes Firebase, once', () {
    expect(uses(RegExp(r'\binitializeApp\(')), {bootstrap: 1});
    expect(uses(RegExp(r'\.useAuthEmulator\(')), {bootstrap: 1});
    expect(uses(RegExp(r'\.useFirestoreEmulator\(')), {bootstrap: 1});
  });

  test('main() is the only caller of the bootstrap', () {
    expect(uses(RegExp(r'await FirebaseBootstrap\.initialize\(')), {
      'lib/main.dart': 1,
    });
  });

  test('Firebase instances come only from the shared providers', () {
    expect(uses(RegExp(r'\bFirebase(Auth|Firestore)\.instance')).keys, [
      bootstrap,
    ]);
  });

  test('the app never imports test support or demo fixtures', () {
    expect(
      uses(
        RegExp(
          r'''import\s+['"][^'"]*(flutter_test|integration_test|/test/|demo_fixtures)''',
        ),
      ),
      isEmpty,
    );
  });
}

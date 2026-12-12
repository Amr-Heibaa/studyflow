import 'dart:math';

const _alphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// A 20-character document ID like Firestore's automatic IDs.
///
/// Repository contracts whose `add` takes the ID from the model (courses,
/// classes) get it from here when the form starts the save, so a retried save
/// reuses the same ID (D-P14). Pure Dart.
String newDocumentId([Random? random]) {
  final source = random ?? Random.secure();
  return String.fromCharCodes(
    List.generate(
      20,
      (_) => _alphabet.codeUnitAt(source.nextInt(_alphabet.length)),
    ),
  );
}

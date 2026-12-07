/// Encodes and decodes timestamps without coupling shared models to Firebase.
///
/// Repositories can provide a codec backed by Firestore `Timestamp`. Pure Dart
/// callers and tests use [ModelDateCodec.dateTime], which stores [DateTime]
/// values directly.
final class ModelDateCodec {
  const ModelDateCodec({required this.encode, required this.decode});

  final Object Function(DateTime value) encode;

  /// Decodes a storage timestamp.
  ///
  /// The nullable input lets a repository resolve a pending server timestamp.
  /// The default codec rejects null because model timestamps are required.
  final DateTime Function(Object? value) decode;

  static const dateTime = ModelDateCodec(
    encode: _encodeDateTime,
    decode: _decodeDateTime,
  );
}

Object _encodeDateTime(DateTime value) => value;

DateTime _decodeDateTime(Object? value) {
  if (value case final DateTime dateTime) {
    return dateTime;
  }
  throw FormatException('Expected a DateTime value, got ${value.runtimeType}.');
}

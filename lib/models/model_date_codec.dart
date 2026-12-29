/// Maps timestamps without a Firebase dependency.
final class ModelDateCodec {
  const ModelDateCodec({required this.encode, required this.decode});

  final Object Function(DateTime value) encode;

  /// Decodes a storage timestamp; the default rejects null.
  final DateTime Function(Object? value) decode;

  static const dateTime = ModelDateCodec(
    encode: _encodeDateTime,
    decode: _decodeDateTime,
  );
}

// Keeps the DateTime value for pure Dart storage.
Object _encodeDateTime(DateTime value) => value;

// Reads a required DateTime value.
DateTime _decodeDateTime(Object? value) {
  if (value case final DateTime dateTime) {
    return dateTime;
  }
  throw FormatException('Expected a DateTime value, got ${value.runtimeType}.');
}

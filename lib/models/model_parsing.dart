import 'model_date_codec.dart';

// Reads a required string field.
String readString(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value is String) {
    return value;
  }
  throw FormatException('Expected "$field" to be a string.');
}

// Reads a nullable string field.
String? readOptionalString(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value == null || value is String) {
    return value as String?;
  }
  throw FormatException('Expected "$field" to be a string or null.');
}

// Reads a required integer field.
int readInt(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value is int) {
    return value;
  }
  throw FormatException('Expected "$field" to be an integer.');
}

// Reads a nullable integer field.
int? readOptionalInt(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value == null || value is int) {
    return value as int?;
  }
  throw FormatException('Expected "$field" to be an integer or null.');
}

// Reads a required boolean field.
bool readBool(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value is bool) {
    return value;
  }
  throw FormatException('Expected "$field" to be a boolean.');
}

// Reads a stored enum value by name.
T readEnum<T extends Enum>(
  Map<String, Object?> map,
  String field,
  Iterable<T> values,
) {
  final raw = readString(map, field);
  for (final value in values) {
    if (value.name == raw) {
      return value;
    }
  }
  throw FormatException('Unknown "$field" value "$raw".');
}

// Decodes a required timestamp.
DateTime readDateTime(
  Map<String, Object?> map,
  String field,
  ModelDateCodec codec,
) {
  if (!map.containsKey(field)) {
    throw FormatException('Missing required field "$field".');
  }
  final value = map[field];
  try {
    return codec.decode(value);
  } on FormatException catch (error) {
    throw FormatException('Invalid "$field": ${error.message}');
  }
}

// Decodes a nullable timestamp.
DateTime? readOptionalDateTime(
  Map<String, Object?> map,
  String field,
  ModelDateCodec codec,
) {
  final value = map[field];
  if (value == null) {
    return null;
  }
  try {
    return codec.decode(value);
  } on FormatException catch (error) {
    throw FormatException('Invalid "$field": ${error.message}');
  }
}

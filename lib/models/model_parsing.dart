import 'model_date_codec.dart';

String readString(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value is String) {
    return value;
  }
  throw FormatException('Expected "$field" to be a string.');
}

String? readOptionalString(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value == null || value is String) {
    return value as String?;
  }
  throw FormatException('Expected "$field" to be a string or null.');
}

int readInt(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value is int) {
    return value;
  }
  throw FormatException('Expected "$field" to be an integer.');
}

int? readOptionalInt(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value == null || value is int) {
    return value as int?;
  }
  throw FormatException('Expected "$field" to be an integer or null.');
}

bool readBool(Map<String, Object?> map, String field) {
  final value = map[field];
  if (value is bool) {
    return value;
  }
  throw FormatException('Expected "$field" to be a boolean.');
}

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

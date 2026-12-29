import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/model_date_codec.dart';

const firestoreDateCodec = ModelDateCodec(
  encode: _encodeTimestamp,
  decode: _decodeTimestamp,
);

/// Turns a date into a Firestore timestamp.
Object _encodeTimestamp(DateTime value) => Timestamp.fromDate(value.toUtc());

/// Turns a Firestore timestamp into a date.
DateTime _decodeTimestamp(Object? value) {
  if (value case final Timestamp timestamp) return timestamp.toDate().toUtc();
  throw FormatException('Expected a Timestamp, got ${value.runtimeType}.');
}

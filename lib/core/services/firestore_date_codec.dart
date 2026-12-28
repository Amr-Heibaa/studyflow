import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/model_date_codec.dart';

/// Maps UTC `DateTime` ⇄ Firestore `Timestamp` for repositories (D-024).
const firestoreDateCodec = ModelDateCodec(
  encode: _encodeTimestamp,
  decode: _decodeTimestamp,
);

Object _encodeTimestamp(DateTime value) => Timestamp.fromDate(value.toUtc());

DateTime _decodeTimestamp(Object? value) {
  if (value case final Timestamp timestamp) return timestamp.toDate().toUtc();
  throw FormatException('Expected a Timestamp, got ${value.runtimeType}.');
}

import 'local_date.dart';
import 'minute_range.dart';
import 'model_date_codec.dart';
import 'model_parsing.dart';
import 'model_validation_exception.dart';

const _unset = Object();

/// A change to availability for one local date
/// (`users/{uid}/availabilityOverrides/{YYYY-MM-DD}`).
///
/// Semantics (DATABASE_DESIGN.md):
/// * [availableSlots] `null` ⇒ the weekly availability applies that date.
/// * [availableSlots] a list, even empty ⇒ it replaces the weekly availability;
///   `[]` means "not available at all that day".
/// * [blockedSlots] (dated busy periods) are subtracted afterwards. Timetable
///   classes are always subtracted by the planner.
final class AvailabilityOverride {
  factory AvailabilityOverride({
    required LocalDate localDate,
    List<MinuteRange>? availableSlots,
    List<MinuteRange> blockedSlots = const [],
    required DateTime updatedAt,
  }) => AvailabilityOverride._(
    localDate: localDate,
    availableSlots: availableSlots == null
        ? null
        : MinuteRange.normalize(availableSlots),
    blockedSlots: MinuteRange.normalize(blockedSlots),
    updatedAt: updatedAt.toUtc(),
  );

  const AvailabilityOverride._({
    required this.localDate,
    required this.availableSlots,
    required this.blockedSlots,
    required this.updatedAt,
  });

  /// [id] is the document ID and must equal the stored `localDate`.
  factory AvailabilityOverride.fromMap({
    required String id,
    required Map<String, Object?> map,
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) {
    final localDate = LocalDate.parse(readString(map, 'localDate'));
    if (localDate.toIsoString() != id) {
      throw ModelValidationException('AvailabilityOverride', [
        'document ID "$id" must equal localDate "$localDate"',
      ]);
    }
    final rawAvailable = map['availableSlots'];
    return AvailabilityOverride(
      localDate: localDate,
      availableSlots: rawAvailable == null
          ? null
          : readMinuteRanges(rawAvailable, 'availableSlots'),
      blockedSlots: map['blockedSlots'] == null
          ? const []
          : readMinuteRanges(map['blockedSlots'], 'blockedSlots'),
      updatedAt: readDateTime(map, 'updatedAt', dateCodec),
    );
  }

  final LocalDate localDate;
  final List<MinuteRange>? availableSlots;
  final List<MinuteRange> blockedSlots;
  final DateTime updatedAt;

  /// The document ID, `YYYY-MM-DD`.
  String get id => localDate.toIsoString();

  bool get replacesWeekly => availableSlots != null;

  /// Writes `availableSlots` as explicit `null` when the weekly schedule
  /// applies, so a merging write never keeps a stale replacement (D-028).
  Map<String, Object?> toMap({
    ModelDateCodec dateCodec = ModelDateCodec.dateTime,
  }) => <String, Object?>{
    'localDate': localDate.toIsoString(),
    'availableSlots': availableSlots == null
        ? null
        : [for (final range in availableSlots!) range.toMap()],
    'blockedSlots': [for (final range in blockedSlots) range.toMap()],
    'updatedAt': dateCodec.encode(updatedAt),
  };

  AvailabilityOverride copyWith({
    LocalDate? localDate,
    Object? availableSlots = _unset,
    List<MinuteRange>? blockedSlots,
    DateTime? updatedAt,
  }) => AvailabilityOverride(
    localDate: localDate ?? this.localDate,
    availableSlots: identical(availableSlots, _unset)
        ? this.availableSlots
        : availableSlots as List<MinuteRange>?,
    blockedSlots: blockedSlots ?? this.blockedSlots,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AvailabilityOverride &&
          localDate == other.localDate &&
          updatedAt == other.updatedAt &&
          _sameOptional(availableSlots, other.availableSlots) &&
          _same(blockedSlots, other.blockedSlots);

  @override
  int get hashCode => Object.hash(
    localDate,
    updatedAt,
    availableSlots == null ? null : Object.hashAll(availableSlots!),
    Object.hashAll(blockedSlots),
  );
}

bool _sameOptional(List<MinuteRange>? left, List<MinuteRange>? right) =>
    left == null || right == null ? left == right : _same(left, right);

bool _same(List<MinuteRange> left, List<MinuteRange> right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

/// How providers expose one student's data without mixing accounts (SFP-48).
///
/// When a provider rebuilds, Riverpod copies its previous value into the new
/// loading or error state. A stream provider that only watches the signed-in
/// account therefore still exposes the previous student's data, and neither
/// `invalidate` nor `autoDispose` (while something listens) clears it.
///
/// So each stream lives in an auto-disposed family keyed by the account's own
/// repository (`…Of`), and the public provider is a plain `Provider` that
/// points at the current account's entry:
///
/// ```dart
/// final notesOf = StreamProvider.autoDispose
///     .family<List<Note>, NoteRepository>((ref, r) => r.watchNotes());
///
/// final notesProvider = Provider.autoDispose<AsyncValue<List<Note>>>(
///   (ref) => watchAccountData(ref, noteRepositoryProvider, notesOf.call),
/// );
/// ```
///
/// Another account has another repository, hence another entry that has never
/// held anyone else's data. To retry a failed read, invalidate the family
/// (`ref.invalidate(notesOf)`); invalidating the public provider reads nothing.
AsyncValue<T> watchAccountData<R, T>(
  Ref ref,
  Provider<R> repository,
  ProviderListenable<AsyncValue<T>> Function(R repository) data,
) {
  final R owner;
  try {
    owner = ref.watch(repository);
  } catch (error, stack) {
    // Signed out: an error without any value.
    return AsyncError(error, stack);
  }
  return ref.watch(data(owner));
}

/// Reads one value of [data] for a write, keeping it loaded meanwhile.
///
/// Read the repository first and pass its own entry (`notesOf(repository)`),
/// then write to that same repository. If the account changes while waiting,
/// this fails instead of returning another account's value.
Future<T> readAccountData<T>(
  Ref ref,
  ProviderListenable<Future<T>> data,
) async {
  final subscription = ref.listen(data, (_, _) {});
  try {
    return await subscription.read();
  } finally {
    subscription.close();
  }
}

/// Combines account data that is already loaded: the first final error wins,
/// then loading (also while a failed read is retried), then [build].
AsyncValue<T> combineAccountData<T>(
  List<AsyncValue<Object?>> sources,
  T Function() build,
) {
  for (final source in sources) {
    if (source.hasError && !source.isLoading) {
      return AsyncValue.error(source.error!, source.stackTrace!);
    }
  }
  return sources.every((source) => source.hasValue)
      ? AsyncValue.data(build())
      : const AsyncValue.loading();
}

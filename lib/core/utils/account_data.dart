import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

/// Watches data that belongs to the signed-in student only.
AsyncValue<T> watchAccountData<R, T>(
  Ref ref,
  Provider<R> repository,
  ProviderListenable<AsyncValue<T>> Function(R repository) data,
) {
  final R owner;
  try {
    owner = ref.watch(repository);
  } catch (error, stack) {
    return AsyncError(error, stack);
  }
  return ref.watch(data(owner));
}

/// Reads a student's value once, before saving a change.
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

/// Joins several loaded values, or returns loading or an error.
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

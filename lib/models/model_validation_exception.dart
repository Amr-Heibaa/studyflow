/// Thrown when a domain model is created from invalid input.
final class ModelValidationException implements Exception {
  const ModelValidationException(this.modelName, this.errors);

  final String modelName;
  final List<String> errors;

  @override
  String toString() =>
      'ModelValidationException($modelName): ${errors.join(', ')}';
}

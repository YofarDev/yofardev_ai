/// The encrypted storage of the API keys could not be read or written.
///
/// [reason] never holds a secret: it ends up in the logs.
class SecretStorageException implements Exception {
  const SecretStorageException(this.reason);

  /// Wraps what the platform threw, keeping its type only.
  factory SecretStorageException.from(Object error) =>
      error is SecretStorageException
      ? error
      : SecretStorageException('${error.runtimeType}');

  final String reason;

  @override
  String toString() => 'SecretStorageException: $reason';
}

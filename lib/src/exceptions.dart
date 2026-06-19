/// Base exception for all seika errors.
sealed class SeikaException implements Exception {
  final String message;
  final Object? cause;

  const SeikaException(this.message, {this.cause});

  @override
  String toString() =>
      'SeikaException: $message'
      '${cause != null ? ' (caused by: $cause)' : ''}';
}

/// Model file is not present on device. Call [SeikaModelManager.download].
final class SeikaModelNotAvailableException extends SeikaException {
  const SeikaModelNotAvailableException()
    : super('LaMa model is not available. Call SeikaModelManager.download().');
}

/// Downloaded file checksum does not match — file may be corrupted.
final class SeikaModelCorruptException extends SeikaException {
  const SeikaModelCorruptException()
    : super('Model file checksum mismatch — the download may be corrupt.');
}

/// HTTP error while downloading the model.
final class SeikaModelDownloadException extends SeikaException {
  final int statusCode;

  const SeikaModelDownloadException(this.statusCode)
    : super('Model download failed with HTTP $statusCode.');
}

/// Error during ONNX inference.
final class SeikaInferenceException extends SeikaException {
  const SeikaInferenceException(super.message, {super.cause});
}

/// Invalid input — wrong dimensions, null buffers, etc.
final class SeikaInvalidInputException extends SeikaException {
  const SeikaInvalidInputException(super.message);
}

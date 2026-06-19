/// Smart inpainting for Flutter.
///
/// Routes between the on-device PatchMatch algorithm (zero extra MB)
/// and the LaMa neural model (optional ~210 MB download) based on
/// mask complexity analysis.
///
/// Basic usage:
/// ```dart
/// import 'package:seika/seika.dart';
///
/// final seika = Seika();
///
/// // Optional: download neural model for complex scenes
/// if (!await seika.modelManager.isAvailable()) {
///   await for (final p in seika.modelManager.download()) {
///     print('${(p.fraction * 100).toStringAsFixed(0)}%');
///   }
/// }
///
/// // Inpaint
/// final result = await seika.inpaint(
///   rgbaBytes, maskBytes, imageWidth, imageHeight,
/// );
/// // result.image     — RGBA output
/// // result.engineUsed
/// // result.duration
/// ```
library;

// Main class
export 'src/seika_impl.dart' show Seika;

// Value types
export 'src/models.dart'
    show
        SeikaEngine,
        SeikaQuality,
        SeikaInpaintOptions,
        SeikaAnalysis,
        SeikaInpaintResult;

// Model management
export 'src/models/model_info.dart' show SeikaModelInfo, SeikaModelType;
export 'src/models/model_manager.dart' show SeikaModelManager;
export 'src/models/download_progress.dart' show SeikaDownloadProgress;

// Exceptions (so callers can catch typed errors)
export 'src/exceptions.dart'
    show
        SeikaException,
        SeikaModelNotAvailableException,
        SeikaModelCorruptException,
        SeikaModelDownloadException,
        SeikaInferenceException,
        SeikaInvalidInputException;

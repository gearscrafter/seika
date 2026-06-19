import 'dart:typed_data';

enum SeikaEngine {
  /// Let [Seika] decide based on mask complexity analysis.
  auto,

  /// Always use the PatchMatch C algorithm (no model required).
  patchMatch,

  /// Always use the LaMa neural model (requires prior download).
  neural,
}

enum SeikaQuality {
  /// ~1–2 s on mid-range device. Good for uniform textures.
  fast,

  /// ~3–5 s. Multi-scale, more iterations.
  balanced,

  /// ~8–12 s. Maximum quality, deepest pyramid.
  quality,
}

/// Options controlling how [Seika.inpaint] behaves.
class SeikaInpaintOptions {
  /// Which engine to prefer.  Defaults to [SeikaEngine.auto].
  final SeikaEngine engine;

  /// Quality preset for the PatchMatch engine.
  final SeikaQuality quality;

  const SeikaInpaintOptions({
    this.engine = SeikaEngine.auto,
    this.quality = SeikaQuality.balanced,
  });

  SeikaInpaintOptions copyWith({SeikaEngine? engine, SeikaQuality? quality}) =>
      SeikaInpaintOptions(
        engine: engine ?? this.engine,
        quality: quality ?? this.quality,
      );
}

/// Result of [Seika.analyze].
class SeikaAnalysis {
  /// Fraction of the image covered by the mask (0–1).
  final double maskRatio;

  /// Standard deviation of luminance near the mask boundary.
  final double textureVariance;

  /// Circular mean resultant length of gradient angles near the boundary.
  final double edgeCoherence;

  /// Engine recommended by the analyzer.
  final SeikaEngine recommended;

  const SeikaAnalysis({
    required this.maskRatio,
    required this.textureVariance,
    required this.edgeCoherence,
    required this.recommended,
  });

  @override
  String toString() =>
      'SeikaAnalysis('
      'maskRatio: ${maskRatio.toStringAsFixed(3)}, '
      'textureVariance: ${textureVariance.toStringAsFixed(1)}, '
      'edgeCoherence: ${edgeCoherence.toStringAsFixed(3)}, '
      'recommended: $recommended)';
}

/// Result of [Seika.inpaint].
class SeikaInpaintResult {
  /// The inpainted image as RGBA bytes (same dimensions as input).
  final Uint8List image;

  /// Which engine was actually used.
  final SeikaEngine engineUsed;

  /// How long inference took.
  final Duration duration;

  /// Complexity analysis that informed engine selection.
  final SeikaAnalysis analysis;

  const SeikaInpaintResult({
    required this.image,
    required this.engineUsed,
    required this.duration,
    required this.analysis,
  });

  @override
  String toString() =>
      'SeikaInpaintResult('
      'engine: $engineUsed, '
      'duration: ${duration.inMilliseconds}ms)';
}

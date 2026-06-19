import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:ffi/ffi.dart';

import '../../seika_bindings_generated.dart';
import '../exceptions.dart';
import '../models.dart';

class PatchMatchEngine {
  const PatchMatchEngine();

  Future<SeikaAnalysis> analyze(
    Uint8List rgba,
    Uint8List mask,
    int width,
    int height,
  ) => Isolate.run(() => _analyzeSync(rgba, mask, width, height));

  Future<Uint8List> inpaint(
    Uint8List rgba,
    Uint8List mask,
    int width,
    int height,
    SeikaQuality quality,
  ) => Isolate.run(() => _inpaintSync(rgba, mask, width, height, quality));

  static DynamicLibrary _openLib() {
    if (Platform.isAndroid) {
      return DynamicLibrary.open('libseika.so');
    } else if (Platform.isIOS) {
      return DynamicLibrary.open('seika.framework/seika');
    } else if (Platform.isMacOS) {
      return DynamicLibrary.open('libseika.dylib');
    } else {
      return DynamicLibrary.process();
    }
  }

  static final DynamicLibrary _lib = _openLib();

  static SeikaAnalysis _analyzeSync(
    Uint8List rgba,
    Uint8List mask,
    int width,
    int height,
  ) {
    _validateInput(rgba, mask, width, height);

    final bindings = SeikaBindings(_lib); // ← _lib es static, accesible aquí
    final imgPtr = calloc<Uint8>(rgba.length);
    final mskPtr = calloc<Uint8>(mask.length);
    final outPtr = calloc<SeikaComplexity>();

    try {
      imgPtr.asTypedList(rgba.length).setAll(0, rgba);
      mskPtr.asTypedList(mask.length).setAll(0, mask);

      _checkReturnCode(
        bindings.seika_analyze(imgPtr, mskPtr, width, height, outPtr),
      );

      final raw = outPtr.ref;
      return SeikaAnalysis(
        maskRatio: raw.mask_ratio,
        textureVariance: raw.texture_variance,
        edgeCoherence: raw.edge_coherence,
        recommended: _strategyToEngine(raw.recommended_strategy),
      );
    } finally {
      calloc.free(imgPtr);
      calloc.free(mskPtr);
      calloc.free(outPtr);
    }
  }

  static Uint8List _inpaintSync(
    Uint8List rgba,
    Uint8List mask,
    int width,
    int height,
    SeikaQuality quality,
  ) {
    _validateInput(rgba, mask, width, height);

    final bindings = SeikaBindings(_lib);
    final imgPtr = calloc<Uint8>(rgba.length);
    final mskPtr = calloc<Uint8>(mask.length);
    final outPtr = calloc<Uint8>(rgba.length);
    final cfgPtr = calloc<SeikaConfig>();

    try {
      imgPtr.asTypedList(rgba.length).setAll(0, rgba);
      mskPtr.asTypedList(mask.length).setAll(0, mask);

      cfgPtr.ref = switch (quality) {
        SeikaQuality.fast => bindings.seika_config_fast(),
        SeikaQuality.balanced => bindings.seika_config_balanced(),
        SeikaQuality.quality => bindings.seika_config_quality(),
      };

      _checkReturnCode(
        bindings.seika_inpaint(imgPtr, mskPtr, width, height, cfgPtr, outPtr),
      );

      return Uint8List.fromList(outPtr.asTypedList(rgba.length));
    } finally {
      calloc.free(imgPtr);
      calloc.free(mskPtr);
      calloc.free(outPtr);
      calloc.free(cfgPtr);
    }
  }

  static void _validateInput(Uint8List rgba, Uint8List mask, int w, int h) {
    if (w <= 0 || h <= 0) {
      throw SeikaInvalidInputException('Invalid dimensions: ${w}x$h');
    }
    if (rgba.length != w * h * 4) {
      throw SeikaInvalidInputException(
        'rgba length ${rgba.length} != ${w * h * 4}',
      );
    }
    if (mask.length != w * h) {
      throw SeikaInvalidInputException(
        'mask length ${mask.length} != ${w * h}',
      );
    }
  }

  static void _checkReturnCode(int code) {
    if (code != 0) throw SeikaInferenceException('seika C error $code');
  }

  static SeikaEngine _strategyToEngine(int s) => switch (s) {
    0 => SeikaEngine.patchMatch,
    1 => SeikaEngine.neural,
    _ => SeikaEngine.auto,
  };
}

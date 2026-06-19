import 'dart:typed_data';

import 'package:seika/src/engines/migan_engine.dart';
import 'package:seika/src/models/model_info.dart';
import 'package:seika/src/models/model_manager.dart';

import 'engines/lama_engine.dart';
import 'engines/patchmatch_engine.dart';
import 'exceptions.dart';
import 'models.dart';

/// Smart inpainting engine.
///
/// Routes automatically between PatchMatch (always available, zero extra MB)
/// and neural models — LaMa or MI-GAN (require one-time download).
///
class Seika {
  SeikaModelManager _activeManager;

  SeikaModelManager get modelManager => _activeManager;

  final PatchMatchEngine _pm = const PatchMatchEngine();
  final LamaEngine _lama = LamaEngine();
  final MiganEngine _migan = MiganEngine();

  Seika({SeikaModelInfo? model})
    : _activeManager = SeikaModelManager(info: model ?? SeikaModelInfo.lama);

  Future<void> switchModel(SeikaModelInfo info) async {
    await _lama.dispose();
    await _migan.dispose();
    _activeManager = SeikaModelManager(info: info);
  }

  Future<SeikaAnalysis> analyze(
    Uint8List rgba,
    Uint8List mask,
    int width,
    int height,
  ) => _pm.analyze(rgba, mask, width, height);

  Future<SeikaInpaintResult> inpaint(
    Uint8List rgba,
    Uint8List mask,
    int width,
    int height, {
    SeikaInpaintOptions options = const SeikaInpaintOptions(),
  }) async {
    final sw = Stopwatch()..start();

    final analysis = await _pm.analyze(rgba, mask, width, height);
    final engine = await _resolveEngine(options.engine, analysis);

    final Uint8List output;

    switch (engine) {
      case SeikaEngine.neural:
        final modelPath = await _activeManager.localPath();
        final modelType = _activeManager.info.type;

        final dilatedMask = _dilateMask(mask, width, height, radius: 8);

        final Uint8List rawOut;
        if (modelType == SeikaModelType.migan) {
          await _migan.load(modelPath);
          rawOut = await _migan.inpaint(rgba, dilatedMask, width, height);
        } else {
          await _lama.load(modelPath);
          rawOut = await _lama.inpaint(rgba, dilatedMask, width, height);
        }

        output = _softBlend(rawOut, rgba, mask, width, height, blendRadius: 10);

      case SeikaEngine.patchMatch || SeikaEngine.auto:
        output = await _pm.inpaint(rgba, mask, width, height, options.quality);
    }

    sw.stop();

    return SeikaInpaintResult(
      image: output,
      engineUsed: engine,
      duration: sw.elapsed,
      analysis: analysis,
    );
  }

  Future<void> unloadModel() async {
    await _lama.dispose();
    await _migan.dispose();
  }

  Future<SeikaEngine> _resolveEngine(
    SeikaEngine requested,
    SeikaAnalysis analysis,
  ) async {
    switch (requested) {
      case SeikaEngine.patchMatch:
        return SeikaEngine.patchMatch;

      case SeikaEngine.neural:
        if (!await modelManager.isAvailable()) {
          throw const SeikaModelNotAvailableException();
        }
        return SeikaEngine.neural;

      case SeikaEngine.auto:
        if (analysis.recommended == SeikaEngine.neural &&
            await modelManager.isAvailable()) {
          return SeikaEngine.neural;
        }
        return SeikaEngine.patchMatch;
    }
  }

  Uint8List _dilateMask(Uint8List mask, int w, int h, {int radius = 8}) {
    final out = Uint8List(w * h);

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        if (mask[y * w + x] <= 128) continue;
        for (int dy = -radius; dy <= radius; dy++) {
          for (int dx = -radius; dx <= radius; dx++) {
            if (dx * dx + dy * dy > radius * radius) continue;
            final nx = x + dx, ny = y + dy;
            if (nx >= 0 && nx < w && ny >= 0 && ny < h) {
              out[ny * w + nx] = 255;
            }
          }
        }
      }
    }
    return out;
  }

  Uint8List _softBlend(
    Uint8List neural,
    Uint8List original,
    Uint8List mask,
    int w,
    int h, {
    int blendRadius = 10,
  }) {
    final df = List<int>.filled(w * h, 0);
    final queue = <int>[];

    for (int i = 0; i < w * h; i++) {
      if (mask[i] > 128) df[i] = -1;
    }

    for (int y = 0; y < h; y++) {
      for (int x = 0; x < w; x++) {
        if (mask[y * w + x] <= 128) continue;
        bool boundary = false;
        if (x > 0 && mask[y * w + x - 1] <= 128) boundary = true;
        if (x < w - 1 && mask[y * w + x + 1] <= 128) boundary = true;
        if (y > 0 && mask[(y - 1) * w + x] <= 128) boundary = true;
        if (y < h - 1 && mask[(y + 1) * w + x] <= 128) boundary = true;
        if (boundary) {
          df[y * w + x] = 1;
          queue.add(y * w + x);
        }
      }
    }

    const dirs = [
      [-1, 0],
      [1, 0],
      [0, -1],
      [0, 1],
    ];
    int qi = 0;
    while (qi < queue.length) {
      final idx = queue[qi++];
      final cy = idx ~/ w;
      final cx = idx % w;
      final d = df[idx];
      if (d >= blendRadius) continue;

      for (final dir in dirs) {
        final nx = cx + dir[0], ny = cy + dir[1];
        if (nx < 0 || nx >= w || ny < 0 || ny >= h) continue;
        final ni = ny * w + nx;
        if (df[ni] != -1) continue;
        df[ni] = d + 1;
        queue.add(ni);
      }
    }

    final out = Uint8List(w * h * 4);

    for (int i = 0; i < w * h; i++) {
      final dist = df[i];

      if (dist == 0) {
        out[i * 4] = original[i * 4];
        out[i * 4 + 1] = original[i * 4 + 1];
        out[i * 4 + 2] = original[i * 4 + 2];
        out[i * 4 + 3] = original[i * 4 + 3];
      } else if (dist == -1) {
        out[i * 4] = neural[i * 4];
        out[i * 4 + 1] = neural[i * 4 + 1];
        out[i * 4 + 2] = neural[i * 4 + 2];
        out[i * 4 + 3] = 255;
      } else {
        final alpha = dist / blendRadius;
        for (int c = 0; c < 3; c++) {
          final n = neural[i * 4 + c].toDouble();
          final o = original[i * 4 + c].toDouble();
          out[i * 4 + c] = (alpha * n + (1.0 - alpha) * o).round().clamp(
            0,
            255,
          );
        }
        out[i * 4 + 3] = 255;
      }
    }

    return out;
  }
}

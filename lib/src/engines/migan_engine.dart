import 'dart:io';
import 'dart:typed_data';
import 'package:onnxruntime_v2/onnxruntime_v2.dart';
import '../exceptions.dart';

class MiganEngine {
  OrtSession? _session;

  bool get isLoaded => _session != null;

  Future<void> load(String modelPath) async {
    if (_session != null) return;
    try {
      OrtEnv.instance.init();
      final opts = OrtSessionOptions();
      final bytes = await File(modelPath).readAsBytes();
      _session = OrtSession.fromBuffer(bytes, opts);
      opts.release();
    } catch (e) {
      throw SeikaInferenceException(
        'Failed to load MI-GAN model from $modelPath',
        cause: e,
      );
    }
  }

  Future<void> dispose() async {
    _session?.release();
    _session = null;
    OrtEnv.instance.release();
  }

  Future<Uint8List> inpaint(
    Uint8List rgba,
    Uint8List mask,
    int width,
    int height,
  ) async {
    if (_session == null) throw const SeikaModelNotAvailableException();

    try {
      final rgbChw = _toRgbChw(rgba, width, height);

      final maskChw = _invertMask(mask);

      final inputNames = _session!.inputNames;
      final inputs = {
        inputNames[0]: OrtValueTensor.createTensorWithDataList(rgbChw, [
          1,
          3,
          height,
          width,
        ]),
        inputNames[1]: OrtValueTensor.createTensorWithDataList(maskChw, [
          1,
          1,
          height,
          width,
        ]),
      };

      final runOpts = OrtRunOptions();
      final outputs = await _session!.runAsync(runOpts, inputs);
      runOpts.release();

      // 3. Output [1, 3, H, W] → RGBA
      final rawOut = (outputs!.first! as OrtValueTensor).value as List;
      final out = _chw3ToRgba(rawOut, width, height);

      for (final t in inputs.values) {
        t.release();
      }
      for (var t in outputs) {
        t?.release();
      }

      return out;
    } catch (e) {
      if (e is SeikaException) rethrow;
      throw SeikaInferenceException('MI-GAN inference failed', cause: e);
    }
  }

  Uint8List _toRgbChw(Uint8List rgba, int w, int h) {
    final area = w * h;
    final chw = Uint8List(area * 3);
    for (int i = 0; i < area; i++) {
      chw[0 * area + i] = rgba[i * 4 + 0];
      chw[1 * area + i] = rgba[i * 4 + 1];
      chw[2 * area + i] = rgba[i * 4 + 2];
    }
    return chw;
  }

  Uint8List _invertMask(Uint8List mask) {
    final inv = Uint8List(mask.length);
    for (int i = 0; i < mask.length; i++) {
      inv[i] = mask[i] > 128 ? 0 : 255;
    }
    return inv;
  }

  Uint8List _chw3ToRgba(List rawOut, int w, int h) {
    final area = w * h;
    final rgba = Uint8List(area * 4);
    final batch = rawOut[0] as List;

    if (batch[0] is List) {
      final rPlane = batch[0] as List;
      final gPlane = batch[1] as List;
      final bPlane = batch[2] as List;
      int i = 0;
      for (int y = 0; y < h; y++) {
        final rRow = rPlane[y] as List;
        final gRow = gPlane[y] as List;
        final bRow = bPlane[y] as List;
        for (int x = 0; x < w; x++) {
          rgba[i * 4 + 0] = (rRow[x] as num).toInt().clamp(0, 255);
          rgba[i * 4 + 1] = (gRow[x] as num).toInt().clamp(0, 255);
          rgba[i * 4 + 2] = (bRow[x] as num).toInt().clamp(0, 255);
          rgba[i * 4 + 3] = 255;
          i++;
        }
      }
    } else {
      for (int i = 0; i < area; i++) {
        rgba[i * 4 + 0] = (batch[0 * area + i] as num).toInt().clamp(0, 255);
        rgba[i * 4 + 1] = (batch[1 * area + i] as num).toInt().clamp(0, 255);
        rgba[i * 4 + 2] = (batch[2 * area + i] as num).toInt().clamp(0, 255);
        rgba[i * 4 + 3] = 255;
      }
    }
    return rgba;
  }
}

import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:onnxruntime_v2/onnxruntime_v2.dart';

import '../exceptions.dart';

class LamaEngine {
  static const int _inputSize = 512;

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
        'Failed to load LaMa model from $modelPath',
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
      final imageTensor = _preprocessImage(rgba, width, height);
      final maskTensor = _preprocessMask(mask, width, height);

      final inputNames = _session!.inputNames;
      final inputs = {
        inputNames[0]: OrtValueTensor.createTensorWithDataList(imageTensor, [
          1,
          3,
          _inputSize,
          _inputSize,
        ]),
        inputNames[1]: OrtValueTensor.createTensorWithDataList(maskTensor, [
          1,
          1,
          _inputSize,
          _inputSize,
        ]),
      };

      final runOpts = OrtRunOptions();
      final outputs = await _session!.runAsync(runOpts, inputs);
      runOpts.release();

      final rawTensor = (outputs!.first! as OrtValueTensor).value as List;
      final batchData = rawTensor[0] as List;

      final area = _inputSize * _inputSize;
      final flatCHW = List<double>.filled(3 * area, 0.0);

      for (int c = 0; c < 3; c++) {
        final rows = batchData[c] as List;
        for (int y = 0; y < _inputSize; y++) {
          final row = rows[y] as List;
          for (int x = 0; x < _inputSize; x++) {
            flatCHW[c * area + y * _inputSize + x] = (row[x] as num).toDouble();
          }
        }
      }

      for (final t in inputs.values) {
        t.release();
      }
      for (var t in outputs) {
        t?.release();
      }

      return _postprocess(flatCHW, width, height);
    } catch (e) {
      if (e is SeikaException) rethrow;
      throw SeikaInferenceException('LaMa inference failed', cause: e);
    }
  }

  Float32List _preprocessImage(Uint8List rgba, int w, int h) {
    final src = img.Image.fromBytes(
      width: w,
      height: h,
      bytes: rgba.buffer,
      order: img.ChannelOrder.rgba,
    );
    final resized = img.copyResize(
      src,
      width: _inputSize,
      height: _inputSize,
      interpolation: img.Interpolation.linear,
    );

    final tensor = Float32List(_inputSize * _inputSize * 3);
    final area = _inputSize * _inputSize;
    for (int y = 0; y < _inputSize; y++) {
      for (int x = 0; x < _inputSize; x++) {
        final px = resized.getPixel(x, y);
        final idx = y * _inputSize + x;
        tensor[0 * area + idx] = px.r / 255.0;
        tensor[1 * area + idx] = px.g / 255.0;
        tensor[2 * area + idx] = px.b / 255.0;
      }
    }
    return tensor;
  }

  Float32List _preprocessMask(Uint8List mask, int w, int h) {
    final src = img.Image.fromBytes(
      width: w,
      height: h,
      bytes: mask.buffer,
      numChannels: 1,
    );
    final resized = img.copyResize(
      src,
      width: _inputSize,
      height: _inputSize,
      interpolation: img.Interpolation.nearest,
    );

    final tensor = Float32List(_inputSize * _inputSize);
    for (int y = 0; y < _inputSize; y++) {
      for (int x = 0; x < _inputSize; x++) {
        tensor[y * _inputSize + x] = resized.getPixel(x, y).r > 128 ? 1.0 : 0.0;
      }
    }
    return tensor;
  }

  Uint8List _postprocess(List<double> output, int origW, int origH) {
    final area = _inputSize * _inputSize;

    final rgba512 = Uint8List(_inputSize * _inputSize * 4);
    for (int i = 0; i < area; i++) {
      rgba512[i * 4 + 0] = output[0 * area + i]
          .clamp(0.0, 255.0)
          .round()
          .toInt();
      rgba512[i * 4 + 1] = output[1 * area + i]
          .clamp(0.0, 255.0)
          .round()
          .toInt();
      rgba512[i * 4 + 2] = output[2 * area + i]
          .clamp(0.0, 255.0)
          .round()
          .toInt();
      rgba512[i * 4 + 3] = 255;
    }

    if (origW == _inputSize && origH == _inputSize) {
      return rgba512;
    }
    final srcImg = img.Image.fromBytes(
      width: _inputSize,
      height: _inputSize,
      bytes: rgba512.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    final resized = img.copyResize(
      srcImg,
      width: origW,
      height: origH,
      interpolation: img.Interpolation.linear,
    );

    final out = Uint8List(origW * origH * 4);
    for (int y = 0; y < origH; y++) {
      for (int x = 0; x < origW; x++) {
        final px = resized.getPixel(x, y);
        final idx = (y * origW + x) * 4;
        out[idx] = px.r.toInt();
        out[idx + 1] = px.g.toInt();
        out[idx + 2] = px.b.toInt();
        out[idx + 3] = 255;
      }
    }
    return out;
  }
}

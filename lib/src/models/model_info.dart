/// Metadata for a downloadable inpainting model.
class SeikaModelInfo {
  final String id;
  final String name;
  final String description;

  final String url;
  final String sha256;

  /// Approximate compressed size in bytes (for progress display).
  final int sizeBytes;

  final String version;

  final SeikaModelType type;

  final List<String> tags;

  const SeikaModelInfo({
    required this.id,
    required this.name,
    required this.description,
    required this.url,
    required this.sha256,
    required this.sizeBytes,
    required this.version,
    required this.type,
    this.tags = const [],
  });

  static const lama = SeikaModelInfo(
    id: 'lama-fp32',
    name: 'LaMa',
    description: 'High quality - general use',
    url: 'https://huggingface.co/Carve/LaMa-ONNX/resolve/main/lama_fp32.onnx',
    sha256: '1faef5301d78db7dda502fe59966957ec4b79dd64e16f03ed96913c7a4eb68d6',
    sizeBytes: 209_000_000, // ~209 MB
    version: 'lama-fp32-v1',
    type: SeikaModelType.lama,
  );

  static const migan = SeikaModelInfo(
    id: 'migan-v2',
    name: 'MI-GAN',
    description: 'Fast · mobile-native · ICCV 2023',
    url:
        'https://huggingface.co/andraniksargsyan/migan/resolve/main/migan_pipeline_v2.onnx',
    sha256: '6f1f3530a1a2324b19752018ce756088b07973cda8d7d890034ace5c8a48c40b',
    sizeBytes: 80_000_000,
    version: 'migan-pipeline-v2',
    type: SeikaModelType.migan,
  );

  static const all = <SeikaModelInfo>[lama, migan];

  @override
  bool operator ==(Object other) => other is SeikaModelInfo && other.id == id;

  @override
  int get hashCode => id.hashCode;

  String get sizeMb => '${(sizeBytes / 1_000_000).round()} MB';
}

enum SeikaModelType { lama, migan }

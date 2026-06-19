import 'package:flutter/material.dart';
import 'package:seika/seika.dart';

class ModelCatalogSheet extends StatefulWidget {
  final SeikaModelInfo selectedModel;
  final Map<String, bool> initialAvailable;
  final ValueChanged<SeikaModelInfo> onModelSelected;
  final ValueChanged<SeikaModelInfo> onModelDeleted;
  final ValueChanged<SeikaModelInfo> onModelDownloaded;

  const ModelCatalogSheet({
    super.key,
    required this.selectedModel,
    required this.initialAvailable,
    required this.onModelSelected,
    required this.onModelDeleted,
    required this.onModelDownloaded,
  });

  @override
  State<ModelCatalogSheet> createState() => _ModelCatalogSheetState();
}

class _ModelCatalogSheetState extends State<ModelCatalogSheet> {
  late Map<String, bool> _available;
  final Map<String, double> _progress = {};
  final Map<String, bool> _downloading = {};
  late SeikaModelInfo _selected;

  final _urlController = TextEditingController();
  final _nameController = TextEditingController();
  bool _showCustomForm = false;

  @override
  void initState() {
    super.initState();
    _available = Map.from(widget.initialAvailable);
    _selected = widget.selectedModel;
  }

  @override
  void dispose() {
    _urlController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _download(SeikaModelInfo model) async {
    setState(() {
      _downloading[model.id] = true;
      _progress[model.id] = 0;
    });
    try {
      await for (final p in SeikaModelManager(info: model).download()) {
        if (mounted) setState(() => _progress[model.id] = p.fraction);
      }
      if (mounted) {
        setState(() {
          _available[model.id] = true;
          _downloading[model.id] = false;
        });
        widget.onModelDownloaded(model);
      }
    } catch (e) {
      if (mounted) setState(() => _downloading[model.id] = false);
    }
  }

  Future<void> _delete(SeikaModelInfo model) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete ${model.name}'),
        content: Text(
          'Remove ${model.sizeMb} from storage?\n\n'
          'You can re-download it anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    await SeikaModelManager(info: model).delete();
    if (!mounted) return;

    setState(() => _available[model.id] = false);
    widget.onModelDeleted(model);

    if (_selected == model) {
      setState(() => _selected = SeikaModelInfo.lama);
    }
  }

  void _select(SeikaModelInfo model) {
    widget.onModelSelected(model);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Row(
              children: [
                const Icon(Icons.model_training, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Model catalog',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'Download and use the models you want',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Scrollable list
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Available models
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
                    child: Text(
                      'Available models',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Colors.black54,
                      ),
                    ),
                  ),

                  ...SeikaModelInfo.all.map((m) => _modelCard(m)),

                  // Coming soon
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 16, 16, 6),
                    child: Text(
                      'Coming soon',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Colors.black54,
                      ),
                    ),
                  ),

                  _comingSoonCard(
                    name: 'LaMa Lite',
                    description:
                        'INT8 quantized version of LaMa. '
                        'Same algorithm, ~4x smaller.',
                    sizeEst: '~55 MB',
                    color: Colors.indigo,
                  ),
                  _comingSoonCard(
                    name: 'MAT',
                    description:
                        'Mask-Aware Transformer (CVPR 2022). '
                        'Better quality for large masks.',
                    sizeEst: '~180 MB',
                    color: Colors.deepPurple,
                  ),

                  // Custom model
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 16, 16, 6),
                    child: Text(
                      'Custom model',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Colors.black54,
                      ),
                    ),
                  ),

                  _customModelSection(),

                  SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modelCard(SeikaModelInfo model) {
    final isSelected = _selected == model;
    final isAvailable = _available[model.id] ?? false;
    final isDownloading = _downloading[model.id] ?? false;
    final progress = _progress[model.id] ?? 0.0;
    final isMigan = model.type == SeikaModelType.migan;
    final accentColor = isMigan ? Colors.teal : Colors.blue;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isSelected
            ? accentColor.withValues(alpha: 0.05)
            : Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected ? accentColor : Colors.grey[200]!,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Name + size + status icon
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          model.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (isSelected)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'ACTIVE',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      model.sizeMb,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isAvailable ? Colors.green[50] : Colors.orange[50],
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isAvailable
                      ? Icons.check_circle
                      : isDownloading
                      ? Icons.downloading
                      : Icons.cloud_download_outlined,
                  color: isAvailable
                      ? Colors.green[600]
                      : isDownloading
                      ? Colors.orange
                      : Colors.orange[400],
                  size: 20,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Description
          Text(
            model.description,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[700],
              height: 1.4,
            ),
          ),

          const SizedBox(height: 8),

          // Tags
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: model.tags
                .map(
                  (tag) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        fontSize: 10,
                        color: accentColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),

          // Download progress
          if (isDownloading) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      backgroundColor: Colors.grey[200],
                      valueColor: AlwaysStoppedAnimation(accentColor),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${(progress * 100).toInt()}%',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey[600],
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Downloading ${model.sizeMb}...',
              style: TextStyle(fontSize: 11, color: Colors.orange[700]),
            ),
          ],

          const SizedBox(height: 10),

          // Action buttons
          Row(
            children: [
              if (!isAvailable && !isDownloading)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _download(model),
                    icon: const Icon(Icons.download, size: 16),
                    label: Text('Download (${model.sizeMb})'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      textStyle: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),

              if (isDownloading)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: null,
                    icon: SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accentColor,
                      ),
                    ),
                    label: const Text('Downloading...'),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: accentColor),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),

              if (isAvailable && !isSelected)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _select(model),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Use this model'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      textStyle: const TextStyle(fontSize: 13),
                    ),
                  ),
                ),

              if (isAvailable && isSelected)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: null,
                    icon: Icon(
                      Icons.check_circle,
                      size: 16,
                      color: accentColor,
                    ),
                    label: Text(
                      'Active model',
                      style: TextStyle(color: accentColor),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: accentColor),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),

              if (isAvailable && !isDownloading) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => _delete(model),
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 16,
                    color: Colors.red,
                  ),
                  label: const Text(
                    'Delete',
                    style: TextStyle(color: Colors.red),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.red[300]!),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _comingSoonCard({
    required String name,
    required String description,
    required String sizeEst,
    required Color color,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.hourglass_empty, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.grey[200],
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Coming soon',
                        style: TextStyle(
                          fontSize: 9,
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey[600],
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sizeEst,
                  style: TextStyle(
                    fontSize: 11,
                    color: color,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _customModelSection() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.purple[50],
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.add_link,
                  size: 18,
                  color: Colors.purple[400],
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Load model from URL',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'Load any ONNX inpainting model compatible with seika.',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => setState(() => _showCustomForm = !_showCustomForm),
                child: Icon(
                  _showCustomForm ? Icons.expand_less : Icons.expand_more,
                  color: Colors.grey,
                ),
              ),
            ],
          ),

          if (_showCustomForm) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),

            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'Model name',
                hintText: 'My ONNX model',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                isDense: true,
              ),
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 8),

            TextField(
              controller: _urlController,
              decoration: InputDecoration(
                labelText: 'Model URL (.onnx)',
                hintText: 'https://huggingface.co/.../model.onnx',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                isDense: true,
              ),
              style: const TextStyle(fontSize: 13),
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 4),

            Text(
              'The model must be compatible with ONNX Runtime and accept '
              'the same inputs as LaMa (image + mask).',
              style: TextStyle(fontSize: 10, color: Colors.grey[600]),
            ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _urlController.text.trim().isEmpty
                    ? null
                    : _loadCustomModel,
                icon: const Icon(Icons.download, size: 16),
                label: const Text('Download model'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purple[600],
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _loadCustomModel() {
    final url = _urlController.text.trim();
    final name = _nameController.text.trim().isEmpty
        ? 'Custom Model'
        : _nameController.text.trim();
    if (url.isEmpty) return;

    final fileName = url.split('/').last.replaceAll('.onnx', '');

    final customModel = SeikaModelInfo(
      id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      description: 'Custom model loaded from URL.',
      url: url,
      sha256: '',
      sizeBytes: 0,
      version: fileName,
      type: SeikaModelType.lama,
      tags: ['custom'],
    );

    setState(() {
      _showCustomForm = false;
      _urlController.clear();
      _nameController.clear();
    });

    _download(customModel);
  }
}

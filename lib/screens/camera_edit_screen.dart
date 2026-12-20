import 'package:flutter/material.dart';
import '../models/camera.dart';
import '../services/camera_service.dart';

class CameraEditScreen extends StatefulWidget {
  final Camera? camera; // null for add, Camera object for edit

  const CameraEditScreen({super.key, this.camera});

  @override
  State<CameraEditScreen> createState() => _CameraEditScreenState();
}

class _CameraEditScreenState extends State<CameraEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late List<TextEditingController> _urlControllers;
  late TextEditingController _descriptionController;
  final CameraService _cameraService = CameraService();

  @override
  void initState() {
    super.initState();
    final camera = widget.camera;
    _nameController = TextEditingController(text: camera?.name ?? '');
    final urls = camera?.liveRtspUrls ?? const <String>[];
    _urlControllers = [
      for (final url in urls.isEmpty ? const [''] : urls)
        TextEditingController(text: url),
    ];
    _descriptionController =
        TextEditingController(text: camera?.description ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    for (final controller in _urlControllers) {
      controller.dispose();
    }
    _descriptionController.dispose();
    super.dispose();
  }

  void _addUrl() {
    setState(() {
      _urlControllers.add(TextEditingController());
    });
  }

  void _removeUrl(int index) {
    if (_urlControllers.length <= 1) return;
    setState(() {
      _urlControllers.removeAt(index).dispose();
    });
  }

  String? _validateUrl(String? value, {required bool required}) {
    final trimmedValue = value?.trim() ?? '';
    if (trimmedValue.isEmpty) {
      return required ? 'Por favor, insira a URL RTSP' : null;
    }
    if (!Camera.isValidRtspUrl(trimmedValue)) {
      return 'A URL RTSP deve ser válida e conter host/porta';
    }
    return null;
  }

  Future<void> _saveCamera() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final urls = _urlControllers
        .map((controller) => controller.text.trim())
        .where(Camera.isValidRtspUrl)
        .toList();
    if (urls.isEmpty) return;

    final baseCamera = widget.camera;
    final newCamera = (baseCamera ?? Camera(id: 0, name: '', rtspUrl: '')).copyWith(
      id: baseCamera?.id ?? 0,
      name: _nameController.text.trim(),
      rtspUrl: urls.first,
      extraRtspUrls: urls.skip(1).toList(),
      description: _descriptionController.text.trim(),
    );

    if (widget.camera == null) {
      await _cameraService.addCamera(newCamera);
    } else {
      await _cameraService.updateCamera(newCamera);
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(
              'Câmera ${widget.camera == null ? 'adicionada' : 'atualizada'} com sucesso!')),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title:
            Text(widget.camera == null ? 'ADICIONAR CÂMERA' : 'EDITAR CÂMERA'),
        backgroundColor: Theme.of(context).colorScheme.surface,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Nome da Câmera'),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Por favor, insira o nome da câmera';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              for (var index = 0; index < _urlControllers.length; index++) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _urlControllers[index],
                        decoration: InputDecoration(
                          labelText: index == 0
                              ? 'URL RTSP'
                              : 'URL RTSP ${index + 1}',
                        ),
                        validator: (value) =>
                            _validateUrl(value, required: index == 0),
                      ),
                    ),
                    if (index > 0)
                      IconButton(
                        tooltip: 'Remover URL',
                        onPressed: () => _removeUrl(index),
                        icon: const Icon(Icons.close),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _addUrl,
                  icon: const Icon(Icons.add),
                  label: const Text('Adicionar outra URL'),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _descriptionController,
                decoration:
                    const InputDecoration(labelText: 'Descrição (opcional)'),
                maxLines: 3,
              ),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: _saveCamera,
                child: Text(widget.camera == null ? 'ADICIONAR' : 'SALVAR'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

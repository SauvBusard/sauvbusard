import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/photo_pipeline.dart';
import '../../core/qa/qa_id.dart';
import '../../i18n/strings.g.dart';
import 'capture_keys.dart';

const brightnessRange = 50.0;

ColorFilter brightnessFilter(double percent) {
  final f = 1 + percent / 100;
  return ColorFilter.matrix(<double>[
    f,
    0,
    0,
    0,
    0,
    0,
    f,
    0,
    0,
    0,
    0,
    0,
    f,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);
}

class PhotoEditorScreen extends StatefulWidget {
  const PhotoEditorScreen({super.key, required this.source});

  final Uint8List source;

  @override
  State<PhotoEditorScreen> createState() => _PhotoEditorScreenState();
}

class _PhotoEditorScreenState extends State<PhotoEditorScreen> {
  final _cropController = CropController();
  Uint8List? _working;
  double _brightness = 0;
  bool _cropping = false;
  bool _busy = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final processed = await compressForUpload(widget.source);
      if (!mounted) return;
      setState(() {
        _working = processed.bytes;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _busy = false;
      });
    }
  }

  Future<void> _guarded(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rotate() => _guarded(() async {
    final rotated = await rotateQuarterTurns(_working!, 1);
    if (mounted) setState(() => _working = rotated.bytes);
  });

  void _toggleCrop() {
    if (_cropping) {
      setState(() => _busy = true);
      _cropController.crop();
    } else {
      setState(() => _cropping = true);
    }
  }

  Future<void> _onCropped(CropResult result) async {
    switch (result) {
      case CropSuccess(:final croppedImage):
        try {
          final processed = await compressForUpload(croppedImage);
          if (!mounted) return;
          setState(() {
            _working = processed.bytes;
            _cropping = false;
            _busy = false;
          });
        } catch (_) {
          if (!mounted) return;
          setState(() {
            _failed = true;
            _cropping = false;
            _busy = false;
          });
        }
      case CropFailure():
        if (!mounted) return;
        setState(() {
          _failed = true;
          _cropping = false;
          _busy = false;
        });
    }
  }

  Future<void> _done() async {
    final bytes = _working;
    if (bytes == null) return;
    setState(() => _busy = true);
    try {
      final result = _brightness == 0
          ? bytes
          : (await adjustBrightness(bytes, _brightness)).bytes;
      if (mounted) context.pop(result);
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final working = _working;
    return Scaffold(
      appBar: AppBar(
        title: Text(t.photoEditor.title),
        leading: QaId(
          CaptureKeys.editorCancel,
          child: IconButton(
            tooltip: t.photoEditor.cancel,
            icon: const Icon(Icons.close),
            onPressed: () => context.pop(),
          ),
        ),
      ),
      body: QaId(
        CaptureKeys.editorScreen,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black,
                      child: working == null
                          ? const SizedBox.shrink()
                          : _cropping
                          ? Crop(
                              key: ValueKey(working),
                              image: working,
                              controller: _cropController,
                              onCropped: _onCropped,
                              baseColor: Colors.black,
                            )
                          : QaId(
                              CaptureKeys.editorPreview,
                              child: ColorFiltered(
                                colorFilter: brightnessFilter(_brightness),
                                child: Image.memory(
                                  working,
                                  key: ValueKey(working),
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                    ),
                  ),
                  if (_busy)
                    Positioned.fill(
                      child: ColoredBox(
                        color: Colors.black38,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(),
                              const SizedBox(height: 12),
                              Text(
                                t.photoEditor.processing,
                                style: const TextStyle(color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_failed)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  t.photoEditor.error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.brightness_6),
                        Expanded(
                          child: QaId(
                            CaptureKeys.editorBrightness,
                            child: Slider(
                              value: _brightness,
                              min: -brightnessRange,
                              max: brightnessRange,
                              divisions: 20,
                              label: t.photoEditor.brightness_value(
                                value: _brightness.round().toString(),
                              ),
                              onChanged: _busy || _cropping
                                  ? null
                                  : (v) => setState(() => _brightness = v),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 56,
                          child: Text(
                            t.photoEditor.brightness_value(
                              value: _brightness.round().toString(),
                            ),
                            textAlign: TextAlign.end,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        QaId(
                          CaptureKeys.editorRotate,
                          child: OutlinedButton.icon(
                            onPressed: _busy || _cropping || working == null
                                ? null
                                : _rotate,
                            icon: const Icon(Icons.rotate_90_degrees_cw),
                            label: Text(t.photoEditor.rotate),
                          ),
                        ),
                        QaId(
                          CaptureKeys.editorCrop,
                          child: OutlinedButton.icon(
                            onPressed: _busy || working == null
                                ? null
                                : _toggleCrop,
                            icon: const Icon(Icons.crop),
                            label: Text(
                              _cropping
                                  ? t.photoEditor.crop_apply
                                  : t.photoEditor.crop,
                            ),
                          ),
                        ),
                        if (_cropping)
                          QaId(
                            CaptureKeys.editorCropCancel,
                            child: TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => setState(() => _cropping = false),
                              child: Text(t.photoEditor.crop_cancel),
                            ),
                          ),
                        QaId(
                          CaptureKeys.editorDone,
                          child: FilledButton.icon(
                            onPressed: _busy || _cropping || working == null
                                ? null
                                : _done,
                            icon: const Icon(Icons.check),
                            label: Text(t.photoEditor.done),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/photo_source.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../capture/media/capture_media.dart';
import '../settings/diagnostic_actions.dart';
import 'auth_keys.dart';
import 'membership_card_upload.dart';
import 'auth_widgets.dart';
import 'membership_card_flow.dart';

class RegisterCardGroup extends ConsumerStatefulWidget {
  const RegisterCardGroup({
    super.key,
    required this.onChanged,
    this.enabled = true,
  });

  final ValueChanged<Uint8List?> onChanged;
  final bool enabled;

  @override
  ConsumerState<RegisterCardGroup> createState() => _RegisterCardGroupState();
}

class _RegisterCardGroupState extends ConsumerState<RegisterCardGroup> {
  DecodedPhoto? _source;
  Uint8List? _jpeg;
  bool _preparing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _recoverLost());
  }

  Future<void> _recoverLost() async {
    final source = ref.read(cardPhotoSourceProvider);
    if (source is! LostPhotoRecovery) return;
    try {
      final lost = await (source as LostPhotoRecovery).recoverLost();
      if (lost == null || !mounted || _jpeg != null) return;
      await _prepare(() => decodePhoto(lost.bytes), origin: PhotoOrigin.camera);
    } on Object catch (e, stack) {
      if (mounted) {
        setState(() => _error = cardPrepareErrorMessage(ref, e, origin: PhotoOrigin.camera, stack: stack));
      }
    }
  }

  Future<void> _prepare(
    Future<DecodedPhoto?> Function() load, {
    PhotoOrigin? origin,
  }) async {
    setState(() {
      _preparing = true;
      _error = null;
    });
    try {
      final photo = await load();
      if (photo == null || !mounted) return;
      final jpeg = await prepareCardJpeg(photo);
      if (!mounted) return;
      setState(() {
        _source = photo;
        _jpeg = jpeg;
      });
      widget.onChanged(jpeg);
    } on Object catch (e, stack) {
      if (mounted) setState(() => _error = cardPrepareErrorMessage(ref, e, origin: origin, stack: stack));
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<void> _pick(PhotoOrigin origin) =>
      _prepare(() => pickCardPhoto(ref, origin), origin: origin);

  Future<void> _change() async {
    final origin = await chooseCardSource(
      context,
      cameraKey: AuthKeys.registerCardCamera,
      galleryKey: AuthKeys.registerCardGallery,
    );
    if (origin != null && mounted) await _pick(origin);
  }

  Future<void> _edit() async {
    final source = _source;
    if (source == null) return;
    await _prepare(() => editCardPhoto(context, source));
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final r = t.auth.register;
    final stacked = sbTextScale(context) > 1.3;
    final ready = _jpeg != null && !_preparing;
    final Widget body;
    if (_preparing) {
      body = Semantics(
        liveRegion: true,
        container: true,
        child: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(r.card_preparing, style: sb.text.bodySmall)),
          ],
        ),
      );
    } else if (ready) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          QaId(
            AuthKeys.registerCardPreview,
            child: Semantics(
              label: r.card_preview_label,
              image: true,
              excludeSemantics: true,
              child: Container(
                height: 120,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.line, width: sb.borderWidth),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.memory(
                  _jpeg!,
                  height: 120,
                  fit: BoxFit.contain,
                  cacheHeight: 240,
                  gaplessPlayback: true,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              r.card_ready,
              style: sb.text.bodySmall.copyWith(color: c.primary),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              SbButton(
                label: r.card_edit,
                kind: SbButtonKind.text,
                onPressed: widget.enabled ? _edit : null,
                qaKey: AuthKeys.registerCardEdit,
              ),
              SbButton(
                label: r.card_change,
                kind: SbButtonKind.text,
                onPressed: widget.enabled ? _change : null,
                qaKey: AuthKeys.registerCardChange,
              ),
            ],
          ),
        ],
      );
    } else {
      final camera = SbButton(
        label: r.card_camera,
        kind: SbButtonKind.outline,
        expanded: true,
        leading: const Icon(Icons.photo_camera_outlined),
        onPressed: widget.enabled ? () => _pick(PhotoOrigin.camera) : null,
        qaKey: AuthKeys.registerCardCamera,
      );
      final gallery = SbButton(
        label: r.card_gallery,
        kind: SbButtonKind.outline,
        expanded: true,
        leading: const Icon(Icons.photo_library_outlined),
        onPressed: widget.enabled ? () => _pick(PhotoOrigin.gallery) : null,
        qaKey: AuthKeys.registerCardGallery,
      );
      body = stacked
          ? Column(children: [camera, const SizedBox(height: 8), gallery])
          : Row(
              children: [
                Expanded(child: camera),
                const SizedBox(width: 8),
                Expanded(child: gallery),
              ],
            );
    }
    return QaId(
      AuthKeys.registerCard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(r.card_label, style: sb.text.label),
          const SizedBox(height: 4),
          Text(
            r.card_help,
            style: sb.text.bodySmall.copyWith(color: c.inkMuted),
          ),
          const SizedBox(height: 4),
          Text(
            r.card_help_hide,
            style: sb.text.caption.copyWith(color: c.inkMuted),
          ),
          const SizedBox(height: 12),
          body,
          if (_error != null) ...[
            const SizedBox(height: 8),
            AuthErrorBox(message: _error!, qaKey: AuthKeys.registerCardError),
            if (_error != t.auth.register.card_too_small)
              Align(
                alignment: Alignment.centerLeft,
                child: SbButton(
                  label: t.settings.diagnostic_link,
                  kind: SbButtonKind.text,
                  onPressed: () => showDiagnosticSheet(context, ref),
                  qaKey: AuthKeys.registerCardDiagnostic,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

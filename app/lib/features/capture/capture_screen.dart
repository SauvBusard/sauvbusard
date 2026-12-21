import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/photo_source.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/ui/choice_field.dart';
import '../../i18n/strings.g.dart';
import 'capture_controller.dart';
import 'capture_keys.dart';
import 'location_picker_screen.dart';
import 'widgets.dart';

final _dateFormat = DateFormat('dd/MM/yyyy HH:mm');

class CaptureScreen extends ConsumerWidget {
  const CaptureScreen({super.key, this.editId});

  final String? editId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = captureFormProvider(editId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final errors = controller.errors;
    final canSave =
        !state.loading && !state.saving && state.hasLocation && errors.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(state.isEdit ? t.capture.title_edit : t.capture.title),
      ),
      body: QaId(
        CaptureKeys.screen,
        child: state.loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  _LocationSection(editId: editId),
                  const SizedBox(height: 16),
                  _DateTimeField(editId: editId),
                  const SizedBox(height: 16),
                  ChoiceField<String>(
                    qaKey: CaptureKeys.species,
                    label: t.capture.species,
                    value: state.species,
                    options: [
                      for (final code in codes.species)
                        ChoiceOption(
                          value: code,
                          label: speciesLabel(code),
                          code: code,
                        ),
                    ],
                    onChanged: controller.setSpecies,
                  ),
                  const SizedBox(height: 16),
                  ChoiceField<String>(
                    qaKey: CaptureKeys.sex,
                    label: t.capture.sex,
                    value: state.sex,
                    options: [
                      for (final code in codes.sexes)
                        ChoiceOption(
                          value: code,
                          label: sexLabel(code),
                          code: code,
                        ),
                    ],
                    onChanged: controller.setSex,
                  ),
                  const SizedBox(height: 16),
                  ChoiceField<int>(
                    qaKey: CaptureKeys.behaviour,
                    label: t.capture.behaviour,
                    value: state.breedingIndex,
                    options: [
                      for (final code in codes.breedingIndices)
                        ChoiceOption(
                          value: code,
                          label: breedingOptionLabel(code),
                          code: code == 0 ? 'none' : '$code',
                        ),
                    ],
                    onChanged: controller.setBreeding,
                  ),
                  if (state.sensitive) ...[
                    const SizedBox(height: 8),
                    QaId(
                      CaptureKeys.sensitiveHint,
                      child: _SensitiveBanner(text: t.capture.sensitive_hint),
                    ),
                  ],
                  const SizedBox(height: 16),
                  ChoiceField<String>(
                    qaKey: CaptureKeys.tagStatus,
                    label: t.capture.tag_status,
                    value: state.tagStatus,
                    options: [
                      for (final code in codes.tagStatuses)
                        ChoiceOption(
                          value: code,
                          label: tagStatusLabel(code),
                          code: code,
                        ),
                    ],
                    onChanged: controller.setTagStatus,
                  ),
                  if (state.tagStatus == 'read') ...[
                    const SizedBox(height: 16),
                    QaId(
                      CaptureKeys.wingTagCode,
                      child: SyncedTextField(
                        value: state.wingTagCode,
                        onChanged: controller.setWingTag,
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: const [UpperCaseFormatter()],
                        decoration: InputDecoration(
                          labelText: t.capture.wing_tag_code,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    QaId(
                      CaptureKeys.ringNumber,
                      child: SyncedTextField(
                        value: state.ringNumber,
                        onChanged: controller.setRing,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          labelText: t.capture.ring_number,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  QaId(
                    CaptureKeys.melanistic,
                    child: CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: state.melanistic,
                      title: Text(t.capture.melanistic),
                      onChanged: (v) => controller.setMelanistic(v ?? false),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _CountField(editId: editId),
                  const SizedBox(height: 16),
                  QaId(
                    CaptureKeys.notes,
                    child: SyncedTextField(
                      value: state.notes,
                      onChanged: controller.setNotes,
                      maxLines: 4,
                      keyboardType: TextInputType.multiline,
                      decoration: InputDecoration(
                        labelText: t.capture.notes,
                        alignLabelWithHint: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _PhotosSection(editId: editId),
                  if (errors.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    QaId(
                      CaptureKeys.validationError,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final message in errors)
                            Text(
                              message,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  QaId(
                    CaptureKeys.save,
                    child: FilledButton.icon(
                      onPressed: canSave ? () => _save(context, ref) : null,
                      icon: const Icon(Icons.check),
                      label: Text(t.capture.save),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _save(BuildContext context, WidgetRef ref) async {
    final id = await ref.read(captureFormProvider(editId).notifier).save();
    if (id == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: QaId(CaptureKeys.saved, child: Text(t.capture.saved))),
    );
    if (editId != null) {
      context.go('/observations/$id');
    } else {
      context.go('/map');
    }
  }
}

class _SensitiveBanner extends StatelessWidget {
  const _SensitiveBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.shield_outlined, color: scheme.onTertiaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: scheme.onTertiaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _LocationSection extends ConsumerWidget {
  const _LocationSection({required this.editId});

  final String? editId;

  String _summary(CaptureFormState s) {
    if (s.source == LocationSource.map) return t.capture.location.map_point;
    final lat = s.lat!.toStringAsFixed(5);
    final lon = s.lon!.toStringAsFixed(5);
    final acc = s.accuracyM;
    if (acc == null) {
      return t.capture.location.gps_no_accuracy(lat: lat, lon: lon);
    }
    return t.capture.location.gps(
      lat: lat,
      lon: lon,
      accuracy: acc.round().toString(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = captureFormProvider(editId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.capture.location.title, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            if (state.hasLocation)
              QaId(
                CaptureKeys.locationSummary,
                child: Text(
                  _summary(state),
                  style: theme.textTheme.titleMedium,
                ),
              )
            else if (state.gps == GpsStatus.locating)
              Row(
                children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Text(t.capture.location.locating),
                ],
              )
            else
              QaId(
                CaptureKeys.gpsDenied,
                child: Text(
                  t.capture.gps_denied,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                QaId(
                  CaptureKeys.locationEditOnMap,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final start = state.hasLocation
                          ? LatLng(state.lat!, state.lon!)
                          : null;
                      final picked = await context.push<LatLng>(
                        '/location-picker',
                        extra: LocationPickerArgs(initial: start),
                      );
                      if (picked != null) {
                        controller.setMapPoint(
                          picked.latitude,
                          picked.longitude,
                        );
                      }
                    },
                    icon: const Icon(Icons.edit_location_alt),
                    label: Text(t.capture.location.edit_on_map),
                  ),
                ),
                if (state.gps == GpsStatus.unavailable ||
                    state.source == LocationSource.map)
                  QaId(
                    CaptureKeys.locationRetry,
                    child: TextButton.icon(
                      onPressed: controller.retryGps,
                      icon: const Icon(Icons.my_location),
                      label: Text(t.capture.location.retry),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DateTimeField extends ConsumerWidget {
  const _DateTimeField({required this.editId});

  final String? editId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = captureFormProvider(editId);
    final value = ref.watch(provider.select((s) => s.observedAt));
    final controller = ref.read(provider.notifier);
    return QaId(
      CaptureKeys.datetime,
      child: InkWell(
        onTap: () async {
          final now = ref.read(clockProvider).now();
          final date = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: DateTime(2000),
            lastDate: now.add(const Duration(days: 366)),
          );
          if (date == null || !context.mounted) return;
          final time = await showTimePicker(
            context: context,
            initialTime: TimeOfDay.fromDateTime(value),
          );
          if (time == null) return;
          controller.setObservedAt(
            DateTime(date.year, date.month, date.day, time.hour, time.minute),
          );
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: t.capture.datetime,
            suffixIcon: const Icon(Icons.event),
          ),
          child: Text(_dateFormat.format(value)),
        ),
      ),
    );
  }
}

class _CountField extends ConsumerWidget {
  const _CountField({required this.editId});

  final String? editId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = captureFormProvider(editId);
    final text = ref.watch(provider.select((s) => s.countText));
    final controller = ref.read(provider.notifier);
    return Row(
      children: [
        QaId(
          CaptureKeys.countDec,
          child: IconButton.filledTonal(
            tooltip: t.capture.count_dec,
            onPressed: controller.decrementCount,
            icon: const Icon(Icons.remove),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: QaId(
            CaptureKeys.count,
            child: SyncedTextField(
              value: text,
              onChanged: controller.setCountText,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9-]')),
              ],
              decoration: InputDecoration(labelText: t.capture.count),
            ),
          ),
        ),
        const SizedBox(width: 12),
        QaId(
          CaptureKeys.countInc,
          child: IconButton.filledTonal(
            tooltip: t.capture.count_inc,
            onPressed: controller.incrementCount,
            icon: const Icon(Icons.add),
          ),
        ),
      ],
    );
  }
}

class _PhotosSection extends ConsumerWidget {
  const _PhotosSection({required this.editId});

  final String? editId;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final origin = await showModalBottomSheet<PhotoOrigin>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QaId(
              CaptureKeys.photoSourceCamera,
              child: ListTile(
                leading: const Icon(Icons.photo_camera),
                title: Text(t.capture.photo_camera),
                onTap: () => Navigator.of(sheet).pop(PhotoOrigin.camera),
              ),
            ),
            QaId(
              CaptureKeys.photoSourceGallery,
              child: ListTile(
                leading: const Icon(Icons.photo_library),
                title: Text(t.capture.photo_gallery),
                onTap: () => Navigator.of(sheet).pop(PhotoOrigin.gallery),
              ),
            ),
          ],
        ),
      ),
    );
    if (origin == null || !context.mounted) return;
    final picked = await ref.read(photoSourceProvider).pick(origin);
    if (picked == null || !context.mounted) return;
    final edited = await context.push<Uint8List>(
      '/photo-editor',
      extra: picked.bytes,
    );
    if (edited == null) return;
    try {
      await ref.read(captureFormProvider(editId).notifier).addPhoto(edited);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t.capture.photo_failed)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = captureFormProvider(editId);
    final photos = ref.watch(provider.select((s) => s.photos));
    final controller = ref.read(provider.notifier);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t.capture.photos, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var i = 0; i < photos.length; i++)
              _Thumb(
                photo: photos[i],
                index: i,
                onRemove: () => controller.removePhoto(i),
              ),
          ],
        ),
        if (photos.any((p) => p.blurry))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              t.capture.photo_blurry,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 8),
        QaId(
          CaptureKeys.photoAdd,
          child: OutlinedButton.icon(
            onPressed: () => _add(context, ref),
            icon: const Icon(Icons.add_a_photo),
            label: Text(t.capture.photo_add),
          ),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.photo,
    required this.index,
    required this.onRemove,
  });

  final PhotoDraft photo;
  final int index;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 96,
      height: 96,
      child: Stack(
        children: [
          Positioned.fill(
            child: QaId(
              CaptureKeys.photoThumb(index),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: photo.bytes == null
                    ? ColoredBox(
                        color: scheme.surfaceContainerHighest,
                        child: const Icon(Icons.image),
                      )
                    : Image.memory(
                        photo.bytes!,
                        fit: BoxFit.cover,
                        cacheWidth: 192,
                      ),
              ),
            ),
          ),
          if (photo.blurry)
            Positioned(
              left: 4,
              bottom: 4,
              child: QaId(
                CaptureKeys.photoBlur(index),
                child: Icon(Icons.blur_on, color: scheme.error),
              ),
            ),
          Positioned(
            right: 0,
            top: 0,
            child: QaId(
              CaptureKeys.photoRemove(index),
              child: IconButton.filled(
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                tooltip: t.capture.photo_remove,
                onPressed: onRemove,
                icon: const Icon(Icons.close),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

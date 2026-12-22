import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/trash/trash_keys.dart';
import 'observation_detail_controller.dart';

Future<void> trashObservation(
  BuildContext context,
  WidgetRef ref,
  String id, {
  VoidCallback? onUndone,
}) async {
  final container = ProviderScope.containerOf(context);
  final now = ref.read(clockProvider).now().toUtc();
  await ref.read(observationsDaoProvider).softDelete(id, now);
  if (!context.mounted) return;
  SbToast.show(
    context,
    message: t.observations.delete.toast,
    qaKey: TrashKeys.toast,
    actionLabel: t.observations.delete.undo,
    actionQaKey: TrashKeys.undo,
    onAction: () async {
      await restoreObservation(container, id);
      onUndone?.call();
    },
  );
}

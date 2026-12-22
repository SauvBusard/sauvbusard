import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import '../device/providers.dart';
import 'sync_status_chip.dart';
import 'ui.dart';

class OfflineStrip extends ConsumerWidget {
  const OfflineStrip({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(onlineProvider).value ?? true;
    if (online) return child;
    return Column(
      children: [
        Material(
          color: context.sb.colors.infoContainer,
          child: SafeArea(
            bottom: false,
            child: SbNotice(
              message: t.shell.offline_banner,
              kind: SbNoticeKind.info,
              qaKey: SyncChipKeys.offlineBanner,
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    );
  }
}

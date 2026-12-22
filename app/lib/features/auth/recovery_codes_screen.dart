import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/ui/ui.dart';
import 'membership_card_sender.dart';
import 'recovery_codes_view.dart';

class RecoveryCodesScreen extends ConsumerWidget {
  const RecoveryCodesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final codes = ref.watch(pendingRecoveryCodesProvider);
    return Scaffold(
      backgroundColor: context.sb.colors.background,
      body: SafeArea(
        bottom: false,
        child: codes == null
            ? const SizedBox.shrink()
            : RecoveryCodesView(
                codes: codes,
                footer: const CardUploadStatusLine(),
                onDone: () =>
                    ref.read(pendingRecoveryCodesProvider.notifier).clear(),
              ),
      ),
    );
  }
}

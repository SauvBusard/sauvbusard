import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/settings_page.dart';
import 'admin_common.dart';
import 'admin_keys.dart';
import 'admin_repository.dart';

class AdminCardViewerScreen extends ConsumerStatefulWidget {
  const AdminCardViewerScreen({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<AdminCardViewerScreen> createState() => _AdminCardViewerScreenState();
}

class _AdminCardViewerScreenState extends ConsumerState<AdminCardViewerScreen> {
  MemoryImage? _image;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _image?.evict();
    _image = null;
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final bytes = await ref.read(adminRepositoryProvider).membershipCard(widget.userId);
      if (mounted) setState(() => _image = MemoryImage(bytes));
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = t.admin.card_screen;
    final sb = context.sb;
    final image = _image;
    final error = _error;
    final Widget body;
    if (error != null) {
      body = needsMfa(error) || (error is ApiException && error.isNetwork)
          ? SingleChildScrollView(
              padding: EdgeInsets.all(sb.margin),
              child: AdminErrorView(error: error, onRetry: _load),
            )
          : Padding(
              padding: EdgeInsets.all(sb.margin),
              child: Center(
                child: QaId(
                  AdminKeys.cardError,
                  child: Text(
                    error is ApiException && error.code == 'not_found' ? c.not_found : c.failed,
                    textAlign: TextAlign.center,
                    style: sb.text.body,
                  ),
                ),
              ),
            );
    } else if (image == null) {
      body = Center(
        child: Semantics(label: c.loading, child: const CircularProgressIndicator()),
      );
    } else {
      body = Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(sb.margin, 8, sb.margin, 8),
            child: Text(
              c.hint,
              style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
            ),
          ),
          Expanded(
            child: QaId(
              AdminKeys.cardImage,
              child: Semantics(
                label: c.label,
                image: true,
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Center(
                    child: Image(image: image, fit: BoxFit.contain, gaplessPlayback: true),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return QaId(
      AdminKeys.cardScreen,
      child: SettingsPage(
        title: c.title,
        scrollable: false,
        parent: '/admin/users/${widget.userId}',
        child: body,
      ),
    );
  }
}

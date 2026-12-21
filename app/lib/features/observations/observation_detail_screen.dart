import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/coming_soon.dart';
import '../../i18n/strings.g.dart';
import 'observations_keys.dart';

class ObservationDetailScreen extends StatelessWidget {
  const ObservationDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    return QaId(
      ObservationsKeys.detailScreen,
      child: ComingSoonScreen(
        title: t.observations.detail_title,
        extra: QaId(
          ObservationsKeys.detailEdit,
          child: OutlinedButton.icon(
            onPressed: () => context.push('/observations/$id/edit'),
            icon: const Icon(Icons.edit),
            label: Text(t.common.edit),
          ),
        ),
      ),
    );
  }
}

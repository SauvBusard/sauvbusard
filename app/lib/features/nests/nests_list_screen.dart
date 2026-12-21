import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../i18n/strings.g.dart';
import '../map/map_models.dart' show nestStatusColors;
import 'nests_keys.dart';
import 'nests_providers.dart';

class NestsListScreen extends ConsumerWidget {
  const NestsListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nests = ref.watch(localNestsProvider).value ?? const [];
    final pending = ref.watch(pendingNestIdsProvider).value ?? const {};
    return Scaffold(
      appBar: AppBar(title: Text(t.nests.title)),
      floatingActionButton: QaId(
        NestsKeys.create,
        child: FloatingActionButton.extended(
          heroTag: 'nests-new',
          onPressed: () => context.push('/nests/new'),
          icon: const Icon(Icons.add),
          label: Text(t.nests.new_),
        ),
      ),
      body: nests.isEmpty
          ? Center(
              child: QaId(NestsKeys.empty, child: Text(t.nests.empty)),
            )
          : QaId(
              NestsKeys.list,
              child: ListView.separated(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: nests.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final n = nests[index];
                  final place = [
                    if (n.localCode != null && n.localCode!.isNotEmpty) n.localCode!,
                    if (n.lieuDit != null && n.lieuDit!.isNotEmpty) n.lieuDit!,
                  ].join(' · ');
                  return QaId(
                    NestsKeys.item(n.id),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: codes.speciesColors[n.species],
                        child: Icon(
                          Icons.egg,
                          color: nestStatusColors[n.status] ?? Colors.white,
                        ),
                      ),
                      title: Text(
                        '${speciesLabel(n.species)}'
                        '${place.isEmpty ? '' : ' · $place'}',
                      ),
                      subtitle: Text(
                        t.nests.list.subtitle(
                          status: nestStatusLabel(n.status),
                          year: '${n.seasonYear}',
                        ),
                      ),
                      trailing: pending.contains(n.id)
                          ? Tooltip(
                              message: t.nests.pending_sync,
                              child: const Icon(Icons.cloud_sync_outlined),
                            )
                          : null,
                      onTap: () => context.push('/nests/${n.id}'),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

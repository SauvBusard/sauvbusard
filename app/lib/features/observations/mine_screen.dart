import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/daos.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/sync/sync_engine.dart';
import '../../i18n/strings.g.dart';
import 'observations_keys.dart';

final _format = DateFormat('dd/MM/yyyy HH:mm');

final liveObservationsProvider = StreamProvider<List<Observation>>(
  (ref) => ref.watch(observationsDaoProvider).watchLive(),
);

final pendingObservationIdsProvider = StreamProvider<Set<String>>(
  (ref) =>
      ref.watch(outboxDaoProvider).watchPendingIds(OutboxEntity.observation),
);

class MineScreen extends ConsumerWidget {
  const MineScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(liveObservationsProvider).value ?? const [];
    final pending = ref.watch(pendingObservationIdsProvider).value ?? const {};
    return Scaffold(
      appBar: AppBar(title: Text(t.observations.mine_title)),
      body: RefreshIndicator(
        onRefresh: () => ref.read(syncEngineProvider).syncNow(),
        child: items.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: 240,
                    child: Center(
                      child: QaId(
                        ObservationsKeys.mineEmpty,
                        child: Text(t.observations.empty),
                      ),
                    ),
                  ),
                ],
              )
            : QaId(
                ObservationsKeys.mineList,
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final o = items[index];
                    final isPending = pending.contains(o.id);
                    return QaId(
                      ObservationsKeys.mineItem(o.id),
                      child: ListTile(
                        title: Text(
                          '${speciesLabel(o.species)}, ${sexLabel(o.sex).toLowerCase()}, ${o.count}',
                        ),
                        subtitle: Text(
                          o.syncError == null
                              ? _format.format(o.observedAt.toLocal())
                              : t.observations.sync_error(
                                  message: o.syncError!,
                                ),
                        ),
                        trailing: QaId(
                          ObservationsKeys.mineItemSync(o.id),
                          child: Tooltip(
                            message: o.syncError != null
                                ? t.observations.sync_error(
                                    message: o.syncError!,
                                  )
                                : isPending
                                ? t.observations.pending_sync
                                : t.observations.sent,
                            child: Icon(
                              o.syncError != null
                                  ? Icons.error_outline
                                  : isPending
                                  ? Icons.cloud_upload_outlined
                                  : Icons.cloud_done,
                            ),
                          ),
                        ),
                        onTap: () => context.push('/observations/${o.id}'),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

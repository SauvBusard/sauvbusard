import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/reference/territory.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'places.dart';

abstract final class TerritoryKeys {
  static const outside = 'territory.outside';
}

class TerritoryNotice extends ConsumerWidget {
  const TerritoryNotice({super.key, required this.lat, required this.lon});

  final double? lat;
  final double? lon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final la = lat, lo = lon;
    if (la == null || lo == null) return const SizedBox.shrink();
    final territory = ref.watch(territoryProvider);
    final outside = outsideTerritory(ref.watch(gazetteerProvider).value, territory, la, lo);
    if (outside == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SbNotice(
        kind: SbNoticeKind.warning,
        qaKey: TerritoryKeys.outside,
        message: t.places.outside_territory(territory: territory.label),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/features/nests/nest_detail_sections.dart';
import 'package:sauvbusard/features/nests/nest_record.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('laying group shows every count of the field sheet', (tester) async {
    final nest = NestRecord({
      'id': 'N1',
      'lat': 48.6,
      'lon': 6.1,
      'eggs_count': 4,
      'laying_code': 'OBS',
      'eggs_unhatched': 1,
      'chicks_max': 3,
      'chicks_dead_in_nest': 1,
      'chicks_missing': 2,
      'fledged_before_harvest': 5,
      'fledged_after_harvest': 6,
      'dead_after_fledging': 7,
    });
    await tester.pumpWidget(_host(LayingGroup(nest: nest)));
    for (final label in [
      'Œufs non éclos',
      'Morts au nid',
      'Disparus',
      'Jeunes envolés avant la moisson',
      'Jeunes envolés après la moisson',
      'Morts après envol',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Bagués'), findsNothing);
  });
}

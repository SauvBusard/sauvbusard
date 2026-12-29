import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sauvbusard/core/ui/map_tiles.dart';

Future<TileLayer> _pump(
  WidgetTester tester,
  double ratio,
  Basemap basemap,
) async {
  tester.view
    ..physicalSize = const Size(800, 800)
    ..devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery.fromView(
          view: tester.view,
          child: FlutterMap(
            options: const MapOptions(
              initialCenter: LatLng(48.46, 6.09),
              initialZoom: 15,
            ),
            children: [BusardTileLayer(basemap: basemap)],
          ),
        ),
      ),
    ),
  );
  return tester.widget<TileLayer>(find.byType(TileLayer));
}

void main() {
  testWidgets('high density screens use retina tiles', (tester) async {
    final layer = await _pump(tester, 2.6, Basemap.plan);
    expect(layer.resolvedRetinaMode, RetinaMode.simulation);
    expect(layer.maxNativeZoom + layer.zoomOffset, 19);
  });

  testWidgets('orthophoto stays within its native zoom', (tester) async {
    final layer = await _pump(tester, 3, Basemap.ortho);
    expect(layer.resolvedRetinaMode, RetinaMode.simulation);
    expect(layer.maxNativeZoom + layer.zoomOffset, 18);
  });

  testWidgets('density 1 keeps plain tiles', (tester) async {
    final layer = await _pump(tester, 1, Basemap.plan);
    expect(layer.resolvedRetinaMode, RetinaMode.disabled);
    expect(layer.maxNativeZoom, 19);
  });
}

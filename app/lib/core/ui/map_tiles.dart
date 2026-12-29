import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../device/providers.dart';

enum Basemap { plan, ortho }

const planUrl =
    'https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0'
    '&LAYER=GEOGRAPHICALGRIDSYSTEMS.PLANIGNV2&STYLE=normal&FORMAT=image/png'
    '&TILEMATRIXSET=PM&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}';
const orthoUrl =
    'https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0'
    '&LAYER=ORTHOIMAGERY.ORTHOPHOTOS&STYLE=normal&FORMAT=image/jpeg'
    '&TILEMATRIXSET=PM&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}';

final _tileCache = <int, Uint8List>{};

Uint8List buildCheckerTile(int seed) =>
    _tileCache.putIfAbsent(seed, () => _renderCheckerTile(seed));

Uint8List _renderCheckerTile(int seed) {
  const size = 256;
  const cell = 32;
  final palettes = [
    [
      const [196, 214, 196],
      const [170, 190, 170],
    ],
    [
      const [200, 186, 150],
      const [170, 156, 120],
    ],
  ];
  final palette = palettes[seed % palettes.length];
  final image = img.Image(width: size, height: size);
  for (final pixel in image) {
    final even = ((pixel.x ~/ cell) + (pixel.y ~/ cell)) % 2 == 0;
    final c = even ? palette[0] : palette[1];
    pixel
      ..r = c[0]
      ..g = c[1]
      ..b = c[2]
      ..a = 255;
  }
  return Uint8List.fromList(img.encodePng(image));
}

class CheckerTileProvider extends TileProvider {
  CheckerTileProvider(int seed) : _tile = buildCheckerTile(seed);

  final Uint8List _tile;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return MemoryImage(_tile);
  }
}

final busardTileLayerOverrideProvider = Provider<Widget Function(Basemap)?>(
  (ref) => null,
);

class BusardTileLayer extends ConsumerWidget {
  const BusardTileLayer({super.key, this.basemap = Basemap.plan});

  final Basemap basemap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final custom = ref.watch(busardTileLayerOverrideProvider);
    if (custom != null) return custom(basemap);
    final fake = ref.watch(appConfigProvider).fakeDevice;
    if (fake) {
      return TileLayer(
        key: ValueKey(basemap),
        tileProvider: CheckerTileProvider(basemap.index),
        urlTemplate: planUrl,
        userAgentPackageName: 'org.sauvbusard.app',
        maxNativeZoom: basemap == Basemap.plan ? 19 : 18,
        retinaMode: RetinaMode.isHighDensity(context),
      );
    }
    return TileLayer(
      key: ValueKey(basemap),
      urlTemplate: basemap == Basemap.plan ? planUrl : orthoUrl,
      userAgentPackageName: 'org.sauvbusard.app',
      maxNativeZoom: basemap == Basemap.plan ? 19 : 18,
      retinaMode: RetinaMode.isHighDensity(context),
    );
  }
}

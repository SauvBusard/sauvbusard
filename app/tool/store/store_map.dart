import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';
import 'package:sauvbusard/features/map/map_models.dart';

import '../../test/features/map/map_golden_support.dart' show nest, obs;

final tilesDir = Platform.environment['STORE_TILES'] ?? 'tool/store/.tiles';
final missingFile = '$tilesDir/missing.txt';

const storeCameraCenter = LatLng(48.4640, 6.0900);
const storeCameraZoom = 13.0;

MapData storeMapData() => MapData(
  observations: [
    obs('OWN', 48.4699, 6.0804, pseudonym: 'obs_alice'),
    obs('A0', 48.483, 6.101, species: 'pygargus'),
    obs('A1', 48.4845, 6.1044, species: 'cyaneus'),
    obs('A2', 48.4802, 6.0996, species: 'pygargus'),
    obs('B0', 48.4716, 6.1078, species: 'cyaneus'),
    obs('C0', 48.4722, 6.0649, species: 'aeruginosus'),
    obs('D0', 48.4659, 6.0718, species: 'pygargus'),
    obs('E0', 48.464, 6.1013, species: 'macrourus'),
    obs('F0', 48.4659, 6.0915, species: 'cyaneus'),
    obs('F1', 48.4667, 6.0938, species: 'aeruginosus'),
  ],
  nests: [
    nest('N1', 48.483, 6.0684),
    nest('N2', 48.4742, 6.095, status: 'located', species: 'cyaneus'),
    nest('N3', 48.4847, 6.0804, status: 'marked'),
    nest('N4', 48.4807, 6.0881, status: 'suspected', species: 'aeruginosus'),
  ],
  sectors: const [],
  fetchedAt: DateTime.utc(2026, 6, 14, 16, 20),
  fromCache: false,
);

class CachedTileProvider extends TileProvider {
  CachedTileProvider(this.layer, this.dir, this.missingPath);

  final String layer;
  final String dir;
  final String missingPath;

  static final _reported = <String>{};
  static final _bytes = <String, Uint8List>{};
  static final _blank = <String, Uint8List>{};

  @override
  ImageProvider getImage(TileCoordinates c, TileLayer options) {
    final z = c.z + options.zoomOffset.round();
    final id = '$layer $z ${c.x} ${c.y}';
    final cached = _bytes[id];
    if (cached != null) return MemoryImage(cached);
    final ext = layer == 'ortho' ? 'jpg' : 'png';
    final file = File('$dir/$layer/$z/${c.x}/${c.y}.$ext');
    if (file.existsSync()) {
      return MemoryImage(_bytes[id] = file.readAsBytesSync());
    }
    if (_reported.add(id)) {
      Directory(dir).createSync(recursive: true);
      File(missingPath).writeAsStringSync('$id\n', mode: FileMode.append);
    }
    return MemoryImage(_blank.putIfAbsent(layer, () => _blankTile(layer)));
  }

  static Uint8List _blankTile(String layer) {
    final image = img.Image(width: 256, height: 256);
    final c = layer == 'ortho' ? const [58, 70, 52] : const [236, 232, 220];
    img.fill(image, color: img.ColorRgb8(c[0], c[1], c[2]));
    return Uint8List.fromList(img.encodePng(image));
  }
}

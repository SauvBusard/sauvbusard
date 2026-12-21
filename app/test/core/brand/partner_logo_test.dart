import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/brand/partner_logo.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

const _pixel =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

class _Bundle extends CachingAssetBundle {
  _Bundle({required this.withLogo});

  final bool withLogo;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      final manifest = <String, Object>{
        if (withLogo) partnerLogoAsset: <Object>[],
      };
      return const StandardMessageCodec().encodeMessage(manifest)!;
    }
    if (key == partnerLogoAsset && withLogo) {
      return ByteData.sublistView(Uint8List.fromList(base64Decode(_pixel)));
    }
    throw FlutterError('Unable to load asset: $key');
  }
}

Widget _host(AssetBundle bundle) => MaterialApp(
      home: Scaffold(body: PartnerLogo(bundle: bundle)),
    );

void main() {
  setUpAll(() => LocaleSettings.setLocale(AppLocale.fr));

  testWidgets('renders nothing when the asset is not in the manifest', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_Bundle(withLogo: false)));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('renders the logo when the asset is in the manifest', (
    tester,
  ) async {
    await tester.pumpWidget(_host(_Bundle(withLogo: true)));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
  });
}

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';

const partnerLogoAsset = 'assets/partners/lpo-54-55-88.png';

Future<bool> partnerLogoAvailable(AssetBundle bundle) async {
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    return manifest.listAssets().contains(partnerLogoAsset);
  } catch (_) {
    return false;
  }
}

class PartnerLogo extends StatefulWidget {
  const PartnerLogo({super.key, this.height = 56, this.bundle});

  final double height;
  final AssetBundle? bundle;

  @override
  State<PartnerLogo> createState() => _PartnerLogoState();
}

class _PartnerLogoState extends State<PartnerLogo> {
  late Future<bool> _available;
  AssetBundle? _bundle;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = widget.bundle ?? DefaultAssetBundle.of(context);
    if (_bundle != bundle) {
      _bundle = bundle;
      _available = partnerLogoAvailable(bundle);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _available,
      builder: (context, snapshot) {
        if (snapshot.data != true) return const SizedBox.shrink();
        return Semantics(
          label: t.common.partner_logo_label,
          image: true,
          child: Image.asset(
            partnerLogoAsset,
            bundle: _bundle,
            height: widget.height,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          ),
        );
      },
    );
  }
}

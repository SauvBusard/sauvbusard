import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import '../ui/sb_base.dart';
import '../ui/sb_theme.dart';

const partnerLogoQaKey = 'app.partner_logo';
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
  const PartnerLogo({super.key, this.height = 56, this.bundle, this.band = false});

  final double height;
  final AssetBundle? bundle;
  final bool band;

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
        final logo = Semantics(
          label: widget.band ? t.common.partner_logo_header_label : t.common.partner_logo_label,
          image: true,
          child: Image.asset(
            partnerLogoAsset,
            bundle: _bundle,
            height: widget.height,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          ),
        );
        if (!widget.band) return logo;
        final sb = context.sb;
        return Container(
          width: double.infinity,
          color: sb.colors.surface,
          padding: EdgeInsets.fromLTRB(sb.margin, 3, sb.margin, 3),
          child: Row(
            children: [
              sbQa(
                partnerLogoQaKey,
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: sb.colors.line, width: sb.borderWidth),
                  ),
                  child: logo,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ExcludeSemantics(
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: Text(
                      t.common.partner_band_text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: sb.text.labelSmall.copyWith(color: sb.colors.inkMuted),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

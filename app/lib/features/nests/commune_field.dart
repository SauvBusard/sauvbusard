import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'form_widgets.dart';
import 'nest_rules.dart';
import 'nests_keys.dart';
import 'places.dart';

class CommuneField extends StatefulWidget {
  const CommuneField({
    super.key,
    required this.gazetteer,
    required this.insee,
    required this.commune,
    required this.auto,
    required this.onPick,
    this.departements,
  });

  final Set<String>? departements;
  final Gazetteer? gazetteer;
  final String insee;
  final Commune? commune;
  final bool auto;
  final ValueChanged<String> onPick;

  @override
  State<CommuneField> createState() => _CommuneFieldState();
}

class _CommuneFieldState extends State<CommuneField> {
  bool _manual = false;

  Future<void> _search() async {
    final g = widget.gazetteer;
    if (g == null) return;
    final picked = await showSbSheet<Commune>(
      context: context,
      title: t.places.commune,
      scrollable: false,
      builder: (_) => _CommuneSearch(gazetteer: g, departements: widget.departements),
    );
    if (picked != null) widget.onPick(picked.insee);
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final p = t.places;
    final muted = sb.text.caption.copyWith(color: sb.colors.inkMuted);
    final insee = widget.insee.trim().toUpperCase();
    final c = widget.commune;
    final invalid = insee.isNotEmpty && !inseePattern.hasMatch(insee);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbPickerField(
          qaKey: NestsKeys.formCommune,
          label: p.commune,
          value: insee.isEmpty ? null : (c?.label ?? p.unknown_commune(insee: insee)),
          placeholder: p.commune_placeholder,
          leading: Icon(Icons.place_outlined, color: sb.colors.inkMuted),
          errorText: invalid ? t.nests.validation.commune : null,
          enabled: widget.gazetteer != null,
          onTap: _search,
        ),
        if (insee.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: QaId(
              NestsKeys.formCommuneDetail,
              child: Text(
                [
                  if (c != null && c.departementName.isNotEmpty)
                    p.commune_detail(departement: c.departementName, region: c.regionName),
                  p.insee(insee: insee),
                ].join(' · '),
                style: muted,
              ),
            ),
          ),
        if (widget.auto)
          QaId(NestsKeys.formCommuneAuto, child: Text(p.auto, style: muted)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SbButton(
            qaKey: NestsKeys.formCommuneManual,
            label: p.manual_insee,
            kind: SbButtonKind.text,
            leading: Icon(_manual ? Icons.expand_less_rounded : Icons.expand_more_rounded),
            onPressed: () => setState(() => _manual = !_manual),
          ),
        ),
        if (_manual)
          FormText(
            qaKey: NestsKeys.formCommuneInsee,
            label: p.manual_insee_label,
            value: widget.insee,
            mono: true,
            helper: p.manual_insee_hint,
            onChanged: widget.onPick,
          ),
      ],
    );
  }
}

class _CommuneSearch extends StatefulWidget {
  const _CommuneSearch({required this.gazetteer, this.departements});

  final Gazetteer gazetteer;
  final Set<String>? departements;

  @override
  State<_CommuneSearch> createState() => _CommuneSearchState();
}

class _CommuneSearchState extends State<_CommuneSearch> {
  String _query = '';
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sb.colors;
    final p = t.places;
    final hits = widget.gazetteer.search(
      _query,
      limit: 30,
      departements: widget.departements,
    );
    final names = <String, int>{};
    for (final h in hits) {
      names[h.name] = (names[h.name] ?? 0) + 1;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbTextField(
          qaKey: NestsKeys.formCommuneSearch,
          hint: p.commune_placeholder,
          focusNode: _focus,
          onChanged: (v) => setState(() => _query = v),
          suffix: Icon(Icons.search_rounded, color: c.inkMuted),
        ),
        const SizedBox(height: 8),
        if (_query.trim().isNotEmpty && hits.isEmpty)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(p.commune_none, style: context.sb.text.body.copyWith(color: c.inkMuted)),
          ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final h in hits)
                SbListRow(
                  qaKey: NestsKeys.formCommuneOption(h.insee),
                  title: h.label,
                  subtitle: (names[h.name] ?? 0) > 1 || !h.core ? h.departementName : null,
                  semanticLabel: h.label,
                  onTap: () => Navigator.of(context).pop(h),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

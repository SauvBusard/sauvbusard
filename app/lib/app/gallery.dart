import 'package:material_ui/material_ui.dart';

import '../core/ui/ui.dart';
import 'theme.dart';

class GalleryGroup {
  const GalleryGroup(this.id, this.title, this.builder);

  final String id;
  final String title;
  final WidgetBuilder builder;
}

const _speciesNames = {
  'pygargus': 'Busard cendré',
  'cyaneus': 'Busard Saint-Martin',
  'aeruginosus': 'Busard des roseaux',
  'macrourus': 'Busard pâle',
  'maillardi': 'Busard de Maillard',
  'unknown': 'Busard indéterminé',
};

const _statusNames = {
  'suspected': 'Nid supposé',
  'located': 'Nid localisé',
  'marked': 'Nid jalonné',
  'protected': 'Protégé',
  'fledged': 'Jeunes à l’envol',
  'fledged_cleared': 'Enclos retiré',
  'failed_protected': 'Protégé en échec',
  'failed': 'Nid en échec',
};

const _stepLabels = {
  'suspected': 'Supposé',
  'located': 'Localisé',
  'marked': 'Jalonné',
  'protected': 'Protégé',
  'fledged': 'Envol',
  'fledged_cleared': 'Retiré',
};

Widget _col(List<Widget> children, {double gap = 12}) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          children[i],
        ],
      ],
    );

void _noop() {}

Widget _typography(BuildContext context) {
  final text = context.sb.text;
  final c = context.sb.colors;
  Widget swatch(String name, Color color) => Container(
        width: 84,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color,
          border: Border.all(color: c.lineStrong),
          borderRadius: BorderRadius.circular(SbRadius.xs),
        ),
        child: Text(name, style: text.caption.copyWith(color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : Colors.black)),
      );
  final roles = {
    'bg': c.background,
    'surface': c.surface,
    'sunken': c.surfaceSunken,
    'raised': c.surfaceRaised,
    'primary': c.primary,
    'container': c.primaryContainer,
    'accent': c.accent,
    'accentC': c.accentContainer,
    'danger': c.danger,
    'dangerC': c.dangerContainer,
    'warning': c.warning,
    'warnC': c.warningContainer,
    'info': c.info,
    'infoC': c.infoContainer,
    'ink': c.ink,
    'muted': c.inkMuted,
  };
  return _col([
    Text('Display 40', style: text.display),
    Text('Headline 28', style: text.headline),
    Text('Title 22', style: text.title),
    Text('Title small 18', style: text.titleSmall),
    Text('Body 17 : le busard cendré niche dans les cultures.', style: text.body),
    Text('Body small 15 : texte secondaire', style: text.bodySmall),
    Text('Label 16', style: text.label),
    Text('Label small 14', style: text.labelSmall),
    Text('Caption 13 : métadonnée', style: text.caption),
    Text('FRP-0001  26CP54528A  R12  Il1O0', style: text.mono),
    Text('0123456789  3 421  98 mm', style: text.metric),
    Wrap(spacing: 8, runSpacing: 8, children: [for (final e in roles.entries) swatch(e.key, e.value)]),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final code in SbSpecies.all.keys)
          Container(
            width: 84,
            padding: const EdgeInsets.all(8),
            color: context.sb.speciesColor(code),
            child: Text(SbSpecies.of(code).abbr, style: text.label.copyWith(color: context.sb.onSpecies(code))),
          ),
      ],
    ),
  ]);
}

Widget _buttons(BuildContext context) {
  return _col([
    for (final kind in SbButtonKind.values)
      Row(
        children: [
          Expanded(child: SbButton(label: kind.name, kind: kind, onPressed: _noop, leading: const Icon(Icons.add_rounded))),
          const SizedBox(width: 8),
          Expanded(child: SbButton(label: 'Désactivé', kind: kind, onPressed: null)),
        ],
      ),
    const SbButton(label: 'Chargement', onPressed: _noop, loading: true, expanded: true),
    const SbButton(label: 'Pleine largeur', onPressed: _noop, expanded: true),
    SbStickyActionBar(
      reason: 'Choisissez une espèce pour enregistrer',
      primary: const SbButton(label: 'Enregistrer', onPressed: null, expanded: true, leading: Icon(Icons.check_rounded)),
    ),
    SbStickyActionBar(
      secondary: const SbButton(label: 'Annuler', onPressed: _noop, kind: SbButtonKind.outline, expanded: true),
      primary: const SbButton(label: 'Valider', onPressed: _noop, expanded: true),
    ),
  ]);
}

Widget _fields(BuildContext context) {
  return _col([
    const SbGroupHeader(label: 'Comportement', value: '1 Milieu favorable', onHelp: _noop, helpLabel: 'Aide'),
    const SbTextField(label: 'Pseudonyme', hint: 'ex. busard_lorrain', helper: 'Visible des autres bénévoles'),
    const SbTextField(label: 'Mot de passe', obscure: true, initialValue: 'secret1234', showLabel: 'Afficher', hideLabel: 'Masquer'),
    const SbTextField(label: 'Bague', mono: true, initialValue: 'FRP-0001'),
    const SbTextField(label: 'Pseudonyme', errorText: 'Ce champ est obligatoire', initialValue: ''),
    const SbTextField(label: 'Notes', minLines: 3, maxLength: 280, counter: true, initialValue: 'Chasse au-dessus du colza'),
    const SbTextField(label: 'Désactivé', enabled: false, initialValue: 'Valeur'),
    const SbPickerField(label: 'Date de ponte', placeholder: 'Non renseignée', onTap: _noop, leading: Icon(Icons.calendar_today_rounded)),
    const SbPickerField(label: 'Culture', value: 'Blé tendre', onTap: _noop, onClear: _noop, clearLabel: 'Effacer'),
    const SbPickerField(label: 'Culture', placeholder: 'Non renseignée', errorText: 'Valeur requise', onTap: _noop),
    _StepperDemo(),
    const SbStepper(value: 3, onChanged: _ignore, compact: true),
    const SbStepper(value: 0, onChanged: _ignore, errorText: 'Doit être au moins 1', min: 0),
  ]);
}

void _ignore(int _) {}

class _StepperDemo extends StatefulWidget {
  @override
  State<_StepperDemo> createState() => _StepperDemoState();
}

class _StepperDemoState extends State<_StepperDemo> {
  int _v = 3;

  @override
  Widget build(BuildContext context) => SbStepper(
        value: _v,
        onChanged: (v) => setState(() => _v = v),
        qaKey: 'gallery.stepper',
        label: 'Effectif',
        incrementLabel: 'Augmenter',
        decrementLabel: 'Diminuer',
      );
}

class _ChoiceDemo extends StatefulWidget {
  @override
  State<_ChoiceDemo> createState() => _ChoiceDemoState();
}

class _ChoiceDemoState extends State<_ChoiceDemo> {
  String _species = 'pygargus';
  String _sex = 'male';
  int _index = 1;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    SbChoice<String> species(String code) => SbChoice(
          value: code,
          label: code == 'cyaneus' ? 'Saint-Martin' : (_speciesNames[code]!.replaceFirst('Busard ', '').replaceFirst('des ', '').replaceFirst('de ', '').replaceFirst('indéterminé', 'Indéterminé')),
          short: SbSpecies.of(code).abbr,
          icon: sbSpeciesIcon(code),
          iconColor: sb.speciesColor(code),
          semanticLabel: _speciesNames[code],
        );
    const sexes = {
      'male': 'Mâle',
      'female': 'Femelle',
      'pair': 'Couple',
      'immature': 'Immature',
      'female_type': 'Type femelle',
      'unknown': 'Indéterminé',
    };
    return _col([
      SbGroupHeader(label: 'Espèce', value: _speciesNames[_species]),
      SbChoiceTiles<String>(
        choices: [for (final c in ['pygargus', 'cyaneus', 'aeruginosus', 'unknown']) species(c)],
        moreChoices: [species('macrourus'), species('maillardi')],
        moreLabel: 'Pâle, Maillard',
        value: _species,
        onChanged: (v) => setState(() => _species = v),
        qaKey: 'gallery.species',
        groupLabel: 'Espèce',
      ),
      SbGroupHeader(label: 'Sexe / âge', value: sexes[_sex]),
      SbSegmented<String>(
        choices: [
          for (final e in sexes.entries)
            SbChoice(
              value: e.key,
              label: e.value,
              short: e.key == 'female_type' ? 'Type fem.' : null,
              icon: sbSexIcon(e.key),
              semanticLabel: e.value,
            ),
        ],
        perRow: 3,
        value: _sex,
        onChanged: (v) => setState(() => _sex = v),
        groupLabel: 'Sexe',
      ),
      const SbGroupHeader(label: 'Marquage', value: 'Non défini'),
      SbSegmented<String>(
        choices: const [
          SbChoice(value: 'undefined', label: 'Non défini'),
          SbChoice(value: 'no', label: 'Non marqué'),
          SbChoice(value: 'unread', label: 'Marque non lue'),
          SbChoice(value: 'read', label: 'Marque lue', enabled: false),
        ],
        perRow: 2,
        value: 'undefined',
        onChanged: _ignoreString,
      ),
      SbGroupHeader(label: 'Comportement', value: '$_index', onHelp: _noop, helpLabel: 'Aide'),
      SbIndexPicker(
        value: _index,
        onChanged: (v) => setState(() => _index = v),
        description: _index >= 3
            ? 'Cris d’alarme ou autre comportement agité suggérant la présence d’un nid'
            : 'Observation pendant la période de reproduction dans un milieu favorable',
      ),
    ]);
  }
}

void _ignoreString(String _) {}

Widget _choices(BuildContext context) => _ChoiceDemo();

Widget _badges(BuildContext context) {
  const counts = {'pygargus': 5, 'cyaneus': 3, 'aeruginosus': 1};
  return _col([
    Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final code in SbSpecies.all.keys) SbSpeciesBadge(species: code),
        const SbSpeciesBadge(species: 'pygargus', size: 24),
        const SbSpeciesBadge(species: 'cyaneus', size: 40),
        const SbSpeciesBadge(species: 'pygargus', own: true),
        const SbSpeciesBadge(species: 'aeruginosus', unsynced: true),
      ],
    ),
    Wrap(
      spacing: 14,
      runSpacing: 14,
      children: [
        for (final s in SbNestStatus.all.keys) SbNestBadge(status: s, species: 'pygargus'),
        const SbNestBadge(status: 'protected', size: 24),
        const SbNestBadge(status: 'located', species: 'cyaneus', reduceFinal: false),
      ],
    ),
    Wrap(
      spacing: 16,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const SbClusterBubble(count: 9, distribution: {'pygargus': 9}),
        const SbClusterBubble(count: 23, distribution: counts),
        const SbClusterBubble(count: 148, distribution: {'pygargus': 80, 'cyaneus': 40, 'macrourus': 20, 'unknown': 8}),
        const SbBlurCell(count: 3),
        const SbBlurCell(size: 56, hatched: true),
        const SbBlurCell(pill: true, count: 3),
      ],
    ),
    const SbFurrows(height: 56),
    for (final status in ['suspected', 'protected', 'fledged'])
      SbLifecycle(
        status: status,
        labels: _stepLabels,
        dates: const {'suspected': '02/06', 'located': '05/06', 'marked': '07/06', 'protected': '10/06'},
        reached: {for (final s in sbLifecycleSteps.take(sbLifecycleSteps.indexOf(status) + 1)) s},
        semanticLabel: 'Cycle du nid : ${_statusNames[status]}',
      ),
    SbLifecycle(
      status: 'protected',
      labels: _stepLabels,
      dates: const {'suspected': '02/06', 'located': '05/06', 'protected': '10/06'},
      reached: const {'suspected', 'located', 'protected'},
      semanticLabel: 'Cycle du nid avec étape non renseignée',
    ),
    SbLifecycle(
      status: 'failed_protected',
      labels: _stepLabels,
      dates: const {'suspected': '02/06', 'located': '05/06', 'marked': '07/06', 'protected': '10/06'},
      reached: const {'suspected', 'located', 'marked', 'protected'},
      failureLabel: _statusNames['failed_protected'],
      failureDetail: '18/06 · prédation',
      semanticLabel: 'Cycle du nid : échec après protection',
    ),
    for (final status in ['located', 'protected', 'failed'])
      SbLifecycle(
        mini: true,
        status: status,
        labels: _stepLabels,
        reached: {for (final s in sbLifecycleSteps.take(sbLifecycleSteps.indexOf(status) + 1)) s},
        semanticLabel: _statusNames[status]!,
      ),
  ], gap: 18);
}

Widget _surfaces(BuildContext context) {
  return _col([
    const SbCard(child: Text('Carte simple')),
    const SbCard(floating: true, child: Text('Carte flottante')),
    for (final tone in SbTone.values.where((t) => t != SbTone.neutral))
      SbCard(tone: tone, child: Text('Carte ${tone.name}')),
    SbFactGroup(
      title: 'Marquage',
      action: const Icon(Icons.lock_outline_rounded),
      children: const [
        SbFact(label: 'Marque alaire', value: 'R12', mono: true, icon: null),
        SbFact(label: 'Bague', value: 'FRP-0001', mono: true),
        SbFact(label: 'Position', value: '48,68000 · 5,89000'),
      ],
    ),
    SbFactGroup(
      title: 'Informations',
      columns: 2,
      children: const [
        SbFact(label: 'Culture', value: 'Blé tendre'),
        SbFact(label: 'Drone', value: 'Oui'),
        SbFact(label: 'Naissance', value: '01/06/2026'),
        SbFact(label: 'Adultes', value: 'Femelle bagué', muted: true),
      ],
    ),
    SbCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          SbListRow(title: 'Mon profil', leading: const Icon(Icons.person_outline_rounded), chevron: true, onTap: _noop),
          SbListRow(title: 'Mémoriser mes derniers choix', leading: const Icon(Icons.history_rounded), switchValue: true, onSwitch: (_) {}),
          SbListRow(title: 'Mode plein soleil', subtitle: 'Contraste maximal et boutons plus grands', leading: const Icon(Icons.wb_sunny_outlined), switchValue: false, onSwitch: (_) {}),
          SbListRow(title: 'Supprimer mon compte', leading: const Icon(Icons.delete_outline_rounded), danger: true, onTap: _noop),
          SbListRow(title: 'Désactivée', enabled: false, onTap: _noop),
          const SbListRow(
            entity: true,
            leading: SbSpeciesBadge(species: 'pygargus', size: 40),
            title: 'Busard cendré · Mâle · 3',
            subtitle: '10:00 · indice 5 · 1 photo',
            trailing: Icon(Icons.cloud_upload_rounded),
          ),
        ],
      ),
    ),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        const SbStatusPill(label: 'Position exacte', icon: Icons.my_location_rounded, tone: SbTone.success),
        SbStatusPill(label: 'Position floutée (~5 km)', sbIcon: SbIcons.blurCell, tone: SbTone.info),
        const SbStatusPill(label: 'En cours d’examen', icon: Icons.hourglass_top_rounded, tone: SbTone.warning),
        const SbStatusPill(label: 'Envoyée', icon: Icons.cloud_done_rounded),
        const SbStatusPill(label: 'Erreur', icon: Icons.error_outline_rounded, tone: SbTone.danger),
        SbStatusPill.level(code: 'new', label: 'Nouveau'),
        SbStatusPill.level(code: 'bronze', label: 'Bronze'),
        SbStatusPill.level(code: 'silver', label: 'Argent'),
        SbStatusPill.level(code: 'gold', label: 'Or'),
      ],
    ),
    const Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        SbAvatar(name: 'alice', size: 32),
        SbAvatar(name: 'alice'),
        SbAvatar(name: 'bruno', size: 72),
        SbAvatar(hidden: true),
        SbAvatar(deleted: true),
      ],
    ),
    const SbSkeleton(kind: SbSkeletonKind.list, count: 2, appearAfter: Duration.zero),
    const SbSkeleton(kind: SbSkeletonKind.tile, appearAfter: Duration.zero),
    const SbSkeleton(kind: SbSkeletonKind.card, appearAfter: Duration.zero),
    for (final kind in [SbIllustrationKind.field, SbIllustrationKind.nest, SbIllustrationKind.wait, SbIllustrationKind.bin, SbIllustrationKind.offline])
      SbEmptyState(
        illustration: kind,
        title: 'Aucune saisie pour l’instant',
        message: 'Votre première observation apparaîtra ici, même sans réseau.',
        actionLabel: 'Observer',
        onAction: _noop,
      ),
    const SbEmptyState(icon: Icons.person_off_rounded, title: 'Personne n’est masqué'),
    SbErrorState(title: 'Statistiques indisponibles. Vérifiez la connexion puis réessayez.', retryLabel: 'Réessayer', onRetry: _noop),
    const Align(
      alignment: Alignment.centerRight,
      child: SbOverflowMenu(
        semanticLabel: 'Plus d’actions',
        entries: [
          SbMenuEntry(label: 'Signaler', onTap: _noop, icon: Icons.flag_outlined),
          SbMenuEntry(label: 'Supprimer', onTap: _noop, icon: Icons.delete_outline_rounded, danger: true),
        ],
      ),
    ),
  ], gap: 16);
}

Widget _bars(BuildContext context) {
  final items = [
    const SbNavItem(label: 'Carte', icon: Icons.map_outlined, selectedIcon: Icons.map_rounded),
    const SbNavItem(label: 'Saisies', icon: Icons.list_alt_rounded),
    const SbNavItem(label: 'Nids', icon: Icons.egg_outlined, selectedIcon: Icons.egg_rounded),
    const SbNavItem(label: 'Stats', icon: Icons.bar_chart_rounded),
  ];
  return _col([
    SbAppBar(
      safeTop: false,
      title: 'SauvBusard',
      actions: [
        const SbSyncChip(state: SbSyncState.pending, label: 'À envoyer', count: 2),
        const SizedBox(width: 4),
        SbAvatarButton(name: 'alice', onTap: _noop, semanticLabel: 'Compte'),
      ],
    ),
    const SbAppBar(safeTop: false, title: 'Fiche d’observation', leading: SbLeading.back, onLeading: _noop, leadingLabel: 'Retour', actions: [SbOverflowMenu(semanticLabel: 'Plus', entries: [SbMenuEntry(label: 'Signaler', onTap: _noop)])]),
    const SbAppBar(safeTop: false, title: 'Nouvelle observation', leading: SbLeading.close, onLeading: _noop, leadingLabel: 'Fermer'),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        const SbSyncChip(state: SbSyncState.upToDate, label: 'À jour'),
        const SbSyncChip(state: SbSyncState.pending, label: 'À envoyer', count: 3),
        const SbSyncChip(state: SbSyncState.sending, label: 'Envoi…', count: 3),
        const SbSyncChip(state: SbSyncState.offline, label: 'Hors ligne', count: 2),
        const SbSyncChip(state: SbSyncState.failed, label: 'Échec', count: 1),
      ],
    ),
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: const [
        SbCaptureButton(onPressed: _noop, label: 'Observer'),
        SbCaptureButton(onPressed: null, label: 'Observer'),
      ],
    ),
    const SizedBox(height: 4),
    SbNavBar(
      leading: items.take(2).toList(),
      trailing: items.skip(2).toList(),
      selectedIndex: 0,
      onSelected: (_) {},
      capture: const SbCaptureButton(onPressed: _noop, label: 'Observer'),
    ),
    SbNavBar(
      leading: const [
        SbNavItem(label: 'Accueil', icon: Icons.home_outlined, selectedIcon: Icons.home_rounded),
        SbNavItem(label: 'Saisies', icon: Icons.list_alt_rounded),
      ],
      selectedIndex: 1,
      onSelected: (_) {},
      capture: const SbCaptureButton(onPressed: _noop, label: 'Observer'),
    ),
    const SbNotice(message: 'Hors ligne – vos saisies seront envoyées plus tard'),
    SbNotice(message: 'Synchro impossible, nouvel essai plus tard', kind: SbNoticeKind.error, action: SbNoticeAction(label: 'Réessayer', onTap: () {})),
    SbNotice(message: 'Votre mot de passe a été réinitialisé le 12/06', kind: SbNoticeKind.security, action: SbNoticeAction(label: 'Voir', onTap: () {}), onDismiss: () {}, dismissLabel: 'Fermer'),
    SbNotice(
      message: '',
      kind: SbNoticeKind.warning,
      icon: Icons.admin_panel_settings_outlined,
      segments: [SbNoticeAction(label: '1 compte en attente', onTap: () {}), SbNoticeAction(label: '5 signalements', onTap: () {})],
      onDismiss: () {},
      dismissLabel: 'Fermer',
    ),
    const SbNotice(message: 'Observation enregistrée', kind: SbNoticeKind.success),
  ], gap: 16);
}

Widget _data(BuildContext context) {
  return _col([
    const SbStatTile(label: 'Jeunes à l’envol', value: '4', detail: 'dont 4 grâce à la protection', size: SbStatSize.hero, flightLine: true),
    const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: SbStatTile(label: 'Taux de réussite', value: '50 %', detail: '1 nid sur 2', ratio: 0.5)),
        SizedBox(width: 12),
        Expanded(child: SbStatTile(label: 'Couples observés', value: '6')),
      ],
    ),
    const Row(
      children: [
        Expanded(child: SbStatTile(label: 'Localisés', value: '10', size: SbStatSize.compact)),
        SizedBox(width: 8),
        Expanded(child: SbStatTile(label: 'Succès', value: '1', size: SbStatSize.compact)),
        SizedBox(width: 8),
        Expanded(child: SbStatTile(label: 'Échecs', size: SbStatSize.compact)),
      ],
    ),
    const SbStatTile(label: 'Observations', loading: true),
    SbChartCard(
      title: 'Phénologie',
      exportLabel: 'Exporter en PNG',
      onExport: _noop,
      dataLabel: 'Voir les données',
      onData: _noop,
      summary: 'Phénologie : maximum en semaine 24',
      chart: const _FakeChart(),
    ),
    const SbChartCard(title: 'Zones', state: SbChartState.loading),
    const SbChartCard(title: 'Années', state: SbChartState.empty, emptyMessage: 'Aucune donnée pour ces filtres'),
    SbChartCard(title: 'Effort', state: SbChartState.error, errorMessage: 'Statistiques indisponibles', retryLabel: 'Réessayer', onRetry: _noop),
    SbMediaStrip(
      items: const [
        SbMediaItem(kind: SbMediaKind.photo, thumbnail: ColoredBox(color: Color(0xFF7DB3F0))),
        SbMediaItem(kind: SbMediaKind.video, thumbnail: ColoredBox(color: Color(0xFF5CCB9F)), duration: '0:12'),
        SbMediaItem(kind: SbMediaKind.video, thumbnail: ColoredBox(color: Color(0xFFCDB57A)), progress: 0.6),
        SbMediaItem(kind: SbMediaKind.photo, failed: true),
      ],
      onAddPhoto: _noop,
      onAddVideo: _noop,
      onRemove: _ignore,
      photoLabel: 'Photo',
      videoLabel: 'Vidéo',
      removeLabel: 'Retirer',
      counts: '3 / 6 photos · 1 / 1 vidéo',
      videoLimitReached: true,
      videoLimitLabel: '1 vidéo maximum',
      hint: 'Évitez de filmer des personnes ou des plaques ; le son n’est pas conservé.',
    ),
    SbMediaHero(
      pages: const [ColoredBox(color: Color(0xFF7DB3F0)), ColoredBox(color: Color(0xFFCDB57A)), ColoredBox(color: Color(0xFF5CCB9F))],
      videoDurations: const {1: '0:12'},
      underReview: const {2},
      reviewLabel: 'En cours d’examen',
    ),
    const SbMiniMap(accuracyRadius: 26, semanticLabel: 'Position'),
    const SbMiniMap(kind: SbMiniMapKind.blurred, height: 120),
    const SbMiniMap(kind: SbMiniMapKind.coordinates, coordinates: '48,68000 · 5,89000'),
    const SbMiniMap(kind: SbMiniMapKind.loading),
    const SbMiniMap(kind: SbMiniMapKind.unavailable, message: 'Carte indisponible hors ligne'),
  ], gap: 16);
}

class _FakeChart extends StatelessWidget {
  const _FakeChart();

  @override
  Widget build(BuildContext context) {
    final c = context.sb.colors;
    const values = [2.0, 4, 6, 9, 13, 10, 7, 5, 3, 2, 1, 1];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              height: 150 * values[i] / 13,
              decoration: BoxDecoration(
                color: i == 4 ? c.accent : c.primary,
                border: i == 4 ? Border.all(color: c.ink) : null,
              ),
            ),
          ),
      ],
    );
  }
}

Widget _overlays(BuildContext context) {
  final sb = context.sb;
  return _col([
    DecoratedBox(
      decoration: BoxDecoration(color: sb.colors.surfaceRaised, borderRadius: const BorderRadius.vertical(top: Radius.circular(SbRadius.l)), border: Border.all(color: sb.colors.line)),
      child: SbSheetFrame(
        title: 'Signaler cette observation',
        scrollable: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(sb.margin, 0, sb.margin, 16),
          child: _col([
            const SbListRow(title: 'Contenu choquant ou inapproprié', leading: Icon(Icons.radio_button_unchecked_rounded)),
            const SbListRow(title: 'Donnée fausse ou canular', leading: Icon(Icons.radio_button_checked_rounded)),
            const SbButton(label: 'Envoyer', onPressed: _noop, expanded: true),
          ], gap: 4),
        ),
      ),
    ),
    const SbToastView(message: 'Observation enregistrée', actionLabel: 'Voir'),
    const SbToastView(message: 'Mise à la corbeille', actionLabel: 'Annuler'),
    SbConfirmDialog(title: 'Supprimer cette observation ?', message: 'Elle sera placée dans la corbeille pendant 90 jours.', confirmLabel: 'Supprimer', cancelLabel: 'Annuler', destructive: true),
    SbButton(label: 'Ouvrir la feuille', kind: SbButtonKind.tonal, onPressed: () => showSbOptionSheet<String>(context: context, title: 'Culture', searchHint: 'Rechercher', options: [for (final c in ['Blé tendre', 'Orge', 'Colza', 'Luzerne', 'Pois', 'Prairie', 'Jachère', 'Maïs', 'Tournesol']) SbOption(value: c, label: c)], selected: 'Colza'), expanded: true),
    SbButton(label: 'Ouvrir la confirmation', kind: SbButtonKind.outline, onPressed: () => showSbConfirm(context: context, title: 'Vider la corbeille ?', message: 'Cette action est définitive.', confirmLabel: 'Vider', cancelLabel: 'Annuler', destructive: true), expanded: true),
    SbButton(label: 'Afficher un message', kind: SbButtonKind.outline, onPressed: () => SbToast.show(context, message: 'Observation enregistrée', actionLabel: 'Voir'), expanded: true),
  ], gap: 16);
}

Widget _icons(BuildContext context) {
  final c = context.sb.colors;
  return Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final e in SbIcons.all.entries)
        if (e.value.width == 24)
          SizedBox(
            width: 76,
            child: Column(
              children: [
                SbIcon(e.value, size: 32, color: c.ink),
                const SizedBox(height: 4),
                Text(e.key.replaceFirst('_', '\n'), textAlign: TextAlign.center, style: context.sb.text.caption.copyWith(fontSize: 11)),
              ],
            ),
          ),
    ],
  );
}

final galleryGroups = <GalleryGroup>[
  GalleryGroup('type', 'Typographie et couleurs', _typography),
  GalleryGroup('buttons', 'Boutons', _buttons),
  GalleryGroup('fields', 'Champs', _fields),
  GalleryGroup('choices', 'Choix', _choices),
  GalleryGroup('badges', 'Marqueurs et frise', _badges),
  GalleryGroup('surfaces', 'Surfaces et états', _surfaces),
  GalleryGroup('bars', 'Barres et bandeaux', _bars),
  GalleryGroup('data', 'Données et médias', _data),
  GalleryGroup('overlays', 'Feuilles et dialogues', _overlays),
  GalleryGroup('icons', 'Icônes', _icons),
];

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  SbMode _mode = SbMode.light;
  double _scale = 1;

  @override
  Widget build(BuildContext context) {
    final theme = buildTheme(
      brightness: _mode == SbMode.dark ? Brightness.dark : Brightness.light,
      sunMode: _mode == SbMode.sun,
    );
    final sb = SbTheme.of(_mode);
    return Theme(
      data: theme,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(_scale)),
        child: Scaffold(
          body: Column(
            children: [
              SbAppBar(title: 'Galerie'),
              Container(
                color: sb.colors.surfaceSunken,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: SbSegmented<SbMode>(
                        choices: const [
                          SbChoice(value: SbMode.light, label: 'Clair', code: 'light'),
                          SbChoice(value: SbMode.dark, label: 'Sombre', code: 'dark'),
                          SbChoice(value: SbMode.sun, label: 'Soleil', code: 'sun'),
                        ],
                        value: _mode,
                        onChanged: (m) => setState(() => _mode = m),
                        qaKey: 'gallery.mode',
                      ),
                    ),
                    const SizedBox(width: 8),
                    SbButton(
                      label: '×${_scale.toString().replaceAll(RegExp(r'\.0$'), '')}',
                      kind: SbButtonKind.outline,
                      onPressed: () => setState(() => _scale = _scale == 1 ? 2 : 1),
                      qaKey: 'gallery.scale',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.all(sb.margin),
                  children: [
                    for (final g in galleryGroups) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 24, bottom: 4),
                        child: Text(g.title, style: sb.text.headline),
                      ),
                      g.builder(context),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

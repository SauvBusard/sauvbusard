import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'map_cluster.dart';
import 'map_controls.dart';
import 'map_keys.dart';
import 'map_providers.dart';

const legendHalfSize = 0.55;
const legendFullSize = 0.92;
const _legendMinLayoutHeight = 180.0;
const _legendFlingVelocity = 700.0;

class MapLegendPanel extends ConsumerStatefulWidget {
  const MapLegendPanel({
    super.key,
    required this.countText,
    required this.onClose,
  });

  final String countText;
  final VoidCallback onClose;

  @override
  ConsumerState<MapLegendPanel> createState() => _MapLegendPanelState();
}

class _MapLegendPanelState extends ConsumerState<MapLegendPanel> {
  final _sheet = DraggableScrollableController();
  bool _closing = false;
  bool _wasFull = false;
  double _height = 1;

  @override
  void initState() {
    super.initState();
    _sheet.addListener(_onSize);
  }

  @override
  void dispose() {
    _sheet.removeListener(_onSize);
    _sheet.dispose();
    super.dispose();
  }

  void _onSize() {
    if (_sheet.size <= 0.02) _close();
    final full = _full;
    if (full != _wasFull) setState(() => _wasFull = full);
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      widget.onClose();
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onClose();
    });
  }

  void _animateTo(double size) {
    if (size == 0) {
      _close();
      return;
    }
    _sheet.animateTo(
      size,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  bool get _full => _sheet.isAttached && _sheet.size >= legendFullSize - 0.01;

  void _toggleSize() => _animateTo(_full ? legendHalfSize : legendFullSize);

  void _onDragUpdate(DragUpdateDetails d) {
    if (!_sheet.isAttached) return;
    final next = (_sheet.size - d.primaryDelta! / _height).clamp(
      0.0,
      legendFullSize,
    );
    _sheet.jumpTo(next);
  }

  void _onDragEnd(DragEndDetails d) {
    if (!_sheet.isAttached) return;
    const stops = [0.0, legendHalfSize, legendFullSize];
    final size = _sheet.size;
    final v = d.primaryVelocity ?? 0;
    final double target;
    if (v > _legendFlingVelocity) {
      target = stops.lastWhere((s) => s < size - 0.01, orElse: () => 0);
    } else if (v < -_legendFlingVelocity) {
      target = stops.firstWhere(
        (s) => s > size + 0.01,
        orElse: () => legendFullSize,
      );
    } else {
      target = stops.reduce(
        (a, b) => (a - size).abs() <= (b - size).abs() ? a : b,
      );
    }
    _animateTo(target);
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final large = MediaQuery.textScalerOf(context).scale(16) > 22;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          _height = constraints.maxHeight;
          return QaId(
            MapKeys.legendPanel,
            child: DraggableScrollableSheet(
              controller: _sheet,
              initialChildSize: large ? legendFullSize : legendHalfSize,
              minChildSize: 0,
              maxChildSize: legendFullSize,
              snap: true,
              snapSizes: const [legendHalfSize],
              builder: (context, controller) => DecoratedBox(
                decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(SbRadius.l),
                  ),
                  boxShadow: sb.floatShadow,
                  border: sb.isSun
                      ? Border.all(color: c.lineStrong, width: 2)
                      : null,
                ),
                child: LayoutBuilder(
                  builder: (context, box) => ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: 0,
                      maxHeight: box.maxHeight < _legendMinLayoutHeight
                          ? _legendMinLayoutHeight
                          : box.maxHeight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _LegendHeader(
                            countText: widget.countText,
                            onClose: _close,
                            onToggleSize: _toggleSize,
                            full: _sheet.isAttached ? _full : large,
                            onDragUpdate: _onDragUpdate,
                            onDragEnd: _onDragEnd,
                          ),
                          Expanded(child: _LegendBody(controller: controller)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LegendHeader extends ConsumerWidget {
  const _LegendHeader({
    required this.countText,
    required this.onClose,
    required this.onToggleSize,
    required this.full,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  final String countText;
  final VoidCallback onClose;
  final VoidCallback onToggleSize;
  final bool full;
  final GestureDragUpdateCallback onDragUpdate;
  final GestureDragEndCallback onDragEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: onDragUpdate,
      onVerticalDragEnd: onDragEnd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            key: const ValueKey<String>(MapKeys.legendHandle),
            identifier: MapKeys.legendHandle,
            container: true,
            label: t.map.legend.handle,
            customSemanticsActions: {
              CustomSemanticsAction(label: t.map.legend.close): onClose,
              CustomSemanticsAction(
                label: full ? t.map.legend.collapse : t.map.legend.expand,
              ): onToggleSize,
            },
            child: GestureDetector(
              onTap: onToggleSize,
              child: SizedBox(
                height: 24,
                child: Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: c.lineStrong,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(sb.margin, 0, 4, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(t.map.legend.title, style: sb.text.title),
                        ),
                        const SizedBox(height: 2),
                        QaId(
                          MapKeys.count,
                          child: Text(
                            countText,
                            style: sb.text.bodySmall.copyWith(
                              color: c.inkMuted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                QaId(
                  MapKeys.legendClose,
                  child: SbPressable(
                    onTap: onClose,
                    radius: 24,
                    semanticLabel: t.map.legend.close,
                    excludeChildSemantics: true,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(
                        child: Icon(
                          Icons.close_rounded,
                          size: 24,
                          color: c.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ResetButton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => SbButton(
    qaKey: MapKeys.filterReset,
    kind: SbButtonKind.text,
    label: t.map.legend.reset,
    onPressed: ref.read(mapFiltersProvider.notifier).reset,
  );
}

class _LegendBody extends ConsumerWidget {
  const _LegendBody({required this.controller});

  final ScrollController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(mapFiltersProvider);
    final notifier = ref.read(mapFiltersProvider.notifier);
    final sb = context.sb;
    final noNests = filters.nestStatuses.isEmpty;
    return SingleChildScrollView(
      controller: controller,
      padding: EdgeInsets.fromLTRB(sb.margin, 0, sb.margin, sb.margin + 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(alignment: Alignment.centerLeft, child: _ResetButton()),
          _SectionTitle(t.map.legend.period),
          const MapPeriodFilter(),
          _SectionTitle(t.map.legend.species),
          _ChipGrid([
            for (final code in codes.species)
              LegendChip(
                qaKey: MapKeys.layerSpecies(code),
                label: speciesLabel(code),
                on: !filters.hiddenSpecies.contains(code),
                leading: SbSpeciesBadge(species: code, size: 36),
                onTap: () => notifier.toggleSpecies(code),
              ),
          ]),
          const SizedBox(height: 8),
          SbListRow(
            qaKey: MapKeys.layerNests,
            title: t.map.legend.nests,
            switchValue: !noNests,
            onSwitch: notifier.setAllNests,
          ),
          _ChipGrid([
            for (final status in codes.nestStatuses)
              LegendChip(
                qaKey: MapKeys.layerNestStatus(status),
                label: nestStatusLabel(status),
                on: filters.nestStatuses.contains(status),
                leading: SbNestBadge(
                  status: status,
                  size: 36,
                  reduceFinal: false,
                ),
                onTap: () => notifier.toggleNestStatus(status),
              ),
          ]),
          _SectionTitle(t.map.legend.other_layers),
          SbListRow(
            qaKey: MapKeys.layerSectors,
            title: t.map.legend.sectors,
            leading: Icon(
              Icons.pentagon_outlined,
              color: context.sb.colors.primary,
            ),
            switchValue: filters.sectors,
            onSwitch: notifier.setSectors,
          ),
          _SectionTitle(t.map.legend.symbols),
          const _SymbolsList(),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: SbButton(
              qaKey: MapKeys.refresh,
              kind: SbButtonKind.outline,
              label: t.map.refresh,
              leading: const Icon(Icons.refresh_rounded),
              onPressed: () => ref.read(remoteMapProvider.notifier).refresh(),
            ),
          ),
        ],
      ),
    );
  }
}

class _SymbolRow extends StatelessWidget {
  const _SymbolRow({required this.symbol, required this.text});

  final Widget symbol;
  final String text;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(
              width: 52,
              child: Center(child: ExcludeSemantics(child: symbol)),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: sb.text.bodySmall)),
          ],
        ),
      ),
    );
  }
}

class _SymbolsList extends StatelessWidget {
  const _SymbolsList();

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return QaId(
      MapKeys.legendSymbols,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SymbolRow(
            symbol: const SbMapGlyph(species: 'pygargus'),
            text: t.map.legend.symbol_observation,
          ),
          _SymbolRow(
            symbol: const SbMapGlyph(
              species: 'pygargus',
              nestStatus: 'protected',
            ),
            text: t.map.legend.symbol_nest,
          ),
          _SymbolRow(
            symbol: const MapClusterBubble(
              count: 3,
              distribution: {'pygargus': 2, 'cyaneus': 1},
              nests: 1,
            ),
            text: t.map.legend.symbol_group,
          ),
          _SymbolRow(
            symbol: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: sb.colors.accent,
                shape: BoxShape.circle,
                border: Border.all(color: sb.colors.ink, width: 1.5),
              ),
            ),
            text: t.map.legend.symbol_own,
          ),
          _SymbolRow(
            symbol: const SbMapGlyph(species: 'unknown', unsynced: true),
            text: t.map.legend.symbol_unsynced,
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: sb.text.label.copyWith(color: sb.colors.inkMuted),
        ),
      ),
    );
  }
}

class _ChipGrid extends StatelessWidget {
  const _ChipGrid(this.chips);

  final List<Widget> chips;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.textScalerOf(context).scale(16) > 24;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = wide ? 1 : 2;
        final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final chip in chips) SizedBox(width: width, child: chip),
          ],
        );
      },
    );
  }
}

class LegendChip extends StatelessWidget {
  const LegendChip({
    super.key,
    required this.label,
    required this.on,
    required this.leading,
    required this.onTap,
    this.qaKey,
  });

  final String label;
  final bool on;
  final Widget leading;
  final VoidCallback onTap;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final body = Container(
      constraints: BoxConstraints(minHeight: sb.isSun ? 60 : 52),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: on ? c.primaryContainer : c.surfaceSunken,
        borderRadius: BorderRadius.circular(SbRadius.s),
        border: Border.all(
          color: on ? c.primary : (sb.isSun ? c.lineStrong : c.line),
          width: on ? 2 : sb.borderWidth,
        ),
      ),
      child: Row(
        children: [
          Opacity(opacity: on ? 1 : 0.5, child: leading),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: sb.text.bodySmall.copyWith(
                color: on ? c.onPrimaryContainer : c.inkMuted,
                fontWeight: on ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          if (on)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: SbCheckMark(
                size: 18,
                color: c.onPrimary,
                background: c.primary,
              ),
            ),
        ],
      ),
    );
    return sbQa(
      qaKey,
      SbPressable(
        onTap: onTap,
        radius: SbRadius.s,
        toggled: on,
        semanticLabel: label,
        excludeChildSemantics: true,
        child: body,
      ),
    );
  }
}

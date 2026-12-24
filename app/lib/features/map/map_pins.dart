import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';

const _white = Color(0xFFFFFFFF);

Widget _fixedScale(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
    child: child,
  ),
);

class _SpeciesLetter extends StatelessWidget {
  const _SpeciesLetter({required this.species, required this.onColor});

  final String? species;
  final bool onColor;

  @override
  Widget build(BuildContext context) {
    final token = SbSpecies.of(species);
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: onColor ? _white : token.fill,
        shape: BoxShape.circle,
        border: Border.all(
          color: onColor ? context.sb.colors.ink : _white,
          width: 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: _fixedScale(
        Text(
          token.letter,
          maxLines: 1,
          style: TextStyle(
            fontFamily: sbFontFamily,
            fontSize: 12,
            height: 1,
            fontWeight: FontWeight.w800,
            color: onColor ? token.fill : _white,
          ),
        ),
      ),
    );
  }
}

class ObservationPin extends StatelessWidget {
  const ObservationPin({
    super.key,
    required this.species,
    this.size = 36,
    this.own = false,
    this.unsynced = false,
    this.semanticLabel,
  });

  final String? species;
  final double size;
  final bool own;
  final bool unsynced;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final token = SbSpecies.of(species);
    final box = sb.isSun && size == 36 ? 44.0 : size;
    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: semanticLabel != null,
      child: RepaintBoundary(
        child: SizedBox(
          width: box,
          height: box,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: token.fill,
                    shape: BoxShape.circle,
                    border: Border.all(color: _white, width: 2),
                    boxShadow: [
                      BoxShadow(color: sb.colors.ink, spreadRadius: 1),
                    ],
                  ),
                  child: Center(
                    child: SbIcon(
                      sbSpeciesIcon(species),
                      size: box * 0.8,
                      color: _white,
                    ),
                  ),
                ),
              ),
              if (unsynced)
                Positioned.fill(
                  child: SbDashedBox(
                    color: sb.colors.ink,
                    width: 2,
                    radius: box / 2,
                    dash: 3,
                    gap: 3,
                  ),
                ),
              Positioned(
                right: -5,
                bottom: -5,
                child: _SpeciesLetter(species: species, onColor: true),
              ),
              if (own)
                Positioned(
                  top: -2,
                  left: -2,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: sb.colors.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: sb.colors.ink, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class NestPin extends StatelessWidget {
  const NestPin({
    super.key,
    required this.status,
    this.species,
    this.size = 36,
    this.reduceFinal = true,
    this.semanticLabel,
  });

  final String status;
  final String? species;
  final double size;
  final bool reduceFinal;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final token = SbNestStatus.of(status);
    final isFinal = status == 'fledged_cleared' || status == 'failed';
    final base = sb.isSun && size == 36 ? 44.0 : size;
    final s = reduceFinal && isFinal ? base * 0.8 : base;
    final radius = s * 0.24;
    final glyph = SbIcon(SbIcons.nestChick, size: s * 0.74, color: token.glyph);
    final Widget body = token.dashed
        ? SizedBox(
            width: s,
            height: s,
            child: SbDashedBox(
              color: token.border!,
              width: 2,
              radius: radius,
              fill: token.fill,
              child: Center(child: glyph),
            ),
          )
        : Container(
            width: s,
            height: s,
            decoration: BoxDecoration(
              color: token.fill,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: token.border ?? _white,
                width: token.border == null ? 1.5 : 1,
              ),
              boxShadow: [BoxShadow(color: sb.colors.ink, spreadRadius: 1)],
            ),
            alignment: Alignment.center,
            child: glyph,
          );
    final offset = -5 - (base - s) / 2;
    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: semanticLabel != null,
      child: RepaintBoundary(
        child: SizedBox(
          width: base,
          height: base,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              body,
              Positioned(
                left: offset,
                top: offset,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: token.fill,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: token.border ?? _white,
                      width: 1.5,
                    ),
                    boxShadow: [BoxShadow(color: sb.colors.ink)],
                  ),
                  alignment: Alignment.center,
                  child: SbIcon(
                    sbStatusIcon(status),
                    size: 13,
                    color: token.glyph,
                  ),
                ),
              ),
              if (species != null)
                Positioned(
                  right: offset,
                  bottom: offset,
                  child: _SpeciesLetter(species: species, onColor: false),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

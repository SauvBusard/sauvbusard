import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'privacy_capture.dart';
import 'sb_badges.dart';
import 'sb_base.dart';
import 'sb_controls.dart';
import 'sb_surfaces.dart';
import 'sb_theme.dart';
import 'tokens.dart';

enum SbStatSize { hero, normal, compact }

class _FlightLine extends CustomPainter {
  const _FlightLine(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height * 0.7)
      ..cubicTo(
        size.width * 0.25,
        size.height * 0.1,
        size.width * 0.5,
        size.height * 1.0,
        size.width * 0.75,
        size.height * 0.35,
      )
      ..quadraticBezierTo(size.width * 0.88, size.height * 0.1, size.width, size.height * 0.2);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_FlightLine old) => old.color != color;
}

class _RatioRing extends CustomPainter {
  const _RatioRing({required this.ratio, required this.track, required this.color});

  final double ratio;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(2);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * ratio.clamp(0, 1),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RatioRing old) =>
      old.ratio != ratio || old.color != color || old.track != track;
}

class SbStatTile extends StatelessWidget {
  const SbStatTile({
    super.key,
    required this.label,
    this.value,
    this.detail,
    this.size = SbStatSize.normal,
    this.ratio,
    this.loading = false,
    this.flightLine = false,
    this.emptyValue = '\u2014',
    this.semanticLabel,
    this.qaKey,
    this.valueQaKey,
  });

  final String label;
  final String? value;
  final String? detail;
  final SbStatSize size;
  final double? ratio;
  final bool loading;
  final bool flightLine;
  final String emptyValue;
  final String? semanticLabel;
  final String? qaKey;
  final String? valueQaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final minHeight = switch (size) {
      SbStatSize.hero => 160.0,
      SbStatSize.normal => 112.0,
      SbStatSize.compact => 84.0,
    };
    final valueStyle = size == SbStatSize.hero
        ? sb.text.display.copyWith(fontFeatures: const [FontFeature.tabularFigures()])
        : (size == SbStatSize.compact
              ? sb.text.title.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                )
              : sb.text.metric);
    final padding = size == SbStatSize.compact
        ? const EdgeInsets.all(12)
        : const EdgeInsets.all(16);
    Widget body;
    if (loading) {
      body = const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SbSkeleton(width: 96, appearAfter: Duration.zero),
          SizedBox(height: 12),
          SbSkeleton(width: 64, height: 28, appearAfter: Duration.zero),
        ],
      );
    } else {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: sb.text.bodySmall.copyWith(color: c.inkMuted)),
                const SizedBox(height: 4),
                sbQa(
                  valueQaKey,
                  Text(
                    value ?? emptyValue,
                    style: valueStyle.copyWith(color: value == null ? c.inkMuted : c.ink),
                  ),
                ),
                if (flightLine)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 4),
                    child: SizedBox(
                      width: 120,
                      height: 14,
                      child: CustomPaint(painter: _FlightLine(sb.isSun ? c.ink : c.accent)),
                    ),
                  ),
                if (detail != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(detail!, style: sb.text.caption.copyWith(color: c.inkMuted)),
                  ),
              ],
            ),
          ),
          if (ratio != null)
            SizedBox(
              width: 28,
              height: 28,
              child: CustomPaint(
                painter: _RatioRing(ratio: ratio!, track: c.surfaceSunken, color: c.primary),
              ),
            ),
        ],
      );
    }
    final semantic =
        semanticLabel ?? [label, value ?? emptyValue, ?detail].join(', ');
    return sbQa(
      qaKey,
      Semantics(
        container: true,
        label: semantic,
        excludeSemantics: !loading,
        child: Container(
          width: double.infinity,
          constraints: BoxConstraints(minHeight: minHeight),
          padding: padding,
          decoration: BoxDecoration(
            color: size == SbStatSize.hero ? c.primaryContainer : c.surface,
            borderRadius: BorderRadius.circular(SbRadius.m),
            border: Border.all(
              color: sb.isSun
                  ? c.lineStrong
                  : (size == SbStatSize.hero ? Colors.transparent : c.line),
              width: sb.borderWidth,
            ),
          ),
          alignment: Alignment.centerLeft,
          child: body,
        ),
      ),
    );
  }
}

enum SbChartState { ready, loading, empty, error }

class SbChartCard extends StatelessWidget {
  const SbChartCard({
    super.key,
    required this.title,
    this.chart,
    this.state = SbChartState.ready,
    this.exportLabel,
    this.onExport,
    this.dataLabel,
    this.onData,
    this.emptyMessage,
    this.errorMessage,
    this.retryLabel,
    this.onRetry,
    this.summary,
    this.qaKey,
    this.exportQaKey,
    this.dataQaKey,
    this.height,
  });

  final String title;
  final Widget? chart;
  final SbChartState state;
  final String? exportLabel;
  final VoidCallback? onExport;
  final String? dataLabel;
  final VoidCallback? onData;
  final String? emptyMessage;
  final String? errorMessage;
  final String? retryLabel;
  final VoidCallback? onRetry;
  final String? summary;
  final String? qaKey;
  final String? exportQaKey;
  final String? dataQaKey;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final height = this.height ?? (sb.isSun ? 240.0 : 200.0);
    Widget body;
    switch (state) {
      case SbChartState.loading:
        body = SizedBox(
          height: height,
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SbSkeleton(
                  kind: SbSkeletonKind.card,
                  height: 160,
                  appearAfter: Duration.zero,
                ),
              ),
            ],
          ),
        );
      case SbChartState.empty:
        body = SizedBox(
          height: height,
          child: Center(
            child: Text(
              emptyMessage ?? '',
              textAlign: TextAlign.center,
              style: sb.text.bodySmall.copyWith(color: c.inkMuted),
            ),
          ),
        );
      case SbChartState.error:
        body = SbErrorState(
          title: errorMessage ?? '',
          retryLabel: retryLabel ?? '',
          onRetry: onRetry,
        );
      case SbChartState.ready:
        body = Semantics(
          label: summary,
          container: summary != null,
          child: SizedBox(height: height, child: chart),
        );
    }
    return SbCard(
      qaKey: qaKey,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(header: true, child: Text(title, style: sb.text.titleSmall)),
              ),
              if (onExport != null)
                sbQa(
                  exportQaKey,
                  SbPressable(
                    onTap: onExport,
                    radius: 24,
                    semanticLabel: exportLabel,
                    excludeChildSemantics: true,
                    child: SizedBox(
                      width: sb.target,
                      height: sb.target,
                      child: Icon(Icons.file_download_outlined, color: c.ink),
                    ),
                  ),
                ),
            ],
          ),
          Padding(padding: const EdgeInsets.only(right: 8, bottom: 4), child: body),
          if (onData != null && dataLabel != null)
            Align(
              alignment: Alignment.centerLeft,
              child: SbButton(
                label: dataLabel!,
                kind: SbButtonKind.text,
                onPressed: onData,
                qaKey: dataQaKey,
              ),
            ),
        ],
      ),
    );
  }
}

enum SbMediaKind { photo, video }

class SbMediaItem {
  const SbMediaItem({
    required this.kind,
    this.thumbnail,
    this.progress,
    this.duration,
    this.failed = false,
    this.semanticLabel,
  });

  final SbMediaKind kind;
  final Widget? thumbnail;
  final double? progress;
  final String? duration;
  final bool failed;
  final String? semanticLabel;
}

class SbMediaStrip extends StatelessWidget {
  const SbMediaStrip({
    super.key,
    required this.items,
    required this.onAddPhoto,
    required this.onAddVideo,
    required this.onRemove,
    required this.photoLabel,
    required this.videoLabel,
    required this.removeLabel,
    required this.counts,
    this.photoLimitLabel,
    this.videoLimitLabel,
    this.photoLimitReached = false,
    this.videoLimitReached = false,
    this.hint,
    this.photoAddQaKey,
    this.videoAddQaKey,
    this.photoLimitQaKey,
    this.videoLimitQaKey,
    this.thumbQaKey,
    this.removeQaKey,
  });

  final List<SbMediaItem> items;
  final VoidCallback onAddPhoto;
  final VoidCallback onAddVideo;
  final void Function(int index) onRemove;
  final String photoLabel;
  final String videoLabel;
  final String removeLabel;
  final String counts;
  final String? photoLimitLabel;
  final String? videoLimitLabel;
  final bool photoLimitReached;
  final bool videoLimitReached;
  final String? hint;
  final String? photoAddQaKey;
  final String? videoAddQaKey;
  final String? photoLimitQaKey;
  final String? videoLimitQaKey;
  final String Function(int index)? thumbQaKey;
  final String Function(int index)? removeQaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    Widget add(
      IconData icon,
      String label,
      VoidCallback onTap,
      bool limit,
      String? limitLabel,
      String? qa,
      String? limitQa,
    ) {
      if (limit) {
        return sbQa(
          limitQa,
          Container(
            constraints: const BoxConstraints(minHeight: 80, maxWidth: 120),
            padding: const EdgeInsets.all(8),
            alignment: Alignment.center,
            child: Text(
              limitLabel ?? '',
              textAlign: TextAlign.center,
              style: sb.text.caption.copyWith(color: c.inkMuted),
            ),
          ),
        );
      }
      return sbQa(
        qa,
        SbPressable(
          onTap: onTap,
          radius: SbRadius.s,
          semanticLabel: label,
          excludeChildSemantics: true,
          child: Container(
            width: 80,
            constraints: const BoxConstraints(minHeight: 80),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(SbRadius.s),
              border: Border.all(color: c.lineStrong, width: sb.borderWidth),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: c.primary, size: 26),
                const SizedBox(height: 4),
                Text(label, style: sb.text.labelSmall.copyWith(color: c.primary)),
              ],
            ),
          ),
        ),
      );
    }

    Widget thumb(int i, SbMediaItem item) {
      return sbQa(
        thumbQaKey?.call(i),
        Semantics(
          label: item.semanticLabel,
          image: true,
          child: SizedBox(
            width: 88,
            height: 88,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  bottom: 0,
                  child: Container(
                    width: 80,
                    height: 80,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: c.surfaceSunken,
                      borderRadius: BorderRadius.circular(SbRadius.s),
                      border: Border.all(
                        color: item.failed ? c.danger : c.line,
                        width: item.failed ? 2 : 1,
                      ),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (item.thumbnail != null) item.thumbnail!,
                        if (item.kind == SbMediaKind.video)
                          Center(
                            child: Container(
                              width: 32,
                              height: 32,
                              decoration: const BoxDecoration(
                                color: Color(0x99000000),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ),
                        if (item.duration != null)
                          Positioned(
                            left: 4,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              color: const Color(0xB3000000),
                              child: Text(
                                item.duration!,
                                style: sb.text.caption.copyWith(
                                  color: Colors.white,
                                  fontFamily: sbMonoFamily,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        if (item.progress != null)
                          Container(
                            color: const Color(0x80000000),
                            alignment: Alignment.center,
                            child: SizedBox(
                              width: 36,
                              height: 36,
                              child: CircularProgressIndicator(
                                value: item.progress,
                                strokeWidth: 4,
                                color: c.accent,
                                backgroundColor: Colors.white24,
                              ),
                            ),
                          ),
                        if (item.failed)
                          Container(
                            color: c.dangerContainer.withValues(alpha: 0.85),
                            alignment: Alignment.center,
                            child: Icon(Icons.error_outline_rounded, color: c.danger),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: -6,
                  top: -6,
                  child: sbQa(
                    removeQaKey?.call(i),
                    SbPressable(
                      onTap: () => onRemove(i),
                      radius: 24,
                      semanticLabel: removeLabel,
                      excludeChildSemantics: true,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Align(
                          alignment: const Alignment(0.35, -0.35),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: c.inverseSurface,
                              shape: BoxShape.circle,
                              border: Border.all(color: c.onInverseSurface, width: 2),
                            ),
                            child: Icon(Icons.close_rounded, size: 18, color: c.onInverseSurface),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Padding(
            padding: const EdgeInsets.only(top: 6, right: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                add(
                  Icons.photo_camera_outlined,
                  photoLabel,
                  onAddPhoto,
                  photoLimitReached,
                  photoLimitLabel,
                  photoAddQaKey,
                  photoLimitQaKey,
                ),
                const SizedBox(width: 8),
                add(
                  Icons.videocam_outlined,
                  videoLabel,
                  onAddVideo,
                  videoLimitReached,
                  videoLimitLabel,
                  videoAddQaKey,
                  videoLimitQaKey,
                ),
                for (var i = 0; i < items.length; i++) ...[
                  const SizedBox(width: 8),
                  thumb(i, items[i]),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(counts, style: sb.text.bodySmall.copyWith(color: c.inkMuted)),
        if (hint != null) ...[
          const SizedBox(height: 4),
          Text(hint!, style: sb.text.caption.copyWith(color: c.inkMuted)),
        ],
      ],
    );
  }
}

class SbMediaHero extends StatefulWidget {
  const SbMediaHero({
    super.key,
    required this.pages,
    this.videoDurations = const {},
    this.underReview = const {},
    this.reviewLabel,
    this.onTap,
    this.semanticLabel,
    this.qaKey,
  });

  final List<Widget> pages;
  final Map<int, String> videoDurations;
  final Set<int> underReview;
  final String? reviewLabel;
  final void Function(int index)? onTap;
  final String? semanticLabel;
  final String? qaKey;

  @override
  State<SbMediaHero> createState() => _SbMediaHeroState();
}

class _SbMediaHeroState extends State<SbMediaHero> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return sbQa(
      widget.qaKey,
      Semantics(
        label: widget.semanticLabel,
        child: AspectRatio(
          aspectRatio: 16 / 10,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(SbRadius.m),
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView(
                  controller: _controller,
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    for (var i = 0; i < widget.pages.length; i++)
                      GestureDetector(
                        onTap: widget.onTap == null ? null : () => widget.onTap!(i),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            widget.pages[i],
                            if (widget.videoDurations.containsKey(i))
                              Center(
                                child: Container(
                                  width: 64,
                                  height: 64,
                                  decoration: const BoxDecoration(
                                    color: Color(0x99000000),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 40,
                                  ),
                                ),
                              ),
                            if (widget.underReview.contains(i))
                              Container(
                                color: c.surfaceSunken.withValues(alpha: 0.7),
                                alignment: Alignment.center,
                                child: SbStatusPill(
                                  label: widget.reviewLabel ?? '',
                                  icon: Icons.hourglass_top_rounded,
                                  tone: SbTone.warning,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
                if (widget.pages.length > 1)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 8,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < widget.pages.length; i++)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i == _page ? Colors.white : const Color(0x80FFFFFF),
                              border: Border.all(color: const Color(0x66000000)),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (widget.videoDurations.containsKey(_page))
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xB3000000),
                        borderRadius: BorderRadius.circular(SbRadius.xs),
                      ),
                      child: Text(
                        widget.videoDurations[_page]!,
                        style: sb.text.caption.copyWith(
                          color: Colors.white,
                          fontFamily: sbMonoFamily,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum SbMiniMapKind { position, blurred, coordinates, loading, unavailable }

class _ReticlePainter extends CustomPainter {
  const _ReticlePainter({required this.ink, required this.info, this.radius});

  final Color ink;
  final Color info;
  final double? radius;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    if (radius != null) {
      canvas.drawCircle(center, radius!, Paint()..color = info.withValues(alpha: 0.14));
      canvas.drawCircle(
        center,
        radius!,
        Paint()
          ..color = info
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    final white = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    final line = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final p in [white, line]) {
      canvas.drawLine(center + const Offset(-14, 0), center + const Offset(-4, 0), p);
      canvas.drawLine(center + const Offset(4, 0), center + const Offset(14, 0), p);
      canvas.drawLine(center + const Offset(0, -14), center + const Offset(0, -4), p);
      canvas.drawLine(center + const Offset(0, 4), center + const Offset(0, 14), p);
    }
    canvas.drawCircle(center, 3, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(center, 2, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_ReticlePainter old) =>
      old.ink != ink || old.info != info || old.radius != radius;
}

class SbMiniMap extends StatelessWidget {
  const SbMiniMap({
    super.key,
    this.kind = SbMiniMapKind.position,
    this.map,
    this.height = 96,
    this.coordinates,
    this.accuracyRadius,
    this.message,
    this.semanticLabel,
    this.qaKey,
  });

  final SbMiniMapKind kind;
  final Widget? map;
  final double height;
  final String? coordinates;
  final double? accuracyRadius;
  final String? message;
  final String? semanticLabel;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    Widget inner;
    switch (kind) {
      case SbMiniMapKind.position:
        inner = Stack(
          fit: StackFit.expand,
          children: [
            map ?? ColoredBox(color: c.surfaceSunken),
            CustomPaint(
              painter: _ReticlePainter(ink: c.ink, info: c.info, radius: accuracyRadius),
            ),
          ],
        );
      case SbMiniMapKind.blurred:
        inner = ColoredBox(
          color: c.surfaceSunken,
          child: Center(child: SbBlurCell(size: height - 24, hatched: true)),
        );
      case SbMiniMapKind.coordinates:
        inner = ColoredBox(
          color: c.surfaceSunken,
          child: Center(child: Text(coordinates ?? '', style: sb.text.mono)),
        );
      case SbMiniMapKind.loading:
        inner = ColoredBox(color: c.surfaceSunken);
      case SbMiniMapKind.unavailable:
        inner = ColoredBox(
          color: c.surfaceSunken,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                message ?? '',
                textAlign: TextAlign.center,
                style: sb.text.bodySmall.copyWith(color: c.inkMuted),
              ),
            ),
          ),
        );
    }
    return sbQa(
      qaKey,
      Semantics(
        label: semanticLabel,
        image: true,
        excludeSemantics: semanticLabel != null,
        child: Container(
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SbRadius.s),
            border: Border.all(color: c.line, width: sb.borderWidth),
          ),
          child: PrivacyMask(map: true, child: inner),
        ),
      ),
    );
  }
}

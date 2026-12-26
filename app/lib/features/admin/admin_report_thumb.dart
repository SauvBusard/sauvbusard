import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import '../observations/photo_image.dart';
import 'admin_models.dart';

IconData reportKindIcon(String type) => switch (type) {
  'user' => Icons.person_outline,
  'nest' => Icons.egg_outlined,
  'photo' => Icons.photo_outlined,
  'video' => Icons.videocam_outlined,
  _ => Icons.visibility_outlined,
};

class ReportThumb extends StatelessWidget {
  const ReportThumb({super.key, required this.group, this.size = 48});

  final AdminReportGroup group;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.sb.colors;
    final media = group.targetType == 'photo' || group.targetType == 'video';
    return ClipRRect(
      borderRadius: BorderRadius.circular(SbRadius.s),
      child: SizedBox(
        width: size,
        height: size,
        child: media && group.thumbUrl != null
            ? UrlImage(url: group.thumbUrl)
            : ColoredBox(
                color: c.surfaceSunken,
                child: Icon(reportKindIcon(group.targetType), color: c.inkMuted),
              ),
      ),
    );
  }
}

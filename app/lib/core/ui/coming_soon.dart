import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';

class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title, this.extra});

  final String title;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.construction, size: 48),
              const SizedBox(height: 16),
              Text(
                t.common.coming_soon,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(t.common.coming_soon_hint, textAlign: TextAlign.center),
              if (extra != null) ...[const SizedBox(height: 16), extra!],
            ],
          ),
        ),
      ),
    );
  }
}

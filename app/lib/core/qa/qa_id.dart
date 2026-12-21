import 'package:material_ui/material_ui.dart';

class QaId extends StatelessWidget {
  const QaId(this.id, {super.key, required this.child});

  final String id;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: ValueKey<String>(id),
      identifier: id,
      child: child,
    );
  }
}

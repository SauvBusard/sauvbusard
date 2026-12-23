import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/settings_page.dart';
import 'admin_common.dart';
import 'admin_keys.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

const adminRoleCodes = ['observer', 'confirmed_observer', 'data_manager', 'admin'];

bool roleNeedsSectors(String role) => role != 'observer';

class AdminRoleControl extends ConsumerStatefulWidget {
  const AdminRoleControl({super.key, required this.user, required this.onSaved});

  final AdminUser user;
  final VoidCallback onSaved;

  @override
  ConsumerState<AdminRoleControl> createState() => _AdminRoleControlState();
}

class _AdminRoleControlState extends ConsumerState<AdminRoleControl> {
  late String _role;
  late Set<String> _sectors;
  List<AdminSector>? _available;
  bool _saving = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _reset();
    if (roleNeedsSectors(_role)) _loadSectors();
  }

  @override
  void didUpdateWidget(AdminRoleControl old) {
    super.didUpdateWidget(old);
    if (old.user.role != widget.user.role ||
        old.user.coordinatorSectorIds.join() != widget.user.coordinatorSectorIds.join()) {
      _reset();
    }
  }

  void _reset() {
    _role = widget.user.role;
    _sectors = {...widget.user.coordinatorSectorIds};
  }

  bool get _dirty =>
      _role != widget.user.role ||
      (roleNeedsSectors(_role) &&
          (_sectors.toList()..sort()).join() !=
              (widget.user.coordinatorSectorIds.toList()..sort()).join());

  Future<void> _loadSectors() async {
    if (_available != null) return;
    try {
      final list = await ref.read(adminRepositoryProvider).sectors();
      if (mounted) setState(() => _available = list);
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _select(String role) {
    setState(() {
      _role = role;
      _error = null;
    });
    if (roleNeedsSectors(role)) _loadSectors();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(adminRepositoryProvider).setRole(
        widget.user.id,
        role: _role,
        sectorIds: _sectors.toList(),
      );
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onSaved();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = t.admin.role;
    final sb = context.sb;
    final error = _error;
    return QaId(
      AdminKeys.roleSection,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SbSegmented<String>(
            groupLabel: r.title,
            value: _role,
            perRow: 1,
            qaKey: AdminKeys.userRole,
            optionQaKey: (c) => AdminKeys.roleOption(c.value),
            onChanged: _saving ? (_) {} : _select,
            choices: [
              for (final code in adminRoleCodes) SbChoice(value: code, label: roleLabel(code)),
            ],
          ),
          const SizedBox(height: 4),
          Text(roleDescription(_role), style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
          if (roleNeedsSectors(_role)) ...[
            const SizedBox(height: 16),
            Text(r.sectors, style: sb.text.label),
            const SizedBox(height: 8),
            if (_available == null)
              const SbSkeleton(kind: SbSkeletonKind.line)
            else if (_available!.isEmpty)
              Text(r.no_sectors, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted))
            else
              SettingsGroup(
                children: [
                  for (final s in _available!)
                    SbListRow(
                      qaKey: AdminKeys.roleSector(s.id),
                      title: s.name,
                      switchValue: _sectors.contains(s.id),
                      onSwitch: _saving
                          ? null
                          : (on) => setState(() => on ? _sectors.add(s.id) : _sectors.remove(s.id)),
                    ),
                ],
              ),
          ] else if (roleNeedsSectors(widget.user.role) && widget.user.coordinatorSectorIds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(r.removed_sectors, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: InlineError(message: adminErrorText(error), qaKey: AdminKeys.roleError),
            ),
          const SizedBox(height: 16),
          SbButton(
            qaKey: AdminKeys.roleSave,
            label: r.save,
            expanded: true,
            loading: _saving,
            onPressed: _dirty ? _save : null,
          ),
        ],
      ),
    );
  }
}

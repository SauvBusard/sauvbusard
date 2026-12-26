import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'admin_common.dart';
import 'admin_keys.dart';
import 'admin_user_list.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  String _status = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final next = value.trim();
      if (mounted && next != _query) setState(() => _query = next);
    });
  }

  Future<void> _pickStatus() async {
    final f = t.admin.filter;
    final picked = await showSbOptionSheet<String>(
      context: context,
      title: t.admin.users_screen.filter,
      qaKey: AdminKeys.usersFilter,
      selected: _status,
      options: [
        SbOption(value: '', label: f.all, code: 'all'),
        SbOption(value: 'pending', label: f.pending),
        SbOption(value: 'active', label: f.active),
        SbOption(value: 'rejected', label: f.rejected),
        SbOption(value: 'suspended', label: f.suspended),
      ],
    );
    if (picked != null && mounted) setState(() => _status = picked);
  }

  String _statusLabel() {
    final f = t.admin.filter;
    return switch (_status) {
      'pending' => f.pending,
      'active' => f.active,
      'rejected' => f.rejected,
      'suspended' => f.suspended,
      _ => f.all,
    };
  }

  @override
  Widget build(BuildContext context) {
    final u = t.admin.users_screen;
    final filtered = _query.isNotEmpty || _status.isNotEmpty;
    return AdminPage(
      title: u.title,
      qaKey: AdminKeys.usersScreen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SbTextField(
            qaKey: AdminKeys.usersSearch,
            controller: _search,
            label: u.search,
            hint: u.search_hint,
            textInputAction: TextInputAction.search,
            onChanged: _onSearch,
            onSubmitted: (v) {
              _debounce?.cancel();
              setState(() => _query = v.trim());
            },
          ),
          const SizedBox(height: 12),
          SbPickerField(
            qaKey: AdminKeys.usersFilter,
            label: u.filter,
            value: _statusLabel(),
            onTap: _pickStatus,
          ),
          const SizedBox(height: 16),
          AdminUserList(
            status: _status.isEmpty ? null : _status,
            query: _query,
            rowKey: AdminKeys.userRow,
            moreKey: AdminKeys.usersMore,
            moreLabel: u.more,
            subtitle: (user) => [?user.identityLine, roleLabel(user.role)].join('\n'),
            trailing: (user) => SbStatusPill(
              label: accountStatusLabel(user.status),
              tone: accountStatusTone(user.status),
            ),
            empty: SizedBox(
              height: 360,
              child: SbEmptyState(
                qaKey: AdminKeys.usersEmpty,
                icon: Icons.groups_outlined,
                title: filtered ? u.empty_filtered : u.empty,
                message: filtered ? u.empty_filtered_hint : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

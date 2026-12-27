import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import '../settings/settings_page.dart';
import 'admin_common.dart';
import 'admin_keys.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

class AdminUserList extends ConsumerStatefulWidget {
  const AdminUserList({
    super.key,
    required this.status,
    required this.rowKey,
    required this.subtitle,
    required this.trailing,
    required this.empty,
    required this.moreKey,
    required this.moreLabel,
    this.query = '',
    this.limit = 50,
    this.onLoaded,
  });

  final String? status;
  final String query;
  final int limit;
  final String Function(String id) rowKey;
  final String Function(AdminUser user) subtitle;
  final Widget? Function(AdminUser user) trailing;
  final Widget empty;
  final String moreKey;
  final String moreLabel;
  final void Function(int count, bool hasMore)? onLoaded;

  @override
  ConsumerState<AdminUserList> createState() => _AdminUserListState();
}

class _AdminUserListState extends ConsumerState<AdminUserList> {
  List<AdminUser> _items = const [];
  String? _cursor;
  Object? _error;
  bool _loading = true;
  bool _loadingMore = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AdminUserList old) {
    super.didUpdateWidget(old);
    if (old.status != widget.status || old.query != widget.query) _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(adminRepositoryProvider)
          .users(status: widget.status, query: widget.query, limit: widget.limit);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = page.items;
        _cursor = page.nextCursor;
        _loading = false;
      });
      widget.onLoaded?.call(page.items.length, page.nextCursor != null);
    } on Object catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _more() async {
    final cursor = _cursor;
    if (cursor == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await ref.read(adminRepositoryProvider).users(
        status: widget.status,
        query: widget.query,
        cursor: cursor,
        limit: widget.limit,
      );
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...page.items];
        _cursor = page.nextCursor;
        _loadingMore = false;
      });
      widget.onLoaded?.call(_items.length, _cursor != null);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _error = e;
      });
    }
  }

  Future<void> _open(AdminUser user) async {
    await context.push('/admin/users/${user.id}');
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(adminRevisionProvider, (_, _) => _load());
    final error = _error;
    if (_loading && _items.isEmpty) {
      return const SbSkeleton(kind: SbSkeletonKind.list, count: 4);
    }
    if (error != null && _items.isEmpty) {
      return AdminErrorView(error: error, onRetry: _load);
    }
    if (_items.isEmpty) return widget.empty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          children: [
            for (final user in _items)
              SbListRow(
                qaKey: widget.rowKey(user.id),
                entity: true,
                title: user.pseudonym,
                subtitle: widget.subtitle(user),
                trailing: widget.trailing(user),
                chevron: true,
                onTap: () => _open(user),
              ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: InlineError(message: adminErrorText(error), qaKey: AdminKeys.error),
          ),
        if (_cursor != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: SbButton(
              qaKey: widget.moreKey,
              label: widget.moreLabel,
              kind: SbButtonKind.outline,
              loading: _loadingMore,
              onPressed: _more,
            ),
          ),
      ],
    );
  }
}

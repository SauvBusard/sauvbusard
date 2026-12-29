import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session.dart';

final nestFormDraftsProvider =
    NotifierProvider<NestFormDrafts, Map<String, Object>>(NestFormDrafts.new);

class NestFormDrafts extends Notifier<Map<String, Object>> {
  @override
  Map<String, Object> build() {
    ref.watch(currentUserProvider.select((user) => user?.id));
    return const {};
  }

  T? read<T extends Object>(String key) {
    final draft = state[key];
    return draft is T ? draft : null;
  }

  void keep(String key, Object draft) => state = {...state, key: draft};

  void drop(String key) {
    if (!state.containsKey(key)) return;
    state = {...state}..remove(key);
  }
}

String newNestDraftKey() => 'nest:new';

String newVisitDraftKey(String nestId) => 'visit:$nestId:new';

String newChickDraftKey(String nestId) => 'chick:$nestId:new';

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models.dart';
import '../api/problem.dart';
import '../auth/session.dart';
import '../db/db_provider.dart';
import '../device/providers.dart';

const referenceCacheKey = 'reference';

class ReferenceRepository {
  ReferenceRepository(this._ref);

  final Ref _ref;

  Future<Reference> load() async {
    final kv = _ref.read(kvDaoProvider);
    try {
      final json = await _ref.read(apiClientProvider).getReferenceJson();
      await kv.putReferenceCache(
        referenceCacheKey,
        jsonEncode(json),
        _ref.read(clockProvider).now(),
      );
      return Reference.fromJson(json);
    } on ApiException {
      final cached = await kv.referenceCacheEntry(referenceCacheKey);
      if (cached == null) rethrow;
      return Reference.fromJson(jsonDecode(cached.json) as Map<String, dynamic>);
    }
  }
}

final referenceProvider = FutureProvider<Reference>(
  (ref) => ReferenceRepository(ref).load(),
  retry: (_, _) => null,
);

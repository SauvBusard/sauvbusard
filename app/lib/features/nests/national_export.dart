import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/save_feedback.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'nests_keys.dart';

const xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

bool canExportNationalXlsx(Me? me) =>
    me != null && (me.role == 'data_manager' || (me.role == 'admin' && me.mfaSession));

enum NationalExportScope { sector, all }

class NationalExportFile {
  const NationalExportFile({required this.filename, required this.bytes, required this.mimeType});

  final String filename;
  final Uint8List bytes;
  final String mimeType;
}

class NationalSector {
  const NationalSector({required this.id, required this.name});

  final String id;
  final String name;
}

String? filenameFromDisposition(String? header) {
  if (header == null) return null;
  final match = RegExp(r'filename="?([^";]+)"?').firstMatch(header);
  final name = match?.group(1)?.trim();
  if (name == null || name.isEmpty || name.contains('/') || name.contains(r'\')) return null;
  return name;
}

Map<String, dynamic> nationalExportQuery({
  required int season,
  required NationalExportScope scope,
  String? sectorId,
}) => {
  'season': season,
  'scope': scope.name,
  if (scope == NationalExportScope.sector && sectorId != null) 'sector_id': sectorId,
};

Future<NationalExportFile> downloadNationalXlsx(
  ApiClient api, {
  required int season,
  required NationalExportScope scope,
  String? sectorId,
  bool retried = false,
}) async {
  final Response<dynamic> response;
  try {
    response = await api.dio.get<dynamic>(
      '/exports/nests.xlsx',
      queryParameters: nationalExportQuery(season: season, scope: scope, sectorId: sectorId),
      options: Options(
        responseType: ResponseType.bytes,
        headers: {'Accept': '$xlsxMime, application/zip, application/problem+json'},
      ),
    );
  } on DioException catch (e) {
    throw apiExceptionFromDio(e);
  } on ApiException {
    rethrow;
  } on Object catch (e) {
    throw ApiException.unexpected(e);
  }
  final status = response.statusCode ?? 0;
  if (status == 401 && !retried && await api.tokens.refresh() != null) {
    return downloadNationalXlsx(api, season: season, scope: scope, sectorId: sectorId, retried: true);
  }
  final data = response.data;
  final bytes = data is Uint8List
      ? data
      : data is List<int>
          ? Uint8List.fromList(data)
          : Uint8List(0);
  if (status >= 200 && status < 300) {
    final type = response.headers.value(Headers.contentTypeHeader) ?? xlsxMime;
    final zip = type.startsWith('application/zip');
    final filename = filenameFromDisposition(response.headers.value('content-disposition')) ??
        'nids_$season.${zip ? 'zip' : 'xlsx'}';
    return NationalExportFile(filename: filename, bytes: bytes, mimeType: zip ? 'application/zip' : xlsxMime);
  }
  Object? body;
  try {
    body = jsonDecode(utf8.decode(bytes));
  } on Object {
    body = null;
  }
  throw apiExceptionFromResponse(
    Response<dynamic>(
      requestOptions: response.requestOptions,
      statusCode: status,
      headers: response.headers,
      data: body,
    ),
  );
}

Future<List<NationalSector>> fetchNationalSectors(ApiClient api) => api.get('/sectors', (d) {
  final features = (d as Map<String, dynamic>)['features'] as List<dynamic>? ?? const [];
  final sectors = [
    for (final f in features)
      NationalSector(
        id: (f as Map<String, dynamic>)['id']?.toString() ?? '',
        name: (f['properties'] as Map<String, dynamic>?)?['name'] as String? ?? '',
      ),
  ]..sort((a, b) => a.name.compareTo(b.name));
  return sectors;
});

String nationalExportError(ApiException e) {
  final x = t.nests.national_export;
  if (e.isNetwork) return t.common.error_network;
  return switch (e.code) {
    'national_export_empty' => x.empty,
    'national_export_forbidden' || 'mfa_enrolment_required' => x.forbidden,
    _ => x.error,
  };
}

Future<void> showNationalExportSheet(BuildContext context) => showSbSheet<void>(
  context: context,
  title: t.nests.national_export.title,
  builder: (_) => const NationalExportSheet(),
);

class NationalExportSheet extends ConsumerStatefulWidget {
  const NationalExportSheet({super.key});

  @override
  ConsumerState<NationalExportSheet> createState() => _NationalExportSheetState();
}

class _NationalExportSheetState extends ConsumerState<NationalExportSheet> {
  late final TextEditingController _season;
  NationalExportScope _scope = NationalExportScope.all;
  String? _sectorId;
  List<NationalSector>? _sectors;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _season = TextEditingController(text: '${ref.read(clockProvider).now().year}');
    final mine = ref.read(currentUserProvider)?.coordinatorSectorIds ?? const [];
    if (mine.isNotEmpty) _sectorId = mine.first;
    _loadSectors();
  }

  @override
  void dispose() {
    _season.dispose();
    super.dispose();
  }

  Future<void> _loadSectors() async {
    try {
      final sectors = await fetchNationalSectors(ref.read(apiClientProvider));
      if (!mounted) return;
      setState(() {
        _sectors = sectors;
        if (_sectorId != null && !sectors.any((s) => s.id == _sectorId)) _sectorId = null;
      });
    } on ApiException {
      if (mounted) setState(() => _sectors = const []);
    }
  }

  Future<void> _export() async {
    if (_busy) return;
    final x = t.nests.national_export;
    final season = int.tryParse(_season.text.trim());
    if (season == null || season < 1990 || season > 2100) {
      setState(() => _error = x.season_invalid);
      return;
    }
    if (_scope == NationalExportScope.sector && _sectorId == null) {
      setState(() => _error = x.sector_required);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await downloadNationalXlsx(
        ref.read(apiClientProvider),
        season: season,
        scope: _scope,
        sectorId: _sectorId,
      );
      if (!mounted) return;
      final navigator = Navigator.of(context);
      final saved = await saveFile(context, ref, filename: file.filename, bytes: file.bytes, mimeType: file.mimeType);
      if (!mounted) return;
      if (saved && navigator.canPop()) {
        navigator.pop();
      } else {
        setState(() => _busy = false);
      }
    } on ApiException catch (e) {
      if (isMembershipDenial(e)) {
        await ref.read(sessionProvider.notifier).membershipDenied();
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = isMembershipDenial(e) ? t.auth.members_only.short : nationalExportError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = t.nests.national_export;
    final sb = context.sb;
    final online = ref.watch(onlineProvider).value ?? true;
    final sectors = _sectors;
    return QaId(
      NestsKeys.nationalExportSheet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(x.hint, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
          const SizedBox(height: 12),
          SbTextField(
            qaKey: NestsKeys.nationalExportSeason,
            controller: _season,
            label: x.season,
            maxLength: 4,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          const SizedBox(height: 12),
          SbSegmented<NationalExportScope>(
            qaKey: NestsKeys.nationalExportScope,
            groupLabel: x.scope,
            value: _scope,
            onChanged: (v) => setState(() {
              _scope = v;
              _error = null;
            }),
            optionQaKey: (c) => NestsKeys.nationalExportScopeOption(c.value.name),
            choices: [
              SbChoice(value: NationalExportScope.sector, label: x.scope_sector),
              SbChoice(value: NationalExportScope.all, label: x.scope_all),
            ],
          ),
          if (_scope == NationalExportScope.sector) ...[
            const SizedBox(height: 12),
            if (sectors == null)
              const SbSkeleton(kind: SbSkeletonKind.list, count: 1)
            else if (sectors.isEmpty)
              Text(x.no_sectors, style: sb.text.bodySmall)
            else
              SbSegmented<String>(
                qaKey: NestsKeys.nationalExportSector,
                groupLabel: x.sector,
                perRow: 1,
                value: _sectorId,
                onChanged: (v) => setState(() {
                  _sectorId = v;
                  _error = null;
                }),
                optionQaKey: (c) => NestsKeys.nationalExportSectorOption(c.value),
                choices: [for (final s in sectors) SbChoice(value: s.id, label: s.name)],
              ),
          ],
          if (!online) ...[
            const SizedBox(height: 12),
            SbNotice(message: x.offline, kind: SbNoticeKind.info, qaKey: NestsKeys.nationalExportOffline),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            SbNotice(message: _error!, kind: SbNoticeKind.error, qaKey: NestsKeys.nationalExportError),
          ],
          const SizedBox(height: 16),
          SbButton(
            qaKey: NestsKeys.nationalExportSubmit,
            label: x.submit,
            expanded: true,
            leading: const Icon(Icons.file_download_outlined),
            loading: _busy,
            onPressed: online && !_busy ? _export : null,
          ),
        ],
      ),
    );
  }
}

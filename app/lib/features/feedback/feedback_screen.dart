import 'dart:io';
import 'dart:typed_data';

import 'package:busard_media/busard_media.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/db/app_prefs.dart';
import '../../core/device/photo_source.dart';
import '../../core/device/providers.dart';
import '../../core/log/app_log.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../capture/media/capture_media.dart';
import '../capture/media/video_error_text.dart';
import '../capture/video_trim_screen.dart';
import '../settings/settings_page.dart';
import 'feedback_keys.dart';
import 'feedback_launch.dart';
import 'feedback_queue.dart';
import 'sanitize.dart';

const feedbackMaxPhotos = 3;
const feedbackMaxDescription = 5000;
const feedbackMaxSteps = 2000;

class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  final _id = const Uuid().v7();
  final _description = TextEditingController();
  final _steps = TextEditingController();
  var _category = FeedbackCategory.bug;
  Uint8List? _screenshot;
  bool _screenshotPending = false;
  final _photos = <Uint8List>[];
  String? _video;
  double? _videoProgress;
  bool _logs = true;
  bool _preview = false;
  FeedbackPreview? _previewData;
  bool _previewOffline = false;
  int _previewGeneration = 0;
  bool _busy = false;
  String? _error;
  FeedbackOutcome? _outcome;
  Map<String, String>? _context;
  late final String _logText;
  late final List<String> _names;
  late final FeedbackQueue _queue;

  @override
  void initState() {
    super.initState();
    final user = ref.read(currentUserProvider);
    _names = [?user?.pseudonym, ?user?.displayName];
    _logText = sanitizeLogs(AppLog.instance.text, names: _names);
    _queue = ref.read(feedbackQueueProvider)..activeDraft = _id;
    final shot = ref.read(feedbackLaunchProvider).screenshot;
    if (shot != null) {
      _screenshotPending = true;
      ref.read(feedbackPhotoEncoderProvider)(shot).then(
        (bytes) {
          if (mounted) setState(() => _screenshot = bytes);
        },
        onError: (_) {},
      ).whenComplete(() {
        if (mounted) setState(() => _screenshotPending = false);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _context ??= _buildContext();
  }

  Map<String, String> _buildContext() {
    final media = MediaQuery.of(context);
    return buildFeedbackContext(
      logicalSize: media.size,
      pixelRatio: media.devicePixelRatio,
      locale: Localizations.localeOf(context).toLanguageTag(),
      prefs: ref.read(appPrefsProvider),
      online: ref.read(onlineProvider).value ?? true,
      route: ref.read(feedbackLaunchProvider).route,
      names: _names,
    );
  }

  @override
  void dispose() {
    if (_queue.activeDraft == _id) _queue.activeDraft = null;
    _description.dispose();
    _steps.dispose();
    super.dispose();
  }

  int get _photoCount => _photos.length;

  Future<T?> _pickSource<T>(String title, T camera, T gallery) {
    final f = t.feedback;
    return showSbSheet<T>(
      context: context,
      title: title,
      builder: (sheetContext) => Column(
        children: [
          SbListRow(
            qaKey: FeedbackKeys.sourceCamera,
            title: f.source_camera,
            leading: const Icon(Icons.photo_camera_outlined),
            onTap: () => Navigator.of(sheetContext).pop(camera),
          ),
          SbListRow(
            qaKey: FeedbackKeys.sourceGallery,
            title: f.source_gallery,
            leading: const Icon(Icons.photo_library_outlined),
            onTap: () => Navigator.of(sheetContext).pop(gallery),
          ),
        ],
      ),
    );
  }

  Future<void> _addPhoto() async {
    final origin = await _pickSource(t.feedback.add_photo, PhotoOrigin.camera, PhotoOrigin.gallery);
    if (origin == null || !mounted) return;
    final picked = await ref.read(photoSourceProvider).pick(origin);
    if (picked == null || !mounted) return;
    try {
      final decoded = await decodePhoto(picked.bytes);
      final bytes = await ref.read(feedbackPhotoEncoderProvider)(decoded);
      if (mounted) setState(() => _photos.add(bytes));
    } on Object {
      if (mounted) SbToast.show(context, message: t.feedback.photo_error);
    }
  }

  Future<void> _addVideo() async {
    final origin = await _pickSource(t.feedback.add_video, VideoOrigin.camera, VideoOrigin.gallery);
    if (origin == null || !mounted) return;
    final picked = await ref.read(captureVideoSourceProvider).pick(origin);
    if (picked == null || !mounted) return;
    final pipeline = ref.read(captureVideoPipelineProvider);
    try {
      final probe = await pipeline.probe(picked.path);
      var start = 0;
      if (probe.durationMs > mediaSpec.videoMaxDurationMs + MediaSpec.durationToleranceMs) {
        if (!mounted) return;
        final chosen = await context.push<int>(
          '/video-trim',
          extra: VideoTrimArgs(path: picked.path, durationMs: probe.durationMs),
        );
        if (chosen == null) return;
        start = chosen;
      }
      setState(() => _videoProgress = 0);
      final dir = await feedbackMediaDirectory(ref.read(feedbackDirectoryProvider), _id);
      final prepared = await pipeline.prepare(
        source: picked.path,
        outputPath: '${dir.path}/video.mp4',
        startMs: start,
        probe: probe,
        onProgress: (v) {
          if (mounted) setState(() => _videoProgress = v.clamp(0.0, 1.0));
        },
      );
      if (mounted) setState(() => _video = prepared.video.path);
    } on VideoException catch (e) {
      if (mounted && e.code != VideoErrorCode.cancelled) {
        SbToast.show(context, message: videoErrorMessage(e.code.name));
      }
    } on Object {
      if (mounted) SbToast.show(context, message: videoErrorMessage('encoderFailed'));
    } finally {
      if (mounted) setState(() => _videoProgress = null);
    }
  }

  Future<List<FeedbackMediaFile>> _writeMedia() async {
    final dir = await feedbackMediaDirectory(ref.read(feedbackDirectoryProvider), _id);
    final out = <FeedbackMediaFile>[];
    final shot = _screenshot;
    if (shot != null) {
      final file = File('${dir.path}/screenshot.jpg');
      await file.writeAsBytes(shot);
      out.add(FeedbackMediaFile(path: file.path, screenshot: true));
    }
    for (var i = 0; i < _photos.length; i++) {
      final file = File('${dir.path}/photo_${i + 1}.jpg');
      await file.writeAsBytes(_photos[i]);
      out.add(FeedbackMediaFile(path: file.path));
    }
    final video = _video;
    if (video != null) out.add(FeedbackMediaFile(path: video, video: true));
    return out;
  }

  String _rejection(ApiException e) {
    final f = t.feedback;
    return switch (e.status) {
      413 => f.too_large,
      422 => e.code == 'validation' ? f.invalid : videoOrMediaMessage(e.code),
      _ => t.common.error_generic,
    };
  }

  String videoOrMediaMessage(String? code) =>
      code != null && code.startsWith('video_') ? videoErrorMessage(code) : t.feedback.invalid;

  Future<void> _send() async {
    if (_busy) return;
    final description = _description.text.trim();
    if (description.isEmpty) {
      setState(() => _error = t.feedback.description_required);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final steps = _steps.text.trim();
    final report = FeedbackReport(
      id: _id,
      category: _category,
      description: description,
      steps: steps.isEmpty ? null : steps,
      context: _context ?? const {},
      logs: _logs ? _logText : null,
      media: await _writeMedia(),
    );
    final outcome = await _queue.submit(report);
    if (!mounted) return;
    setState(() {
      _busy = false;
      switch (outcome) {
        case FeedbackRejected(:final error):
          _error = error.code == 'rate_limited' ? t.feedback.rate_limited : _rejection(error);
        case FeedbackSent() || FeedbackQueued():
          _outcome = outcome;
      }
    });
  }

  int get _attachments => _photos.length + (_video != null ? 1 : 0);

  FeedbackPreview _localPreview() {
    final f = t.feedback;
    final description = sanitizeText(_description.text.trim(), names: _names);
    final steps = sanitizeText(_steps.text.trim(), names: _names);
    final category = switch (_category) {
      FeedbackCategory.bug => f.category_bug,
      FeedbackCategory.idea => f.category_idea,
      FeedbackCategory.question => f.category_question,
    };
    final head = String.fromCharCodes(description.replaceAll('\n', ' ').runes.take(60));
    final ctx = _context ?? const {};
    return FeedbackPreview(
      title: '[app] $category : $head',
      body: [
        '## ${f.preview_description}\n\n$description',
        if (steps.isNotEmpty) '## ${f.preview_steps}\n\n$steps',
        '## ${f.preview_context}\n\n${[for (final e in ctx.entries) '${e.key}: ${e.value}'].join('\n')}',
        if (_logs && _logText.isNotEmpty) '## ${f.preview_logs}\n\n$_logText',
      ].join('\n\n'),
    );
  }

  Future<void> _togglePreview() async {
    if (_preview) {
      setState(() => _preview = false);
      return;
    }
    final generation = ++_previewGeneration;
    setState(() {
      _preview = true;
      _previewData = null;
      _previewOffline = false;
    });
    final steps = _steps.text.trim();
    FeedbackPreview? data;
    if (ref.read(onlineProvider).value ?? true) {
      try {
        data = await fetchFeedbackPreview(
          ref.read(apiClientProvider),
          category: _category,
          description: _description.text.trim(),
          steps: steps.isEmpty ? null : steps,
          context: _context ?? const {},
          logs: _logs ? _logText : null,
          screenshot: _screenshot != null,
          attachments: _attachments,
        );
      } on Object {
        data = null;
      }
    }
    if (!mounted || generation != _previewGeneration) return;
    setState(() {
      _previewOffline = data == null;
      _previewData = data ?? _localPreview();
    });
  }

  Widget _previewPanel(BuildContext context) {
    final f = t.feedback;
    final sb = context.sb;
    final c = sb.colors;
    final data = _previewData;
    return Padding(
      padding: EdgeInsets.all(sb.margin),
      child: data == null
          ? Text(f.preview_loading, style: sb.text.bodySmall.copyWith(color: c.inkMuted))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_previewOffline) ...[
                  QaId(
                    FeedbackKeys.previewOffline,
                    child: Text(
                      f.preview_offline,
                      style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                QaId(
                  FeedbackKeys.previewTitle,
                  child: SelectableText(data.title, style: sb.text.titleSmall),
                ),
                const SizedBox(height: 8),
                QaId(
                  FeedbackKeys.previewBody,
                  child: SelectableText(data.body, style: sb.text.mono),
                ),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = t.feedback;
    final reference = ref.watch(referenceProvider).value;
    final disabled = reference != null && !feedbackEnabled(reference.raw);
    return QaId(
      FeedbackKeys.screen,
      child: SettingsPage(
        title: f.title,
        child: disabled
            ? InlineError(message: f.disabled, qaKey: FeedbackKeys.disabled)
            : _outcome != null
            ? _done(_outcome!)
            : _form(context),
      ),
    );
  }

  Widget _done(FeedbackOutcome outcome) {
    final f = t.feedback;
    final sb = context.sb;
    final sent = outcome is FeedbackSent ? outcome : null;
    final url = sent?.url;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbCard(
          qaKey: sent != null ? FeedbackKeys.done : FeedbackKeys.queued,
          tone: sent != null ? SbTone.success : SbTone.info,
          child: Row(
            children: [
              Icon(
                sent != null ? Icons.check_circle_outline_rounded : Icons.schedule_rounded,
                color: sbToneColors(sb, sent != null ? SbTone.success : SbTone.info).accent,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  sent != null ? f.done(reference: sent.reference) : f.queued,
                  style: sb.text.body,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        QaId(
          FeedbackKeys.publicNotice,
          child: Text(f.public_notice, style: sb.text.bodySmall),
        ),
        if (url != null) ...[
          const SizedBox(height: 12),
          SbButton(
            qaKey: FeedbackKeys.openIssue,
            label: f.open_issue,
            kind: SbButtonKind.tonal,
            expanded: true,
            leading: const Icon(Icons.open_in_new_rounded),
            onPressed: () => ref.read(externalNavigatorProvider).open(Uri.parse(url)),
          ),
        ],
        const SizedBox(height: 12),
        SbButton(
          qaKey: FeedbackKeys.close,
          label: f.close,
          expanded: true,
          onPressed: () => leaveTo(context, '/settings'),
        ),
      ],
    );
  }

  Widget _thumb(Uint8List bytes, String key, String label, VoidCallback onRemove, String removeKey) {
    final sb = context.sb;
    return QaId(
      key,
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(SbRadius.s),
            child: Image.memory(bytes, width: 72, height: 72, fit: BoxFit.cover, semanticLabel: label),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: sb.text.body)),
          SbButton(
            qaKey: removeKey,
            label: t.common.remove,
            kind: SbButtonKind.text,
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }

  Widget _form(BuildContext context) {
    final f = t.feedback;
    final sb = context.sb;
    final c = sb.colors;
    final shot = _screenshot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbGroupHeader(label: f.category),
        const SizedBox(height: 8),
        SbSegmented<FeedbackCategory>(
          qaKey: FeedbackKeys.category,
          groupLabel: f.category,
          value: _category,
          onChanged: (v) => setState(() => _category = v),
          optionQaKey: (choice) => switch (choice.value) {
            FeedbackCategory.bug => FeedbackKeys.categoryBug,
            FeedbackCategory.idea => FeedbackKeys.categoryIdea,
            FeedbackCategory.question => FeedbackKeys.categoryQuestion,
          },
          choices: [
            SbChoice(value: FeedbackCategory.bug, label: f.category_bug),
            SbChoice(value: FeedbackCategory.idea, label: f.category_idea),
            SbChoice(value: FeedbackCategory.question, label: f.category_question),
          ],
        ),
        const SizedBox(height: 16),
        SbTextField(
          qaKey: FeedbackKeys.description,
          controller: _description,
          label: f.description,
          minLines: 4,
          maxLines: 10,
          maxLength: feedbackMaxDescription,
          counter: true,
          keyboardType: TextInputType.multiline,
        ),
        const SizedBox(height: 12),
        SbTextField(
          qaKey: FeedbackKeys.steps,
          controller: _steps,
          label: f.steps,
          minLines: 2,
          maxLines: 6,
          maxLength: feedbackMaxSteps,
          keyboardType: TextInputType.multiline,
        ),
        const SizedBox(height: 16),
        SettingsGroup(
          title: f.media,
          children: [
            if (shot != null || _screenshotPending)
              Padding(
                padding: EdgeInsets.all(sb.margin),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (shot == null)
                      const Center(child: CircularProgressIndicator())
                    else
                      _thumb(
                        shot,
                        FeedbackKeys.screenshotPreview,
                        f.screenshot,
                        () => setState(() => _screenshot = null),
                        FeedbackKeys.screenshotRemove,
                      ),
                    const SizedBox(height: 8),
                    QaId(
                      FeedbackKeys.screenshot,
                      child: Text(
                        f.screenshot_warning,
                        style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                      ),
                    ),
                  ],
                ),
              ),
            for (var i = 0; i < _photos.length; i++)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 8),
                child: _thumb(
                  _photos[i],
                  FeedbackKeys.photo,
                  f.photo_label(n: i + 1),
                  () => setState(() => _photos.removeAt(i)),
                  FeedbackKeys.photoRemove,
                ),
              ),
            if (_video != null)
              QaId(
                FeedbackKeys.video,
                child: SbListRow(
                  leading: const Icon(Icons.movie_outlined),
                  title: f.video_label,
                  trailing: SbButton(
                    qaKey: FeedbackKeys.videoRemove,
                    label: t.common.remove,
                    kind: SbButtonKind.text,
                    onPressed: () => setState(() => _video = null),
                  ),
                ),
              ),
            if (_videoProgress != null)
              Padding(
                padding: EdgeInsets.all(sb.margin),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(f.video_preparing, style: sb.text.bodySmall),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: _videoProgress),
                  ],
                ),
              ),
            SbListRow(
              qaKey: FeedbackKeys.addPhoto,
              leading: const Icon(Icons.add_photo_alternate_outlined),
              title: f.add_photo,
              subtitle: f.media_limit,
              enabled: _photoCount < feedbackMaxPhotos,
              onTap: _photoCount < feedbackMaxPhotos ? _addPhoto : null,
            ),
            SbListRow(
              qaKey: FeedbackKeys.addVideo,
              leading: const Icon(Icons.video_call_outlined),
              title: f.add_video,
              enabled: _video == null && _videoProgress == null,
              onTap: _video == null && _videoProgress == null ? _addVideo : null,
            ),
            Padding(
              padding: EdgeInsets.all(sb.margin),
              child: QaId(
                FeedbackKeys.mediaNotice,
                child: Text(
                  f.media_notice,
                  style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                ),
              ),
            ),
          ],
        ),
        SettingsGroup(
          children: [
            SbListRow(
              qaKey: FeedbackKeys.logs,
              leading: const Icon(Icons.receipt_long_outlined),
              title: f.logs,
              subtitle: f.logs_hint,
              switchValue: _logs,
              onSwitch: (v) => setState(() => _logs = v),
            ),
            SbListRow(
              qaKey: FeedbackKeys.preview,
              leading: Icon(_preview ? Icons.expand_less_rounded : Icons.expand_more_rounded),
              title: f.preview,
              onTap: _togglePreview,
            ),
            if (_preview) _previewPanel(context),
          ],
        ),
        if (_error != null) ...[
          InlineError(message: _error!, qaKey: FeedbackKeys.error),
          const SizedBox(height: 12),
        ],
        SbCard(
          qaKey: FeedbackKeys.publicNotice,
          tone: SbTone.info,
          child: Text(f.public_notice, style: sb.text.body),
        ),
        const SizedBox(height: 12),
        SbButton(
          qaKey: FeedbackKeys.send,
          label: f.send,
          expanded: true,
          loading: _busy,
          leading: const Icon(Icons.send_rounded),
          onPressed: _videoProgress != null || _screenshotPending ? null : _send,
        ),
      ],
    );
  }
}

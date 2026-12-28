import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/providers.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../map/map_providers.dart' show newMarkerProvider;
import '../onboarding/onboarding_controller.dart';
import '../onboarding/onboarding_keys.dart';
import '../glossary/glossary_data.dart' show breedingGroupLabel, breedingGroupOf;
import '../nests/nest_form_screen.dart' show NestPrefill;
import 'breeding_picker.dart';
import 'capture_controller.dart';
import 'capture_keys.dart';
import 'capture_media_section.dart';
import 'capture_position.dart';
import 'capture_toast.dart';
import 'capture_validation.dart';
import 'widgets.dart';

const _primarySpecies = ['pygargus', 'cyaneus', 'aeruginosus', 'unknown'];
const _moreSpecies = ['macrourus', 'maillardi'];
const _tagOrder = ['undefined', 'no', 'unread', 'read'];

class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({super.key, this.editId, this.repeatLast = false});

  final String? editId;
  final bool repeatLast;

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen> {
  final _scroll = ScrollController();
  final _fieldKeys = <CaptureField?, GlobalKey>{
    for (final field in CaptureField.values) field: GlobalKey(),
    null: GlobalKey(),
  };
  bool _repeatApplied = false;
  bool _resumed = false;
  late final CaptureFormController _notifier;
  late final bool _practice =
      widget.editId == null && ref.read(practiceCaptureProvider);

  CaptureFormController get _controller =>
      ref.read(captureFormProvider(widget.editId).notifier);

  @override
  void initState() {
    super.initState();
    _notifier = _controller;
    _resumed = widget.editId == null && !_practice && _notifier.isDirty;
    Future<void>.microtask(_notifier.resumeLocation);
    if (_practice) {
      final id = ref.read(captureFormProvider(null)).id;
      ref.read(onboardingProvider.notifier).notePracticeDraft(id);
    }
  }

  @override
  void dispose() {
    _notifier.suspendLocation();
    _notifier.releaseIfClean();
    _scroll.dispose();
    super.dispose();
  }

  void _jumpTo(CaptureField? field) {
    final context = _fieldKeys[field]?.currentContext;
    if (context == null) {
      _scroll.animateTo(
        0,
        duration: sbDuration(this.context, 250),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    Scrollable.ensureVisible(
      context,
      duration: sbDuration(this.context, 250),
      curve: Curves.easeOutCubic,
    );
  }

  Future<bool> _confirmDiscard({required bool edit}) => showSbConfirm(
    context: context,
    title: edit
        ? t.capture.draft.discard_edit_title
        : t.capture.draft.discard_title,
    message: edit
        ? t.capture.draft.discard_edit_message
        : t.capture.draft.discard_message,
    confirmLabel: t.capture.draft.discard,
    cancelLabel: t.capture.draft.keep,
    destructive: true,
    confirmQaKey: CaptureKeys.draftDiscardConfirm,
    cancelQaKey: CaptureKeys.draftKeep,
  );

  Future<void> _abandon() async {
    if (!await _confirmDiscard(edit: false) || !mounted) return;
    _controller.discard();
    setState(() => _resumed = false);
  }

  Future<void> _close() async {
    if (widget.editId != null &&
        _controller.isDirty &&
        !await _confirmDiscard(edit: true)) {
      return;
    }
    if (mounted) context.pop();
  }

  Future<void> _pickDateTime() async {
    final provider = captureFormProvider(widget.editId);
    final value = ref.read(provider).observedAt;
    final now = ref.read(clockProvider).now().toLocal();
    final date = await showDatePicker(
      context: context,
      initialDate: value,
      firstDate: DateTime(2000),
      lastDate: now.add(const Duration(days: 366)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(value),
    );
    if (time == null) return;
    _controller.setObservedAt(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
  }

  void _setBreeding(int index) {
    final before = ref.read(captureFormProvider(widget.editId)).sensitive;
    _controller.setBreeding(index);
    if (!before && index >= codes.sensitiveBreedingIndex) {
      announce(context, _nestLikelyHint(index));
    }
  }

  String _nestLikelyHint(int index) => t.capture.nest_likely_hint(
    label: breedingGroupLabel(breedingGroupOf(index)),
  );

  void _createNest(CaptureFormState state) {
    context.push(
      '/nests/new',
      extra: NestPrefill(
        species: state.species,
        lat: state.lat,
        lon: state.lon,
        foundOn: state.observedAt,
      ),
    );
  }

  Future<void> _save() async {
    final router = GoRouter.of(context);
    if (_practice) {
      HapticFeedback.mediumImpact();
      announce(context, t.tutorial.practice.done);
      showFlightLineToast(
        context,
        message: t.tutorial.practice.done,
        qaKey: OnboardingKeys.practiceDone,
      );
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/map');
      }
      return;
    }
    final id = await _controller.save();
    if (id == null || !mounted) return;
    HapticFeedback.mediumImpact();
    announce(context, t.capture.saved);
    if (widget.editId == null) {
      ref.read(newMarkerProvider.notifier).mark(id);
    }
    showFlightLineToast(
      context,
      message: t.capture.saved,
      qaKey: CaptureKeys.saved,
      actionLabel: t.capture.saved_view,
      actionQaKey: CaptureKeys.savedView,
      onAction: () => router.go('/observations/$id'),
    );
    if (widget.editId != null) {
      router.go('/observations/$id');
    } else if (router.canPop()) {
      router.pop();
    } else {
      router.go('/map');
    }
  }

  String _dateLabel(DateTime value) {
    final now = ref.read(clockProvider).now().toLocal();
    final a = DateTime(value.year, value.month, value.day);
    final b = DateTime(now.year, now.month, now.day);
    final diff = b.difference(a).inDays;
    final day = diff == 0
        ? t.capture.today
        : diff == 1
        ? t.capture.yesterday
        : '${value.day == 1 ? t.capture.first_day : value.day} '
              '${t.capture.months_short[value.month - 1]}';
    return '$day ${SbFormat.time(value)}';
  }

  @override
  Widget build(BuildContext context) {
    final provider = captureFormProvider(widget.editId);
    final state = ref.watch(provider);
    final sb = context.sb;
    final c = sb.colors;
    final issues = _controller.issues;
    final missingLocation = !state.hasLocation;
    final String? reason = state.preparingVideo
        ? t.capture.validation.preparing_video
        : issues.isNotEmpty
        ? issues.first.message
        : missingLocation && !state.loading
        ? t.capture.validation.no_location
        : null;
    final canSave = !state.loading && !state.saving && reason == null;

    if (widget.repeatLast &&
        !_repeatApplied &&
        !_resumed &&
        state.canRepeatLast) {
      _repeatApplied = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.applyLastChoices(asStart: true);
      });
    }

    final dateIssue = issues.any((i) => i.field == CaptureField.datetime);
    final guardEdit = widget.editId != null && _controller.isDirty;

    return PopScope(
      canPop: !guardEdit,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: c.background,
        appBar: SbAppBar.preferred(
          context,
          SbAppBar(
            title: _practice
                ? t.tutorial.practice.title
                : state.isEdit
                ? t.capture.title_edit
                : t.capture.title,
            leading: SbLeading.close,
            leadingLabel: t.capture.close,
            leadingQaKey: CaptureKeys.close,
            onLeading: _close,
            actions: [
              _DateChip(
                label: _dateLabel(state.observedAt),
                error: dateIssue ? t.capture.validation.future : null,
                onTap: _pickDateTime,
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
        body: sbQa(
          CaptureKeys.screen,
          Column(
            children: [
              Expanded(
                child: state.loading
                    ? Padding(
                        padding: EdgeInsets.all(sb.margin),
                        child: const SbSkeleton(kind: SbSkeletonKind.card),
                      )
                    : SingleChildScrollView(
                        controller: _scroll,
                        padding: const EdgeInsets.only(top: 8, bottom: 24),
                        child: _form(context, state, issues),
                      ),
              ),
              SbStickyActionBar(
                reason: reason,
                reasonQaKey: CaptureKeys.validationError,
                onReasonTap: reason == null
                    ? null
                    : issues.isNotEmpty &&
                          issues.first.field == CaptureField.datetime
                    ? _pickDateTime
                    : () => _jumpTo(issues.isEmpty ? null : issues.first.field),
                primary: SbButton(
                  label: t.capture.save,
                  expanded: true,
                  leading: const Icon(Icons.check_rounded),
                  qaKey: CaptureKeys.save,
                  loading: state.saving,
                  onPressed: canSave ? _save : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _form(
    BuildContext context,
    CaptureFormState state,
    List<CaptureIssue> issues,
  ) {
    final sb = context.sb;
    final c = sb.colors;
    String? issueFor(CaptureField field) {
      for (final issue in issues) {
        if (issue.field == field) return issue.message;
      }
      return null;
    }

    final repeatLabel = state.canRepeatLast
        ? t.capture.repeat_last(
            species: _speciesShort(state.lastSpecies!),
            sex: sexLabel(state.lastSex ?? 'unknown'),
            index: state.lastBreeding ?? 1,
          )
        : null;
    const gap = SizedBox(height: 12);

    Widget padded(List<Widget> children) => Padding(
      padding: EdgeInsets.symmetric(horizontal: sb.margin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        padded([
          if (_resumed) ...[
            SbNotice(
              message: t.capture.draft.resumed,
              icon: Icons.edit_note_rounded,
              qaKey: CaptureKeys.draftNotice,
              action: SbNoticeAction(
                label: t.capture.draft.discard,
                qaKey: CaptureKeys.draftDiscard,
                onTap: _abandon,
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_practice) ...[
            SbNotice(
              message: t.tutorial.practice.banner,
              kind: SbNoticeKind.success,
              icon: Icons.school_outlined,
              qaKey: OnboardingKeys.practiceBanner,
            ),
            const SizedBox(height: 12),
          ],
          if (repeatLabel != null) ...[
            RepeatLastButton(
              qaKey: CaptureKeys.repeatLast,
              label: repeatLabel,
              semanticLabel: t.capture.repeat_last_semantic(
                species: speciesLabel(state.lastSpecies!),
                sex: sexLabel(state.lastSex ?? 'unknown'),
                index: state.lastBreeding ?? 1,
              ),
              onTap: _controller.applyLastChoices,
            ),
            const SizedBox(height: 8),
          ],
          KeyedSubtree(
            key: _fieldKeys[null],
            child: CapturePosition(editId: widget.editId),
          ),
          gap,
          SbGroupHeader(
            label: t.capture.species,
            value: headerValue(
              state,
              CaptureFormState.choiceSpecies,
              speciesLabel(state.species),
            ),
            qaKey: CaptureKeys.species,
          ),
          const SizedBox(height: 6),
          SbChoiceTiles<String>(
            groupLabel: t.capture.species,
            qaKey: CaptureKeys.species,
            moreQaKey: CaptureKeys.speciesMore,
            moreLabel: t.capture.species_more,
            value: state.species,
            isDefault: !state.isChosen(CaptureFormState.choiceSpecies),
            defaultLabel: t.capture.default_value,
            onChanged: _controller.setSpecies,
            choices: [
              for (final code in _primarySpecies) _speciesChoice(context, code),
            ],
            moreChoices: [
              for (final code in _moreSpecies) _speciesChoice(context, code),
            ],
          ),
          gap,
          SbGroupHeader(
            label: t.capture.sex,
            value: headerValue(
              state,
              CaptureFormState.choiceSex,
              sexLabel(state.sex),
            ),
            qaKey: CaptureKeys.sex,
          ),
          const SizedBox(height: 6),
          SbSegmented<String>(
            groupLabel: t.capture.sex,
            qaKey: CaptureKeys.sex,
            value: state.sex,
            isDefault: !state.isChosen(CaptureFormState.choiceSex),
            defaultLabel: t.capture.default_value,
            perRow: 2,
            onChanged: _controller.setSex,
            choices: [
              for (final code in codes.sexes)
                SbChoice<String>(
                  value: code,
                  code: code,
                  label: sexLabel(code),
                  short: switch (code) {
                    'female_type' => t.capture.sex_short.female_type,
                    'unknown' => t.capture.sex_short.unknown,
                    _ => null,
                  },
                  semanticLabel: sexLabel(code),
                  icon: sbSexIcon(code),
                ),
            ],
          ),
          gap,
          SbGroupHeader(
            label: t.capture.behaviour,
            value: state.isChosen(CaptureFormState.choiceBreeding)
                ? null
                : t.capture.default_value,
          ),
          const SizedBox(height: 6),
          BreedingPicker(
            qaKey: CaptureKeys.behaviour,
            value: state.breedingIndex,
            isDefault: !state.isChosen(CaptureFormState.choiceBreeding),
            onChanged: _setBreeding,
          ),
          if (!_practice && !state.sensitive) ...[
            const SizedBox(height: 8),
            Text(
              t.capture.create_nest_hint,
              style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SbButton(
                label: t.capture.create_nest,
                kind: SbButtonKind.text,
                leading: const Icon(Icons.egg_alt_outlined),
                qaKey: CaptureKeys.createNest,
                onPressed: () => _createNest(state),
              ),
            ),
          ],
          _Reveal(
            child: state.sensitive
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SbNotice(
                      message: _nestLikelyHint(state.breedingIndex),
                      kind: SbNoticeKind.info,
                      icon: Icons.egg_alt_outlined,
                      qaKey: CaptureKeys.nestLikelyHint,
                      action: _practice
                          ? null
                          : SbNoticeAction(
                              label: t.capture.nest_likely_action,
                              qaKey: CaptureKeys.nestLikelyAction,
                              onTap: () => _createNest(state),
                            ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: 24),
          Semantics(
            header: true,
            child: Text(t.capture.details, style: sb.text.title),
          ),
          gap,
          KeyedSubtree(
            key: _fieldKeys[CaptureField.count],
            child: Column(
              children: [
                Text(
                  t.capture.count,
                  style: sb.text.label.copyWith(color: c.inkMuted),
                ),
                const SizedBox(height: 6),
                SbStepper(
                  qaKey: CaptureKeys.count,
                  value: int.tryParse(state.countText.trim()) ?? 1,
                  min: 1,
                  max: 999,
                  label: t.capture.count,
                  incrementLabel: t.capture.count_inc,
                  decrementLabel: t.capture.count_dec,
                  errorText: issueFor(CaptureField.count),
                  onChanged: (v) => _controller.setCountText('$v'),
                ),
              ],
            ),
          ),
          gap,
          SbGroupHeader(
            label: t.capture.tag_status,
            value: headerValue(
              state,
              CaptureFormState.choiceTag,
              tagStatusLabel(state.tagStatus),
            ),
            qaKey: CaptureKeys.tagStatus,
          ),
          const SizedBox(height: 6),
          SbSegmented<String>(
            groupLabel: t.capture.tag_status,
            qaKey: CaptureKeys.tagStatus,
            value: state.tagStatus,
            isDefault: !state.isChosen(CaptureFormState.choiceTag),
            defaultLabel: t.capture.default_value,
            perRow: 2,
            onChanged: _controller.setTagStatus,
            choices: [
              for (final code in _tagOrder)
                SbChoice<String>(
                  value: code,
                  code: code,
                  label: tagStatusLabel(code),
                  short: switch (code) {
                    'undefined' => t.capture.tag_status_short.undefined,
                    'no' => t.capture.tag_status_short.no,
                    'unread' => t.capture.tag_status_short.unread,
                    _ => t.capture.tag_status_short.read,
                  },
                  semanticLabel: tagStatusLabel(code),
                ),
            ],
          ),
          _Reveal(
            child: state.tagStatus == 'read'
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      children: [
                        KeyedSubtree(
                          key: _fieldKeys[CaptureField.wingTag],
                          child: UpperCaseTextField(
                            key: ValueKey('wing.${state.id}'),
                            qaKey: CaptureKeys.wingTagCode,
                            label: t.capture.wing_tag_code,
                            value: state.wingTagCode,
                            errorText: issueFor(CaptureField.wingTag),
                            onChanged: _controller.setWingTag,
                          ),
                        ),
                        const SizedBox(height: 12),
                        KeyedSubtree(
                          key: _fieldKeys[CaptureField.ring],
                          child: UpperCaseTextField(
                            key: ValueKey('ring.${state.id}'),
                            qaKey: CaptureKeys.ringNumber,
                            label: t.capture.ring_number,
                            value: state.ringNumber,
                            errorText: issueFor(CaptureField.ring),
                            onChanged: _controller.setRing,
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: 8),
        ]),
        SbListRow(
          title: t.capture.melanistic,
          switchValue: state.melanistic,
          onSwitch: _controller.setMelanistic,
          qaKey: CaptureKeys.melanistic,
        ),
        padded([
          const SizedBox(height: 8),
          KeyedSubtree(
            key: _fieldKeys[CaptureField.notes],
            child: SbTextField(
              key: ValueKey('notes.${state.id}'),
              qaKey: CaptureKeys.notes,
              label: t.capture.notes,
              hint: t.capture.notes_hint,
              initialValue: state.notes,
              minLines: 3,
              maxLines: 6,
              maxLength: 2000,
              keyboardType: TextInputType.multiline,
              errorText: issueFor(CaptureField.notes),
              onChanged: _controller.setNotes,
            ),
          ),
          gap,
          Semantics(
            header: true,
            child: Text(
              t.capture.photos,
              style: sb.text.label.copyWith(color: c.inkMuted),
            ),
          ),
          const SizedBox(height: 8),
          CaptureMediaSection(editId: widget.editId),
        ]),
      ],
    );
  }

  String _speciesShort(String code) => t.capture.species_short[code] ?? code;

  String headerValue(CaptureFormState state, String field, String label) =>
      state.isChosen(field) ? label : t.capture.value_default(value: label);

  SbChoice<String> _speciesChoice(BuildContext context, String code) {
    return SbChoice<String>(
      value: code,
      code: code,
      label: _speciesShort(code),
      short: codes.speciesAbbr[code],
      semanticLabel: speciesLabel(code),
      icon: sbSpeciesIcon(code),
      iconColor: context.sb.speciesColor(code),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({required this.label, required this.onTap, this.error});

  final String label;
  final String? error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return sbQa(
      CaptureKeys.datetime,
      SbPressable(
        onTap: onTap,
        radius: 24,
        semanticLabel: error == null
            ? '${t.capture.datetime}, $label'
            : '${t.capture.datetime}, $label, $error',
        excludeChildSemantics: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: sb.target),
          child: Center(
            widthFactor: 1,
            child: Container(
              padding: const EdgeInsets.only(left: 12, right: 4),
              height: 40,
              decoration: BoxDecoration(
                color: c.surfaceSunken,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: error == null ? c.lineStrong : c.danger,
                  width: sb.borderWidth,
                ),
              ),
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: sb.text.label.copyWith(
                        color: error == null ? null : c.danger,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      color: error == null ? c.inkMuted : c.danger,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Reveal extends StatelessWidget {
  const _Reveal({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = sbDuration(context, 200);
    // AnimatedSize with a zero duration re-dirties itself during layout and asserts.
    if (duration == Duration.zero) return child;
    return AnimatedSize(
      duration: duration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: child,
    );
  }
}

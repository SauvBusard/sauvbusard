import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/db/app_prefs.dart';
import 'package:sauvbusard/core/db/daos.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/capture/capture_controller.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../support/test_app.dart';

Future<CaptureFormState> _ready(
  ProviderContainer container, {
  String? editId,
}) async {
  final provider = captureFormProvider(editId);
  container.listen(provider, (_, _) {});
  for (var i = 0; i < 50; i++) {
    final s = container.read(provider);
    if (!s.loading && s.gps != GpsStatus.locating) return s;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  throw StateError('form not ready');
}

ProviderContainer _container(AppDatabase db) {
  final container = ProviderContainer(overrides: testOverrides(db));
  addTearDown(container.dispose);
  return container;
}

void main() {
  late AppDatabase db;

  setUpAll(() => LocaleSettings.setLocale(AppLocale.fr));
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  test('first use gives the documented defaults and the GPS position', () async {
    final container = _container(db);
    final s = await _ready(container);

    expect(s.species, 'unknown');
    expect(s.sex, 'unknown');
    expect(s.breedingIndex, 1);
    expect(s.tagStatus, 'undefined');
    expect(s.countText, '1');
    expect(s.melanistic, isFalse);
    expect(s.lat, 48.68);
    expect(s.lon, 5.89);
    expect(s.accuracyM, 8);
    expect(s.source, LocationSource.gps);
    expect(s.observedAt.isAtSameMomentAs(DateTime.parse('2026-06-15T10:00:00+02:00')), isTrue);
    expect(s.observedAt.isUtc, isFalse);
    expect(s.canRepeatLast, isFalse);
  });

  test('the form starts at the local time, not at UTC', () async {
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(db),
        clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 6, 15, 8))),
      ],
    );
    addTearDown(container.dispose);
    final s = await _ready(container);

    expect(s.observedAt.isUtc, isFalse);
    expect(s.observedAt, DateTime.utc(2026, 6, 15, 8).toLocal());
    expect(s.observedAt.hour, DateTime.utc(2026, 6, 15, 8).toLocal().hour);
  });

  test('saving writes the row, the outbox entry and remembers the choices',
      () async {
    final container = _container(db);
    await _ready(container);
    final controller = container.read(captureFormProvider(null).notifier)
      ..setSpecies('cyaneus')
      ..setBreeding(5)
      ..setTagStatus('read')
      ..setWingTag('r12')
      ..setRing('FRP-0001')
      ..incrementCount()
      ..incrementCount();

    final id = await controller.save();

    final row = await db.observationsDao.byId(id!);
    expect(row!.species, 'cyaneus');
    expect(row.count, 3);
    expect(row.wingTagCode, 'R12');
    expect(row.ringNumber, 'FRP-0001');
    expect(row.sensitive, isTrue);
    expect(row.authorId, testUser.id);
    expect(await db.outboxDao.count(), 1);

    final second = _container(db);
    final next = await _ready(second);
    expect(next.species, 'cyaneus');
    expect(next.sex, 'unknown');
    expect(next.breedingIndex, 1);
    expect(next.tagStatus, 'undefined');
    expect(next.canRepeatLast, isTrue);
    expect(next.lastBreeding, 5);
  });

  test('repeat last restores species, sex and index and resets the rest',
      () async {
    final first = _container(db);
    await _ready(first);
    final saved = first.read(captureFormProvider(null).notifier)
      ..setSpecies('pygargus')
      ..setSex('male')
      ..setBreeding(4)
      ..setTagStatus('read')
      ..setWingTag('R1')
      ..incrementCount();
    await saved.save();

    final second = _container(db);
    await _ready(second);
    final controller = second.read(captureFormProvider(null).notifier)
      ..setTagStatus('no')
      ..setCountText('5')
      ..applyLastChoices();
    final s = second.read(captureFormProvider(null));

    expect((s.species, s.sex, s.breedingIndex), ('pygargus', 'male', 4));
    expect((s.tagStatus, s.countText, s.wingTagCode), ('undefined', '1', ''));
    expect(controller.errors, isEmpty);
  });


  test('wing tag and ring are dropped when the tag is not read', () async {
    final container = _container(db);
    await _ready(container);
    final controller = container.read(captureFormProvider(null).notifier)
      ..setTagStatus('read')
      ..setWingTag('X1')
      ..setTagStatus('no');

    final id = await controller.save();

    final row = await db.observationsDao.byId(id!);
    expect(row!.tagStatus, 'no');
    expect(row.wingTagCode, isNull);
    expect(row.ringNumber, isNull);
  });

  test('last choices are not restored when the preference is off', () async {
    await db.kvDao.setPref(prefRememberLast, 'false');
    await db.kvDao.setPref(prefLastSpecies, 'cyaneus');
    final container = _container(db);

    final s = await _ready(container);

    expect(s.species, 'unknown');
    expect(s.canRepeatLast, isFalse);
  });

  test('without GPS the form cannot locate until a map point is chosen',
      () async {
    final container = _container(db);
    (container.read(locationServiceProvider) as FakeLocationService)
        .setPermission(LocationPermissionState.denied);

    final s = await _ready(container);
    expect(s.gps, GpsStatus.unavailable);
    expect(s.hasLocation, isFalse);
    expect(await container.read(captureFormProvider(null).notifier).save(), isNull);

    container
        .read(captureFormProvider(null).notifier)
        .setMapPoint(48.123456, 5.987654);
    final picked = container.read(captureFormProvider(null));
    expect(picked.source, LocationSource.map);
    expect(picked.lat, 48.12346);
    expect(picked.accuracyM, isNull);

    final id = await container.read(captureFormProvider(null).notifier).save();
    final row = await db.observationsDao.byId(id!);
    expect(row!.locationSource, 'map');
    expect(row.gpsAccuracyM, isNull);
  });

  test('invalid values block the save', () async {
    final container = _container(db);
    await _ready(container);
    final controller = container.read(captureFormProvider(null).notifier)
      ..setCountText('0');

    expect(controller.errors, ['Au moins 1']);
    expect(await controller.save(), isNull);
    expect(await db.outboxDao.count(), 0);
  });

  test('editing an existing observation updates it and requeues it', () async {
    final container = _container(db);
    await _ready(container);
    final id = await container.read(captureFormProvider(null).notifier).save();
    await db.outboxDao.remove(OutboxEntity.observation, id!);

    final edit = _container(db);
    await _ready(edit, editId: id);
    final controller = edit.read(captureFormProvider(id).notifier)
      ..setSpecies('aeruginosus')
      ..setCountText('2');
    await controller.save();

    final row = await db.observationsDao.byId(id);
    expect(row!.species, 'aeruginosus');
    expect(row.count, 2);
    expect(row.authorId, testUser.id);
    expect(await db.outboxDao.count(), 1);
  });

  test('the draft is dropped when another account signs in', () async {
    final container = _container(db);
    await _ready(container);
    final controller = container.read(captureFormProvider(null).notifier);
    controller.setNotes('Notes du premier compte');
    expect(
      container.read(captureFormProvider(null)).notes,
      'Notes du premier compte',
    );

    container.read(sessionProvider.notifier).state = const SessionSignedIn(
      Me(
        id: '018f0000-0000-7000-8000-000000000002',
        pseudonym: 'obs_bruno',
        displayName: null,
        role: 'observer',
        locale: 'fr',
        createdAt: null,
        coordinatorSectorIds: [],
        acceptedPrivacyPolicyVersion: '2026-12-01',
        consentRequired: false,
      ),
    );
    final s = await _ready(container);

    expect(s.notes, isEmpty);
  });

  test('the draft is dropped on sign-out', () async {
    final container = _container(db);
    await _ready(container);
    container.read(captureFormProvider(null).notifier).setNotes('Brouillon');

    container.read(sessionProvider.notifier).state = const SessionSignedOut();
    final s = await _ready(container);

    expect(s.notes, isEmpty);
  });

  Future<CaptureFormState> settled(ProviderContainer container) async {
    for (var i = 0; i < 50; i++) {
      final s = container.read(captureFormProvider(null));
      if (!s.loading && s.gps != GpsStatus.locating) return s;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    throw StateError('form not ready');
  }

  test('closing an untouched form starts the next one afresh', () async {
    final container = _container(db);
    final sub = container.listen(captureFormProvider(null), (_, _) {});
    final first = await settled(container);
    container.read(captureFormProvider(null).notifier).releaseIfClean();
    sub.close();
    await container.pump();

    final again = container.listen(captureFormProvider(null), (_, _) {});
    addTearDown(again.close);
    final next = await settled(container);
    expect(next.id, isNot(first.id));
  });

  test('closing a touched form keeps it as a draft', () async {
    final container = _container(db);
    final sub = container.listen(captureFormProvider(null), (_, _) {});
    final first = await settled(container);
    final controller = container.read(captureFormProvider(null).notifier);
    controller.setNotes('Brouillon');
    controller.releaseIfClean();
    sub.close();
    await container.pump();

    final again = container.listen(captureFormProvider(null), (_, _) {});
    addTearDown(again.close);
    final next = await settled(container);
    expect(next.id, first.id);
    expect(next.notes, 'Brouillon');
  });

  test('values filled by the long press are a starting point, not a draft', () async {
    final first = _container(db);
    final saved = await _ready(first);
    first.read(captureFormProvider(null).notifier)
      ..setSpecies('cyaneus')
      ..setSex('female');
    await first.read(captureFormProvider(null).notifier).save();
    expect(saved.id, isNotEmpty);

    final container = _container(db);
    await _ready(container);
    final controller = container.read(captureFormProvider(null).notifier);
    controller.applyLastChoices(asStart: true);
    expect(container.read(captureFormProvider(null)).species, 'cyaneus');
    expect(controller.isDirty, isFalse);

    controller.applyLastChoices();
    controller.setNotes('Vu');
    expect(controller.isDirty, isTrue);
  });
}

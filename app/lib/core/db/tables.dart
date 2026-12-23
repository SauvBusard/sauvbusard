import 'package:drift/drift.dart';

class Observations extends Table {
  TextColumn get id => text()();
  TextColumn get authorId => text().nullable()();
  TextColumn get authorPseudonym => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get observedAt => dateTime()();
  RealColumn get lat => real()();
  RealColumn get lon => real()();
  TextColumn get locationSource => text()();
  RealColumn get gpsAccuracyM => real().nullable()();
  TextColumn get species => text()();
  TextColumn get sex => text()();
  IntColumn get breedingIndex => integer()();
  TextColumn get tagStatus => text()();
  TextColumn get wingTagCode => text().nullable()();
  TextColumn get ringNumber => text().nullable()();
  BoolColumn get melanistic => boolean()();
  IntColumn get count => integer()();
  TextColumn get notes => text()();
  TextColumn get nestId => text().nullable()();
  TextColumn get locationPrecision => text().withDefault(const Constant('exact'))();
  BoolColumn get sensitive => boolean().withDefault(const Constant(false))();
  TextColumn get regionCode => text().nullable()();
  TextColumn get departementCode => text().nullable()();
  TextColumn get sectorId => text().nullable()();
  IntColumn get votesUp => integer().withDefault(const Constant(0))();
  IntColumn get votesDown => integer().withDefault(const Constant(0))();
  RealColumn get score => real().withDefault(const Constant(0))();
  IntColumn get myVote => integer().nullable()();
  TextColumn get syncError => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class PhotosLocal extends Table {
  TextColumn get id => text()();
  TextColumn get observationId => text().nullable()();
  TextColumn get nestId => text().nullable()();
  BlobColumn get data => blob().nullable()();
  BlobColumn get thumb => blob().nullable()();
  IntColumn get width => integer().withDefault(const Constant(0))();
  IntColumn get height => integer().withDefault(const Constant(0))();
  IntColumn get bytes => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get uploadedAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get urlThumb => text().nullable()();
  TextColumn get urlFull => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class VideosLocal extends Table {
  TextColumn get id => text()();
  TextColumn get observationId => text().nullable()();
  TextColumn get nestId => text().nullable()();
  TextColumn get path => text().nullable()();
  IntColumn get bytes => integer().withDefault(const Constant(0))();
  TextColumn get sha256 => text().withDefault(const Constant(''))();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  IntColumn get width => integer().withDefault(const Constant(0))();
  IntColumn get height => integer().withDefault(const Constant(0))();
  BlobColumn get poster => blob().nullable()();
  BlobColumn get posterThumb => blob().nullable()();
  IntColumn get receivedBytes => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get readyAt => dateTime().nullable()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get urlPosterThumb => text().nullable()();
  TextColumn get urlPoster => text().nullable()();
  TextColumn get syncError => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Nests extends Table {
  TextColumn get id => text()();
  TextColumn get authorId => text().nullable()();
  TextColumn get authorPseudonym => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get species => text()();
  IntColumn get seasonYear => integer()();
  TextColumn get sheetType => text()();
  TextColumn get nestType => text()();
  TextColumn get status => text()();
  TextColumn get localCode => text().nullable()();
  RealColumn get lat => real()();
  RealColumn get lon => real()();
  TextColumn get communeInsee => text().nullable()();
  TextColumn get lieuDit => text().nullable()();
  TextColumn get pairFoundOn => text().nullable()();
  TextColumn get nestFoundOn => text().nullable()();
  TextColumn get firstVisitOn => text().nullable()();
  TextColumn get layingEstimatedOn => text().nullable()();
  TextColumn get fledgingOn => text().nullable()();
  TextColumn get harvestOn => text().nullable()();
  TextColumn get harvestPrecision => text().withDefault(const Constant('exact'))();
  TextColumn get broodStageFirstVisit => text().nullable()();
  BoolColumn get droneUsed => boolean().withDefault(const Constant(false))();
  IntColumn get droneFlights => integer().withDefault(const Constant(0))();
  IntColumn get eggsCount => integer().nullable()();
  TextColumn get layingCode => text().nullable()();
  IntColumn get eggsUnhatched => integer().nullable()();
  IntColumn get chicksMax => integer().nullable()();
  IntColumn get chicksDeadInNest => integer().nullable()();
  IntColumn get chicksMissing => integer().nullable()();
  IntColumn get chicksRinged => integer().nullable()();
  IntColumn get fledgedBeforeHarvest => integer().nullable()();
  IntColumn get fledgedAfterHarvest => integer().nullable()();
  IntColumn get fledgedRinged => integer().nullable()();
  IntColumn get deadAfterFledging => integer().nullable()();
  TextColumn get failureCause => text().nullable()();
  TextColumn get habitat => text().nullable()();
  TextColumn get protectionMethod => text().withDefault(const Constant('NON'))();
  BoolColumn get stakes => boolean().withDefault(const Constant(false))();
  TextColumn get protectionInstalledOn => text().nullable()();
  TextColumn get protectionRemovedOn => text().nullable()();
  TextColumn get protectionMoves => text().withDefault(const Constant('[]'))();
  TextColumn get maleIdentity => text().withDefault(const Constant('unknown'))();
  TextColumn get maleTagCode => text().nullable()();
  TextColumn get maleRing => text().nullable()();
  BoolColumn get maleMelanistic => boolean().withDefault(const Constant(false))();
  TextColumn get femaleIdentity => text().withDefault(const Constant('unknown'))();
  TextColumn get femaleTagCode => text().nullable()();
  TextColumn get femaleRing => text().nullable()();
  BoolColumn get femaleMelanistic => boolean().withDefault(const Constant(false))();
  TextColumn get farmerAgreement => text().withDefault(const Constant('pending'))();
  TextColumn get farmerContactedOn => text().nullable()();
  TextColumn get farmerContact => text().nullable()();
  TextColumn get remarks => text().nullable()();
  TextColumn get locationPrecision => text().withDefault(const Constant('exact'))();
  TextColumn get nationalCode => text().nullable()();
  TextColumn get regionCode => text().nullable()();
  TextColumn get departementCode => text().nullable()();
  TextColumn get sectorId => text().nullable()();
  IntColumn get fledgedTotal => integer().nullable()();
  IntColumn get protectionMovesTotalM => integer().withDefault(const Constant(0))();
  TextColumn get statusHistory => text().withDefault(const Constant('[]'))();
  TextColumn get syncError => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class NestVisits extends Table {
  TextColumn get id => text()();
  TextColumn get nestId => text()();
  TextColumn get authorId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get visitedAt => dateTime()();
  IntColumn get eggsSeen => integer().nullable()();
  IntColumn get chicksSeen => integer().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get syncError => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class NestChicks extends Table {
  TextColumn get id => text()();
  TextColumn get nestId => text()();
  TextColumn get authorId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get ringNumber => text().nullable()();
  IntColumn get weightG => integer().nullable()();
  TextColumn get sex => text()();
  IntColumn get wingMm => integer().nullable()();
  TextColumn get ringedOn => text().nullable()();
  IntColumn get ageDays => integer().nullable()();
  TextColumn get birthOn => text().nullable()();
  TextColumn get syncError => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class FieldDays extends Table {
  TextColumn get id => text()();
  TextColumn get authorId => text().nullable()();
  TextColumn get authorPseudonym => text().nullable()();
  TextColumn get day => text()();
  IntColumn get km => integer()();
  IntColumn get durationMin => integer().nullable()();
  TextColumn get mode => text().withDefault(const Constant('car'))();
  TextColumn get sectorId => text().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  BoolColumn get staff => boolean().withDefault(const Constant(false))();
  IntColumn get countedKm => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  TextColumn get updatedBy => text().nullable()();
  TextColumn get syncError => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Outbox extends Table {
  IntColumn get seq => integer().autoIncrement()();
  TextColumn get entity => text()();
  TextColumn get entityId => text()();
  DateTimeColumn get queuedAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {entity, entityId},
      ];
}

class SyncState extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

class PublicObservationsCache extends Table {
  TextColumn get id => text()();
  TextColumn get json => text()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class PublicNestsCache extends Table {
  TextColumn get id => text()();
  TextColumn get json => text()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class StatsCache extends Table {
  TextColumn get key => text()();
  TextColumn get json => text()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {key};
}

class ReferenceCache extends Table {
  TextColumn get key => text()();
  TextColumn get json => text()();
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {key};
}

class Prefs extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

class FeedbackOutbox extends Table {
  TextColumn get id => text()();
  TextColumn get category => text()();
  TextColumn get description => text()();
  TextColumn get steps => text().nullable()();
  TextColumn get context => text()();
  TextColumn get logs => text().nullable()();
  TextColumn get media => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

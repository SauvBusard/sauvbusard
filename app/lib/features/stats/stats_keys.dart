abstract final class StatsKeys {
  static const screen = 'stats.screen';
  static const filterYear = 'stats.filter.year';
  static const filterArea = 'stats.filter.area';
  static const filterSpecies = 'stats.filter.species';
  static const cacheNotice = 'stats.cache_notice';
  static const loadError = 'stats.load_error';
  static const retry = 'stats.retry';
  static const empty = 'stats.empty';
  static const resetFilters = 'stats.reset_filters';
  static const loading = 'stats.loading';
  static const membersOnly = 'stats.members_only';
  static const exportsNotice = 'stats.exports.notice';
  static const exportsTitle = 'stats.exports';
  static const exportObservations = 'stats.export_csv.observations';
  static const exportNests = 'stats.export_csv.nests';
  static const exportNational = 'stats.export_national';
  static const exportsReserved = 'stats.exports.reserved';

  static String tile(String name) => 'stats.tile.$name';
  static String chart(String name) => 'stats.chart.$name';
  static String exportPng(String name) => 'stats.export_png.$name';
  static String data(String name) => 'stats.data.$name';
  static String dataSheet(String name) => 'stats.data_sheet.$name';

  static String smallSample(String chart) => 'stats.chart.$chart.small_sample';
}

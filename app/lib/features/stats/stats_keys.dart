abstract final class StatsKeys {
  static const screen = 'stats.screen';
  static const filterYear = 'stats.filter.year';
  static const filterArea = 'stats.filter.area';
  static const filterSpecies = 'stats.filter.species';
  static const cacheNotice = 'stats.cache_notice';
  static const loadError = 'stats.load_error';
  static const retry = 'stats.retry';
  static const exportsTitle = 'stats.exports';
  static const exportObservations = 'stats.export_csv.observations';
  static const exportNests = 'stats.export_csv.nests';

  static String tile(String name) => 'stats.tile.$name';
  static String chart(String name) => 'stats.chart.$name';
  static String exportPng(String name) => 'stats.export_png.$name';
}

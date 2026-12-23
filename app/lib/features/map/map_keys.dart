abstract final class MapKeys {
  static const view = 'map.view';
  static const myLocation = 'map.my_location';
  static const cluster = 'map.cluster';
  static const count = 'map.count';
  static const refresh = 'map.refresh';
  static const membersOnly = 'map.members_only';
  static const cacheNotice = 'map.cache_notice';
  static const legendToggle = 'map.legend.toggle';
  static const legendPanel = 'map.legend.panel';
  static const legendClose = 'map.legend.close';
  static const legendHandle = 'map.legend.handle';
  static const layerNests = 'map.layer.nests';
  static const layerSectors = 'map.layer.sectors';
  static const layerBlurCells = 'map.layer.blur_cells';
  static const periodAll = 'map.filter.period.all';
  static const period30d = 'map.filter.period.30d';
  static const periodSeason = 'map.filter.period.season';
  static const dateFrom = 'map.filter.date_from';
  static const dateTo = 'map.filter.date_to';
  static const layers = 'map.layers';
  static const layersSheet = 'map.layers.sheet';
  static const layersQuick = 'map.layers.quick';
  static const layersClose = 'map.layers.close';
  static const popup = 'map.popup';
  static const popupOpen = 'map.popup.open';
  static const popupClose = 'map.popup.close';
  static const filterReset = 'map.filter.reset';
  static const stackSheet = 'map.stack.sheet';

  static const joinScreen = 'join.screen';
  static const joinDistance = 'join.distance';
  static const joinBearing = 'join.bearing';
  static const joinOpenExternal = 'join.open_external';
  static const joinExternalOpened = 'join.external_opened';

  static String marker(String id) => 'map.marker.$id';
  static String layersOption(String id) => 'map.layers.option.$id';
  static String stackItem(String id) => 'map.stack.item.$id';
  static String layerSpecies(String code) => 'map.layer.species.$code';
  static String layerNestStatus(String status) =>
      'map.layer.nest_status.$status';
}

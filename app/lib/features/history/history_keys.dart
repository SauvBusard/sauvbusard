abstract final class HistoryKeys {
  static const open = 'history.open';
  static const screen = 'history.screen';
  static const offline = 'history.offline';
  static const retry = 'history.retry';
  static const forbidden = 'history.forbidden';
  static const error = 'history.error';
  static const empty = 'history.empty';

  static String item(int version) => 'history.item.$version';
}

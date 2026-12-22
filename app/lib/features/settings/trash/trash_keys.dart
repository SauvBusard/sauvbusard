abstract final class TrashKeys {
  static const screen = 'trash.screen';
  static const empty = 'trash.empty';
  static const emptyConfirm = 'trash.empty.confirm';
  static const emptyCancel = 'trash.empty.cancel';
  static const emptyState = 'trash.empty_state';
  static const offline = 'trash.offline';
  static const error = 'trash.error';
  static const errorRetry = 'trash.error.retry';
  static const more = 'trash.more';
  static const purgeConfirm = 'trash.purge.confirm';
  static const purgeCancel = 'trash.purge.cancel';
  static const undo = 'trash.undo';
  static const toast = 'trash.toast';

  static String thumb(String id) => 'trash.item.$id.thumb';
  static String item(String id) => 'trash.item.$id';
  static String daysLeft(String id) => 'trash.item.$id.days_left';
  static String restore(String id) => 'trash.item.$id.restore';
  static String menu(String id) => 'trash.item.$id.menu';
  static String purge(String id) => 'trash.item.$id.purge';
}

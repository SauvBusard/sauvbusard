abstract final class ObservationsKeys {
  static const mineList = 'mine.list';
  static const mineEmpty = 'mine.empty';
  static const detailScreen = 'obs_detail.screen';
  static const detailEdit = 'obs_detail.edit';

  static String mineItem(String id) => 'mine.item.$id';
  static String mineItemSync(String id) => 'mine.item.$id.sync';
}

abstract final class ObservationsKeys {
  static const mineList = 'mine.list';
  static const mineEmpty = 'mine.empty';
  static const detailScreen = 'obs_detail.screen';
  static const detailEdit = 'obs_detail.edit';
  static const detailDelete = 'obs_detail.delete';
  static const detailDeleteConfirm = 'obs_detail.delete.confirm';
  static const detailDeleteCancel = 'obs_detail.delete.cancel';
  static const detailPrecision = 'obs_detail.precision';
  static const detailLocationSource = 'obs_detail.location_source';
  static const detailAuthor = 'obs_detail.author';
  static const detailNotes = 'obs_detail.notes';
  static const detailJoin = 'obs_detail.join';
  static const detailVoteUp = 'obs_detail.vote_up';
  static const detailVoteDown = 'obs_detail.vote_down';
  static const detailScore = 'obs_detail.score';
  static const detailDuplicateHint = 'obs_detail.duplicate_hint';
  static const detailSyncError = 'obs_detail.sync_error';
  static const voteNotCountedHint = 'vote.not_counted_hint';

  static String mineItem(String id) => 'mine.item.$id';
  static String mineItemSync(String id) => 'mine.item.$id.sync';
  static String detailPhoto(int i) => 'obs_detail.photo.$i';
}

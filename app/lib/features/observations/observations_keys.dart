abstract final class ObservationsKeys {
  static const mineList = 'mine.list';
  static const mineEmpty = 'mine.empty';
  static const mineEmptyAction = 'mine.empty.action';
  static const mineError = 'mine.error';
  static const detailScreen = 'obs_detail.screen';
  static const detailEdit = 'obs_detail.edit';
  static const detailDelete = 'obs_detail.delete';
  static const detailDeleteConfirm = 'obs_detail.delete.confirm';
  static const detailDeleteCancel = 'obs_detail.delete.cancel';
  static const detailPrecision = 'obs_detail.precision';
  static const detailLocationSource = 'obs_detail.location_source';
  static const detailAuthor = 'obs_detail.author';
  static const detailAuthorHidden = 'obs_detail.author_hidden';
  static const detailNotes = 'obs_detail.notes';
  static const detailJoin = 'obs_detail.join';
  static const detailVoteUp = 'obs_detail.vote_up';
  static const detailVoteDown = 'obs_detail.vote_down';
  static const detailScore = 'obs_detail.score';
  static const detailDuplicateHint = 'obs_detail.duplicate_hint';
  static const detailSyncError = 'obs_detail.sync_error';
  static const detailMore = 'obs_detail.more';
  static const detailReport = 'obs_detail.report';
  static const detailBlock = 'obs_detail.block';
  static const detailMenuDelete = 'obs_detail.menu.delete';
  static const detailPhotos = 'obs_detail.photos';
  static const detailError = 'obs_detail.error';
  static const voteNotCountedHint = 'vote.not_counted_hint';
  static const photoUnderReview = 'photo.under_review';
  static const photoViewerScreen = 'photo_viewer.screen';
  static const photoViewerClose = 'photo_viewer.close';
  static const photoViewerMore = 'photo_viewer.more';
  static const photoViewerReport = 'photo_viewer.report';
  static const videoPlayerScreen = 'video_player.screen';
  static const videoPlayerClose = 'video_player.close';
  static const videoPlayerMore = 'video_player.more';
  static const videoPlayerReport = 'video_player.report';
  static const videoPlayerToggle = 'video_player.toggle';
  static const videoPlayerSeek = 'video_player.seek';
  static const videoPlayerTime = 'video_player.time';
  static const videoPlayerError = 'video_player.error';

  static String mineItem(String id) => 'mine.item.$id';
  static String mineItemSync(String id) => 'mine.item.$id.sync';
  static String mineItemDismiss(String id) => 'mine.item.$id.dismiss';
  static String mineFilter(String code) => 'mine.filter.$code';
  static String detailPhoto(int i) => 'obs_detail.photo.$i';
  static String detailVideo(int i) => 'obs_detail.video.$i';
  static String detailVideoPlay(int i) => 'obs_detail.video.$i.play';
  static const detailSyncErrorEdit = 'obs_detail.sync_error.edit';
  static String detailPhotoWaiting(int i) => 'obs_detail.photo.$i.waiting';
  static String detailVideoSync(int i) => 'obs_detail.video.$i.sync';
  static String detailVideoDelete(int i) => 'obs_detail.video.$i.delete';
  static String detailVideoDeleteConfirm(int i) =>
      'obs_detail.video.$i.delete.confirm';
  static String detailVideoDeleteCancel(int i) =>
      'obs_detail.video.$i.delete.cancel';
}

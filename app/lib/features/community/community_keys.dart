abstract final class CommunityKeys {
  static const profileScreen = 'profile.screen';
  static const profileReputation = 'profile.reputation';
  static const profileLevel = 'profile.level';
  static const profileEndorse = 'profile.endorse';
  static const profileEndorseCount = 'profile.endorse_count';
  static const profileMemberSince = 'profile.member_since';
  static const profileObservations = 'profile.observations';
  static const profileNests = 'profile.nests';
  static const profileError = 'profile.error';
  static const profileMore = 'profile.more';
  static const profileReport = 'profile.report';
  static const profileBlock = 'profile.block';
  static const profileBlocked = 'profile.blocked';
  static const profileUnblock = 'profile.unblock';
  static const profileVotes = 'profile.votes';
  static const blockConfirm = 'block.confirm';
  static const blockCancel = 'block.cancel';
  static const blockToast = 'block.toast';
  static const reportSheet = 'report.sheet';
  static const reportComment = 'report.comment';
  static const reportCommentError = 'report.comment.error';
  static const reportCommentCounter = 'report.comment.counter';
  static const reportSubmit = 'report.submit';
  static const reportDone = 'report.done';
  static const reportBlockToo = 'report.block_too';
  static const reportClose = 'report.close';

  static String reportReason(String code) => 'report.reason.$code';
}

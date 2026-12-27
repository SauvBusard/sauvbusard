abstract final class AdminKeys {
  static const homeScreen = 'admin.screen';
  static const homeValidations = 'admin.validations';
  static const homeValidationsCount = 'admin.validations.count';
  static const homeUsers = 'admin.users';
  static const homeReports = 'admin.reports';
  static const homeReportsCount = 'admin.reports.count';
  static const homeStats = 'admin.stats';

  static const gate = 'admin.gate';
  static const gateAction = 'admin.gate.action';
  static const offline = 'admin.offline';
  static const error = 'admin.error';
  static const errorRetry = 'admin.error.retry';

  static const validationsScreen = 'admin.validations.screen';
  static const validationsEmpty = 'admin.validations.empty';
  static const validationsCount = 'admin.validations.total';
  static const validationsMore = 'admin.validations.more';

  static const reportsScreen = 'admin.reports.screen';
  static const reportsFilter = 'admin.reports.filter.status';
  static const reportsEmpty = 'admin.reports.empty';
  static const reportsMore = 'admin.reports.more';
  static const reportsToast = 'admin.reports.toast';
  static const reportDetail = 'admin.reports.detail';
  static const reportPreview = 'admin.reports.preview';
  static const reportReason = 'admin.reports.reason';
  static const reportNote = 'admin.reports.note';
  static const reportError = 'admin.reports.error';
  static const reportConfirm = 'admin.reports.confirm';
  static const reportCancel = 'admin.reports.cancel';

  static const usersScreen = 'admin.users.screen';
  static const usersSearch = 'admin.users.search';
  static const usersFilter = 'admin.users.filter';
  static const usersEmpty = 'admin.users.empty';
  static const usersMore = 'admin.users.more';

  static const userScreen = 'admin.user.screen';
  static const userStatus = 'admin.user.status';
  static const userRole = 'admin.user.role';
  static const userNote = 'admin.user.note';
  static const userIdentity = 'admin.user.identity';
  static const userFirstName = 'admin.user.first_name';
  static const userLastName = 'admin.user.last_name';
  static const userEmail = 'admin.user.email';
  static const userResubmitted = 'admin.user.resubmitted';
  static const userCard = 'admin.user.card';
  static const userCardView = 'admin.user.card.view';
  static const userCardVerify = 'admin.user.card.verify';
  static const userApprove = 'admin.user.approve';
  static const userApproveBlocked = 'admin.user.approve.blocked';
  static const userApproveGrade = 'admin.user.approve.grade';
  static const userReject = 'admin.user.reject';
  static const userSuspend = 'admin.user.suspend';
  static const userReactivate = 'admin.user.reactivate';
  static const userError = 'admin.user.error';
  static const userToast = 'admin.user.toast';

  static const reasonField = 'admin.reason.field';
  static const reasonConfirm = 'admin.reason.confirm';
  static const reasonCancel = 'admin.reason.cancel';

  static const roleSection = 'admin.role';
  static const roleSave = 'admin.role.save';
  static const roleError = 'admin.role.error';

  static const cardScreen = 'admin.card.screen';
  static const cardImage = 'admin.card.image';
  static const cardError = 'admin.card.error';

  static String validationRow(String id) => 'admin.validations.row.$id';
  static String reportGroup(String type, String id) => 'admin.reports.group.$type.$id';
  static String reportAge(String type, String id) => '${reportGroup(type, id)}.age';
  static String reportReporters(String type, String id) => '${reportGroup(type, id)}.reporters';
  static String reportUnderReview(String type, String id) =>
      '${reportGroup(type, id)}.under_review';
  static String reportState(String type, String id) => '${reportGroup(type, id)}.state';
  static String reportResolution(String type, String id) => '${reportGroup(type, id)}.resolution';
  static String reportDismiss(String type, String id) => 'admin.reports.dismiss.$type.$id';
  static String reportTrash(String type, String id) => 'admin.reports.trash.$type.$id';
  static String reportSuspend(String type, String id) => 'admin.reports.suspend.$type.$id';
  static String reportTrashSuspend(String type, String id) =>
      'admin.reports.trash_suspend.$type.$id';
  static String userRow(String id) => 'admin.users.row.$id';
  static String roleOption(String code) => 'admin.role.option.$code';
  static String approveGradeOption(String code) => 'admin.user.approve.grade.$code';
  static String roleSector(String id) => 'admin.role.sector.$id';
}

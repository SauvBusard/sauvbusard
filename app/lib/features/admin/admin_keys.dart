abstract final class AdminKeys {
  static const homeScreen = 'admin.screen';
  static const homeValidations = 'admin.validations';
  static const homeValidationsCount = 'admin.validations.count';
  static const homeUsers = 'admin.users';
  static const homeReports = 'admin.reports';
  static const homeReportsCount = 'admin.reports.count';

  static const gate = 'admin.gate';
  static const gateAction = 'admin.gate.action';
  static const offline = 'admin.offline';
  static const error = 'admin.error';
  static const errorRetry = 'admin.error.retry';

  static const validationsScreen = 'admin.validations.screen';
  static const validationsEmpty = 'admin.validations.empty';
  static const validationsCount = 'admin.validations.total';
  static const validationsMore = 'admin.validations.more';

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
  static String userRow(String id) => 'admin.users.row.$id';
  static String roleOption(String code) => 'admin.role.option.$code';
  static String approveGradeOption(String code) => 'admin.user.approve.grade.$code';
  static String roleSector(String id) => 'admin.role.sector.$id';
}

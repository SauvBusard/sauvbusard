abstract final class NotificationsKeys {
  static const section = 'settings.notifications';
  static const kindRegistrations = 'settings.notifications.kind.registrations';
  static const kindMessages = 'settings.notifications.kind.messages';
  static const kindsError = 'settings.notifications.kinds.error';
  static const test = 'settings.notifications.test';
  static const testResult = 'settings.notifications.test.result';
  static const received = 'settings.notifications.messages';

  static const invite = 'shell.push_invite';
  static const inviteEnable = 'shell.push_invite.enable';
  static const inviteDismiss = 'shell.push_invite.dismiss';

  static const messagesScreen = 'messages.screen';
  static const messagesEmpty = 'messages.empty';
  static const messageScreen = 'message.screen';
  static const messageTitle = 'message.title';
  static const messageBody = 'message.body';

  static const adminEntry = 'admin.messages';
  static const adminScreen = 'admin.messages.screen';
  static const adminNew = 'admin.messages.new';
  static const adminEmpty = 'admin.messages.empty';
  static const adminMore = 'admin.messages.more';
  static const formTitle = 'admin.messages.form.title';
  static const formBody = 'admin.messages.form.body';
  static const formAudienceAll = 'admin.messages.form.audience.all';
  static const formHint = 'admin.messages.form.hint';
  static const formPreview = 'admin.messages.form.preview';
  static const previewSheet = 'admin.messages.preview.sheet';
  static const previewCounts = 'admin.messages.preview.counts';
  static const previewSend = 'admin.messages.preview.send';
  static const previewCancel = 'admin.messages.preview.cancel';
  static const adminError = 'admin.messages.error';

  static String messageRow(String id) => 'messages.row.$id';
  static String adminRow(String id) => 'admin.messages.row.$id';
  static String adminRowCounts(String id) => 'admin.messages.row.$id.counts';
  static String formAudience(String grade) => 'admin.messages.form.audience.$grade';
}

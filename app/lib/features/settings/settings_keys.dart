abstract final class SettingsKeys {
  static const logout = 'settings.logout';
  static const rememberLast = 'settings.remember_last';
  static const themeSystem = 'settings.theme.system';
  static const themeLight = 'settings.theme.light';
  static const themeDark = 'settings.theme.dark';
  static const sunMode = 'settings.sun_mode';
  static const privacyPolicy = 'settings.privacy_policy';
  static const rules = 'settings.rules';
  static const about = 'settings.about';
  static const exportData = 'settings.export_data';
  static const deleteAccount = 'settings.delete_account';
  static const publicProfile = 'settings.public_profile';
  static const editProfile = 'settings.edit_profile';
  static const editProfilePseudonym = 'settings.edit_profile.pseudonym';
  static const editProfileDisplayName = 'settings.edit_profile.display_name';
  static const editProfileSave = 'settings.edit_profile.save';
  static const editProfileCancel = 'settings.edit_profile.cancel';
  static const editProfileError = 'settings.edit_profile.error';
  static const editProfileScreen = 'settings.edit_profile.screen';
  static const audit = 'settings.audit';
  static const security = 'settings.security';
  static const blockedUsers = 'settings.blocked_users';
  static const myReports = 'settings.my_reports';
  static const trash = 'settings.trash';
  static const aboutScreen = 'about.screen';
  static const aboutLicenses = 'about.licenses';
  static const aboutSupportContact = 'about.support_contact';

  static const deleteScreen = 'delete.screen';
  static const deleteModeAnonymise = 'delete.mode.anonymise';
  static const deleteModeDelete = 'delete.mode.delete';
  static const deletePassword = 'delete.password';
  static const deleteCode = 'delete.code';
  static const deleteImmediate = 'delete.immediate';
  static const deleteConfirm = 'delete.confirm';
  static const deleteConfirmDialog = 'delete.confirm_dialog';
  static const deleteConfirmDialogOk = 'delete.confirm_dialog.confirm';
  static const deleteConfirmDialogCancel = 'delete.confirm_dialog.cancel';
  static const deleteError = 'delete.error';

  static const auditScreen = 'audit.screen';
  static const auditEmpty = 'audit.empty';
  static const auditMore = 'audit.more';
  static const auditError = 'audit.error';

  static String auditItem(int i) => 'audit.item.$i';

  static const securityOffline = 'security.offline';
  static const securityScreen = 'settings.security.screen';
  static const mfaStatus = 'security.mfa.status';
  static const mfaEnable = 'security.mfa.enable';
  static const mfaCancel = 'security.mfa.cancel';
  static const mfaPassword = 'security.mfa.password';
  static const mfaPasswordSubmit = 'security.mfa.password.submit';
  static const mfaQr = 'security.mfa.qr';
  static const mfaSecret = 'security.mfa.secret';
  static const mfaCopy = 'security.mfa.copy';
  static const mfaOpenApp = 'security.mfa.open_app';
  static const mfaCode = 'security.mfa.code';
  static const mfaConfirm = 'security.mfa.confirm';
  static const mfaError = 'security.mfa.error';
  static const mfaDisable = 'security.mfa.disable';
  static const mfaDisablePassword = 'security.mfa.disable.password';
  static const mfaDisableCode = 'security.mfa.disable.code';
  static const mfaDisableConfirm = 'security.mfa.disable.confirm';
  static const mfaDisableError = 'security.mfa.disable.error';
  static const recoveryRemaining = 'security.recovery_codes.remaining';
  static const recoveryRegenerate = 'security.recovery_codes.regenerate';
  static const recoveryPassword = 'security.recovery.password';
  static const recoveryCode = 'security.recovery.code';
  static const recoverySubmit = 'security.recovery.submit';
  static const recoveryError = 'security.recovery.error';
  static const events = 'security.events';
  static const eventsScreen = 'security.events.screen';
  static const eventsEmpty = 'security.events.empty';
  static const eventsError = 'security.events.error';
  static const banner = 'security.banner';
  static const bannerDismiss = 'security.banner.dismiss';

  static String event(int i) => 'security.events.item.$i';

  static const blockedScreen = 'blocked.screen';
  static const blockedEmpty = 'blocked.empty_state';
  static const blockedError = 'blocked.error';
  static const blockedOffline = 'blocked.offline';

  static const reportsScreen = 'reports.screen';
  static const reportsEmpty = 'reports.empty_state';
  static const reportsError = 'reports.error';
  static const reportsOffline = 'reports.offline';
  static const reportsMore = 'reports.more';

  static String reportItem(String id) => 'reports.item.$id';
  static String reportStatus(String id) => 'reports.item.$id.status';
  static String blockedItem(String id) => 'blocked.item.$id';
  static String blockedUnblock(String id) => 'blocked.item.$id.unblock';
}

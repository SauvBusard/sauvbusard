abstract final class SettingsKeys {
  static const logout = 'settings.logout';
  static const rememberLast = 'settings.remember_last';
  static const themeSystem = 'settings.theme.system';
  static const themeLight = 'settings.theme.light';
  static const themeDark = 'settings.theme.dark';
  static const sunMode = 'settings.sun_mode';
  static const privacyPolicy = 'settings.privacy_policy';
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
  static const audit = 'settings.audit';
  static const aboutScreen = 'about.screen';

  static const deleteScreen = 'delete.screen';
  static const deleteModeAnonymise = 'delete.mode.anonymise';
  static const deleteModeDelete = 'delete.mode.delete';
  static const deletePassword = 'delete.password';
  static const deleteConfirm = 'delete.confirm';
  static const deleteError = 'delete.error';

  static const auditScreen = 'audit.screen';
  static const auditEmpty = 'audit.empty';
  static const auditMore = 'audit.more';
  static const auditError = 'audit.error';

  static String auditItem(int i) => 'audit.item.$i';
}

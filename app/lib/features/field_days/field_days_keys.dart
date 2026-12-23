abstract final class FieldDaysKeys {
  static const settingsRow = 'settings.field_days';
  static const settingsHomeCommune = 'settings.home_commune';

  static const communeScreen = 'fieldday.commune.screen';
  static const communeInput = 'fieldday.commune.input';
  static const communeClear = 'fieldday.commune.clear';
  static const communeCurrent = 'fieldday.commune.current';
  static const communeError = 'fieldday.commune.error';

  static String communeOption(String insee) => 'fieldday.commune.option.$insee';

  static const card = 'fieldday.card';
  static const cardOpen = 'fieldday.card.open';
  static const cardDismiss = 'fieldday.card.dismiss';

  static const listScreen = 'fieldday.list.screen';
  static const add = 'fieldday.add';
  static const empty = 'fieldday.empty';
  static const status = 'fieldday.status';

  static String row(String day) => 'fieldday.row.$day';
  static String season(int year) => 'fieldday.season.$year';

  static const formScreen = 'fieldday.form.screen';
  static const formDay = 'fieldday.form.day';
  static const formKm = 'fieldday.form.km';
  static const formDuration = 'fieldday.form.duration';
  static const formPassengerHelp = 'fieldday.form.passenger_help';
  static const formSector = 'fieldday.form.sector';
  static const formNotes = 'fieldday.form.notes';
  static const formEstimate = 'fieldday.form.estimate';
  static const formUseEstimate = 'fieldday.form.use_estimate';
  static const formSave = 'fieldday.form.save';
  static const formDelete = 'fieldday.form.delete';
  static const formError = 'fieldday.form.error';
  static const formDeleteConfirm = 'fieldday.form.delete.confirm';

  static String formMode(String mode) => 'fieldday.form.mode.option.$mode';
}

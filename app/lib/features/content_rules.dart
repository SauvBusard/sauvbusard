import '../core/api/models.dart';

bool editsAnyContent(Me me) => me.isDataManager;

bool canEditAnyContent(Me? me) =>
    me != null && editsAnyContent(me) && me.mfaSession;

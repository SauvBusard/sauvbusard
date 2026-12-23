import '../core/api/models.dart';

bool editsAnyContent(Me me) => me.isAdmin;

bool canEditAnyContent(Me? me) =>
    me != null && editsAnyContent(me) && me.mfaSession;

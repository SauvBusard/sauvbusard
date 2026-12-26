import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';

bool validEmail(String value) {
  final v = value.trim();
  if (v.length < 3 || v.length > 254 || v.contains(RegExp(r'\s'))) return false;
  final at = v.indexOf('@');
  if (at <= 0) return false;
  final domain = v.substring(at + 1);
  return !domain.contains('@') &&
      domain.contains('.') &&
      !domain.startsWith('.') &&
      !domain.endsWith('.') &&
      !domain.contains('..');
}

String? nameError(String value, {required bool submitted, required String required}) {
  final v = value.trim();
  if (v.isEmpty) return submitted ? required : null;
  return v.length > 64 ? t.auth.register.name_max : null;
}

String? emailError(String value, {required bool submitted}) {
  final v = value.trim();
  if (v.isEmpty) return submitted ? t.auth.register.email_invalid : null;
  return validEmail(v) ? null : t.auth.register.email_invalid;
}

class IdentityControllers {
  IdentityControllers({String? firstName, String? lastName, String? email})
    : firstName = TextEditingController(text: firstName ?? ''),
      lastName = TextEditingController(text: lastName ?? ''),
      email = TextEditingController(text: email ?? '');

  final TextEditingController firstName;
  final TextEditingController lastName;
  final TextEditingController email;

  bool get valid =>
      nameError(firstName.text, submitted: true, required: '') == null &&
      nameError(lastName.text, submitted: true, required: '') == null &&
      validEmail(email.text);

  void dispose() {
    firstName.dispose();
    lastName.dispose();
    email.dispose();
  }
}

class IdentityFields extends StatelessWidget {
  const IdentityFields({
    super.key,
    required this.controllers,
    required this.submitted,
    required this.firstNameKey,
    required this.lastNameKey,
    required this.emailKey,
    required this.onChanged,
    this.enabled = true,
  });

  final IdentityControllers controllers;
  final bool submitted;
  final String firstNameKey;
  final String lastNameKey;
  final String emailKey;
  final VoidCallback onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final r = t.auth.register;
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbTextField(
          controller: controllers.firstName,
          label: r.first_name,
          errorText: nameError(
            controllers.firstName.text,
            submitted: submitted,
            required: r.first_name_required,
          ),
          qaKey: firstNameKey,
          enabled: enabled,
          maxLength: 64,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.givenName],
          onChanged: (_) => onChanged(),
        ),
        gap,
        SbTextField(
          controller: controllers.lastName,
          label: r.last_name,
          errorText: nameError(
            controllers.lastName.text,
            submitted: submitted,
            required: r.last_name_required,
          ),
          qaKey: lastNameKey,
          enabled: enabled,
          maxLength: 64,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.familyName],
          onChanged: (_) => onChanged(),
        ),
        gap,
        SbTextField(
          controller: controllers.email,
          label: r.email,
          helper: r.identity_help,
          errorText: emailError(controllers.email.text, submitted: submitted),
          qaKey: emailKey,
          enabled: enabled,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          onChanged: (_) => onChanged(),
        ),
      ],
    );
  }
}

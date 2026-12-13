import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../logic/phone.dart';
import '../services/db.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'demo_screen.dart';

final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String _authError(BuildContext context, Object e) {
  if (e is FirebaseAuthException) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
      case 'invalid-email':
        return context.tr('err_login');
      case 'email-already-in-use':
        return context.tr('err_email_in_use');
      case 'network-request-failed':
        return context.tr('err_network');
      case 'too-many-requests':
        return context.tr('err_too_many');
    }
  }
  return context.tr('err_generic');
}

/// Shared frame for the three auth pages: header, big title, form, footer link.
class _AuthFrame extends StatelessWidget {
  const _AuthFrame({
    required this.title1,
    required this.title2,
    required this.sub,
    required this.form,
    required this.footer,
  });
  final String title1, title2, sub;
  final Widget form, footer;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          TopBar(
            leading: Navigator.of(context).canPop()
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(onPressed: () => Navigator.pop(context), icon: const BackButtonIcon()),
                      const LangButton(),
                    ],
                  )
                : null,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              children: [
                const PhotoBanner('assets/photos/farm.jpg', height: 140),
                const SizedBox(height: 22),
                DisplayTitle(title1, title2, 44),
                gap8,
                Text(sub, style: const TextStyle(color: C.muted)),
                const SizedBox(height: 28),
                form,
              ],
            ),
          ),
          Padding(padding: const EdgeInsets.only(bottom: 16), child: footer),
        ],
      ),
    ),
  );
}

class _FooterLink extends StatelessWidget {
  const _FooterLink(this.text, this.link, this.onTap);
  final String text, link;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Text(text, style: const TextStyle(color: C.muted)),
      TextButton(
        onPressed: onTap,
        child: Text(link, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    ],
  );
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({required this.controller, this.validator, this.helper, this.onSubmitted});
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final String? helper;
  final VoidCallback? onSubmitted;
  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _hide = true;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: _hide,
    autofillHints: const [AutofillHints.password],
    onFieldSubmitted: (_) => widget.onSubmitted?.call(),
    decoration: InputDecoration(
      labelText: context.tr('password'),
      helperText: widget.helper,
      helperMaxLines: 2,
      suffixIcon: IconButton(
        icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
        onPressed: () => setState(() => _hide = !_hide),
      ),
    ),
    validator: widget.validator,
  );
}

// ---------------------------------------------------------------------------

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _pw = TextEditingController();
  bool _busy = false;
  late bool _remember;

  @override
  void initState() {
    super.initState();
    _remember = context.read<AppState>().rememberMe;
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      context.read<AppState>().rememberMe = _remember;
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: _email.text.trim(), password: _pw.text);
    } catch (e) {
      if (mounted) toast(context, _authError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthFrame(
    title1: context.tr('hi'),
    title2: context.tr('welcome_back'),
    sub: context.tr('login_sub'),
    form: Form(
      key: _form,
      child: AutofillGroup(
        child: Column(
          children: [
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(labelText: context.tr('email')),
              validator: (v) => _emailRe.hasMatch(v?.trim() ?? '') ? null : context.tr('err_email'),
            ),
            gap16,
            _PasswordField(
              controller: _pw,
              onSubmitted: _submit,
              validator: (v) => (v ?? '').isEmpty ? context.tr('err_required') : null,
            ),
            gap8,
            Row(
              children: [
                Checkbox(value: _remember, onChanged: (v) => setState(() => _remember = v ?? true)),
                Text(context.tr('remember_me')),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotScreen())),
                  child: Text(context.tr('forgot_password')),
                ),
              ],
            ),
            gap16,
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                    )
                  : Text(context.tr('log_in')),
            ),
            gap12,
            OutlinedButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DemoScreen())),
              icon: const Icon(Icons.play_circle_outline),
              label: Text(context.tr('demo_btn')),
            ),
          ],
        ),
      ),
    ),
    footer: _FooterLink(
      context.tr('no_account'),
      context.tr('sign_up'),
      () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SignupScreen())),
    ),
  );
}

// ---------------------------------------------------------------------------

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});
  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _email = TextEditingController(), _pw = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _email.text.trim(),
        password: _pw.text,
      );
      await cred.user?.updateDisplayName(_name.text.trim());
      await Db.createProfile(_name.text.trim(), _email.text.trim());
      final phone = normalizePhone(_phone.text);
      if (phone != null) {
        // Typing a number here, next to the note that says urgent alerts will be sent to it, turns SMS alerts on.
        await Db.saveSmsSettings(phone: phone, smsAlerts: true, lang: mounted ? context.read<AppState>().locale : 'en');
      }
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) toast(context, _authError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthFrame(
    title1: context.tr('hi'),
    title2: context.tr('welcome'),
    sub: context.tr('create_account'),
    form: Form(
      key: _form,
      child: Column(
        children: [
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            decoration: InputDecoration(labelText: context.tr('full_name')),
            validator: (v) => (v ?? '').trim().isEmpty ? context.tr('err_required') : null,
          ),
          gap16,
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(labelText: context.tr('email')),
            validator: (v) => _emailRe.hasMatch(v?.trim() ?? '') ? null : context.tr('err_email'),
          ),
          gap16,
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            autofillHints: const [AutofillHints.telephoneNumber],
            decoration: InputDecoration(
              labelText: context.tr('phone_optional'),
              helperText: context.tr('signup_phone_note'),
            ),
            validator: (v) => (v ?? '').trim().isEmpty || normalizePhone(v!) != null ? null : context.tr('err_phone'),
          ),
          gap16,
          _PasswordField(
            controller: _pw,
            helper: context.tr('pw_rule'),
            onSubmitted: _submit,
            validator: (v) => strongPassword(v ?? '') ? null : context.tr('pw_rule'),
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  )
                : Text(context.tr('sign_up')),
          ),
        ],
      ),
    ),
    footer: _FooterLink(context.tr('have_account'), context.tr('log_in'), () => Navigator.pop(context)),
  );
}

// ---------------------------------------------------------------------------

class ForgotScreen extends StatefulWidget {
  const ForgotScreen({super.key});
  @override
  State<ForgotScreen> createState() => _ForgotScreenState();
}

class _ForgotScreenState extends State<ForgotScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _busy = false, _sent = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: _email.text.trim());
      setState(() => _sent = true);
    } catch (e) {
      if (mounted) toast(context, _authError(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthFrame(
    title1: context.tr('oh_no'),
    title2: context.tr('i_forgot'),
    sub: context.tr('forgot_sub'),
    form: Form(
      key: _form,
      child: Column(
        children: [
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: context.tr('email')),
            validator: (v) => _emailRe.hasMatch(v?.trim() ?? '') ? null : context.tr('err_email'),
          ),
          const SizedBox(height: 28),
          if (_sent) ...[InfoBanner(context.tr('reset_sent'), icon: Icons.mark_email_read_outlined), gap16],
          FilledButton(onPressed: _busy ? null : _submit, child: Text(context.tr('send_reset'))),
        ],
      ),
    ),
    footer: _FooterLink(
      context.tr('no_account'),
      context.tr('sign_up'),
      () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const SignupScreen())),
    ),
  );
}

/// At least 8 characters, with a letter (Latin or Arabic) and a number.
bool strongPassword(String v) =>
    v.length >= 8 && RegExp(r'\d').hasMatch(v) && RegExp('[A-Za-z\u0600-\u06FF]').hasMatch(v);

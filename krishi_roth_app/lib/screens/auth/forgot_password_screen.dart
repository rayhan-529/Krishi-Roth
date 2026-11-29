import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/language.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';
import 'register_screen.dart' show PasswordChecklist;

/// Forgot password: email -> 6-digit code by email -> new password (logs the user in).
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});
  final String email;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _info;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_email, _code, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _sendCode() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _errors = {};
    });
    try {
      final res = await Api.post('/auth/forgot-password', {'email': _email.text.trim()});
      if (mounted) {
        setState(() {
          _sent = true;
          _info = res.message;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _errors = {'email': e.errors['email'] ?? e.message});
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    FocusScope.of(context).unfocus();
    final lang = context.read<LangController>();
    if (!isStrongPassword(_password.text)) {
      setState(() => _errors = {
            'new_password': lang.tr('পাসওয়ার্ডে কমপক্ষে ৬ অক্ষর, একটি অক্ষর, একটি সংখ্যা ও একটি চিহ্ন (@ # \$ !) দিন।',
                'Use at least 6 characters with a letter, a number and a symbol (@ # \$ !).'),
          });
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _errors = {'confirm': lang.tr('দুটি পাসওয়ার্ড মিলছে না।', 'The passwords do not match.')});
      return;
    }
    setState(() {
      _busy = true;
      _errors = {};
    });
    final auth = context.read<AuthController>();
    try {
      final res = await Api.post('/auth/reset-password', {
        'email': _email.text.trim(),
        'code': _code.text.trim(),
        'new_password': _password.text,
      });
      // The server logs the user in right away with the new password.
      await auth.startSession(res.map);
      if (!mounted) return;
      showToast(context, res.message);
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) setState(() => _errors = e.errors.isEmpty ? {'code': e.message} : e.errors);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('পাসওয়ার্ড ভুলে গেছেন?', 'Forgot password?'))),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text(
            context.tr('অ্যাকাউন্টের ইমেইল দিন। আমরা ৬ অঙ্কের একটি কোড পাঠাব, সেটা দিয়ে নতুন পাসওয়ার্ড দিতে পারবেন।',
                'Enter your account email. We will send a 6-digit code to set a new password.'),
            style: const TextStyle(color: KColors.muted),
          ),
          const SizedBox(height: 16),
          KTextField(
            controller: _email,
            label: context.tr('ইমেইল', 'Email'),
            keyboardType: TextInputType.emailAddress,
            error: _errors['email'],
            autofillHints: const [AutofillHints.email],
          ),
          if (!_sent)
            FilledButton(onPressed: _busy ? null : _sendCode, child: Text(context.tr('কোড পাঠান', 'Send code')))
          else ...[
            if (_info != null) InfoBox(_info!, tone: Tone.green, icon: Icons.mark_email_read_outlined),
            KTextField(controller: _code, label: context.tr('৬ অঙ্কের কোড', '6-digit code'), keyboardType: TextInputType.number, maxLength: 6, error: _errors['code']),
            PasswordField(controller: _password, label: context.tr('নতুন পাসওয়ার্ড', 'New password'), error: _errors['new_password'], onChanged: (_) => setState(() {})),
            PasswordChecklist(password: _password.text),
            const SizedBox(height: 8),
            PasswordField(controller: _confirm, label: context.tr('নতুন পাসওয়ার্ড আবার', 'Confirm new password'), error: _errors['confirm']),
            FilledButton(onPressed: _busy ? null : _reset, child: Text(context.tr('পাসওয়ার্ড বদলান', 'Reset password'))),
            TextButton(onPressed: _busy ? null : _sendCode, child: Text(context.tr('আবার কোড পাঠান', 'Send the code again'))),
          ],
        ]),
      ),
    );
  }
}

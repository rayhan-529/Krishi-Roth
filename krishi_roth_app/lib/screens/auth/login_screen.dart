import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/language.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';
import '../home_shell.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';
import 'two_factor_screen.dart';

/// One login page for every role — farmers, buyers, providers and admins.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final lang = context.read<LangController>();
    setState(() {
      _busy = true;
      _error = null;
      _errors = {};
    });
    try {
      final auth = context.read<AuthController>();
      final user = await auth.login(_identifier.text.trim(), _password.text);
      if (!mounted) return;
      if (user == null) {
        // Two-step verification: a code was sent; the next screen finishes the login.
        final challenge = auth.twoFactor;
        if (challenge != null) await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TwoFactorScreen(challenge: challenge)));
        return;
      }
      showToast(context, lang.tr('স্বাগতম, ${user['name']}!', 'Welcome, ${user['name']}!'));
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _errors = e.errors;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    final lang = context.read<LangController>();
    final auth = context.read<AuthController>();
    setState(() {
      _busy = true;
      _error = null;
      _errors = {};
    });
    try {
      final result = await auth.loginWithGoogle();
      if (!mounted || result == null) return; // closed the Google window
      if (result['signup'] != null) {
        // New person: finish the account with role, phone and district.
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => RegisterScreen(social: asMap(result['signup']))));
        return;
      }
      if (result['two_factor'] == true && auth.twoFactor != null) {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TwoFactorScreen(challenge: auth.twoFactor!)));
        return;
      }
      final user = asMap(result['user']);
      showToast(context, lang.tr('স্বাগতম, ${user['name']}!', 'Welcome, ${user['name']}!'));
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = lang.tr('Google লগইন হয়নি। আবার চেষ্টা করুন।', 'Google sign-in failed. Please try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final features = [
      (Icons.trending_up_rounded, context.tr('প্রতিদিনের বাজারদর', 'Daily market prices')),
      (Icons.shield_outlined, context.tr('নিরাপদ লেনদেন', 'Tracked, safe trades')),
      (Icons.agriculture_rounded, context.tr('শ্রমিক, যন্ত্র ও পরিবহন', 'Labour, machinery & transport')),
    ];
    return Scaffold(
      appBar: AppBar(actions: const [LangButton()]),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: KColors.greenDeep, borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const BrandMark(size: 40),
                const SizedBox(width: 10),
                Text(context.tr('কৃষি রথ', 'Krishi Roth'), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 12),
              Text(context.tr('কৃষকের পাশে, বাংলার কৃষির উন্নয়নে', 'Beside every farmer, growing Bangladesh'),
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              for (final (icon, text) in features)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [Icon(icon, color: KColors.leaf, size: 18), const SizedBox(width: 8), Text(text, style: const TextStyle(color: Colors.white70))]),
                ),
            ]),
          ),
          const SizedBox(height: 24),
          Text(context.tr('লগইন', 'Login'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          if (_error != null) InfoBox(_error!, tone: Tone.red, icon: Icons.error_outline),
          AutofillGroup(
            child: Column(children: [
              KTextField(
                controller: _identifier,
                label: context.tr('মোবাইল নম্বর বা ইমেইল', 'Mobile number or email'),
                hint: '01XXXXXXXXX',
                error: _errors['identifier'],
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.username],
              ),
              PasswordField(controller: _password, label: context.tr('পাসওয়ার্ড', 'Password'), error: _errors['password'], autofillHints: const [AutofillHints.password]),
            ]),
          ),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(context.tr('লগইন', 'Login')),
          ),
          const SizedBox(height: 12),
          Row(children: [
            const Expanded(child: Divider()),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(context.tr('অথবা', 'or'), style: const TextStyle(color: KColors.muted))),
            const Expanded(child: Divider()),
          ]),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _google,
            icon: const Text('G', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF4285F4))),
            label: Text(context.tr('Google দিয়ে চালিয়ে যান', 'Continue with Google')),
          ),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(context.tr('অ্যাকাউন্ট নেই?', "Don't have an account?")),
            TextButton(
              onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const RegisterScreen())),
              child: Text(context.tr('নিবন্ধন করুন', 'Sign up')),
            ),
          ]),
          TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ForgotPasswordScreen(email: _identifier.text.contains('@') ? _identifier.text.trim() : ''))),
            child: Text(context.tr('পাসওয়ার্ড ভুলে গেছেন?', 'Forgot password?')),
          ),
        ]),
      ),
    );
  }
}

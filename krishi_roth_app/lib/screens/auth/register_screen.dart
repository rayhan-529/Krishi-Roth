import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/language.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';
import '../home_shell.dart';
import 'login_screen.dart';
import 'two_factor_screen.dart';

const _roles = [
  ('farmer', Icons.spa_rounded, 'কৃষক', 'Farmer'),
  ('buyer', Icons.shopping_cart_rounded, 'ক্রেতা', 'Buyer'),
  ('labour', Icons.groups_rounded, 'কৃষি শ্রমিক', 'Farm worker'),
  ('harvester_owner', Icons.grass_rounded, 'হারভেস্টার মালিক', 'Harvester owner'),
  ('tractor_owner', Icons.agriculture_rounded, 'ট্রাক্টর মালিক', 'Tractor owner'),
  ('transport_owner', Icons.local_shipping_rounded, 'পরিবহন মালিক', 'Transport owner'),
];

/// Registration for every role except admin. Logs the user in immediately.
/// With [social] (from "Continue with Google": name, email, provider, id_token)
/// the email comes from Google and no password is needed.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.social});
  final Map<String, dynamic>? social;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  String _role = 'farmer';
  String _districtId = '';
  late final _name = TextEditingController(text: (widget.social?['name'] ?? '').toString());
  final _phone = TextEditingController();
  late final _email = TextEditingController(text: (widget.social?['email'] ?? '').toString());
  // Google details (name, email, provider, id_token): from the login screen, or
  // filled in here when the user taps "Sign up with Google".
  late Map<String, dynamic>? _social = widget.social;
  bool get _isSocial => _social != null;
  final _upazila = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _upazila, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  /// "Sign up with Google": an existing account just logs in; otherwise the form
  /// switches to Google mode (name/email filled, no password).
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
      if (!mounted || result == null) return;
      if (result['signup'] != null) {
        final social = asMap(result['signup']);
        setState(() {
          _social = social;
          _name.text = (social['name'] ?? _name.text).toString();
          _email.text = (social['email'] ?? '').toString();
        });
        return;
      }
      if (result['two_factor'] == true && auth.twoFactor != null) {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TwoFactorScreen(challenge: auth.twoFactor!)));
        return;
      }
      // This Google account already has a Krishi Roth account: logged in.
      showToast(context, lang.tr('আগেই অ্যাকাউন্ট আছে, লগইন হয়েছে।', 'You already have an account; you are logged in.'));
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = lang.tr('Google দিয়ে নিবন্ধন হয়নি। আবার চেষ্টা করুন।', 'Google sign-up failed. Please try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final lang = context.read<LangController>();
    setState(() {
      _error = null;
      _errors = {};
    });
    if (!_isSocial && !isStrongPassword(_password.text)) {
      setState(() => _errors = {
            'password': lang.tr('পাসওয়ার্ডে কমপক্ষে ৬ অক্ষর, একটি অক্ষর, একটি সংখ্যা ও একটি চিহ্ন (@ # \$ !) দিন।',
                'Use at least 6 characters with a letter, a number and a symbol (@ # \$ !).'),
          });
      return;
    }
    if (!_isSocial && _password.text != _confirm.text) {
      setState(() => _errors = {'confirm': lang.tr('দুটি পাসওয়ার্ড মিলছে না।', 'The passwords do not match.')});
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<AuthController>().register({
        'role': _role,
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'email': _email.text.trim(),
        if (_isSocial) ...{
          'provider': _social!['provider'],
          'id_token': _social!['id_token'],
        } else
          'password': _password.text,
        'district_id': _districtId,
        'upazila': _upazila.text.trim(),
        'preferred_language': lang.lang,
      });
      if (!mounted) return;
      showToast(context, lang.tr('নিবন্ধন সফল হয়েছে। স্বাগতম!', 'Registration successful. Welcome!'));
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('নিবন্ধন', 'Sign up')), actions: const [LangButton()]),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(context.tr('আপনার ভূমিকা বেছে নিন', 'Choose your role'), style: const TextStyle(color: KColors.muted)),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.05,
            children: [
              for (final (code, icon, bn, en) in _roles)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _role = code),
                  child: Container(
                    decoration: BoxDecoration(
                      color: _role == code ? KColors.greenSoft : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _role == code ? KColors.green : KColors.border, width: _role == code ? 2 : 1),
                    ),
                    padding: const EdgeInsets.all(6),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(icon, color: KColors.green),
                      const SizedBox(height: 6),
                      Text(context.tr(bn, en), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (!_isSocial) ...[
            OutlinedButton.icon(
              onPressed: _busy ? null : _google,
              icon: const Text('G', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF4285F4))),
              label: Text(context.tr('Google দিয়ে নিবন্ধন করুন', 'Sign up with Google')),
            ),
            const SizedBox(height: 8),
            Row(children: [
              const Expanded(child: Divider()),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(context.tr('অথবা ফর্ম পূরণ করুন', 'or fill in the form'), style: const TextStyle(color: KColors.muted))),
              const Expanded(child: Divider()),
            ]),
            const SizedBox(height: 8),
          ],
          if (_error != null) InfoBox(_error!, tone: Tone.red, icon: Icons.error_outline),
          KTextField(controller: _name, label: context.tr('পুরো নাম', 'Full name'), maxLength: 100, error: _errors['name']),
          KTextField(controller: _phone, label: context.tr('মোবাইল নম্বর', 'Mobile number'), hint: '01XXXXXXXXX', keyboardType: TextInputType.phone, error: _errors['phone']),
          if (_isSocial)
            InfoBox(
              context.tr('Google অ্যাকাউন্ট (${_email.text}) দিয়ে নিবন্ধন হচ্ছে। পাসওয়ার্ড লাগবে না, পরে Google দিয়েই লগইন করবেন।',
                  'Signing up with your Google account (${_email.text}). No password needed; you will log in with Google.'),
              tone: Tone.green,
              icon: Icons.verified_user_outlined,
            )
          else
            KTextField(controller: _email, label: context.tr('ইমেইল', 'Email'), keyboardType: TextInputType.emailAddress, error: _errors['email']),
          LocationFields(districtId: _districtId, onDistrict: (v) => setState(() => _districtId = v), upazila: _upazila, districtError: _errors['district_id']),
          if (!_isSocial) ...[
            PasswordField(controller: _password, label: context.tr('পাসওয়ার্ড', 'Password'), error: _errors['password'], onChanged: (_) => setState(() {})),
            PasswordChecklist(password: _password.text),
            const SizedBox(height: 8),
            PasswordField(controller: _confirm, label: context.tr('পাসওয়ার্ড আবার লিখুন', 'Confirm password'), error: _errors['confirm']),
          ],
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(context.tr('নিবন্ধন করুন', 'Register')),
          ),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(context.tr('আগেই অ্যাকাউন্ট আছে?', 'Already registered?')),
            TextButton(
              onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen())),
              child: Text(context.tr('লগইন করুন', 'Log in')),
            ),
          ]),
        ]),
      ),
    );
  }
}

class PasswordChecklist extends StatelessWidget {
  const PasswordChecklist({super.key, required this.password});
  final String password;

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 12, runSpacing: 4, children: [
      for (final rule in passwordRules)
        Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(rule.test(password) ? Icons.check_circle : Icons.radio_button_unchecked, size: 16, color: rule.test(password) ? KColors.green : KColors.muted),
          const SizedBox(width: 4),
          Text(context.tr(rule.bn, rule.en), style: const TextStyle(fontSize: 12)),
        ]),
    ]);
  }
}

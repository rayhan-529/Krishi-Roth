import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/language.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';

/// Second login step when two-step verification is on (mirrors TwoFactorLogin.jsx).
/// [challenge] is the login answer: { challenge, method, destination, expires_in_minutes }.
class TwoFactorScreen extends StatefulWidget {
  const TwoFactorScreen({super.key, required this.challenge});
  final Map<String, dynamic> challenge;

  @override
  State<TwoFactorScreen> createState() => _TwoFactorScreenState();
}

class _TwoFactorScreenState extends State<TwoFactorScreen> {
  final _code = TextEditingController();
  late Map<String, dynamic> _info = widget.challenge;
  bool _remember = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final lang = context.read<LangController>();
    try {
      final user = await context.read<AuthController>().verifyTwoFactor(_info['challenge'].toString(), _code.text.trim(), rememberDevice: _remember);
      if (!mounted) return;
      showToast(context, lang.tr('স্বাগতম, ${user['name']}!', 'Welcome, ${user['name']}!'));
      Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.errors['code'] ?? e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _error = null);
    final res = await runAction(context, () => Api.post('/auth/login/resend', {'challenge': _info['challenge']}));
    if (res != null && mounted) setState(() => _info = {..._info, ...res.map});
  }

  @override
  Widget build(BuildContext context) {
    final bySms = _info['method'] == 'sms';
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('টু-স্টেপ যাচাই', 'Two-step verification'))),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          const Icon(Icons.verified_user_outlined, size: 56, color: KColors.green),
          const SizedBox(height: 12),
          Text(
            bySms
                ? context.tr('আপনার মোবাইলে ৬ অঙ্কের কোড পাঠানো হয়েছে:', 'We sent a 6-digit code by SMS to:')
                : context.tr('আপনার ইমেইলে ৬ অঙ্কের কোড পাঠানো হয়েছে:', 'We sent a 6-digit code by email to:'),
            textAlign: TextAlign.center,
          ),
          Text('${_info['destination'] ?? ''}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if (!bySms)
            Text(context.tr('ইনবক্সে না পেলে স্প্যাম ফোল্ডার দেখুন।', 'Check the spam folder if it is not in your inbox.'),
                textAlign: TextAlign.center, style: const TextStyle(color: KColors.muted, fontSize: 12)),
          const SizedBox(height: 20),
          if (_error != null) InfoBox(_error!, tone: Tone.red, icon: Icons.error_outline),
          KTextField(
            controller: _code,
            label: context.tr('৬ অঙ্কের কোড', '6-digit code'),
            keyboardType: TextInputType.number,
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            onChanged: (_) => setState(() {}),
          ),
          CheckboxListTile(
            value: _remember,
            onChanged: (v) => setState(() => _remember = v ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(context.tr('এই ফোন মনে রাখুন (৯০ দিন কোড লাগবে না)', 'Remember this phone (no code for 90 days)')),
          ),
          FilledButton(
            onPressed: _busy || _code.text.trim().length != 6 ? null : _verify,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(context.tr('যাচাই করুন', 'Verify')),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: _busy ? null : _resend, child: Text(context.tr('কোড পাননি? আবার পাঠান', "Didn't get it? Send again"))),
        ]),
      ),
    );
  }
}

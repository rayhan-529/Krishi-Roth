import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/value_labels.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/review_sheet.dart';
import '../../widgets/ui.dart';
import '../auth/register_screen.dart' show PasswordChecklist;

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _p;
  Object? _error;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Api.get('/profile');
      if (!mounted) return;
      setState(() => _p = res.map);
      context.read<AuthController>().updateUser({
        'name': _p!['name'],
        'profile_photo': _p!['profile_photo'],
        'verification_status': _p!['verification_status'],
        'district_id': _p!['district_id'],
        'upazila': _p!['upazila'],
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _changePhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final form = await Api.formData({}, filePaths: [file.path], fileField: 'photo');
      final res = await Api.post('/profile/photo', form);
      if (!mounted) return;
      setState(() => _p = {..._p!, 'profile_photo': res.map['profile_photo']});
      context.read<AuthController>().updateUser({'profile_photo': res.map['profile_photo']});
      showToast(context, res.message);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = context.tr('আমার প্রোফাইল', 'My profile');
    if (_error != null && _p == null) return Scaffold(appBar: AppBar(title: Text(title)), body: ErrorView(error: _error!, onRetry: _load));
    if (_p == null) return Scaffold(appBar: AppBar(title: Text(title)), body: const Loader());
    final p = _p!;
    final lang = context.lang;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              UserAvatar(src: p['profile_photo'], name: p['name']?.toString(), size: 88),
              TextButton.icon(
                onPressed: _uploading ? null : _changePhoto,
                icon: const Icon(Icons.photo_camera_outlined, size: 18),
                label: Text(_uploading ? context.tr('আপলোড হচ্ছে...', 'Uploading...') : context.tr('ছবি বদলান', 'Change photo')),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(p['name']?.toString() ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(width: 4),
                VerifiedBadge(p['verification_status'], size: 20),
              ]),
              Text('${label('role', p['role'], lang)}${pick(p, 'district', lang).isNotEmpty ? ' · ${pick(p, 'district', lang)}' : ''}', style: const TextStyle(color: KColors.muted)),
              const SizedBox(height: 4),
              Stars(value: p['average_rating'], count: p['review_count']),
              Text('${context.tr('সদস্য হয়েছেন', 'Member since')} ${date(p['created_at'], lang)}', style: const TextStyle(fontSize: 12, color: KColors.muted)),
              if (p['role'] != 'admin') ...[
                const SizedBox(height: 8),
                StatusBadge('verification', p['verification_status']),
                if (p['verification_status'] != 'verified')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      context.tr('যাচাইয়ের জন্য পরিচয়পত্র আপলোড আপাতত ওয়েবসাইটের প্রোফাইল পাতা থেকে করুন।', 'For now, upload your ID for verification from the profile page on the website.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: KColors.muted),
                    ),
                  ),
              ],
            ]),
          ),
        ),
        const _PendingReviews(),
        _ProfileForm(profile: p, onSaved: (data) => setState(() => _p = {..._p!, ...data})),
        const _PasswordForm(),
        if (p['role'] != 'admin') const _DeleteAccount(),
      ]),
    );
  }
}

/// "Delete my account" (required by Google Play). Mirrors frontend DeleteAccount.jsx:
/// check what blocks it -> send a 6-digit code -> enter it -> account deleted.
class _DeleteAccount extends StatelessWidget {
  const _DeleteAccount();

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: context.tr('অ্যাকাউন্ট মুছে ফেলুন', 'Delete account'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          context.tr(
            'অ্যাকাউন্ট মুছলে আপনার নাম, মোবাইল, ইমেইল, ছবি, ঠিকানা, যাচাইয়ের ডকুমেন্ট, খাতা ও ফসলের হিসাব মুছে যাবে এবং বিজ্ঞাপন সরিয়ে নেওয়া হবে। শেষ হওয়া লেনদেন ও ওয়ালেটের হিসাব নাম ছাড়া রাখা হয়। এটা ফেরানো যায় না।',
            'Deleting removes your name, mobile, email, photo, address, verification documents, notebooks and harvests, and takes down your listings. Finished trades and wallet records are kept without your name. This cannot be undone.',
          ),
          style: const TextStyle(fontSize: 13, color: KColors.muted),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: KColors.red, side: const BorderSide(color: KColors.redSoft)),
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) => const _DeleteAccountSheet(),
          ),
          icon: const Icon(Icons.delete_outline, size: 18),
          label: Text(context.tr('আমার অ্যাকাউন্ট মুছুন', 'Delete my account')),
        ),
      ]),
    );
  }
}

class _DeleteAccountSheet extends StatefulWidget {
  const _DeleteAccountSheet();

  @override
  State<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<_DeleteAccountSheet> {
  final _code = TextEditingController();
  Map<String, dynamic>? _info;
  String? _sentTo;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await Api.get('/profile/delete');
      if (mounted) setState(() => _info = res.map);
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.message, error: true);
      Navigator.of(context).pop();
    }
  }

  Future<void> _sendCode() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await Api.post('/profile/delete/code', {});
      if (!mounted) return;
      setState(() => _sentTo = res.map['destination']?.toString());
      showToast(context, res.message);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = context.read<AuthController>();
    final navigator = Navigator.of(context);
    try {
      final res = await Api.post('/profile/delete', {'code': _code.text.trim()});
      if (!mounted) return;
      showToast(context, res.message);
      // The server already ended every session; just forget it on this phone.
      await auth.forgetSession();
      navigator.popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final info = _info;
    final destination = info == null || info['code_destination'] == null ? null : asMap(info['code_destination']);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: info == null
          ? const SizedBox(height: 120, child: Loader())
          : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(context.tr('অ্যাকাউন্ট মুছে ফেলুন', 'Delete account'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              if (info['can_delete'] != true) ...[
                InfoBox(context.tr('এখনই অ্যাকাউন্ট মোছা যাবে না:', 'The account cannot be deleted yet:'), tone: Tone.amber, icon: Icons.info_outline),
                const SizedBox(height: 8),
                for (final b in asMapList(info['blockers']))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('• ${lang == 'en' ? b['en'] : b['bn']}'),
                  ),
              ] else ...[
                InfoBox(context.tr('এটা ফেরানো যায় না। নিশ্চিত হলে যাচাই কোড নিন।', 'This cannot be undone. Get a confirmation code if you are sure.'), tone: Tone.amber, icon: Icons.warning_amber_outlined),
                const SizedBox(height: 12),
                if (_sentTo == null)
                  OutlinedButton(
                    onPressed: _busy || destination == null ? null : _sendCode,
                    child: Text('${context.tr('যাচাই কোড পাঠান', 'Send confirmation code')}${destination != null ? ' (${destination['destination']})' : ''}'),
                  )
                else ...[
                  Text('${context.tr('কোড পাঠানো হয়েছে:', 'Code sent to:')} $_sentTo'),
                  const SizedBox(height: 8),
                  KTextField(
                    controller: _code,
                    label: context.tr('6 অঙ্কের কোড', '6-digit code'),
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                if (destination == null)
                  Text(context.tr('কোড পাঠাতে প্রোফাইলে ইমেইল দিন।', 'Add an email to your profile to receive the code.'), style: const TextStyle(color: KColors.red, fontSize: 13)),
                if (_error != null) Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_error!, style: const TextStyle(color: KColors.red, fontSize: 13)),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: KColors.red),
                  onPressed: _busy || _sentTo == null || _code.text.trim().length != 6 ? null : _confirm,
                  child: Text(context.tr('চিরতরে মুছুন', 'Delete forever')),
                ),
              ],
              TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: Text(context.tr('বাতিল', 'Cancel')),
              ),
            ]),
    );
  }
}

class _PendingReviews extends StatefulWidget {
  const _PendingReviews();

  @override
  State<_PendingReviews> createState() => _PendingReviewsState();
}

class _PendingReviewsState extends State<_PendingReviews> {
  Key _key = UniqueKey();

  @override
  Widget build(BuildContext context) {
    return FetchBuilder(
      key: _key,
      inline: true,
      fetch: () => Api.get('/reviews/pending'),
      builder: (context, res, _) {
        final items = res.list;
        if (items.isEmpty) return const SizedBox.shrink();
        final lang = context.lang;
        return SectionCard(
          title: context.tr('রেটিং দেওয়া বাকি', 'Waiting for your rating'),
          child: Column(children: [
            for (final item in items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(item['other_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(item['kind'] == 'trade'
                    ? '${context.tr('লেনদেন', 'Trade')}: ${lang == 'en' ? item['title_en'] : item['title_bn']}'
                    : '${context.tr('বুকিং', 'Booking')}: ${label('bookingType', item['title_en'], lang)}'),
                trailing: OutlinedButton(
                  onPressed: () async {
                    final ok = await showReviewSheet(
                      context,
                      tradeId: item['kind'] == 'trade' ? toInt(item['id']) : null,
                      bookingId: item['kind'] == 'booking' ? toInt(item['id']) : null,
                      otherName: item['other_name']?.toString() ?? '',
                    );
                    if (ok) setState(() => _key = UniqueKey());
                  },
                  child: Text(context.tr('রেটিং দিন', 'Rate')),
                ),
              ),
          ]),
        );
      },
    );
  }
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({required this.profile, required this.onSaved});
  final Map<String, dynamic> profile;
  final ValueChanged<Map<String, dynamic>> onSaved;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  late final p = widget.profile;
  late final _name = TextEditingController(text: (p['name'] ?? '').toString());
  late final _phone = TextEditingController(text: (p['phone'] ?? '').toString());
  late final _email = TextEditingController(text: (p['email'] ?? '').toString());
  late final _upazila = TextEditingController(text: (p['upazila'] ?? '').toString());
  late final _address = TextEditingController(text: (p['address'] ?? '').toString());
  late final _bio = TextEditingController(text: (p['bio'] ?? '').toString());
  late String _districtId = (p['district_id'] ?? '').toString();
  late String _language = (p['preferred_language'] ?? 'bn').toString();
  bool _busy = false;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _upazila, _address, _bio]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _errors = {};
    });
    try {
      final res = await Api.put('/profile', {
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'email': _email.text.trim(),
        'district_id': _districtId,
        'upazila': _upazila.text.trim(),
        'address': _address.text.trim(),
        'bio': _bio.text.trim(),
        'preferred_language': _language,
      });
      if (!mounted) return;
      await context.read<LangController>().setLang(_language);
      if (!mounted) return;
      context.read<AuthController>().updateUser({'name': _name.text.trim(), 'district_id': _districtId, 'upazila': _upazila.text.trim()});
      widget.onSaved(res.map);
      showToast(context, res.message);
    } on ApiException catch (e) {
      setState(() => _errors = e.errors);
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: context.tr('ব্যক্তিগত তথ্য', 'Personal information'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        KTextField(controller: _name, label: context.tr('পুরো নাম', 'Full name'), maxLength: 100, error: _errors['name']),
        KTextField(controller: _phone, label: context.tr('মোবাইল নম্বর', 'Mobile number'), keyboardType: TextInputType.phone, error: _errors['phone']),
        KTextField(controller: _email, label: context.tr('ইমেইল', 'Email'), keyboardType: TextInputType.emailAddress, error: _errors['email']),
        LocationFields(districtId: _districtId, onDistrict: (v) => setState(() => _districtId = v), upazila: _upazila, districtError: _errors['district_id']),
        KTextField(controller: _address, label: context.tr('ঠিকানা', 'Address'), maxLength: 255),
        KTextField(controller: _bio, label: context.tr('নিজের সম্পর্কে', 'About you'), maxLines: 3, maxLength: 500),
        SelectField(
          label: context.tr('ভাষা', 'Language'),
          value: _language,
          options: const [MapEntry('bn', 'বাংলা'), MapEntry('en', 'English')],
          onChanged: (v) => setState(() => _language = v),
        ),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(context.tr('সংরক্ষণ করুন', 'Save'))),
      ]),
    );
  }
}

class _PasswordForm extends StatefulWidget {
  const _PasswordForm();

  @override
  State<_PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends State<_PasswordForm> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  Map<String, String> _errors = {};

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final lang = context.read<LangController>();
    if (!isStrongPassword(_new.text)) {
      setState(() => _errors = {
            'new_password': lang.tr('পাসওয়ার্ডে কমপক্ষে ৬ অক্ষর, একটি অক্ষর, একটি সংখ্যা ও একটি চিহ্ন (@ # \$ !) দিন।',
                'Use at least 6 characters with a letter, a number and a symbol (@ # \$ !).'),
          });
      return;
    }
    if (_new.text != _confirm.text) {
      setState(() => _errors = {'confirm': lang.tr('দুটি পাসওয়ার্ড মিলছে না।', 'The passwords do not match.')});
      return;
    }
    setState(() {
      _busy = true;
      _errors = {};
    });
    try {
      final res = await Api.post('/auth/change-password', {'current_password': _current.text, 'new_password': _new.text});
      if (!mounted) return;
      // A fresh token for this phone; other devices are logged out.
      await context.read<AuthController>().startSession(res.map);
      if (!mounted) return;
      showToast(context, res.message);
      _current.clear();
      _new.clear();
      _confirm.clear();
    } on ApiException catch (e) {
      setState(() => _errors = e.errors);
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthController>();
    return SectionCard(
      title: context.tr('পাসওয়ার্ড পরিবর্তন', 'Change password'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PasswordField(controller: _current, label: context.tr('বর্তমান পাসওয়ার্ড', 'Current password'), error: _errors['current_password']),
        PasswordField(controller: _new, label: context.tr('নতুন পাসওয়ার্ড', 'New password'), error: _errors['new_password'], onChanged: (_) => setState(() {})),
        PasswordChecklist(password: _new.text),
        const SizedBox(height: 8),
        PasswordField(controller: _confirm, label: context.tr('নতুন পাসওয়ার্ড আবার', 'Confirm new password'), error: _errors['confirm']),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(context.tr('পাসওয়ার্ড বদলান', 'Change password'))),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () async {
            if (!await confirmDialog(context, message: context.trr('সব ফোন ও কম্পিউটার থেকে লগআউট করবেন?', 'Log out on every phone and computer?'))) return;
            await auth.logout(everywhere: true);
            if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
          },
          child: Text(context.tr('সব জায়গা থেকে লগআউট করুন', 'Log out everywhere')),
        ),
      ]),
    );
  }
}

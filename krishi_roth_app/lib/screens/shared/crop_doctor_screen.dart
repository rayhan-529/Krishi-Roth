import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/language.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';
import '../home_shell.dart';

/// Crop doctor: photo of a sick leaf/fruit -> AI diagnosis (mirrors pages/shared/CropDoctor.jsx).
/// The photo is only sent to the AI; the server does not keep it.
class CropDoctorScreen extends StatefulWidget {
  const CropDoctorScreen({super.key});

  @override
  State<CropDoctorScreen> createState() => _CropDoctorScreenState();
}

class _CropDoctorScreenState extends State<CropDoctorScreen> {
  final _crop = TextEditingController();
  final _note = TextEditingController();
  XFile? _photo;
  Map<String, dynamic>? _result;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _crop.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 85);
    if (file == null || !mounted) return;
    setState(() {
      _photo = file;
      _result = null;
      _error = null;
    });
  }

  Future<void> _diagnose() async {
    if (_photo == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final form = await Api.formData(
        {'crop': _crop.text.trim(), 'note': _note.text.trim()},
        filePaths: [_photo!.path],
        fileField: 'photo',
      );
      final res = await Api.post('/crop-doctor/diagnose', form);
      if (mounted) setState(() => _result = res.map);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: kAppBar(context, context.tr('ফসলের ডাক্তার', 'Crop doctor')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        InfoBox(
          context.tr('আক্রান্ত পাতা, কাণ্ড বা ফলের কাছ থেকে পরিষ্কার ছবি তুলুন। এআই রোগ বা পোকা চিনে কী করতে হবে বলে দেবে।',
              'Take a clear close-up photo of the affected leaf, stem or fruit. The AI identifies the disease or pest and tells you what to do.'),
          icon: Icons.local_hospital_outlined,
        ),
        SectionCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_photo != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(File(_photo!.path), height: 220, fit: BoxFit.cover),
              ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(context.tr('ছবি তুলুন', 'Take photo')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(context.tr('গ্যালারি', 'Gallery')),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            KTextField(controller: _crop, label: context.tr('ফসলের নাম (ঐচ্ছিক)', 'Crop name (optional)'), hint: context.tr('যেমন: ধান, টমেটো', 'e.g. rice, tomato'), maxLength: 80),
            KTextField(controller: _note, label: context.tr('কী দেখছেন (ঐচ্ছিক)', 'What you notice (optional)'), maxLines: 2, maxLength: 300),
            FilledButton.icon(
              onPressed: _busy || _photo == null ? null : _diagnose,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : const Icon(Icons.search_rounded),
              label: Text(_busy ? context.tr('বিশ্লেষণ হচ্ছে...', 'Analysing...') : context.tr('রোগ খুঁজুন', 'Diagnose')),
            ),
          ]),
        ),
        if (_error != null) InfoBox(_error!, tone: Tone.red, icon: Icons.error_outline),
        if (_result != null) DiagnosisCard(result: _result!),
      ]),
    );
  }
}

/// Diagnosis result (mirrors components/DiagnosisResult.jsx).
class DiagnosisCard extends StatelessWidget {
  const DiagnosisCard({super.key, required this.result});
  final Map<String, dynamic> result;

  static const _confidence = {
    'high': ('বেশ নিশ্চিত', 'Fairly sure', Tone.green),
    'medium': ('মোটামুটি নিশ্চিত', 'Somewhat sure', Tone.amber),
    'low': ('নিশ্চিত নয়', 'Not sure', Tone.grey),
  };

  List<String> _list(dynamic v) => v is List ? v.map((e) => '$e').where((e) => e.isNotEmpty).toList() : const [];

  @override
  Widget build(BuildContext context) {
    final r = result;
    if (r['is_plant'] == false) {
      return InfoBox(
        '${context.tr('ছবিতে কোনো ফসল বা গাছ বোঝা যাচ্ছে না।', 'No crop or plant found in this photo.')} '
        '${r['summary'] ?? context.tr('আক্রান্ত পাতা বা ফলের কাছ থেকে আরেকটা ছবি তুলুন।', 'Take another close-up photo of the affected leaf or fruit.')}',
        tone: Tone.amber,
        icon: Icons.image_not_supported_outlined,
      );
    }
    final healthy = r['healthy'] == true;
    final (cBn, cEn, cTone) = _confidence[r['confidence']] ?? _confidence['low']!;
    final sections = [
      (Icons.visibility_outlined, context.tr('যা দেখা যাচ্ছে', 'What we see'), _list(r['symptoms']), KColors.blue),
      (Icons.info_outline, context.tr('সম্ভাব্য কারণ', 'Likely causes'), _list(r['causes']), KColors.blue),
      (Icons.build_outlined, context.tr('এখন যা করবেন', 'What to do now'), _list(r['treatment']), KColors.amber),
      (Icons.shield_outlined, context.tr('পরের বার এড়াতে', 'To prevent it next time'), _list(r['prevention']), KColors.green),
    ];
    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(healthy ? Icons.check_circle_rounded : Icons.warning_amber_rounded, size: 34, color: healthy ? KColors.green : KColors.red),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${r['crop'] ?? context.tr('ফসল', 'Crop')}', style: const TextStyle(fontSize: 12, color: KColors.muted)),
              Text(
                healthy ? context.tr('গাছ সুস্থ দেখাচ্ছে', 'The plant looks healthy') : '${r['problem'] ?? context.tr('সমস্যা পাওয়া গেছে', 'A problem was found')}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Pill(context.tr(cBn, cEn), tone: cTone),
            ]),
          ),
        ]),
        if ((r['summary'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('${r['summary']}')),
        for (final (icon, title, items, color) in sections)
          if (items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Icon(icon, size: 18, color: color), const SizedBox(width: 6), Text(title, style: const TextStyle(fontWeight: FontWeight.w700))]),
                for (final item in items) Padding(padding: const EdgeInsets.only(left: 24, top: 3), child: Text('• $item')),
              ]),
            ),
        if (r['see_expert'] == true || r['confidence'] == 'low') ...[
          const SizedBox(height: 12),
          InfoBox(
            r['see_expert'] == true
                ? context.tr('সমস্যাটা গুরুতর হতে পারে। দ্রুত উপজেলা কৃষি অফিসারের সাথে কথা বলুন বা কৃষি কল সেন্টারে ফোন করুন: ১৬১২৩',
                    'This may be serious. Talk to your Upazila Agriculture Officer soon or call the agriculture call centre: 16123')
                : context.tr('ফলাফল নিশ্চিত নয়। কাছ থেকে আরেকটা পরিষ্কার ছবি দিন, অথবা ফোন করুন: ১৬১২৩',
                    'The result is not certain. Try a clearer close-up photo, or call: 16123'),
            tone: Tone.amber,
            icon: Icons.phone_outlined,
          ),
          OutlinedButton.icon(
            onPressed: () => launchUrl(Uri(scheme: 'tel', path: '16123')),
            icon: const Icon(Icons.call_outlined),
            label: Text(context.tr('১৬১২৩-এ ফোন করুন', 'Call 16123')),
          ),
        ],
      ]),
    );
  }
}

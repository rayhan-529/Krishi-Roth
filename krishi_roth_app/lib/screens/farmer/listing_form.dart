import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/auth_controller.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/lookup_data.dart';
import '../../core/value_labels.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';

/// Create or edit a crop listing (with up to 5 photos).
class ListingFormScreen extends StatefulWidget {
  const ListingFormScreen({super.key, this.id});
  final int? id;

  @override
  State<ListingFormScreen> createState() => _ListingFormScreenState();
}

class _ListingFormScreenState extends State<ListingFormScreen> {
  bool get _editing => widget.id != null;
  bool _loading = false;
  Object? _loadError;
  bool _busy = false;
  Map<String, String> _errors = {};

  String _cropId = '';
  String _unit = 'kg';
  bool _negotiable = true;
  String _districtId = '';
  String _harvestDate = '';
  final _variety = TextEditingController();
  final _quantity = TextEditingController();
  final _price = TextEditingController();
  final _minOrder = TextEditingController();
  final _upazila = TextEditingController();
  final _description = TextEditingController();

  List<Map<String, dynamic>> _existing = [];
  final List<int> _removeIds = [];
  final List<XFile> _files = [];

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthController>().user;
    if (user != null) {
      _districtId = user['district_id'] == null ? '' : '${user['district_id']}';
      _upazila.text = user['upazila']?.toString() ?? '';
    }
    if (_editing) _load();
  }

  @override
  void dispose() {
    for (final c in [_variety, _quantity, _price, _minOrder, _upazila, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  String _numText(dynamic v) {
    final n = toNum(v);
    if (n == null) return '';
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final l = (await Api.get('/listings/${widget.id}')).map;
      setState(() {
        _cropId = '${l['crop_id']}';
        _variety.text = l['variety']?.toString() ?? '';
        _quantity.text = _numText(l['quantity']);
        _unit = l['unit']?.toString() ?? 'kg';
        _price.text = _numText(l['price_per_unit']);
        _minOrder.text = _numText(l['min_order_quantity']);
        _negotiable = toBool(l['is_negotiable']);
        _districtId = '${l['district_id']}';
        _upazila.text = l['upazila']?.toString() ?? '';
        _harvestDate = l['harvest_date']?.toString() ?? '';
        _description.text = l['description']?.toString() ?? '';
        _existing = asMapList(l['images']);
      });
    } catch (e) {
      setState(() => _loadError = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _photoCount => _existing.where((i) => !_removeIds.contains(toInt(i['id']))).length + _files.length;

  Future<void> _pickPhotos() async {
    final lang = context.read<LangController>();
    final left = 5 - _photoCount;
    if (left <= 0) {
      showToast(context, lang.tr('সর্বোচ্চ ৫টি ছবি দেওয়া যায়।', 'You can add up to 5 photos.'), error: true);
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: Text(lang.tr('ক্যামেরা', 'Camera')), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: Text(lang.tr('গ্যালারি', 'Gallery')), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    final picker = ImagePicker();
    List<XFile> picked;
    if (source == ImageSource.camera) {
      final one = await picker.pickImage(source: source, maxWidth: 1600, imageQuality: 80);
      picked = one == null ? [] : [one];
    } else {
      picked = await picker.pickMultiImage(maxWidth: 1600, imageQuality: 80, limit: left > 1 ? left : null);
    }
    if (!mounted) return;
    setState(() => _files.addAll(picked.take(left)));
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _errors = {};
    });
    try {
      final values = <String, dynamic>{
        'crop_id': _cropId,
        'variety': _variety.text.trim(),
        'quantity': _quantity.text.trim(),
        'unit': _unit,
        'price_per_unit': _price.text.trim(),
        'min_order_quantity': _minOrder.text.trim(),
        'is_negotiable': _negotiable,
        'district_id': _districtId,
        'upazila': _upazila.text.trim(),
        'harvest_date': _harvestDate,
        'description': _description.text.trim(),
        if (_editing) 'remove_image_ids': _removeIds,
      };
      final form = await Api.formData(values, filePaths: _files.map((f) => f.path).toList());
      final res = _editing ? await Api.put('/listings/${widget.id}', form) : await Api.post('/listings', form);
      if (!mounted) return;
      showToast(context, res.message);
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() => _errors = e.errors);
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final title = _editing ? context.tr('বিজ্ঞাপন সম্পাদনা', 'Edit listing') : context.tr('ফসল বিক্রির বিজ্ঞাপন', 'Sell a crop');
    if (_loading) return Scaffold(appBar: AppBar(title: Text(title)), body: const Loader());
    if (_loadError != null) return Scaffold(appBar: AppBar(title: Text(title)), body: ErrorView(error: _loadError!, onRetry: _load));

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SectionCard(
          title: context.tr('ফসলের তথ্য', 'Crop details'),
          child: Column(children: [
            CropField(
              value: _cropId,
              error: _errors['crop_id'],
              placeholder: context.tr('ফসল বেছে নিন', 'Choose a crop'),
              onChanged: (v) {
                setState(() {
                  _cropId = v;
                  final crop = context.read<Lookups>().crop(v);
                  if (crop != null && !_editing && crop['default_unit'] != null) _unit = crop['default_unit'].toString();
                });
              },
            ),
            KTextField(controller: _variety, label: context.tr('জাত (ঐচ্ছিক)', 'Variety (optional)'), hint: context.tr('যেমন: ব্রি ধান ২৮', 'e.g. BRRI dhan28'), maxLength: 100, error: _errors['variety']),
            Row(children: [
              Expanded(child: KTextField(controller: _quantity, label: context.tr('মোট পরিমাণ', 'Total quantity'), keyboardType: const TextInputType.numberWithOptions(decimal: true), error: _errors['quantity'])),
              const SizedBox(width: 8),
              Expanded(child: SelectField(label: context.tr('একক', 'Unit'), value: _unit, options: labelOptions('unit', lang), onChanged: (v) => setState(() => _unit = v), error: _errors['unit'])),
            ]),
            KTextField(controller: _price, label: context.tr('প্রতি এককের দাম (৳)', 'Price per unit (৳)'), keyboardType: const TextInputType.numberWithOptions(decimal: true), error: _errors['price_per_unit']),
            KTextField(controller: _minOrder, label: context.tr('সর্বনিম্ন অর্ডার (ঐচ্ছিক)', 'Minimum order (optional)'), keyboardType: const TextInputType.numberWithOptions(decimal: true), error: _errors['min_order_quantity']),
            DateField(label: context.tr('ফসল কাটার তারিখ', 'Harvest date'), value: _harvestDate, onChanged: (v) => setState(() => _harvestDate = v), error: _errors['harvest_date']),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('দাম আলোচনাযোগ্য', 'Price is negotiable')),
              subtitle: Text(context.tr('ক্রেতা অন্য দাম প্রস্তাব করতে পারবেন', 'Buyers may offer a different price')),
              value: _negotiable,
              onChanged: (v) => setState(() => _negotiable = v),
            ),
            KTextField(
              controller: _description,
              label: context.tr('বিবরণ', 'Description'),
              hint: context.tr('ফসলের মান, শুকানো কি না, কোথা থেকে নিতে হবে ইত্যাদি', 'Quality, dryness, pickup point, etc.'),
              maxLines: 4,
              maxLength: 3000,
              error: _errors['description'],
            ),
          ]),
        ),
        SectionCard(
          title: context.tr('কোথায় আছে', 'Location'),
          child: LocationFields(districtId: _districtId, onDistrict: (v) => setState(() => _districtId = v), upazila: _upazila, districtError: _errors['district_id']),
        ),
        SectionCard(
          title: context.tr('ছবি (সর্বোচ্চ ৫টি)', 'Photos (up to 5)'),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final img in _existing)
              _Thumb(
                image: NetImage(img['image_path'], iconSize: 20),
                removed: _removeIds.contains(toInt(img['id'])),
                onTap: () => setState(() {
                  final id = toInt(img['id']);
                  _removeIds.contains(id) ? _removeIds.remove(id) : _removeIds.add(id);
                }),
              ),
            for (final f in _files)
              _Thumb(image: Image.file(File(f.path), fit: BoxFit.cover), onTap: () => setState(() => _files.remove(f))),
            if (_photoCount < 5)
              InkWell(
                onTap: _pickPhotos,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(border: Border.all(color: KColors.green), borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.add_a_photo_outlined, color: KColors.green),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Text(_editing ? context.tr('সংরক্ষণ করুন', 'Save changes') : context.tr('বিজ্ঞাপন প্রকাশ করুন', 'Publish listing')),
        ),
        const SizedBox(height: 24),
      ]),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.image, required this.onTap, this.removed = false});
  final Widget image;
  final VoidCallback onTap;
  final bool removed;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Opacity(opacity: removed ? 0.35 : 1, child: SizedBox(width: 84, height: 84, child: image)),
        ),
        Positioned(
          right: 2,
          top: 2,
          child: CircleAvatar(
            radius: 12,
            backgroundColor: removed ? KColors.green : KColors.red,
            child: Icon(removed ? Icons.undo : Icons.close, size: 14, color: Colors.white),
          ),
        ),
      ]),
    );
  }
}

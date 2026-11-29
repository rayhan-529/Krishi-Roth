import 'package:material_ui/material_ui.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/value_labels.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';
import '../home_shell.dart';
import '../routes.dart';
import 'my_listings.dart' show StatusTabs;
import 'notebooks.dart';

/// Harvest management: records from planning to harvest, with reminders.
class HarvestsScreen extends StatefulWidget {
  const HarvestsScreen({super.key});

  @override
  State<HarvestsScreen> createState() => _HarvestsScreenState();
}

class _HarvestsScreenState extends State<HarvestsScreen> {
  String _status = '';
  Key _key = UniqueKey();

  void _reload() => setState(() => _key = UniqueKey());

  Future<void> _edit([Map<String, dynamic>? harvest]) async {
    final saved = await push<bool>(context, HarvestFormScreen(harvest: harvest));
    if (saved == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    return Scaffold(
      appBar: kAppBar(context, context.tr('ফসল ব্যবস্থাপনা', 'Harvest management')),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: Text(context.tr('নতুন রেকর্ড', 'New record'))),
      body: Column(children: [
        StatusTabs(
          tabs: [('', context.tr('সব', 'All')), for (final o in labelOptions('harvestStatus', lang)) (o.key, o.value)],
          active: _status,
          onChanged: (s) => setState(() => _status = s),
        ),
        Expanded(
          child: PagedList(
            key: ValueKey('$_status$_key'),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 90),
            fetch: (page) => Api.get('/harvests', {'status': _status, 'page': page}),
            itemBuilder: (context, h, _) => _HarvestCard(harvest: h, onEdit: () => _edit(h), onChanged: _reload),
            empty: EmptyView(
              icon: Icons.spa_outlined,
              title: context.tr('কোনো রেকর্ড নেই', 'No records'),
              text: context.tr('নতুন ফসলের রেকর্ড যোগ করুন, কাটার সময় হলে আমরা মনে করিয়ে দেব।', 'Add a crop record and we will remind you when it is time to harvest.'),
              action: FilledButton(onPressed: () => _edit(), child: Text(context.tr('রেকর্ড যোগ করুন', 'Add record'))),
            ),
          ),
        ),
      ]),
    );
  }
}

class _HarvestCard extends StatelessWidget {
  const _HarvestCard({required this.harvest, required this.onEdit, required this.onChanged});
  final Map<String, dynamic> harvest;
  final VoidCallback onEdit;
  final VoidCallback onChanged;

  Future<void> _quickStatus(BuildContext context, String next) async {
    final payload = <String, dynamic>{'status': next};
    if (next == 'completed' && (harvest['actual_harvest_date'] ?? '').toString().isEmpty) payload['actual_harvest_date'] = todayBD();
    final res = await runAction(context, () => Api.patch('/harvests/${harvest['id']}/status', payload));
    if (res != null) onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final h = harvest;
    final lang = context.lang;
    final completed = h['status'] == 'completed';
    final days = h['days_to_harvest'] == null ? null : toInt(h['days_to_harvest']);
    final soon = !completed && days != null && days <= 3;
    return Card(
      shape: soon
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: KColors.amber, width: 1.5))
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(
                '${pick(h, 'crop', lang)}${(h['variety'] ?? '').toString().isNotEmpty ? ' (${h['variety']})' : ''}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
            StatusBadge('harvestStatus', h['status']),
            const SizedBox(width: 8),
          ]),
          if ((h['field_name'] ?? '').toString().isNotEmpty) Text(h['field_name'].toString(), style: const TextStyle(color: KColors.muted, fontSize: 13)),
          const SizedBox(height: 6),
          DetailRows([
            (context.tr('জমি', 'Land'), Text('${fmtNum(h['land_size'], lang)} ${label('landUnit', h['land_unit'], lang)}')),
            (context.tr('রোপণ', 'Planted'), Text(date(h['planting_date'], lang))),
            (
              context.tr('কাটার তারিখ', 'Harvest'),
              Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(completed ? date(h['actual_harvest_date'], lang) : date(h['expected_harvest_date'], lang)),
                if (!completed && days != null)
                  Pill(
                    days < 0 ? context.tr('সময় পেরিয়ে গেছে', 'overdue') : context.tr('${fmtNum(days, lang)} দিন বাকি', '${fmtNum(days, lang)} days left'),
                    tone: soon ? Tone.amber : Tone.grey,
                  ),
              ]),
            ),
            (
              context.tr('ফলন', 'Yield'),
              Text(
                '${h['actual_quantity'] != null ? fmtNum(h['actual_quantity'], lang) : h['expected_quantity'] != null ? '~${fmtNum(h['expected_quantity'], lang)}' : '—'} ${label('unit', h['quantity_unit'], lang)}',
              ),
            ),
            (context.tr('মোট খরচ', 'Total cost'), Text(money(h['total_expense'], lang))),
          ]),
          Row(children: [
            Expanded(
              child: PopupMenuButton<String>(
                tooltip: context.tr('অবস্থা বদলান', 'Change status'),
                onSelected: (s) => _quickStatus(context, s),
                itemBuilder: (_) => [for (final o in labelOptions('harvestStatus', lang)) PopupMenuItem(value: o.key, child: Text(o.value))],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(children: [
                    const Icon(Icons.swap_horiz, size: 18, color: KColors.green),
                    const SizedBox(width: 4),
                    Text(context.tr('অবস্থা বদলান', 'Change status'), style: const TextStyle(color: KColors.green, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ),
            IconButton(tooltip: context.tr('সম্পাদনা', 'Edit'), icon: const Icon(Icons.edit_outlined), onPressed: onEdit),
            IconButton(
              tooltip: context.tr('খরচের খাতা', 'Expense notebook'),
              icon: const Icon(Icons.calculate_outlined),
              onPressed: () => push(context, const NotebooksScreen()),
            ),
            IconButton(
              tooltip: context.tr('মুছুন', 'Delete'),
              icon: const Icon(Icons.delete_outline, color: KColors.red),
              onPressed: () async {
                if (!await confirmDialog(context, message: context.trr('এই রেকর্ডটি মুছে ফেলবেন? এর খরচের খাতা থাকবে।', 'Delete this record? Its expense notebooks are kept.'))) return;
                if (!context.mounted) return;
                final res = await runAction(context, () => Api.delete('/harvests/${h['id']}'));
                if (res != null) onChanged();
              },
            ),
          ]),
        ]),
      ),
    );
  }
}

class HarvestFormScreen extends StatefulWidget {
  const HarvestFormScreen({super.key, this.harvest});
  final Map<String, dynamic>? harvest;

  @override
  State<HarvestFormScreen> createState() => _HarvestFormScreenState();
}

class _HarvestFormScreenState extends State<HarvestFormScreen> {
  late final Map<String, dynamic> _h = widget.harvest ?? {};
  late String _cropId = _s('crop_id');
  late String _landUnit = _s('land_unit', 'decimal');
  late String _status = _s('status', 'planned');
  late String _qtyUnit = _s('quantity_unit', 'maund');
  late String _planting = _s('planting_date');
  late String _expected = _s('expected_harvest_date');
  late String _actual = _s('actual_harvest_date');
  late final _variety = TextEditingController(text: _s('variety'));
  late final _field = TextEditingController(text: _s('field_name'));
  late final _land = TextEditingController(text: _n('land_size'));
  late final _expQty = TextEditingController(text: _n('expected_quantity'));
  late final _actQty = TextEditingController(text: _n('actual_quantity'));
  late final _notes = TextEditingController(text: _s('notes'));
  bool _busy = false;
  Map<String, String> _errors = {};

  String _s(String key, [String fallback = '']) => (_h[key] ?? fallback).toString();
  String _n(String key) {
    final n = toNum(_h[key]);
    if (n == null) return '';
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  @override
  void dispose() {
    for (final c in [_variety, _field, _land, _expQty, _actQty, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _errors = {};
    });
    final values = {
      'crop_id': _cropId,
      'variety': _variety.text.trim(),
      'field_name': _field.text.trim(),
      'land_size': _land.text.trim(),
      'land_unit': _landUnit,
      'expected_quantity': _expQty.text.trim(),
      'actual_quantity': _actQty.text.trim(),
      'quantity_unit': _qtyUnit,
      'planting_date': _planting,
      'expected_harvest_date': _expected,
      'actual_harvest_date': _actual,
      'status': _status,
      'notes': _notes.text.trim(),
    };
    try {
      final res = widget.harvest != null ? await Api.put('/harvests/${_h['id']}', values) : await Api.post('/harvests', values);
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
    final numKb = const TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(title: Text(widget.harvest != null ? context.tr('ফসলের রেকর্ড সম্পাদনা', 'Edit harvest record') : context.tr('নতুন ফসলের রেকর্ড', 'New harvest record'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        CropField(value: _cropId, error: _errors['crop_id'], placeholder: context.tr('ফসল বেছে নিন', 'Choose a crop'), onChanged: (v) => setState(() => _cropId = v)),
        KTextField(controller: _variety, label: context.tr('জাত', 'Variety'), maxLength: 100, error: _errors['variety']),
        KTextField(controller: _field, label: context.tr('জমির নাম', 'Field name'), hint: context.tr('যেমন: বাড়ির পাশের জমি', 'e.g. Field near home'), maxLength: 100),
        Row(children: [
          Expanded(child: KTextField(controller: _land, label: context.tr('জমির পরিমাণ', 'Land size'), keyboardType: numKb, error: _errors['land_size'])),
          const SizedBox(width: 8),
          Expanded(child: SelectField(label: context.tr('জমির একক', 'Land unit'), value: _landUnit, options: labelOptions('landUnit', lang), onChanged: (v) => setState(() => _landUnit = v))),
        ]),
        SelectField(label: context.tr('অবস্থা', 'Status'), value: _status, options: labelOptions('harvestStatus', lang), onChanged: (v) => setState(() => _status = v), error: _errors['status']),
        DateField(label: context.tr('রোপণের তারিখ', 'Planting date'), value: _planting, onChanged: (v) => setState(() => _planting = v), error: _errors['planting_date']),
        DateField(
          label: context.tr('সম্ভাব্য কাটার তারিখ', 'Expected harvest date'),
          value: _expected,
          onChanged: (v) => setState(() => _expected = v),
          helper: context.tr('৩ দিন আগে মনে করিয়ে দেওয়া হবে', 'You will be reminded 3 days before'),
          error: _errors['expected_harvest_date'],
        ),
        DateField(label: context.tr('আসল কাটার তারিখ', 'Actual harvest date'), value: _actual, onChanged: (v) => setState(() => _actual = v), error: _errors['actual_harvest_date']),
        Row(children: [
          Expanded(child: KTextField(controller: _expQty, label: context.tr('সম্ভাব্য ফলন', 'Expected yield'), keyboardType: numKb, error: _errors['expected_quantity'])),
          const SizedBox(width: 8),
          Expanded(child: KTextField(controller: _actQty, label: context.tr('আসল ফলন', 'Actual yield'), keyboardType: numKb, error: _errors['actual_quantity'])),
        ]),
        SelectField(label: context.tr('ফলনের একক', 'Yield unit'), value: _qtyUnit, options: labelOptions('unit', lang), onChanged: (v) => setState(() => _qtyUnit = v)),
        KTextField(controller: _notes, label: context.tr('নোট', 'Notes'), maxLines: 3, maxLength: 3000),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : Text(context.tr('সংরক্ষণ করুন', 'Save')),
        ),
      ]),
    );
  }
}

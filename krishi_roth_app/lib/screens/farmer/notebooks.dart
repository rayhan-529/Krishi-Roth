import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app_theme.dart';
import '../../core/api_client.dart';
import '../../core/formatting.dart';
import '../../core/language.dart';
import '../../core/lookup_data.dart';
import '../../core/value_labels.dart';
import '../../widgets/form_fields.dart';
import '../../widgets/ui.dart';
import '../home_shell.dart';
import '../routes.dart';

/// All expense notebooks plus the production-cost summary.
class NotebooksScreen extends StatefulWidget {
  const NotebooksScreen({super.key});

  @override
  State<NotebooksScreen> createState() => _NotebooksScreenState();
}

class _NotebooksScreenState extends State<NotebooksScreen> {
  Key _key = UniqueKey();

  void _reload() => setState(() => _key = UniqueKey());

  Future<void> _create() async {
    final created = await push<Map<String, dynamic>>(context, const NotebookFormScreen());
    if (created != null && mounted) {
      await push(context, NotebookEditorScreen(id: toInt(created['id'])));
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: kAppBar(context, context.tr('ডিজিটাল খরচের খাতা', 'Digital expense notebook')),
      floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: Text(context.tr('নতুন খাতা', 'New notebook'))),
      body: FetchBuilder(
        key: _key,
        fetch: () async {
          final results = await Future.wait([Api.get('/notebooks'), Api.get('/notebooks/summary')]);
          return ApiResponse({'data': {'list': results[0].data, 'summary': results[1].data}});
        },
        builder: (context, res, reload) {
          final lang = context.lang;
          final list = asMapList(res.map['list']);
          final summary = asMap(res.map['summary']);
          final totals = asMap(summary['totals']);
          final byHarvest = asMapList(summary['by_harvest']);
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 90), children: [
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 8,
                childAspectRatio: 0.95,
                children: [
                  StatTile(icon: Icons.calculate_outlined, color: KColors.red, label: context.tr('মোট উৎপাদন খরচ', 'Total production cost'), value: money(totals['total_cost'], lang)),
                  StatTile(icon: Icons.menu_book_outlined, label: context.tr('খাতা', 'Notebooks'), value: fmtNum(totals['notebooks'] ?? 0, lang)),
                  StatTile(icon: Icons.edit_note, color: KColors.muted, label: context.tr('খরচের সারি', 'Expense rows'), value: fmtNum(totals['rows_count'] ?? 0, lang)),
                ],
              ),
              const SizedBox(height: 12),
              SectionCard(
                title: context.tr('আমার খাতাগুলো', 'My notebooks'),
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
                child: list.isEmpty
                    ? EmptyView(
                        icon: Icons.menu_book_outlined,
                        title: context.tr('কোনো খাতা নেই', 'No notebooks yet'),
                        text: context.tr('প্রতিটি ফসল বা মৌসুমের জন্য আলাদা খাতা খুলুন।', 'Open a notebook for each crop or season.'),
                      )
                    : Column(children: [
                        for (final n in list)
                          ListTile(
                            leading: const CircleAvatar(backgroundColor: KColors.greenSoft, child: Icon(Icons.menu_book, color: KColors.green)),
                            title: Text(n['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              [
                                pick(n, 'harvest_crop', lang).isNotEmpty ? pick(n, 'harvest_crop', lang) : pick(n, 'crop', lang),
                                label('season', n['season'], lang),
                                if (n['year'] != null) fmtNum(n['year'], lang, maxFraction: 0).replaceAll(',', ''),
                                context.tr('${fmtNum(n['rows_count'] ?? 0, lang)}টি সারি', '${fmtNum(n['rows_count'] ?? 0, lang)} rows'),
                              ].where((s) => s.isNotEmpty).join(' · '),
                            ),
                            trailing: Text(money(n['total_cost'], lang), style: const TextStyle(fontWeight: FontWeight.w700)),
                            onTap: () async {
                              await push(context, NotebookEditorScreen(id: toInt(n['id'])));
                              _reload();
                            },
                            onLongPress: () async {
                              if (!await confirmDialog(context,
                                  message: context.trr('"${n['title']}" খাতা ও এর সব খরচ মুছে ফেলবেন? এটি ফেরানো যাবে না।', 'Delete "${n['title']}" and all its expenses? This cannot be undone.'))) {
                                return;
                              }
                              if (!context.mounted) return;
                              final r = await runAction(context, () => Api.delete('/notebooks/${n['id']}'));
                              if (r != null) _reload();
                            },
                          ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(context.tr('মুছতে খাতার উপর চেপে ধরে রাখুন।', 'Long-press a notebook to delete it.'), style: const TextStyle(fontSize: 12, color: KColors.muted)),
                        ),
                      ]),
              ),
              SectionCard(
                title: context.tr('ফসল অনুযায়ী উৎপাদন খরচ', 'Production cost by crop'),
                child: BarList(
                  items: [
                    for (final r in asMapList(summary['by_crop']))
                      (pick(r, 'crop', lang).isEmpty ? context.tr('ফসল উল্লেখ নেই', 'No crop') : pick(r, 'crop', lang), toNum(r['total']) ?? 0),
                  ],
                  format: (v) => money(v, lang),
                  emptyText: context.tr('এখনো কোনো খরচ নেই।', 'No expenses yet.'),
                ),
              ),
              SectionCard(
                title: context.tr('খাত অনুযায়ী খরচ', 'Cost by category'),
                child: BarList(
                  items: [for (final r in asMapList(summary['by_category'])) (pick(r, 'category', lang), toNum(r['total']) ?? 0)],
                  format: (v) => money(v, lang),
                  emptyText: context.tr('এখনো কোনো খরচ নেই।', 'No expenses yet.'),
                ),
              ),
              if (byHarvest.isNotEmpty)
                SectionCard(
                  title: context.tr('প্রতি ফসলের উৎপাদন খরচ', 'Cost per harvest'),
                  child: Column(children: [
                    for (final h in byHarvest)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(pick(h, 'crop', lang), style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${h['field_name'] ?? ''} · ${fmtNum(h['land_size'], lang)} ${label('landUnit', h['land_unit'], lang)}'),
                        trailing: Text(
                          '${money(h['total'], lang)}${h['cost_per_unit'] != null ? '\n${money(h['cost_per_unit'], lang)}/${label('unit', h['quantity_unit'], lang)}' : ''}',
                          textAlign: TextAlign.right,
                        ),
                      ),
                  ]),
                ),
            ]),
          );
        },
      ),
    );
  }
}

/// Create or edit a notebook's details. Pops with the saved notebook.
class NotebookFormScreen extends StatefulWidget {
  const NotebookFormScreen({super.key, this.notebook});
  final Map<String, dynamic>? notebook;

  @override
  State<NotebookFormScreen> createState() => _NotebookFormScreenState();
}

class _NotebookFormScreenState extends State<NotebookFormScreen> {
  late final Map<String, dynamic> _n = widget.notebook ?? {};
  late final _title = TextEditingController(text: (_n['title'] ?? '').toString());
  late final _year = TextEditingController(text: (_n['year'] ?? (widget.notebook == null ? DateTime.now().year : '')).toString());
  late final _notes = TextEditingController(text: (_n['notes'] ?? '').toString());
  late String _harvestId = (_n['harvest_id'] ?? '').toString();
  late String _cropId = (_n['crop_id'] ?? '').toString();
  late String _season = (_n['season'] ?? '').toString();
  List<Map<String, dynamic>> _harvests = [];
  bool _busy = false;
  Map<String, String> _errors = {};

  @override
  void initState() {
    super.initState();
    Api.get('/harvests', {'limit': 50}).then((r) {
      if (mounted) setState(() => _harvests = r.list);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _title.dispose();
    _year.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _errors = {};
    });
    final values = {
      'title': _title.text.trim(),
      'harvest_id': _harvestId,
      'crop_id': _harvestId.isEmpty ? _cropId : '',
      'season': _season,
      'year': _year.text.trim(),
      'notes': _notes.text.trim(),
    };
    try {
      final res = widget.notebook != null ? await Api.put('/notebooks/${_n['id']}', values) : await Api.post('/notebooks', values);
      if (!mounted) return;
      showToast(context, res.message);
      Navigator.pop(context, res.map);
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
    return Scaffold(
      appBar: AppBar(title: Text(widget.notebook != null ? context.tr('খাতার তথ্য', 'Notebook details') : context.tr('নতুন খরচের খাতা', 'New expense notebook'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        KTextField(controller: _title, label: context.tr('খাতার নাম', 'Notebook title'), hint: context.tr('যেমন: বোরো ধান ২০২৬', 'e.g. Boro rice 2026'), maxLength: 150, error: _errors['title']),
        SelectField(
          label: context.tr('কোন ফসলের রেকর্ডের সঙ্গে যুক্ত (ঐচ্ছিক)', 'Linked harvest record (optional)'),
          value: _harvestId,
          placeholder: context.tr('কোনোটির সঙ্গে নয়', 'None'),
          error: _errors['harvest_id'],
          options: [
            for (final h in _harvests)
              MapEntry('${h['id']}', '${pick(h, 'crop', lang)}${(h['field_name'] ?? '').toString().isNotEmpty ? ' — ${h['field_name']}' : ''} (${label('harvestStatus', h['status'], lang)})'),
          ],
          onChanged: (v) => setState(() => _harvestId = v),
        ),
        if (_harvestId.isEmpty)
          CropField(value: _cropId, label: context.tr('ফসল (ঐচ্ছিক)', 'Crop (optional)'), placeholder: context.tr('বেছে নিন', 'Choose'), onChanged: (v) => setState(() => _cropId = v)),
        Row(children: [
          Expanded(
            child: SelectField(
              label: context.tr('মৌসুম', 'Season'),
              value: _season,
              placeholder: context.tr('বেছে নিন', 'Choose'),
              options: labelOptions('season', lang),
              onChanged: (v) => setState(() => _season = v),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: KTextField(controller: _year, label: context.tr('বছর', 'Year'), keyboardType: TextInputType.number, error: _errors['year'])),
        ]),
        KTextField(controller: _notes, label: context.tr('নোট', 'Notes'), maxLines: 2, maxLength: 2000),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : Text(context.tr('সংরক্ষণ', 'Save')),
        ),
      ]),
    );
  }
}

class _Row {
  _Row({this.id, this.date = '', this.item = '', this.categoryId = '', this.quantity = '', this.unit = '', this.price = '', this.notes = ''});
  int? id;
  String date;
  String item;
  String categoryId;
  String quantity;
  String unit;
  String price;
  String notes;
  Map<String, String> errors = {};

  double get total {
    final q = quantity.isEmpty ? 1 : (double.tryParse(quantity) ?? 0);
    final p = double.tryParse(price) ?? 0;
    return (q * p * 100).roundToDouble() / 100;
  }

  _Row copy() => _Row(id: id, date: date, item: item, categoryId: categoryId, quantity: quantity, unit: unit, price: price, notes: notes);
}

/// The expense notebook itself (mirrors NotebookEditor.jsx), adapted for phones:
/// one numbered line per expense; tap a line to edit; "Save" stores all lines at once.
class NotebookEditorScreen extends StatefulWidget {
  const NotebookEditorScreen({super.key, required this.id});
  final int id;

  @override
  State<NotebookEditorScreen> createState() => _NotebookEditorScreenState();
}

class _NotebookEditorScreenState extends State<NotebookEditorScreen> {
  Map<String, dynamic>? _data;
  Object? _error;
  List<_Row> _rows = [];
  bool _dirty = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _numText(dynamic v) {
    final n = toNum(v);
    if (n == null) return '';
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  void _apply(Map<String, dynamic> data) {
    _data = data;
    _rows = [
      for (final r in asMapList(data['rows']))
        _Row(
          id: toInt(r['id']),
          date: (r['expense_date'] ?? '').toString(),
          item: (r['item_name'] ?? '').toString(),
          categoryId: (r['category_id'] ?? '').toString(),
          quantity: _numText(r['quantity']),
          unit: (r['unit'] ?? '').toString(),
          price: _numText(r['unit_price']),
          notes: (r['notes'] ?? '').toString(),
        ),
    ];
    _dirty = false;
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final res = await Api.get('/notebooks/${widget.id}');
      if (mounted) setState(() => _apply(res.map));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _editRow([int? index]) async {
    final row = index == null ? _Row(date: todayBD()) : _rows[index].copy();
    final result = await showModalBottomSheet<_Row>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RowSheet(row: row),
    );
    if (result == null) return;
    setState(() {
      if (index == null) {
        _rows.add(result);
      } else {
        _rows[index] = result;
      }
      _dirty = true;
    });
  }

  Future<void> _save() async {
    final lang = context.read<LangController>();
    setState(() => _saving = true);
    try {
      final payload = [
        for (final r in _rows)
          {
            if (r.id != null) 'id': r.id,
            'item_name': r.item,
            'category_id': r.categoryId,
            'quantity': r.quantity.isEmpty ? 1 : r.quantity,
            'unit': r.unit,
            'unit_price': r.price,
            'expense_date': r.date,
            'notes': r.notes,
          },
      ];
      final res = await Api.put('/notebooks/${widget.id}/rows', {'rows': payload});
      if (!mounted) return;
      setState(() => _apply(res.map));
      showToast(context, lang.tr('খাতা সংরক্ষণ হয়েছে।', 'Notebook saved.'));
    } on ApiException catch (e) {
      // Map "rows.3.unit_price" back to the lines.
      setState(() {
        for (final r in _rows) {
          r.errors = {};
        }
        e.errors.forEach((field, message) {
          final m = RegExp(r'^rows\.(\d+)\.(\w+)$').firstMatch(field);
          if (m != null) {
            final i = int.parse(m.group(1)!);
            if (i < _rows.length) _rows[i].errors[m.group(2)!] = message;
          }
        });
      });
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    return confirmDialog(context,
        message: context.trr('অসংরক্ষিত পরিবর্তন আছে। সংরক্ষণ না করে বের হবেন?', 'You have unsaved changes. Leave without saving?'),
        confirmText: context.trr('বের হন', 'Leave'));
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final lk = context.watch<Lookups>();
    if (_error != null) return Scaffold(appBar: AppBar(), body: ErrorView(error: _error!, onRetry: _load));
    if (_data == null) return Scaffold(appBar: AppBar(), body: const Loader());

    final nb = asMap(_data!['notebook']);
    final grand = _rows.fold<double>(0, (sum, r) => sum + r.total);
    String category(String id) {
      for (final c in lk.expenseCategories) {
        if ('${c['id']}' == id) return Lookups.name(c, lang);
      }
      return '—';
    }

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          setState(() => _dirty = false);
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(nb['title']?.toString() ?? ''),
          actions: [
            IconButton(
              tooltip: context.tr('খাতার তথ্য', 'Details'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final saved = await push<Map<String, dynamic>>(context, NotebookFormScreen(notebook: nb));
                if (saved != null) setState(() => _data = {..._data!, 'notebook': {...nb, ...saved}});
              },
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: context.tr('খরচ যোগ করুন', 'Add expense'),
          onPressed: () => _editRow(),
          child: const Icon(Icons.add),
        ),
        bottomNavigationBar: SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: KColors.border))),
            child: Row(children: [
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('সর্বমোট উৎপাদন খরচ', 'Total production cost'), style: const TextStyle(fontSize: 12, color: KColors.muted)),
                  Text(money(grand, lang), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: KColors.red)),
                ]),
              ),
              FilledButton.icon(
                onPressed: _saving || !_dirty ? null : _save,
                icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check),
                label: Text(context.tr('সংরক্ষণ', 'Save')),
              ),
            ]),
          ),
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 80), children: [
          if (_dirty) InfoBox(context.tr('অসংরক্ষিত পরিবর্তন আছে', 'Unsaved changes'), tone: Tone.amber),
          Card(
            color: const Color(0xFFFFFDF5),
            child: Column(children: [
              if (_rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(context.tr('এখনো কোনো খরচ লেখা হয়নি। + চেপে খরচ যোগ করুন (যেমন: ধানের বীজ)।', 'No expenses yet. Tap + to add one (e.g. rice seeds).'),
                      textAlign: TextAlign.center, style: const TextStyle(color: KColors.muted)),
                ),
              for (var i = 0; i < _rows.length; i++)
                Dismissible(
                  key: ObjectKey(_rows[i]),
                  direction: DismissDirection.endToStart,
                  background: Container(color: KColors.redSoft, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.delete_outline, color: KColors.red)),
                  onDismissed: (_) => setState(() {
                    _rows.removeAt(i);
                    _dirty = true;
                  }),
                  child: InkWell(
                    onTap: () => _editRow(i),
                    child: Container(
                      decoration: BoxDecoration(
                        border: const Border(bottom: BorderSide(color: Color(0xFFBFDBFE))),
                        color: _rows[i].errors.isNotEmpty ? KColors.redSoft : null,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(children: [
                        SizedBox(width: 28, child: Text(fmtNum(i + 1, lang), style: const TextStyle(color: KColors.red, fontWeight: FontWeight.w600))),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(_rows[i].item.isEmpty ? '—' : _rows[i].item, style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(
                              '${date(_rows[i].date, lang)} · ${category(_rows[i].categoryId)} · ${fmtNum(_rows[i].quantity.isEmpty ? 1 : _rows[i].quantity, lang)} ${_rows[i].unit} × ${fmtNum(_rows[i].price, lang)}',
                              style: const TextStyle(fontSize: 12, color: KColors.muted),
                            ),
                            if (_rows[i].errors.isNotEmpty) Text(_rows[i].errors.values.join(' · '), style: const TextStyle(fontSize: 12, color: KColors.red)),
                          ]),
                        ),
                        Text(money(_rows[i].total, lang), style: const TextStyle(fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
          if (_rows.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(context.tr('সারি মুছতে বাঁ দিকে টানুন।', 'Swipe a line left to delete it.'), style: const TextStyle(fontSize: 12, color: KColors.muted)),
            ),
          SectionCard(
            title: context.tr('খাত অনুযায়ী খরচ', 'Cost by category'),
            child: BarList(
              items: [for (final c in asMapList(_data!['by_category'])) (pick(c, 'category', lang), toNum(c['total']) ?? 0)],
              format: (v) => money(v, lang),
              emptyText: context.tr('সংরক্ষিত খরচ নেই।', 'No saved expenses.'),
            ),
          ),
        ]),
      ),
    );
  }
}

class _RowSheet extends StatefulWidget {
  const _RowSheet({required this.row});
  final _Row row;

  @override
  State<_RowSheet> createState() => _RowSheetState();
}

class _RowSheetState extends State<_RowSheet> {
  late final _Row r = widget.row;
  late final _item = TextEditingController(text: r.item);
  late final _qty = TextEditingController(text: r.quantity);
  late final _unit = TextEditingController(text: r.unit);
  late final _price = TextEditingController(text: r.price);
  late final _notes = TextEditingController(text: r.notes);

  @override
  void dispose() {
    for (final c in [_item, _qty, _unit, _price, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final lk = context.watch<Lookups>();
    final numKb = const TextInputType.numberWithOptions(decimal: true);
    final preview = _Row(quantity: _qty.text.trim(), price: _price.text.trim()).total;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.tr('খরচ', 'Expense'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          KTextField(controller: _item, label: context.tr('বিবরণ (কী কিনলেন)', 'Item'), hint: context.tr('যেমন: ধানের বীজ', 'e.g. Rice seeds'), maxLength: 150, error: r.errors['item_name']),
          SelectField(
            label: context.tr('খাত', 'Category'),
            value: r.categoryId,
            placeholder: '—',
            error: r.errors['category_id'],
            options: [for (final c in lk.expenseCategories) MapEntry('${c['id']}', Lookups.name(c, lang))],
            onChanged: (v) => setState(() => r.categoryId = v),
          ),
          DateField(label: context.tr('তারিখ', 'Date'), value: r.date, clearable: false, error: r.errors['expense_date'], onChanged: (v) => setState(() => r.date = v)),
          Row(children: [
            Expanded(child: KTextField(controller: _qty, label: context.tr('পরিমাণ', 'Qty'), hint: '1', keyboardType: numKb, error: r.errors['quantity'], onChanged: (_) => setState(() {}))),
            const SizedBox(width: 8),
            Expanded(child: KTextField(controller: _unit, label: context.tr('একক', 'Unit'), maxLength: 20)),
            const SizedBox(width: 8),
            Expanded(child: KTextField(controller: _price, label: context.tr('দর (৳)', 'Rate (৳)'), keyboardType: numKb, error: r.errors['unit_price'], onChanged: (_) => setState(() {}))),
          ]),
          KTextField(controller: _notes, label: context.tr('নোট', 'Note'), maxLength: 255),
          Text('${context.tr('মোট', 'Total')}: ${money(preview, lang)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              if (_item.text.trim().isEmpty && _price.text.trim().isEmpty) {
                Navigator.pop(context);
                return;
              }
              r
                ..item = _item.text.trim()
                ..quantity = _qty.text.trim()
                ..unit = _unit.text.trim()
                ..price = _price.text.trim()
                ..notes = _notes.text.trim()
                ..errors = {};
              Navigator.pop(context, r);
            },
            child: Text(context.tr('ঠিক আছে', 'Done')),
          ),
        ]),
      ),
    );
  }
}

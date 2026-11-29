import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_theme.dart';
import '../core/formatting.dart';
import '../core/language.dart';
import '../core/lookup_data.dart';

class KTextField extends StatelessWidget {
  const KTextField({
    super.key,
    required this.controller,
    required this.label,
    this.error,
    this.hint,
    this.helper,
    this.keyboardType,
    this.maxLines = 1,
    this.maxLength,
    this.obscure = false,
    this.enabled = true,
    this.suffix,
    this.onChanged,
    this.autofillHints,
  });

  final TextEditingController controller;
  final String label;
  final String? error;
  final String? hint;
  final String? helper;
  final TextInputType? keyboardType;
  final int maxLines;
  final int? maxLength;
  final bool obscure;
  final bool enabled;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: obscure ? 1 : maxLines,
        maxLength: maxLength,
        obscureText: obscure,
        enabled: enabled,
        onChanged: onChanged,
        autofillHints: autofillHints,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          helperText: helper,
          helperMaxLines: 2,
          errorText: error,
          errorMaxLines: 3,
          suffixIcon: suffix,
          counterText: '',
        ),
      ),
    );
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, required this.label, this.error, this.onChanged, this.autofillHints});
  final TextEditingController controller;
  final String label;
  final String? error;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofillHints;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    return KTextField(
      controller: widget.controller,
      label: widget.label,
      error: widget.error,
      obscure: !_show,
      onChanged: widget.onChanged,
      autofillHints: widget.autofillHints,
      suffix: IconButton(
        tooltip: _show ? context.tr('পাসওয়ার্ড লুকান', 'Hide password') : context.tr('পাসওয়ার্ড দেখুন', 'Show password'),
        icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
        onPressed: () => setState(() => _show = !_show),
      ),
    );
  }
}

/// Dropdown over string values. `placeholder` adds an empty choice ('' value).
class SelectField extends StatelessWidget {
  const SelectField({super.key, required this.label, required this.value, required this.options, required this.onChanged, this.placeholder, this.error});

  final String label;
  final String value;
  final List<MapEntry<String, String>> options;
  final ValueChanged<String> onChanged;
  final String? placeholder;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final items = <DropdownMenuItem<String>>[
      if (placeholder != null) DropdownMenuItem(value: '', child: Text(placeholder!, style: const TextStyle(color: KColors.muted))),
      for (final o in options) DropdownMenuItem(value: o.key, child: Text(o.value, overflow: TextOverflow.ellipsis)),
    ];
    final known = items.any((i) => i.value == value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        key: ValueKey('$label|$value|${options.length}'),
        initialValue: known ? value : (placeholder != null ? '' : null),
        isExpanded: true,
        items: items,
        onChanged: (v) => onChanged(v ?? ''),
        decoration: InputDecoration(labelText: label, errorText: error),
      ),
    );
  }
}

/// Read-only field that opens a date picker. Value is "YYYY-MM-DD" or ''.
class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged, this.error, this.helper, this.first, this.clearable = true});
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final String? error;
  final String? helper;
  final DateTime? first;
  final bool clearable;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () async {
          final firstDate = first ?? DateTime(2000);
          var initial = DateTime.tryParse(value) ?? DateTime.now();
          if (initial.isBefore(firstDate)) initial = firstDate;
          final picked = await showDatePicker(context: context, initialDate: initial, firstDate: firstDate, lastDate: DateTime(2100));
          if (picked != null) onChanged(ymd(picked));
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            errorText: error,
            helperText: helper,
            helperMaxLines: 2,
            suffixIcon: value.isNotEmpty && clearable
                ? IconButton(icon: const Icon(Icons.close), onPressed: () => onChanged(''))
                : const Icon(Icons.calendar_today_outlined, size: 20),
          ),
          isEmpty: value.isEmpty,
          child: Text(value.isEmpty ? '' : date(value, lang)),
        ),
      ),
    );
  }
}

/// Field that opens a searchable list in a bottom sheet.
class PickerField extends StatelessWidget {
  const PickerField({super.key, required this.label, required this.value, required this.options, required this.onChanged, this.placeholder, this.error});

  final String label;
  final String value;
  final List<MapEntry<String, String>> options;
  final ValueChanged<String> onChanged;
  final String? placeholder;
  final String? error;

  @override
  Widget build(BuildContext context) {
    String? current;
    for (final o in options) {
      if (o.key == value) current = o.value;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () async {
          final picked = await showModalBottomSheet<String>(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (_) => _PickerSheet(title: label, options: options, placeholder: placeholder),
          );
          if (picked != null) onChanged(picked);
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, errorText: error, suffixIcon: const Icon(Icons.arrow_drop_down)),
          isEmpty: current == null && placeholder == null,
          child: Text(current ?? placeholder ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: current == null ? KColors.muted : null)),
        ),
      ),
    );
  }
}

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({required this.title, required this.options, this.placeholder});
  final String title;
  final List<MapEntry<String, String>> options;
  final String? placeholder;

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = widget.options.where((o) => q.isEmpty || o.value.toLowerCase().contains(q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: '${widget.title}...'),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Expanded(
            child: ListView(children: [
              if (widget.placeholder != null && q.isEmpty)
                ListTile(title: Text(widget.placeholder!, style: const TextStyle(color: KColors.muted)), onTap: () => Navigator.pop(context, '')),
              for (final o in list) ListTile(title: Text(o.value), onTap: () => Navigator.pop(context, o.key)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Division -> District -> Upazila (mirrors LocationFields.jsx).
class LocationFields extends StatefulWidget {
  const LocationFields({super.key, required this.districtId, required this.onDistrict, this.upazila, this.districtError});

  final String districtId;
  final ValueChanged<String> onDistrict;
  final TextEditingController? upazila;
  final String? districtError;

  @override
  State<LocationFields> createState() => _LocationFieldsState();
}

class _LocationFieldsState extends State<LocationFields> {
  String _division = '';

  @override
  Widget build(BuildContext context) {
    final lk = context.watch<Lookups>();
    final lang = context.lang;
    final current = lk.district(widget.districtId);
    final divisionId = current != null ? '${current['division_id']}' : _division;
    return Column(children: [
      SelectField(
        label: context.tr('বিভাগ', 'Division'),
        value: divisionId,
        placeholder: context.tr('সব বিভাগ', 'All divisions'),
        options: [for (final d in lk.divisions) MapEntry('${d['id']}', Lookups.name(d, lang))],
        onChanged: (v) {
          setState(() => _division = v);
          widget.onDistrict('');
        },
      ),
      PickerField(
        label: context.tr('জেলা', 'District'),
        value: widget.districtId,
        error: widget.districtError,
        placeholder: context.tr('জেলা বেছে নিন', 'Choose district'),
        options: [for (final d in lk.districtsOf(divisionId, lang)) MapEntry('${d['id']}', Lookups.name(d, lang))],
        onChanged: widget.onDistrict,
      ),
      if (widget.upazila != null)
        KTextField(controller: widget.upazila!, label: context.tr('উপজেলা', 'Upazila'), hint: context.tr('যেমন: শিবগঞ্জ', 'e.g. Shibganj'), maxLength: 80),
    ]);
  }
}

/// Crop picker (searchable), optionally limited to one category.
class CropField extends StatelessWidget {
  const CropField({super.key, required this.value, required this.onChanged, this.label, this.placeholder, this.error, this.categoryId});
  final String value;
  final ValueChanged<String> onChanged;
  final String? label;
  final String? placeholder;
  final String? error;
  final String? categoryId;

  @override
  Widget build(BuildContext context) {
    final lk = context.watch<Lookups>();
    final lang = context.lang;
    return PickerField(
      label: label ?? context.tr('ফসল', 'Crop'),
      value: value,
      error: error,
      placeholder: placeholder,
      options: [for (final c in lk.cropsOf(categoryId)) MapEntry('${c['id']}', Lookups.name(c, lang))],
      onChanged: onChanged,
    );
  }
}

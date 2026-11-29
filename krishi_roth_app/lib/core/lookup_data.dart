import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'formatting.dart';

/// Lists loaded once from /meta/lookups: divisions, districts, crop categories,
/// crops and expense categories (mirrors LookupsContext.jsx).
class Lookups extends ChangeNotifier {
  List<Map<String, dynamic>> divisions = [];
  List<Map<String, dynamic>> districts = [];
  List<Map<String, dynamic>> cropCategories = [];
  List<Map<String, dynamic>> crops = [];
  List<Map<String, dynamic>> expenseCategories = [];

  bool loading = false;
  ApiException? error;
  bool get loaded => districts.isNotEmpty;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final d = (await Api.get('/meta/lookups')).map;
      divisions = asMapList(d['divisions']);
      districts = asMapList(d['districts']);
      cropCategories = asMapList(d['crop_categories']);
      crops = asMapList(d['crops']);
      expenseCategories = asMapList(d['expense_categories']);
    } on ApiException catch (e) {
      error = e;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  static String name(Map<String, dynamic>? row, String lang) =>
      row == null ? '' : ((lang == 'en' ? row['name_en'] : row['name_bn']) ?? row['name_bn'] ?? row['name_en'] ?? '').toString();

  Map<String, dynamic>? _find(List<Map<String, dynamic>> list, dynamic id) {
    if (id == null || id == '') return null;
    final want = toInt(id);
    for (final row in list) {
      if (toInt(row['id']) == want) return row;
    }
    return null;
  }

  Map<String, dynamic>? crop(dynamic id) => _find(crops, id);
  Map<String, dynamic>? district(dynamic id) => _find(districts, id);

  List<Map<String, dynamic>> districtsOf(dynamic divisionId, String lang) {
    final list = districts.where((d) => divisionId == null || divisionId == '' || toInt(d['division_id']) == toInt(divisionId)).toList();
    list.sort((a, b) => name(a, lang).compareTo(name(b, lang)));
    return list;
  }

  List<Map<String, dynamic>> cropsOf(dynamic categoryId) =>
      crops.where((c) => categoryId == null || categoryId == '' || toInt(c['category_id']) == toInt(categoryId)).toList();
}

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

/// Bengali-first language switch (mirrors LanguageContext.jsx).
class LangController extends ChangeNotifier {
  static const _key = 'kr_lang';

  String _lang = 'bn';
  String get lang => _lang;
  bool get isEn => _lang == 'en';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _lang = prefs.getString(_key) ?? 'bn';
    Api.language = _lang;
  }

  Future<void> setLang(String value) async {
    if (value != 'bn' && value != 'en') return;
    _lang = value;
    Api.language = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, value);
  }

  void toggle() => setLang(isEn ? 'bn' : 'en');

  String tr(String bn, String en) => isEn ? en : bn;
}

extension LangContext on BuildContext {
  /// Rebuilds when the language changes.
  String get lang => watch<LangController>().lang;
  String tr(String bn, String en) => watch<LangController>().tr(bn, en);

  /// For callbacks (does not subscribe to changes).
  String trr(String bn, String en) => read<LangController>().tr(bn, en);
}

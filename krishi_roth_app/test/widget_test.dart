import 'package:flutter_test/flutter_test.dart';
import 'package:krishi_roth/core/formatting.dart';
import 'package:krishi_roth/core/value_labels.dart';

void main() {
  test('numbers use South Asian grouping and Bengali digits', () {
    expect(fmtNum(1234567.5, 'en'), '12,34,567.5');
    expect(fmtNum(1234567.5, 'bn'), '১২,৩৪,৫৬৭.৫');
    expect(fmtNum('250.00', 'en'), '250');
    expect(money(1500, 'bn'), '৳ ১,৫০০');
    expect(fmtNum(null, 'en'), '—');
  });

  test('dates are shown in Bangladesh time', () {
    expect(date('2026-06-05', 'en'), '5 Jun 2026');
    expect(date('2026-06-05 23:30:00', 'en'), '5 Jun 2026');
  });

  test('labels and picking the language column', () {
    expect(label('unit', 'maund', 'bn'), 'মণ');
    expect(label('unit', 'maund', 'en'), 'maund');
    expect(pick({'crop_bn': 'ধান', 'crop_en': 'Rice'}, 'crop', 'en'), 'Rice');
    expect(pick({'crop_bn': 'ধান'}, 'crop', 'en'), 'ধান');
  });
}

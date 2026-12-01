import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Set<String> _keys(String path) =>
    (jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>)
        .keys
        .where((k) => !k.startsWith('@'))
        .toSet();

void main() {
  test('English, Arabic and Russian have exactly the same keys', () {
    final en = _keys('lib/l10n/app_en.arb');
    final ar = _keys('lib/l10n/app_ar.arb');
    final ru = _keys('lib/l10n/app_ru.arb');
    expect(ar.difference(en), isEmpty, reason: 'only in Arabic');
    expect(ru.difference(en), isEmpty, reason: 'only in Russian');
    expect(en.difference(ar), isEmpty, reason: 'missing in Arabic');
    expect(en.difference(ru), isEmpty, reason: 'missing in Russian');
  });
}

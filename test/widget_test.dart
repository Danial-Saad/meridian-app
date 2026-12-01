import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    expect(const MeridianApp(), isNotNull);
  });
}

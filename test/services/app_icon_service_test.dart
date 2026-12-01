import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/services/app_icon_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('switching the launcher icon never throws without the Android host',
      () async {
    await AppIconService.apply(pink: true);
    await AppIconService.apply(pink: false);
  });
}

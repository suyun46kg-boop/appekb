import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ekbkyrgyzdar/services/moderation_service.dart';
import 'package:ekbkyrgyzdar/services/push_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('guest reporter id is stable per device', () async {
    SharedPreferences.setMockInitialValues({});
    final a = await ModerationService.anonReporterId();
    final b = await ModerationService.anonReporterId();
    expect(a, startsWith('anon_'));
    expect(b, a);
  });

  test('push route gets a leading slash', () {
    expect(PushNotificationService.normalizeRoute('pagpage?idproductpage=1'),
        '/pagpage?idproductpage=1');
    expect(PushNotificationService.normalizeRoute('/'), '/');
  });

  test('guest has no blocked sellers, feed is unchanged', () {
    final items = [
      {'id': '1', 'user_id': 'u1'},
      {'id': '2', 'user_id': 'u2'},
    ];
    expect(ModerationService.withoutBlocked(items), items);
    expect(ModerationService.isFromBlockedSeller('not a map'), isFalse);
  });
}

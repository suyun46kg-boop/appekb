import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/services/share_links.dart';

void main() {
  test('invite text has the download link in both languages', () {
    for (final lang in ['ky', 'ru']) {
      expect(ekbInviteText(lang), contains(kAppDownloadLink));
    }
  });

  test('russian for ru, kyrgyz otherwise', () {
    expect(ekbInviteText('ru'), startsWith('Привет'));
    expect(ekbInviteText('ky'), startsWith('Салам'));
  });
}

import 'package:countdown_todo/features/health/huawei/htc_capture_script.dart';
import 'package:countdown_todo/features/health/huawei/htc_credentials.dart';
import 'package:countdown_todo/features/health/huawei/htc_credentials_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HtcCredentials', () {
    test('isValid is case-insensitive for required headers', () {
      final creds = HtcCredentials(
        headers: {
          'AUTHORIZATION': 'Bearer token-123',
          'X-Client-Id': 'client-abc',
        },
        pageUrl: 'https://health.cloud.huawei.com/TrainingCamp#/dashboard',
        capturedAt: DateTime.utc(2026, 12, 23, 12, 0),
      );
      expect(creds.isValid, isTrue);
      expect(creds.header('authorization'), 'Bearer token-123');
      expect(creds.header('x-client-id'), 'client-abc');
      expect(creds.header('x-version'), isNull);
    });

    test('isValid is false when required header is missing or blank', () {
      final missingClient = HtcCredentials(
        headers: {'Authorization': 'Bearer only-auth'},
        capturedAt: DateTime.utc(2026, 12, 23),
      );
      final blankAuth = HtcCredentials(
        headers: {'authorization': '   ', 'x-client-id': 'abc'},
        capturedAt: DateTime.utc(2026, 12, 23),
      );
      expect(missingClient.isValid, isFalse);
      expect(blankAuth.isValid, isFalse);
    });

    test('toJson / fromJson round-trip preserves fields', () {
      final original = HtcCredentials(
        headers: {
          'Authorization': 'Bearer xyz',
          'x-client-id': 'cid',
          'x-version': '1.0',
        },
        pageUrl: 'https://health.cloud.huawei.com/TrainingCamp#/records',
        capturedAt: DateTime.fromMillisecondsSinceEpoch(1766491200000),
      );
      final restored = HtcCredentials.fromJson(original.toJson());
      expect(restored.isValid, isTrue);
      expect(restored.headers, original.headers);
      expect(restored.pageUrl, original.pageUrl);
      expect(
        restored.capturedAt.millisecondsSinceEpoch,
        original.capturedAt.millisecondsSinceEpoch,
      );
    });
  });

  group('HtcSavedAccount & autofill script', () {
    test('HtcSavedAccount round-trips via JSON and validates', () {
      const valid = HtcSavedAccount(account: '13800138000', password: r'p"w\d!');
      expect(valid.isValid, isTrue);
      final restored = HtcSavedAccount.fromJson(valid.toJson());
      expect(restored.account, valid.account);
      expect(restored.password, valid.password);
      expect(const HtcSavedAccount(account: ' ', password: 'x').isValid, isFalse);
      expect(const HtcSavedAccount(account: 'a', password: '').isValid, isFalse);
    });

    test('buildHtcAutofillScript safely JSON-escapes quotes and backslashes', () {
      final script = buildHtcAutofillScript(
        account: 'user"name\\test',
        password: "p'a\"s\\s\nword",
        overwrite: true,
      );
      expect(script, contains(r'"user\"name\\test"'));
      expect(script, contains(r'''"p'a\"s\\s\nword"'''));
      expect(script, contains('var OVERWRITE = true;'));
      expect(script, contains("dispatchEvent(new Event('input'"));
      expect(script, isNot(contains('__cdtAutoLoginClicked')));

      final autoScript = buildHtcAutofillScript(
        account: 'u',
        password: 'p',
        autoSubmit: true,
      );
      expect(autoScript, contains('__cdtAutoLoginClicked'));
      expect(autoScript, contains('click_login_btn'));
    });
  });
}

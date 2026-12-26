import 'package:countdown_todo/features/health/huawei/htc_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HtcClient URL & timezone helpers', () {
    test('makeUri encodes plus sign as %2B', () {
      final uri = HtcClient.makeUri(
        '${HtcClient.baseUrl}/athleticPerformance/latest',
        const [('timeZone', '+0800')],
      );
      expect(uri.toString(), contains('timeZone=%2B0800'));
    });

    test('localTimezoneOffset matches +HHMM / -HHMM format', () {
      final offset = HtcClient.localTimezoneOffset(DateTime.utc(2026, 12, 23));
      expect(offset, matches(RegExp(r'^[+-]\d{4}$')));
    });

    test('formatDayRange formats YYYYMMDD bounds', () {
      final (start, end) = HtcClient.formatDayRange(
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 23),
      );
      expect(start, '20261201');
      expect(end, '20261223');
    });
  });
}

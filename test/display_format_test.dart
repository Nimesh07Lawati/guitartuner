import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/utils/display_format.dart';

void main() {
  group('durations', () {
    test('seconds are padded and minutes are not', () {
      expect(formatClipDuration(const Duration(seconds: 7)), '0:07');
      expect(formatClipDuration(const Duration(seconds: 70)), '1:10');
      expect(formatClipDuration(Duration.zero), '0:00');
    });

    test('an hour switches to three parts', () {
      expect(
        formatClipDuration(
          const Duration(hours: 1, minutes: 2, seconds: 3),
        ),
        '1:02:03',
      );
    });

    test('a negative duration reads as zero rather than as nonsense', () {
      // The video player reports an odd position occasionally; it must not
      // render as '-0:-1'.
      expect(formatClipDuration(const Duration(seconds: -5)), '0:00');
    });
  });

  group('sizes', () {
    test('bytes below a kilobyte are left alone', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(999), '999 B');
    });

    test('scales up through the decimal units', () {
      expect(formatBytes(1000), '1.0 kB');
      expect(formatBytes(60 * 1000 * 1000), '60 MB');
      expect(formatBytes(1200 * 1000 * 1000), '1.2 GB');
    });

    test('drops the decimal once it stops telling you anything', () {
      expect(formatBytes(482300000), '482 MB');
    });
  });

  group('dates', () {
    test('this year leaves the year out', () {
      expect(
        formatClipDate(
          DateTime(2026, 12, 9, 14, 30),
          today: DateTime(2026, 12, 9),
        ),
        '9 Dec, 14:30',
      );
    });

    test('another year includes it', () {
      expect(
        formatClipDate(
          DateTime(2025, 3, 4, 9, 5),
          today: DateTime(2026, 12, 9),
        ),
        '4 Mar 2025, 09:05',
      );
    });
  });
}

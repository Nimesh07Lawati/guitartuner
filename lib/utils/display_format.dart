/// Short formatters shared by the capture and library screens, so a
/// duration or a file size is written the same way everywhere.
library;

/// `0:07`, or `1:02:03` once there is an hour to show.
///
/// Minutes are not zero-padded at the front because a clip is normally
/// seconds long and `0:07` reads better than `00:07`; the hour case pads
/// them because `1:2:03` does not.
String formatClipDuration(Duration duration) {
  final total = duration.isNegative ? Duration.zero : duration;
  final hours = total.inHours;
  final minutes = total.inMinutes.remainder(60);
  final seconds = total.inSeconds.remainder(60);

  final paddedSeconds = seconds.toString().padLeft(2, '0');
  if (hours == 0) return '$minutes:$paddedSeconds';

  return '$hours:${minutes.toString().padLeft(2, '0')}:$paddedSeconds';
}

/// `48 MB`, `1.2 GB`.
///
/// Decimal units, matching what both phone OSes show in their own storage
/// screens — a number here that disagrees with the one in Settings would
/// just look wrong.
String formatBytes(int bytes) {
  if (bytes < 1000) return '$bytes B';

  const units = ['kB', 'MB', 'GB', 'TB'];
  var value = bytes / 1000;
  var unit = 0;

  while (value >= 1000 && unit < units.length - 1) {
    value /= 1000;
    unit++;
  }

  // One decimal place only while it tells you something: 1.2 GB is useful,
  // 482.3 MB is noise.
  final digits = value < 10 ? 1 : 0;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

const List<String> _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// `9 Dec, 14:30`, with the year added once it is not this one.
String formatClipDate(DateTime when, {DateTime? today}) {
  final now = today ?? DateTime.now();
  final time = '${when.hour.toString().padLeft(2, '0')}:'
      '${when.minute.toString().padLeft(2, '0')}';
  final date = '${when.day} ${_monthNames[when.month - 1]}';

  return when.year == now.year ? '$date, $time' : '$date ${when.year}, $time';
}

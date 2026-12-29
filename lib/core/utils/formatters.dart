String formatCount(int value) {
  if (value < 0) return '0';
  if (value < 10000) return '$value';
  if (value < 100000000) {
    final wan = value / 10000;
    return '${_trimDecimal(wan)} 万';
  }
  final yi = value / 100000000;
  return '${_trimDecimal(yi)} 亿';
}

String _trimDecimal(double value) {
  final fixed = value >= 100
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

String formatDuration(int milliseconds) {
  final seconds = milliseconds / 1000;
  if (seconds < 60) {
    final text = seconds.toStringAsFixed(seconds < 10 ? 1 : 0);
    return '$text 秒';
  }
  final minutes = seconds ~/ 60;
  final remain = (seconds % 60).round();
  return '$minutes 分 $remain 秒';
}

String formatDate(DateTime? date) {
  if (date == null) return '';
  final local = date.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}

String formatDateTime(DateTime? date) {
  if (date == null) return '';
  final local = date.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
}

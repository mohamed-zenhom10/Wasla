String? formatPickupTime(dynamic value) {
  DateTime? parsed;
  if (value is DateTime) {
    parsed = value;
  } else if (value is String) {
    parsed = DateTime.tryParse(value);
  }
  if (parsed == null) return null;
  final local = parsed.toLocal();
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${twoDigits(local.month)}-${twoDigits(local.day)} '
      '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
}

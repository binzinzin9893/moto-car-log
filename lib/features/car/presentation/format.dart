/// Small display formatters. Money/date shapes come from the country
/// pack conceptually (VN: VND with dot thousands, dd/MM/yyyy); kept as
/// pure functions so they are trivially testable.
String formatMoney(double value) {
  final rounded = value.round();
  final digits = rounded.abs().toString();
  final buffer = StringBuffer();
  if (rounded < 0) {
    buffer.write('-');
  }
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

String formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

String formatNumber(double value, {int decimals = 1}) {
  if (value == value.roundToDouble()) {
    return formatMoney(value);
  }
  return value.toStringAsFixed(decimals).replaceAll('.', ',');
}

double? parseNumber(String text) {
  // Vietnamese number entry: dot = thousands separator, comma = decimal.
  var cleaned = text.trim();
  if (cleaned.contains(',')) {
    cleaned = cleaned.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(cleaned)) {
    cleaned = cleaned.replaceAll('.', '');
  }
  if (cleaned.isEmpty) {
    return null;
  }
  return double.tryParse(cleaned);
}

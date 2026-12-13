int? parseInventoryMinorAmount(String input, int digits) {
  final normalized = input.trim().replaceAll(',', '').replaceAll(' ', '');
  if (!RegExp(r'^\d+(?:\.\d+)?$').hasMatch(normalized)) return null;
  final parts = normalized.split('.');
  if (parts.first.length > 13) return null;
  if (parts.length == 2 && parts[1].length > digits) return null;
  final scale = _scale(digits);
  final fraction = parts.length == 1
      ? 0
      : int.parse(parts[1].padRight(digits, '0'));
  final whole = int.tryParse(parts.first);
  if (whole == null) return null;
  final result = whole * scale + fraction;
  return result.isFinite && result <= 1000000000000 ? result : null;
}

int _scale(int digits) {
  var scale = 1;
  for (var i = 0; i < digits.clamp(0, 4); i++) {
    scale *= 10;
  }
  return scale;
}

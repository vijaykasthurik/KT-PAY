/// Integer-paise money helpers. Never uses double for money calculations.
class Money {
  Money._();

  static const int minRupees = 1;
  static const int maxRupees = 100000;

  /// Parse user-entered whole rupee digits. Returns null if empty or invalid.
  static int? parseWholeRupees(String raw) {
    final cleaned = raw.trim().replaceAll(',', '');
    if (cleaned.isEmpty) return null;
    if (!RegExp(r'^\d+$').hasMatch(cleaned)) return null;
    final value = int.tryParse(cleaned);
    if (value == null || value < minRupees || value > maxRupees) return null;
    return value;
  }

  /// Format integer rupees with Indian comma grouping (e.g. 100000 -> "1,00,000").
  static String formatIndianInteger(int value) {
    final isNeg = value < 0;
    final digits = value.abs().toString();
    if (digits.length <= 3) {
      return isNeg ? '-$digits' : digits;
    }
    final lastThree = digits.substring(digits.length - 3);
    final rest = digits.substring(0, digits.length - 3);
    final buf = StringBuffer();
    for (var i = 0; i < rest.length; i++) {
      final posFromRight = rest.length - i;
      buf.write(rest[i]);
      if (posFromRight > 1 && posFromRight % 2 == 1) {
        buf.write(',');
      }
    }
    final result = '${buf.toString()},$lastThree';
    return isNeg ? '-$result' : result;
  }

  /// Format integer paise as exact 2-decimal string without commas or symbol.
  /// E.g. 25001 -> "250.01", 10000 -> "100.00".
  static String formatPaisePlain(int paise) {
    final abs = paise.abs();
    final rupees = abs ~/ 100;
    final rem = abs % 100;
    final sign = paise < 0 ? '-' : '';
    return '$sign$rupees.${rem.toString().padLeft(2, '0')}';
  }

  /// Format integer paise with ₹ symbol and Indian commas (e.g. 125001 -> "₹1,250.01").
  static String formatPaise(int paise) {
    final abs = paise.abs();
    final rupees = abs ~/ 100;
    final rem = abs % 100;
    final sign = paise < 0 ? '-' : '';
    return '$sign₹${formatIndianInteger(rupees)}.${rem.toString().padLeft(2, '0')}';
  }

  /// Format integer rupees with ₹ symbol and Indian commas (e.g. 1000 -> "₹1,000").
  static String formatRupees(int rupees) {
    return '₹${formatIndianInteger(rupees)}';
  }

  /// Split integer paise into rupee text ("₹250") and paisa suffix (".01").
  static (String rupeesPart, String paisePart) splitPaiseDisplay(int paise) {
    final abs = paise.abs();
    final rupees = abs ~/ 100;
    final rem = abs % 100;
    final sign = paise < 0 ? '-' : '';
    return (
      '$sign₹${formatIndianInteger(rupees)}',
      '.${rem.toString().padLeft(2, '0')}',
    );
  }
}

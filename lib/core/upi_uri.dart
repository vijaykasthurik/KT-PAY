import 'money.dart';

/// Hand-built UPI payment URI generator following exact spec rules:
/// `upi://pay?pa=<upiId>&pn=<payeeName>&am=<250.01>&cu=INR&tn=<note>`
///
/// - Encodes pn and tn with Uri.encodeComponent (spaces become %20, NOT +).
/// - Leaves '@' in pa unencoded.
/// - Formats am with exactly two decimals from integer paise.
class UpiUri {
  UpiUri._();

  /// Build short transaction note: "KT" + 4 alphanumeric chars of orderId.
  static String buildNote(String orderId) {
    final cleaned = orderId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final suffix = cleaned.length >= 4 ? cleaned.substring(0, 4) : cleaned.padRight(4, '0');
    return 'KT$suffix';
  }

  /// Build UPI payment URI string strictly by hand.
  static String build({
    required String upiId,
    required String payeeName,
    required int amountPaise,
    required String orderId,
  }) {
    if (amountPaise <= 0) {
      throw ArgumentError.value(amountPaise, 'amountPaise', 'Must be positive');
    }
    final pa = _encodeUpiId(upiId.trim());
    final pn = Uri.encodeComponent(payeeName.trim());
    final am = Money.formatPaisePlain(amountPaise);
    final tn = Uri.encodeComponent(buildNote(orderId));
    return 'upi://pay?pa=$pa&pn=$pn&am=$am&cu=INR&tn=$tn';
  }

  /// Encode payee address while explicitly keeping '@' unencoded.
  static String _encodeUpiId(String raw) {
    return raw.split('@').map(Uri.encodeComponent).join('@');
  }
}

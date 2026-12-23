// Copy this file to lib/config.dart and fill in your real values before building.
class AppConfig {
  static const String upiId = 'REPLACE_WITH_UPI_ID@bank';
  static const String payeeName = 'REPLACE_WITH_PAYEE_NAME';
  static const String backendUrl =
      'https://script.google.com/macros/s/REPLACE_WITH_DEPLOYMENT_ID/exec';
  static const String appKey = 'REPLACE_WITH_64_HEX_CHARACTER_RANDOM_KEY';

  static bool get isValid {
    return _isSet(upiId) &&
        upiId.contains('@') &&
        _isSet(payeeName) &&
        _isSet(backendUrl) &&
        backendUrl.startsWith('https://script.google.com/macros/s/') &&
        backendUrl.endsWith('/exec') &&
        appKey.length == 64 &&
        RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(appKey);
  }

  static bool _isSet(String value) {
    final v = value.trim();
    return v.isNotEmpty &&
        !v.contains('PENDING') &&
        !v.contains('REPLACE') &&
        !v.contains('EXAMPLE');
  }
}

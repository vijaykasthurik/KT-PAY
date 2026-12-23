/// All user-facing strings in one place so Tamil (ta) can be added easily later.
class AppStrings {
  AppStrings._();

  static const String appName = 'KT Pay';
  static const String shopFullName = 'Kumar Tractors Pay';
  static const String shopShortName = 'Kumar Tractors';
  static const String introTitle = 'KUMAR TRACTORS';
  static const String introSubtitle = 'PAYMENT PLATFORM';
  static const String rupeeSymbol = '₹';

  // Config error
  static const String configErrorTitle = 'App configuration error';
  static const String configErrorBody =
      'This build is missing required shop settings. Please install the official release APK.';

  // Connectivity indicator (text shown only when offline)
  static const String offlineBadge = 'Offline';

  // Stage 1: Amount entry
  static const String enterAmountLabel = 'Enter amount';
  static const String createQrButton = 'Create QR';
  static const String amountRangeHint = '₹1 to ₹1,00,000';
  static const String wholeRupeesOnly = 'Whole rupees only';

  // Stage 2: Creating
  static const String creatingQr = 'Preparing QR…';

  // Stage 3: QR / Waiting
  static const String waitingForPayment = 'Waiting for payment';
  static const String scanToPay = 'Scan with any UPI app';
  static const String cancelButton = 'Cancel';
  static const String cancelingButton = 'Cancelling…';
  static const String refPrefix = 'Ref';

  // Stage 4: Success
  static const String receivedLabel = 'Received';
  static const String paymentReceived = 'Payment received';
  static const String tapToContinue = 'Tap for new payment';

  // Stage 5: Not confirmed
  static const String notConfirmedMessage =
      'Payment not confirmed yet. Check the bank app before giving the goods.';
  static const String checkAgainButton = 'Check again';
  static const String newPaymentButton = 'New payment';
  static const String checkingStatus = 'Checking…';

  // Stage 6: Error / Offline
  static const String offlineTitle = 'No internet connection';
  static const String offlineMessage =
      'Check your mobile data or Wi-Fi and try again.';
  static const String serverErrorTitle = 'Could not reach server';
  static const String serverErrorDefault =
      'Something went wrong while contacting the server. Please try again.';
  static const String retryButton = 'Retry';
  static const String backButton = 'Back';

  // Late confirmation banner
  static String latePaymentConfirmed(String amount) =>
      'Received: $amount confirmed';

  // Recent payments section
  static const String recentPaymentsTitle = 'Recent payments';
  static const String todayReceivedLabel = "Today's total";
  static const String todayLabel = 'Today';
  static const String yesterdayLabel = 'Yesterday';
  static String paymentCount(int count) =>
      count == 1 ? '1 payment' : '$count payments';

  static const String customerFallback = 'Customer';
  static const String statusReceived = 'Received';
  static const String statusWaiting = 'Waiting';
  static const String statusUnconfirmed = 'Not confirmed yet';
  static const String statusCancelled = 'Cancelled';

  static const String emptyHistoryTitle = 'Ready for your first payment';
  static const String emptyHistoryBody =
      'Enter an amount above and tap Create QR.';

  // Payment details inline expansion
  static const String detailsTime = 'Time';
  static const String detailsPayer = 'Payer';
  static const String detailsUpiRef = 'UPI Ref No.';
  static const String detailsStatus = 'Status';
}

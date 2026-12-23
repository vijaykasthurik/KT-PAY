import 'package:flutter_test/flutter_test.dart';
import 'package:kt_pay/core/money.dart';
import 'package:kt_pay/core/upi_uri.dart';
import 'package:kt_pay/data/backend_client.dart';

void main() {
  group('Money helpers', () {
    test('parseWholeRupees validates 1..100000 whole rupees only', () {
      expect(Money.parseWholeRupees(''), isNull);
      expect(Money.parseWholeRupees('0'), isNull);
      expect(Money.parseWholeRupees('1'), 1);
      expect(Money.parseWholeRupees('250'), 250);
      expect(Money.parseWholeRupees('100000'), 100000);
      expect(Money.parseWholeRupees('100001'), isNull);
      expect(Money.parseWholeRupees('250.01'), isNull);
      expect(Money.parseWholeRupees('-10'), isNull);
      expect(Money.parseWholeRupees('abc'), isNull);
    });

    test('formatPaise uses integer math, Indian commas, and exact 2 decimals', () {
      expect(Money.formatPaise(1001), '₹10.01');
      expect(Money.formatPaise(25001), '₹250.01');
      expect(Money.formatPaise(125000), '₹1,250.00');
      expect(Money.formatPaise(10000001), '₹1,00,000.01');
      expect(Money.formatPaisePlain(25001), '250.01');
      expect(Money.formatPaisePlain(10000), '100.00');
    });

    test('splitPaiseDisplay separates rupee and paisa parts accurately', () {
      final (r, p) = Money.splitPaiseDisplay(125005);
      expect(r, '₹1,250');
      expect(p, '.05');
    });
  });

  group('UpiUri builder', () {
    test('encodes spaces as %20, keeps @ unencoded, exact 2 decimals', () {
      final uri = UpiUri.build(
        upiId: 'vijaykasthuri777@okaxis',
        payeeName: 'Vijay Kasthuri K',
        amountPaise: 25001,
        orderId: 'ab12cd34-5678-90ef-ghij-klmnopqrstuv',
      );

      expect(
        uri,
        'upi://pay?pa=vijaykasthuri777@okaxis&pn=Vijay%20Kasthuri%20K&am=250.01&cu=INR&tn=KTAB12',
      );
      expect(uri.contains('+'), isFalse);
      expect(uri.contains('%40'), isFalse);
      expect(uri.contains('am=250.01'), isTrue);
    });

    test('always outputs two decimal places even for .00 or .10', () {
      final uri = UpiUri.build(
        upiId: 'shop@okaxis',
        payeeName: 'Shop Name',
        amountPaise: 10010,
        orderId: '9f8e7d6c',
      );
      expect(uri.contains('am=100.10'), isTrue);
      expect(uri.contains('tn=KT9F8E'), isTrue);
    });

    test('rejects zero or negative amountPaise', () {
      expect(
        () => UpiUri.build(
          upiId: 'shop@okaxis',
          payeeName: 'Shop',
          amountPaise: 0,
          orderId: 'abcd1234',
        ),
        throwsArgumentError,
      );
    });
  });

  group('AppsScriptBackendClient redirect security', () {
    test('allows only HTTPS redirects to script.google.com or *.googleusercontent.com', () {
      expect(
        AppsScriptBackendClient.isAllowedRedirectUri(
          Uri.parse('https://script.googleusercontent.com/macros/echo?user_content_key=abc'),
        ),
        isTrue,
      );
      expect(
        AppsScriptBackendClient.isAllowedRedirectUri(
          Uri.parse('https://script.google.com/macros/s/id/exec'),
        ),
        isTrue,
      );
      expect(
        AppsScriptBackendClient.isAllowedRedirectUri(
          Uri.parse('http://script.googleusercontent.com/macros/echo'),
        ),
        isFalse,
      );
      expect(
        AppsScriptBackendClient.isAllowedRedirectUri(
          Uri.parse('https://evil-googleusercontent.com/steal'),
        ),
        isFalse,
      );
      expect(
        AppsScriptBackendClient.isAllowedRedirectUri(
          Uri.parse('https://example.com/phish'),
        ),
        isFalse,
      );
    });
  });
}

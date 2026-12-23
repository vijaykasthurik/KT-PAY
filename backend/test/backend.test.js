'use strict';

const assert = require('node:assert/strict');
const core = require('../CoreLogic.gs');

let passed = 0;
function test(name, fn) {
  try {
    fn();
    passed++;
    console.log(`PASS: ${name}`);
  } catch (err) {
    console.error(`FAIL: ${name}`);
    console.error(err);
    process.exitCode = 1;
  }
}

const SAMPLE_CREDIT_EMAIL = `
Dear Customer,

Thanking you for banking with Canara Bank.

An amount of INR 600.00 has been CREDITED on 23/12/26 to your account  XXX000 from Mr Test Payer with UPI Ref No.:123456789012. Total Available Balance INR 9,999.00.If you are not expecting this credit or suspect any fraudulent activity, please contact: 18001030

This is an auto generated mail
`;

test('parseBankEmail parses real Canara Bank sample format', () => {
  const res = core.parseBankEmail(SAMPLE_CREDIT_EMAIL);
  assert.ok(res);
  assert.equal(res.amountPaise, 60000);
  assert.equal(res.dateText, '23/12/26');
  assert.equal(res.payerName, 'Mr Test Payer');
  assert.equal(res.bankRef, '123456789012');
});

test('parseBankEmail parses HTML email with &nbsp; and commas (1,250.01)', () => {
  const html = `
    <html><body><p>Dear&nbsp;Customer,</p>
    <div>An&nbsp;amount of INR 1,250.01&nbsp;has been CREDITED on 23/12/2026 to your account&nbsp;&nbsp;XXX123 from Jane Doe with UPI Ref No.: 987654321098. Total Available Balance INR 55,432.10.</div>
    </body></html>`;
  const res = core.parseBankEmail(html);
  assert.ok(res);
  assert.equal(res.amountPaise, 125001);
  assert.equal(res.payerName, 'Jane Doe');
  assert.equal(res.bankRef, '987654321098');
});

test('parseBankEmail ignores available balance and extracts only credited amount', () => {
  const res = core.parseBankEmail(SAMPLE_CREDIT_EMAIL);
  assert.equal(res.amountPaise, 60000);
  assert.notEqual(res.amountPaise, 999900);
});

test('parseBankEmail rejects debit email even if it contains the word "credited"', () => {
  const debitEmail = `
    An amount of INR 250.01 has been DEBITED on 23/12/26 to your account XXX000 from Mr Test Payer with UPI Ref No.:123456789012.
    If this amount is not credited to the beneficiary, it will be refunded. Total Available Balance INR 9,000.00.
  `;
  assert.equal(core.parseBankEmail(debitEmail), null);
});

test('parseBankEmail rejects refund/OTP/promo emails', () => {
  const refundEmail =
    'An amount of INR 250.01 has been CREDITED on 23/12/26 to your account XXX000 from Merchant REFUND with UPI Ref No.:123456789012.';
  assert.equal(core.parseBankEmail(refundEmail), null);
});

test('parseBankEmail rejects email missing 12-digit UPI reference', () => {
  const noRef =
    'An amount of INR 250.01 has been CREDITED on 23/12/26 to your account XXX000 from Mr Test Payer with UPI Ref No.:12345. Total Available Balance INR 100.00.';
  assert.equal(core.parseBankEmail(noRef), null);
});

test('parseBankEmail rejects 13-digit reference', () => {
  const badRef =
    'An amount of INR 250.01 has been CREDITED on 23/12/26 to your account XXX000 from Mr Test Payer with UPI Ref No.:1234567890123.';
  assert.equal(core.parseBankEmail(badRef), null);
});

test('isAllowedSender matches exact sender only', () => {
  const allowed = ['canarabank@canarabank.com'];
  assert.equal(core.isAllowedSender('canarabank@canarabank.com', allowed), true);
  assert.equal(core.isAllowedSender('Canara Bank <CANARABANK@CANARABANK.COM>', allowed), true);
  assert.equal(core.isAllowedSender('alerts@canarabank.com', allowed), false);
  assert.equal(core.isAllowedSender('canarabank@evil-canarabank.com', allowed), false);
  assert.equal(core.isAllowedSender('', allowed), false);
  assert.equal(core.isAllowedSender('canarabank@canarabank.com', []), false);
});

test('verifyDkimHeaders accepts valid dkim=pass for canarabank.com and subdomains', () => {
  const headers = [
    {
      name: 'Authentication-Results',
      value: 'mx.google.com; dkim=pass header.i=@canarabank.com header.s=s1; spf=pass',
    },
  ];
  assert.equal(core.verifyDkimHeaders(headers, ['canarabank.com']).ok, true);

  const subHeaders = [
    {
      name: 'authentication-results',
      value: 'mx.google.com; dkim=pass header.d=ncmail.canarabank.com header.b=abc',
    },
  ];
  assert.equal(core.verifyDkimHeaders(subHeaders, ['canarabank.com']).ok, true);
});

test('verifyDkimHeaders rejects missing, failed, or spoofed domain DKIM', () => {
  assert.equal(core.verifyDkimHeaders([], ['canarabank.com']).ok, false);
  assert.equal(
    core.verifyDkimHeaders(
      [{ name: 'Authentication-Results', value: 'mx.google.com; dkim=fail header.d=canarabank.com' }],
      ['canarabank.com']
    ).ok,
    false
  );
  assert.equal(
    core.verifyDkimHeaders(
      [{ name: 'Authentication-Results', value: 'mx.google.com; dkim=pass header.d=evilcanarabank.com' }],
      ['canarabank.com']
    ).ok,
    false
  );
});

test('allocateOffsetPaise starts at .01, skips used offsets in 60 min, never uses .00', () => {
  const now = 1_700_000_000_000;
  assert.equal(core.allocateOffsetPaise(250, [], now), 1);

  const orders = [
    { rupees: 250, amountPaise: 25001, createdAt: now - 10 * 60 * 1000 },
    { rupees: 250, amountPaise: 25002, createdAt: now - 59 * 60 * 1000 },
    // Older than 60 min should be ignored:
    { rupees: 250, amountPaise: 25003, createdAt: now - 61 * 60 * 1000 },
    // Different rupee amount should be ignored:
    { rupees: 100, amountPaise: 10001, createdAt: now - 5 * 60 * 1000 },
  ];
  assert.equal(core.allocateOffsetPaise(250, orders, now), 3);

  // Fill all 99 offsets:
  const full = [];
  for (let i = 1; i <= 99; i++) {
    full.push({ rupees: 250, amountPaise: 25000 + i, createdAt: now - 1000 });
  }
  assert.equal(core.allocateOffsetPaise(250, full, now), null);
});

test('₹250.00 from a friend does NOT confirm an order for ₹250.01', () => {
  const now = 1_700_000_000_000;
  const order = {
    orderId: 'order-250-01',
    rupees: 250,
    amountPaise: 25001,
    status: 'WAITING',
    createdAt: now,
  };
  const email = core.parseBankEmail(
    'An amount of INR 250.00 has been CREDITED on 23/12/26 to your account XXX000 from Friend with UPI Ref No.:111122223333.'
  );
  assert.equal(core.matchOrderForEmail(email, now + 5000, [order]).status, 'NO_MATCH');
});

test('Two orders for ₹250 at the same time confirm separately', () => {
  const now = 1_700_000_000_000;
  const order1 = { orderId: 'ord-1', rupees: 250, amountPaise: 25001, status: 'WAITING', createdAt: now };
  const order2 = { orderId: 'ord-2', rupees: 250, amountPaise: 25002, status: 'WAITING', createdAt: now + 1000 };

  const e2 = core.parseBankEmail(
    'An amount of INR 250.02 has been CREDITED on 23/12/26 to your account XXX000 from Payer Two with UPI Ref No.:222222222222.'
  );
  const e1 = core.parseBankEmail(
    'An amount of INR 250.01 has been CREDITED on 23/12/26 to your account XXX000 from Payer One with UPI Ref No.:111111111111.'
  );

  const m2 = core.matchOrderForEmail(e2, now + 10000, [order1, order2]);
  assert.equal(m2.status, 'MATCHED');
  assert.equal(m2.order.orderId, 'ord-2');
  order2.status = 'PAID';

  const m1 = core.matchOrderForEmail(e1, now + 12000, [order1, order2]);
  assert.equal(m1.status, 'MATCHED');
  assert.equal(m1.order.orderId, 'ord-1');
});

test('Ambiguous match confirms neither order', () => {
  const now = 1_700_000_000_000;
  const o1 = { orderId: 'dup-1', rupees: 250, amountPaise: 25001, status: 'WAITING', createdAt: now };
  const o2 = { orderId: 'dup-2', rupees: 250, amountPaise: 25001, status: 'WAITING', createdAt: now + 1000 };
  const e = core.parseBankEmail(
    'An amount of INR 250.01 has been CREDITED on 23/12/26 to your account XXX000 from Payer with UPI Ref No.:333333333333.'
  );
  const m = core.matchOrderForEmail(e, now + 5000, [o1, o2]);
  assert.equal(m.status, 'AMBIGUOUS');
  assert.deepEqual(m.orderIds, ['dup-1', 'dup-2']);
});

test('Cancelled order can still match late email within 30 min window', () => {
  const now = 1_700_000_000_000;
  const order = { orderId: 'can-1', rupees: 100, amountPaise: 10001, status: 'CANCELLED', createdAt: now };
  const e = core.parseBankEmail(
    'An amount of INR 100.01 has been CREDITED on 23/12/26 to your account XXX000 from Late Payer with UPI Ref No.:444444444444.'
  );
  assert.equal(core.matchOrderForEmail(e, now + 29 * 60 * 1000, [order]).status, 'MATCHED');
  assert.equal(core.matchOrderForEmail(e, now + 31 * 60 * 1000, [order]).status, 'NO_MATCH');
  assert.equal(core.matchOrderForEmail(e, now - 1000, [order]).status, 'NO_MATCH');
});

test('Same email read twice produces same processed refKey and never matches PAID order', () => {
  const ref1 = core.getProcessedRefKey('123456789012', 'msg-1');
  const ref2 = core.getProcessedRefKey('123456789012', 'msg-1');
  assert.equal(ref1, 'REF:123456789012');
  assert.equal(ref1, ref2);
  assert.equal(core.getProcessedRefKey('', 'msg-99'), 'MSG:msg-99');

  const now = 1_700_000_000_000;
  const paidOrder = { orderId: 'paid-1', rupees: 600, amountPaise: 60000, status: 'PAID', createdAt: now };
  const e = core.parseBankEmail(SAMPLE_CREDIT_EMAIL);
  assert.equal(core.matchOrderForEmail(e, now + 1000, [paidOrder]).status, 'NO_MATCH');
});

test('buildGmailQuery enforces from: filter and rejects empty sender list', () => {
  assert.equal(
    core.buildGmailQuery(['canarabank@canarabank.com'], 1700000000),
    'from:canarabank@canarabank.com after:1700000000'
  );
  assert.throws(() => core.buildGmailQuery([], 1700000000));
});

test('constantTimeEqual works accurately', () => {
  assert.equal(core.constantTimeEqual('abc123', 'abc123'), true);
  assert.equal(core.constantTimeEqual('abc123', 'abc124'), false);
  assert.equal(core.constantTimeEqual('abc', 'abcd'), false);
});

test('parseBankEmail accepts valid credit even if footer warns about OTP or offer', () => {
  const emailWithFooter =
    SAMPLE_CREDIT_EMAIL +
    '\nSecurity tip: Never share your OTP or PIN with anyone. Check our loan offer terms.';
  const res = core.parseBankEmail(emailWithFooter);
  assert.ok(res);
  assert.equal(res.amountPaise, 60000);
  assert.equal(res.bankRef, '123456789012');
});

test('extractMessageBodyParts separates plain and html so HTML fallback works', () => {
  const payload = {
    mimeType: 'multipart/alternative',
    parts: [
      { mimeType: 'text/plain', body: { data: 'View HTML version' } },
      { mimeType: 'text/html', body: { data: '<div>' + SAMPLE_CREDIT_EMAIL + '</div>' } },
    ],
  };
  const parts = core.extractMessageBodyParts(payload, (x) => x);
  assert.equal(core.parseBankEmail(parts.plain), null);
  assert.ok(core.parseBankEmail(parts.html));
});

test('verifyDkimHeaders accepts quoted header.d domain', () => {
  const headers = [
    {
      name: 'Authentication-Results',
      value: 'mx.google.com; dkim=pass header.d="canarabank.com"; spf=pass',
    },
  ];
  assert.equal(core.verifyDkimHeaders(headers, ['canarabank.com']).ok, true);
});

if (!process.exitCode) {
  console.log(`\nAll ${passed} backend tests passed.`);
}

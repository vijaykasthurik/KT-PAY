/**
 * KT Pay pure backend logic.
 * Contains NO Apps Script globals so the exact same code runs in V8 and Node.js tests.
 */

var KT_CONSTANTS = Object.freeze({
  MIN_RUPEES: 1,
  MAX_RUPEES: 100000,
  MIN_OFFSET_PAISE: 1,
  MAX_OFFSET_PAISE: 99,
  OFFSET_WINDOW_MS: 60 * 60 * 1000, // 60 minutes
  ORDER_EXPIRY_MS: 5 * 60 * 1000, // 5 minutes
  MATCH_WINDOW_MS: 30 * 60 * 1000, // 30 minutes
  MAX_EMAIL_LOOKBACK_MS: 2 * 60 * 60 * 1000, // 2 hours safety cap
  STATUS_WAITING: 'WAITING',
  STATUS_PAID: 'PAID',
  STATUS_CANCELLED: 'CANCELLED',
});

/**
 * Constant-time string comparison to reduce timing leaks on appKey checks.
 */
function constantTimeEqual(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  var len = Math.max(a.length, b.length);
  var diff = a.length ^ b.length;
  for (var i = 0; i < len; i++) {
    var ca = i < a.length ? a.charCodeAt(i) : 0;
    var cb = i < b.length ? b.charCodeAt(i) : 0;
    diff |= ca ^ cb;
  }
  return diff === 0;
}

/**
 * Convert an amount string like "1,250.01" or "600.00" to integer paise.
 * Returns null if invalid. Never uses floating point arithmetic.
 */
function amountStringToPaise(amountStr) {
  if (typeof amountStr !== 'string') return null;
  var cleaned = amountStr.replace(/,/g, '').trim();
  var match = cleaned.match(/^(\d+)\.(\d{2})$/);
  if (!match) return null;
  var rupees = parseInt(match[1], 10);
  var paise = parseInt(match[2], 10);
  if (!Number.isFinite(rupees) || !Number.isFinite(paise) || rupees < 0 || paise < 0 || paise > 99) {
    return null;
  }
  return rupees * 100 + paise;
}

/**
 * Validate rupees integer for createOrder (1 to 1,00,000).
 */
function validateRupees(rupees) {
  if (typeof rupees !== 'number' || !Number.isInteger(rupees)) return false;
  return rupees >= KT_CONSTANTS.MIN_RUPEES && rupees <= KT_CONSTANTS.MAX_RUPEES;
}

/**
 * Validate orderId format (UUID-like safe identifier, 8-64 chars).
 */
function validateOrderId(orderId) {
  if (typeof orderId !== 'string') return false;
  return /^[A-Za-z0-9-]{8,64}$/.test(orderId);
}

/**
 * Pick the smallest free offset (1..99 paise) for the given rupee amount
 * considering all orders created within the last 60 minutes.
 * Never returns 0 (.00). Returns null if all 99 offsets are taken.
 */
function allocateOffsetPaise(rupees, existingOrders, nowMs) {
  var windowStart = nowMs - KT_CONSTANTS.OFFSET_WINDOW_MS;
  var usedOffsets = {};
  var basePaise = rupees * 100;

  for (var i = 0; i < existingOrders.length; i++) {
    var order = existingOrders[i];
    if (!order) continue;
    var createdAt = Number(order.createdAt);
    var orderPaise = Number(order.amountPaise);
    var orderRupees = Number(order.rupees);
    if (!Number.isFinite(createdAt) || createdAt < windowStart) continue;
    if (orderRupees === rupees) {
      var offset = orderPaise - basePaise;
      if (offset >= KT_CONSTANTS.MIN_OFFSET_PAISE && offset <= KT_CONSTANTS.MAX_OFFSET_PAISE) {
        usedOffsets[offset] = true;
      }
    }
  }

  for (var candidate = KT_CONSTANTS.MIN_OFFSET_PAISE; candidate <= KT_CONSTANTS.MAX_OFFSET_PAISE; candidate++) {
    if (!usedOffsets[candidate]) {
      return candidate;
    }
  }
  return null;
}

/**
 * Extract bare lowercase email address from a From header value.
 * E.g. "Canara Bank <canarabank@canarabank.com>" -> "canarabank@canarabank.com"
 */
function extractEmailAddress(fromHeader) {
  if (typeof fromHeader !== 'string') return '';
  var trimmed = fromHeader.trim();
  var angleMatch = trimmed.match(/<([^<>]+)>/);
  var raw = angleMatch ? angleMatch[1] : trimmed;
  return raw.trim().toLowerCase();
}

/**
 * Return true only if the From header email exactly equals an allowed sender.
 */
function isAllowedSender(fromHeader, allowedSenders) {
  if (!Array.isArray(allowedSenders) || allowedSenders.length === 0) return false;
  var actual = extractEmailAddress(fromHeader);
  if (!actual) return false;
  for (var i = 0; i < allowedSenders.length; i++) {
    var allowed = String(allowedSenders[i] || '').trim().toLowerCase();
    if (allowed && actual === allowed) return true;
  }
  return false;
}

/**
 * Check if domain matches an allowed domain or is a legitimate subdomain of it.
 */
function domainMatches(domain, allowedDomain) {
  var d = String(domain || '').trim().toLowerCase().replace(/\.$/, '');
  var a = String(allowedDomain || '').trim().toLowerCase().replace(/\.$/, '');
  if (!d || !a) return false;
  return d === a || d.endsWith('.' + a);
}

/**
 * Verify DKIM pass for an allowed domain from Authentication-Results headers.
 * Returns { ok: boolean, reason: string, domain: string|null }.
 */
function verifyDkimHeaders(headers, allowedDomains) {
  if (!Array.isArray(headers) || headers.length === 0) {
    return { ok: false, reason: 'missing headers', domain: null };
  }
  if (!Array.isArray(allowedDomains) || allowedDomains.length === 0) {
    return { ok: false, reason: 'no allowed dkim domains', domain: null };
  }

  var authValues = [];
  for (var i = 0; i < headers.length; i++) {
    var h = headers[i];
    if (!h || typeof h.name !== 'string') continue;
    if (h.name.toLowerCase() === 'authentication-results') {
      authValues.push(String(h.value || ''));
    }
  }

  if (authValues.length === 0) {
    return { ok: false, reason: 'missing authentication-results', domain: null };
  }

  var sawDkimPass = false;
  for (var j = 0; j < authValues.length; j++) {
    // Split chained results by ';' so we inspect each DKIM clause accurately.
    var parts = authValues[j].split(';');
    for (var k = 0; k < parts.length; k++) {
      var clause = parts[k].replace(/\s+/g, ' ').trim();
      if (!/\bdkim\s*=\s*pass\b/i.test(clause)) continue;
      sawDkimPass = true;

      var candidates = [];
      var dMatch = clause.match(/\bheader\.d\s*=\s*["']?([A-Za-z0-9.-]+)/i);
      if (dMatch) candidates.push(dMatch[1].toLowerCase());

      var iMatch = clause.match(/\bheader\.i\s*=\s*["']?[^@\s;"']*@([A-Za-z0-9.-]+)/i);
      if (iMatch) candidates.push(iMatch[1].toLowerCase());

      for (var c = 0; c < candidates.length; c++) {
        for (var a = 0; a < allowedDomains.length; a++) {
          if (domainMatches(candidates[c], allowedDomains[a])) {
            return { ok: true, reason: 'ok', domain: candidates[c] };
          }
        }
      }
    }
  }

  if (!sawDkimPass) {
    return { ok: false, reason: 'dkim not pass', domain: null };
  }
  return { ok: false, reason: 'dkim domain mismatch', domain: null };
}

/**
 * Normalize HTML or plain text email body into single-spaced plain text.
 */
function normalizeEmailBody(rawText) {
  if (typeof rawText !== 'string') return '';
  var text = rawText;
  // Remove script/style blocks completely.
  text = text.replace(/<script[\s\S]*?<\/script>/gi, ' ');
  text = text.replace(/<style[\s\S]*?<\/style>/gi, ' ');
  // Convert line breaks and block boundaries to spaces.
  text = text.replace(/<br\s*\/?>/gi, ' ');
  text = text.replace(/<\/(p|div|tr|td|th|li|h[1-6])>/gi, ' ');
  // Strip remaining HTML tags.
  text = text.replace(/<[^>]+>/g, ' ');
  // Decode common HTML entities.
  text = text.replace(/&nbsp;/gi, ' ');
  text = text.replace(/&#160;/g, ' ');
  text = text.replace(/&amp;/gi, '&');
  text = text.replace(/&lt;/gi, '<');
  text = text.replace(/&gt;/gi, '>');
  text = text.replace(/&quot;/gi, '"');
  text = text.replace(/&#39;/g, "'");
  // Collapse whitespace.
  text = text.replace(/\s+/g, ' ').trim();
  return text;
}

/**
 * Parse a normalized Canara Bank credit alert email.
 * All bank email regex patterns live in this single function.
 *
 * Returns null if the email is not a recognized valid credit alert.
 * Otherwise returns { amountPaise, dateText, payerName, bankRef }.
 */
function parseBankEmail(text) {
  if (typeof text !== 'string') return null;
  var normalized = normalizeEmailBody(text);
  if (!normalized) return null;

  // Match the exact Canara Bank credit alert sentence first so unrelated
  // boilerplate footers (e.g. "Never share OTP") cannot reject a real credit.
  var canaraCreditPattern =
    /An amount of INR\s+([\d,]+\.\d{2})\s+has been CREDITED on\s+(\d{2}\/\d{2}\/\d{2,4})\s+to your account\s+\S+\s+from\s+(.+?)\s+with UPI Ref No\.?\s*:?\s*(\d{12})(?!\d)/i;

  var match = normalized.match(canaraCreditPattern);
  if (!match) {
    return null;
  }

  // Reject explicit non-credit wording inside the matched credit clause itself
  // (debits, refunds, reversals, OTPs, promos).
  var matchedClause = match[0];
  var nonCreditPattern = /\b(DEBITED|REFUND|REVERSAL|OTP|ONE TIME PASSWORD|CASHBACK|PROMO|LOAN OFFER)\b/i;
  if (nonCreditPattern.test(matchedClause)) {
    return null;
  }

  // Also reject emails whose primary statement is a debit alert that happens to
  // mention "credited" later in the sentence.
  if (/has been DEBITED\b/i.test(normalized)) {
    return null;
  }

  var amountPaise = amountStringToPaise(match[1]);
  if (amountPaise === null || amountPaise <= 0) {
    return null;
  }

  var dateText = match[2].trim();
  var payerName = match[3].replace(/\s+/g, ' ').trim();
  var bankRef = match[4].trim();

  if (!bankRef || bankRef.length !== 12) {
    return null;
  }

  return {
    amountPaise: amountPaise,
    dateText: dateText,
    payerName: payerName || '',
    bankRef: bankRef,
  };
}

/**
 * Extract readable email body candidates from a Gmail API message payload.
 * Returns { plain: string, html: string } so caller can parse plain first
 * and fall back to HTML if plain is empty or a stub.
 */
function extractMessageBodyParts(payload, decodeBase64Url) {
  if (!payload || typeof decodeBase64Url !== 'function') {
    return { plain: '', html: '' };
  }

  var plainParts = [];
  var htmlParts = [];

  function walk(part) {
    if (!part) return;
    var mime = String(part.mimeType || '').toLowerCase();
    if (part.body && part.body.data) {
      if (mime === 'text/plain') {
        plainParts.push(decodeBase64Url(part.body.data));
      } else if (mime === 'text/html') {
        htmlParts.push(decodeBase64Url(part.body.data));
      } else if (!part.parts && mime === '') {
        plainParts.push(decodeBase64Url(part.body.data));
      }
    }
    if (Array.isArray(part.parts)) {
      for (var i = 0; i < part.parts.length; i++) {
        walk(part.parts[i]);
      }
    }
  }

  walk(payload);

  return {
    plain: plainParts.join('\n'),
    html: htmlParts.join('\n'),
  };
}

/**
 * Extract readable email body from a Gmail API message payload.
 * Prefers text/plain, falls back to text/html.
 */
function extractMessageBody(payload, decodeBase64Url) {
  var parts = extractMessageBodyParts(payload, decodeBase64Url);
  if (parts.plain.trim().length > 0) return parts.plain;
  return parts.html;
}

/**
 * Get header value (case-insensitive) from Gmail message headers array.
 */
function getHeaderValue(headers, name) {
  if (!Array.isArray(headers) || !name) return '';
  var target = name.toLowerCase();
  for (var i = 0; i < headers.length; i++) {
    var h = headers[i];
    if (h && typeof h.name === 'string' && h.name.toLowerCase() === target) {
      return String(h.value || '');
    }
  }
  return '';
}

/**
 * Build Gmail search query strictly restricted to BANK_SENDERS and after epoch seconds.
 * Throws if allowedSenders is empty.
 */
function buildGmailQuery(allowedSenders, afterEpochSec) {
  if (!Array.isArray(allowedSenders) || allowedSenders.length === 0) {
    throw new Error('BANK_SENDERS is empty');
  }
  var cleanSenders = [];
  for (var i = 0; i < allowedSenders.length; i++) {
    var s = String(allowedSenders[i] || '').trim().toLowerCase();
    if (s) cleanSenders.push('from:' + s);
  }
  if (cleanSenders.length === 0) {
    throw new Error('BANK_SENDERS contains no valid addresses');
  }
  var senderExpr = cleanSenders.length === 1 ? cleanSenders[0] : '(' + cleanSenders.join(' OR ') + ')';
  var sec = Math.max(0, Math.floor(Number(afterEpochSec) || 0));
  return senderExpr + ' after:' + sec;
}

/**
 * Compute unique deduplication key for a processed bank email.
 * Uses bank reference number if present, otherwise falls back to Gmail message ID.
 */
function getProcessedRefKey(bankRef, messageId) {
  if (bankRef && String(bankRef).trim()) {
    return 'REF:' + String(bankRef).trim();
  }
  return 'MSG:' + String(messageId || '').trim();
}

/**
 * Find matching orders for a parsed bank email.
 * Eligible orders are WAITING or CANCELLED (so late payments on cancelled orders are never hidden),
 * with exact amountPaise match and emailTimeMs between order.createdAt and order.createdAt + 30 min.
 *
 * Returns:
 * - { status: 'MATCHED', order: matchedOrder }
 * - { status: 'AMBIGUOUS', orderIds: [...] }
 * - { status: 'NO_MATCH' }
 */
function matchOrderForEmail(parsedEmail, emailTimeMs, orders) {
  if (!parsedEmail || !Number.isFinite(emailTimeMs) || !Array.isArray(orders)) {
    return { status: 'NO_MATCH' };
  }

  var matches = [];
  for (var i = 0; i < orders.length; i++) {
    var order = orders[i];
    if (!order) continue;
    if (
      order.status !== KT_CONSTANTS.STATUS_WAITING &&
      order.status !== KT_CONSTANTS.STATUS_CANCELLED
    ) {
      continue;
    }
    var createdAt = Number(order.createdAt);
    var amountPaise = Number(order.amountPaise);
    if (!Number.isFinite(createdAt) || !Number.isFinite(amountPaise)) continue;
    if (amountPaise !== parsedEmail.amountPaise) continue;

    var latestAllowed = createdAt + KT_CONSTANTS.MATCH_WINDOW_MS;
    if (emailTimeMs >= createdAt && emailTimeMs <= latestAllowed) {
      matches.push(order);
    }
  }

  if (matches.length === 1) {
    return { status: 'MATCHED', order: matches[0] };
  }
  if (matches.length > 1) {
    return {
      status: 'AMBIGUOUS',
      orderIds: matches.map(function (o) {
        return o.orderId;
      }),
    };
  }
  return { status: 'NO_MATCH' };
}

/**
 * Build public safe response object for a single order.
 */
function serializeOrder(order) {
  return {
    orderId: String(order.orderId || ''),
    rupees: Number(order.rupees) || 0,
    amountPaise: Number(order.amountPaise) || 0,
    status: String(order.status || ''),
    createdAt: Number(order.createdAt) || 0,
    expiresAt: Number(order.expiresAt) || 0,
    paidAt: order.paidAt ? Number(order.paidAt) : null,
    payerName: order.payerName ? String(order.payerName) : '',
    bankRef: order.bankRef ? String(order.bankRef) : '',
  };
}

// Export for Node.js unit tests without affecting Apps Script V8 runtime.
if (typeof module !== 'undefined' && module.exports) {
  module.exports = {
    KT_CONSTANTS,
    constantTimeEqual,
    amountStringToPaise,
    validateRupees,
    validateOrderId,
    allocateOffsetPaise,
    extractEmailAddress,
    isAllowedSender,
    domainMatches,
    verifyDkimHeaders,
    normalizeEmailBody,
    parseBankEmail,
    extractMessageBodyParts,
    extractMessageBody,
    getHeaderValue,
    buildGmailQuery,
    getProcessedRefKey,
    matchOrderForEmail,
    serializeOrder,
  };
}

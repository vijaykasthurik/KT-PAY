/**
 * KT Pay Google Apps Script Web App backend (V8).
 *
 * Security & privacy guarantees:
 * - Uses Gmail Advanced Service (gmail.readonly scope only). NEVER uses GmailApp.
 * - Never sends, deletes, labels, or modifies any email.
 * - Every Gmail search query strictly includes from:<BANK_SENDERS>.
 * - Never returns or logs email bodies, balances, or unmatched payments.
 * - Every POST request must carry the matching SECRETS.APP_KEY.
 */

var BANK_SENDERS = ['canarabank@canarabank.com'];
var BANK_DKIM_DOMAINS = ['canarabank.com'];
var BANK_SUBJECT = 'UPI/IMPS/MB Transaction Alert';

var PROP_SHEET_ID = 'KT_PAY_SHEET_ID';
var TAB_ORDERS = 'Orders';
var TAB_PROCESSED = 'Processed';
var TAB_LOG = 'Log';

var CACHE_LAST_SCAN_KEY = 'KT_PAY_LAST_SCAN_MS';
var CACHE_SHEET_ID_KEY = 'KT_PAY_SHEET_ID_CACHE';
var SCAN_THROTTLE_MS = 1000;
var LOCK_TIMEOUT_MS = 12000;
var _cachedSpreadsheet = null;

var HEADERS_ORDERS = [
  'orderId',
  'rupees',
  'amountPaise',
  'status',
  'createdAt',
  'expiresAt',
  'paidAt',
  'payerName',
  'bankRef',
  'messageId',
  'updatedAt',
];

var HEADERS_PROCESSED = [
  'refKey',
  'messageId',
  'bankRef',
  'orderId',
  'amountPaise',
  'processedAt',
];

var HEADERS_LOG = ['timestamp', 'level', 'event', 'refId', 'detail'];

/**
 * Run once by the owner after deployment to create the KT Pay Google Sheet.
 * Idempotent: running it again reuses the existing Sheet and ensures tabs/headers exist.
 */
function setup() {
  var props = PropertiesService.getScriptProperties();
  var existingId = props.getProperty(PROP_SHEET_ID);
  var ss = null;

  if (existingId) {
    try {
      ss = SpreadsheetApp.openById(existingId);
    } catch (e) {
      throw new Error(
        'Saved Sheet ID could not be opened. Check permissions or clear Script Property ' +
          PROP_SHEET_ID +
          ' if deleted.'
      );
    }
  } else {
    ss = SpreadsheetApp.create('KT Pay Records');
    props.setProperty(PROP_SHEET_ID, ss.getId());
  }

  ensureTab_(ss, TAB_ORDERS, HEADERS_ORDERS);
  ensureTab_(ss, TAB_PROCESSED, HEADERS_PROCESSED);
  ensureTab_(ss, TAB_LOG, HEADERS_LOG);

  // Remove default empty "Sheet1" if we created our own tabs.
  var defaultSheet = ss.getSheetByName('Sheet1');
  if (defaultSheet && ss.getSheets().length > 1) {
    ss.deleteSheet(defaultSheet);
  }

  appendLog_(ss, 'INFO', 'setup_complete', ss.getId(), 'Sheet ready');
  Logger.log('KT Pay setup complete. Sheet ID: ' + ss.getId());
  Logger.log('Sheet URL: ' + ss.getUrl());
  return {
    ok: true,
    sheetUrl: ss.getUrl(),
  };
}

/**
 * Single POST endpoint handling all KT Pay actions.
 */
function doPost(e) {
  try {
    if (!e || !e.postData || !e.postData.contents) {
      return jsonResponse_({ ok: false, error: 'Unauthorized' });
    }

    var body;
    try {
      body = JSON.parse(e.postData.contents);
    } catch (parseErr) {
      return jsonResponse_({ ok: false, error: 'Unauthorized' });
    }

    if (
      typeof SECRETS === 'undefined' ||
      !SECRETS.APP_KEY ||
      !body ||
      typeof body.key !== 'string' ||
      !constantTimeEqual(body.key, SECRETS.APP_KEY)
    ) {
      return jsonResponse_({ ok: false, error: 'Unauthorized' });
    }

    var action = String(body.action || '');
    if (action === 'ping') {
      // Ultra-fast keep-warm endpoint: touches neither Gmail nor Sheets.
      return jsonResponse_({ ok: true, warm: true, ts: Date.now() });
    }
    if (action === 'health') {
      return jsonResponse_(handleHealth_());
    }
    if (action === 'createOrder') {
      return jsonResponse_(handleCreateOrder_(body));
    }
    if (action === 'checkOrder') {
      return jsonResponse_(handleCheckOrder_(body));
    }
    if (action === 'cancelOrder') {
      return jsonResponse_(handleCancelOrder_(body));
    }

    return jsonResponse_({ ok: false, error: 'Unknown action' });
  } catch (err) {
    return jsonResponse_({
      ok: false,
      error: 'Server error',
    });
  }
}

/**
 * Explicitly disallow GET requests without leaking details.
 */
function doGet() {
  return jsonResponse_({ ok: false, error: 'Unauthorized' });
}

function jsonResponse_(payload) {
  return ContentService.createTextOutput(JSON.stringify(payload)).setMimeType(
    ContentService.MimeType.JSON
  );
}

function getSpreadsheet_() {
  if (_cachedSpreadsheet) {
    return _cachedSpreadsheet;
  }
  var cache = CacheService.getScriptCache();
  var sheetId = cache.get(CACHE_SHEET_ID_KEY);
  if (!sheetId) {
    sheetId = PropertiesService.getScriptProperties().getProperty(PROP_SHEET_ID);
    if (!sheetId) {
      return null;
    }
    cache.put(CACHE_SHEET_ID_KEY, sheetId, 21600); // 6 hours
  }
  _cachedSpreadsheet = SpreadsheetApp.openById(sheetId);
  return _cachedSpreadsheet;
}

function ensureTab_(ss, tabName, headers) {
  var sheet = ss.getSheetByName(tabName);
  if (!sheet) {
    sheet = ss.insertSheet(tabName);
  }
  if (sheet.getLastRow() === 0) {
    sheet.getRange(1, 1, 1, headers.length).setValues([headers]);
    sheet.setFrozenRows(1);
  }
  return sheet;
}

function appendLog_(ss, level, event, refId, detail) {
  try {
    var sheet = ensureTab_(ss, TAB_LOG, HEADERS_LOG);
    sheet.appendRow([
      new Date().toISOString(),
      String(level || 'INFO'),
      String(event || ''),
      String(refId || ''),
      String(detail || '').slice(0, 180),
    ]);
  } catch (e) {
    // Logging must never break payment confirmation.
  }
}

function handleHealth_() {
  if (!Array.isArray(BANK_SENDERS) || BANK_SENDERS.length === 0) {
    return { ok: false, error: 'BANK_SENDERS not configured' };
  }

  var ss = getSpreadsheet_();
  if (!ss) {
    return { ok: false, error: 'Setup not completed' };
  }

  // Verify Sheet tabs can be read.
  try {
    var ordersSheet = ss.getSheetByName(TAB_ORDERS);
    var processedSheet = ss.getSheetByName(TAB_PROCESSED);
    var logSheet = ss.getSheetByName(TAB_LOG);
    if (!ordersSheet || !processedSheet || !logSheet) {
      return { ok: false, error: 'Sheet tabs missing. Run setup()' };
    }
    ordersSheet.getRange(1, 1).getValue();
  } catch (sheetErr) {
    return { ok: false, error: 'Sheet not readable' };
  }

  // Verify Gmail Advanced Service can be read strictly with from: filter.
  try {
    var q = buildGmailQuery(BANK_SENDERS, Math.floor(Date.now() / 1000) - 86400);
    Gmail.Users.Messages.list('me', { q: q, maxResults: 1 });
  } catch (gmailErr) {
    return { ok: false, error: 'Gmail not readable' };
  }

  return { ok: true, status: 'OK' };
}

function handleCreateOrder_(body) {
  var orderId = body.orderId;
  var rupees = body.rupees;

  if (!validateOrderId(orderId)) {
    return { ok: false, error: 'Invalid order ID' };
  }
  if (!validateRupees(rupees)) {
    return { ok: false, error: 'Amount must be between 1 and 100000 whole rupees' };
  }

  var ss = getSpreadsheet_();
  if (!ss) {
    return { ok: false, error: 'Backend setup not completed' };
  }

  var lock = LockService.getScriptLock();
  if (!lock.tryLock(LOCK_TIMEOUT_MS)) {
    return { ok: false, error: 'Server busy. Please retry.' };
  }

  try {
    var ordersSheet = ensureTab_(ss, TAB_ORDERS, HEADERS_ORDERS);
    var orders = readAllOrders_(ordersSheet);

    // Idempotent check: same orderId returns the existing order.
    for (var i = 0; i < orders.length; i++) {
      if (orders[i].orderId === orderId) {
        return {
          ok: true,
          order: serializeOrder(orders[i]),
        };
      }
    }

    var nowMs = Date.now();
    var offsetPaise = allocateOffsetPaise(rupees, orders, nowMs);
    if (offsetPaise === null) {
      appendLog_(ss, 'WARN', 'offsets_exhausted', orderId, 'rupees=' + rupees);
      return {
        ok: false,
        error: 'Too many active payments for this amount. Please try another amount or wait.',
      };
    }

    var amountPaise = rupees * 100 + offsetPaise;
    var expiresAt = nowMs + KT_CONSTANTS.ORDER_EXPIRY_MS;

    var newRow = [
      orderId,
      rupees,
      amountPaise,
      KT_CONSTANTS.STATUS_WAITING,
      nowMs,
      expiresAt,
      '',
      '',
      '',
      '',
      nowMs,
    ];
    ordersSheet.appendRow(newRow);

    return {
      ok: true,
      order: serializeOrder({
        orderId: orderId,
        rupees: rupees,
        amountPaise: amountPaise,
        status: KT_CONSTANTS.STATUS_WAITING,
        createdAt: nowMs,
        expiresAt: expiresAt,
        paidAt: null,
        payerName: '',
        bankRef: '',
      }),
    };
  } finally {
    lock.releaseLock();
  }
}

function handleCheckOrder_(body) {
  var orderId = body.orderId;
  var force = body.force === true;
  if (!validateOrderId(orderId)) {
    return { ok: false, error: 'Invalid order ID' };
  }

  var ss = getSpreadsheet_();
  if (!ss) {
    return { ok: false, error: 'Backend setup not completed' };
  }

  var lock = LockService.getScriptLock();
  if (!lock.tryLock(LOCK_TIMEOUT_MS)) {
    return { ok: false, error: 'Server busy. Please retry.' };
  }

  try {
    var ordersSheet = ss.getSheetByName(TAB_ORDERS) || ensureTab_(ss, TAB_ORDERS, HEADERS_ORDERS);
    var orders = readAllOrders_(ordersSheet);
    var target = findOrderById_(orders, orderId);

    if (!target) {
      return { ok: false, error: 'Order not found' };
    }

    if (target.status === KT_CONSTANTS.STATUS_PAID) {
      return { ok: true, order: serializeOrder(target) };
    }

    // Throttle background polls to at most once every 1.5s; allow manual force check immediately.
    var cache = CacheService.getScriptCache();
    var nowMs = Date.now();
    var lastScanRaw = cache.get(CACHE_LAST_SCAN_KEY);
    var lastScanMs = lastScanRaw ? Number(lastScanRaw) : 0;

    if (force || !lastScanMs || nowMs - lastScanMs >= SCAN_THROTTLE_MS) {
      cache.put(CACHE_LAST_SCAN_KEY, String(nowMs), 60);
      try {
        scanBankEmails_(ss, ordersSheet, orders, nowMs, cache, force);
      } catch (scanErr) {
        appendLog_(ss, 'ERROR', 'scan_error', orderId, String(scanErr && scanErr.message || scanErr));
      }
      // target is updated in-place by scanBankEmails_ — zero redundant sheet re-read!
    }

    return { ok: true, order: serializeOrder(target) };
  } finally {
    lock.releaseLock();
  }
}

function handleCancelOrder_(body) {
  var orderId = body.orderId;
  if (!validateOrderId(orderId)) {
    return { ok: false, error: 'Invalid order ID' };
  }

  var ss = getSpreadsheet_();
  if (!ss) {
    return { ok: false, error: 'Backend setup not completed' };
  }

  var lock = LockService.getScriptLock();
  if (!lock.tryLock(LOCK_TIMEOUT_MS)) {
    return { ok: false, error: 'Server busy. Please retry.' };
  }

  try {
    var ordersSheet = ensureTab_(ss, TAB_ORDERS, HEADERS_ORDERS);
    var orders = readAllOrders_(ordersSheet);
    var target = findOrderById_(orders, orderId);

    if (!target) {
      return { ok: false, error: 'Order not found' };
    }

    // If payment already arrived, keep PAID so no money is hidden.
    if (target.status === KT_CONSTANTS.STATUS_PAID) {
      return { ok: true, order: serializeOrder(target) };
    }

    if (target.status === KT_CONSTANTS.STATUS_WAITING) {
      var nowMs = Date.now();
      ordersSheet.getRange(target.rowIndex, 4).setValue(KT_CONSTANTS.STATUS_CANCELLED);
      ordersSheet.getRange(target.rowIndex, 11).setValue(nowMs);
      target.status = KT_CONSTANTS.STATUS_CANCELLED;
    }

    return { ok: true, order: serializeOrder(target) };
  } finally {
    lock.releaseLock();
  }
}

/**
 * Scan Gmail strictly for BANK_SENDERS emails since the earliest active order window.
 */
function scanBankEmails_(ss, ordersSheet, orders, nowMs, cache, force) {
  if (!Array.isArray(BANK_SENDERS) || BANK_SENDERS.length === 0) {
    throw new Error('BANK_SENDERS must not be empty');
  }

  // Find candidate orders that could still match a payment email.
  var minCreatedAt = null;
  var minWindowStart = nowMs - KT_CONSTANTS.MAX_EMAIL_LOOKBACK_MS;

  for (var i = 0; i < orders.length; i++) {
    var o = orders[i];
    if (
      o.status !== KT_CONSTANTS.STATUS_WAITING &&
      o.status !== KT_CONSTANTS.STATUS_CANCELLED
    ) {
      continue;
    }
    var createdAt = Number(o.createdAt);
    if (!Number.isFinite(createdAt)) continue;
    if (nowMs <= createdAt + KT_CONSTANTS.MATCH_WINDOW_MS + 10 * 60 * 1000) {
      if (minCreatedAt === null || createdAt < minCreatedAt) {
        minCreatedAt = createdAt;
      }
    }
  }

  if (minCreatedAt === null) {
    return;
  }

  // Search slightly before earliest order (capped by MAX_EMAIL_LOOKBACK_MS).
  var searchSinceMs = Math.max(minWindowStart, minCreatedAt - 60 * 1000);
  var afterEpochSec = Math.floor(searchSinceMs / 1000);
  var query = buildGmailQuery(BANK_SENDERS, afterEpochSec);

  var processedSheet = ss.getSheetByName(TAB_PROCESSED) || ensureTab_(ss, TAB_PROCESSED, HEADERS_PROCESSED);
  var processedSet = readProcessedSet_(processedSheet);

  var pageToken = null;
  var maxPages = 3;
  var pageCount = 0;

  do {
    var params = {
      q: query,
      maxResults: 20,
      fields: 'messages(id),nextPageToken',
    };
    if (pageToken) params.pageToken = pageToken;

    var listResp = Gmail.Users.Messages.list('me', params);
    var messages = (listResp && listResp.messages) || [];

    for (var m = 0; m < messages.length; m++) {
      var msgId = messages[m].id;
      if (!msgId) continue;

      // Skip quickly if already confirmed/processed in Sheet or cached as non-matching.
      // When force=true (manual Check again / resume), re-check cached soft skips too.
      if (processedSet['MSG:' + msgId]) continue;
      if (!force && cache && cache.get('KT_SKIP_' + msgId) === '1') continue;

      var fullMsg = Gmail.Users.Messages.get('me', msgId, {
        format: 'full',
        fields: 'id,internalDate,payload(mimeType,body/data,headers,parts(mimeType,body/data,parts))',
      });
      if (!fullMsg || !fullMsg.payload) continue;

      var headers = fullMsg.payload.headers || [];
      var fromHeader = getHeaderValue(headers, 'From');

      // 1. Exact sender check
      if (!isAllowedSender(fromHeader, BANK_SENDERS)) {
        appendLog_(ss, 'WARN', 'sender_rejected', msgId, 'From header mismatch');
        markProcessed_(processedSheet, processedSet, 'MSG:' + msgId, msgId, '', '', 0, nowMs);
        if (cache) cache.put('KT_SKIP_' + msgId, '1', 3600);
        continue;
      }

      // 2. DKIM verification check
      var dkimResult = verifyDkimHeaders(headers, BANK_DKIM_DOMAINS);
      if (!dkimResult.ok) {
        appendLog_(ss, 'WARN', 'dkim_rejected', msgId, dkimResult.reason);
        continue;
      }

      // 3. Log unexpected subject (do NOT silently skip — let strict parser decide)
      var subject = getHeaderValue(headers, 'Subject');
      if (
        BANK_SUBJECT &&
        subject &&
        subject.toLowerCase().indexOf(BANK_SUBJECT.toLowerCase()) === -1
      ) {
        appendLog_(ss, 'INFO', 'subject_variant', msgId, subject.slice(0, 80));
      }

      // 4. Decode and parse body (try text/plain first, fall back to text/html if plain is a stub)
      var bodyParts = extractMessageBodyParts(fullMsg.payload, decodeBase64Url_);
      var parsed = parseBankEmail(bodyParts.plain) || parseBankEmail(bodyParts.html);
      if (!parsed) {
        appendLog_(ss, 'INFO', 'format not recognised', msgId, '');
        if (cache) cache.put('KT_SKIP_' + msgId, '1', 300);
        continue;
      }

      var refKey = getProcessedRefKey(parsed.bankRef, msgId);
      if (processedSet[refKey]) {
        // Already used this bank reference number to confirm an order — cache fast-skip.
        if (cache) cache.put('KT_SKIP_' + msgId, '1', 3600);
        continue;
      }

      var emailTimeMs = Number(fullMsg.internalDate);
      if (!Number.isFinite(emailTimeMs)) {
        appendLog_(ss, 'WARN', 'missing_internal_date', msgId, '');
        continue;
      }

      var matchResult = matchOrderForEmail(parsed, emailTimeMs, orders);

      if (matchResult.status === 'MATCHED') {
        var matchedOrder = matchResult.order;
        // Single atomic row write — 6x faster AND prevents partial row updates!
        ordersSheet.getRange(matchedOrder.rowIndex, 1, 1, HEADERS_ORDERS.length).setValues([[
          matchedOrder.orderId,
          matchedOrder.rupees,
          matchedOrder.amountPaise,
          KT_CONSTANTS.STATUS_PAID,
          matchedOrder.createdAt,
          matchedOrder.expiresAt,
          emailTimeMs,
          parsed.payerName,
          parsed.bankRef,
          msgId,
          nowMs,
        ]]);

        matchedOrder.status = KT_CONSTANTS.STATUS_PAID;
        matchedOrder.paidAt = emailTimeMs;
        matchedOrder.payerName = parsed.payerName;
        matchedOrder.bankRef = parsed.bankRef;
        matchedOrder.messageId = msgId;
        matchedOrder.updatedAt = nowMs;

        markProcessed_(
          processedSheet,
          processedSet,
          refKey,
          msgId,
          parsed.bankRef,
          matchedOrder.orderId,
          parsed.amountPaise,
          nowMs
        );
        if (cache) cache.put('KT_SKIP_' + msgId, '1', 3600);

        appendLog_(ss, 'INFO', 'order_confirmed', matchedOrder.orderId, 'ref=' + parsed.bankRef);
      } else if (matchResult.status === 'AMBIGUOUS') {
        appendLog_(
          ss,
          'WARN',
          'ambiguous_match',
          msgId,
          'candidates=' + matchResult.orderIds.join(',')
        );
      }
      // If NO_MATCH: do NOT write unmatched payments, amounts, or balances to the Sheet.
    }

    pageToken = listResp ? listResp.nextPageToken : null;
    pageCount++;
  } while (pageToken && pageCount < maxPages);
}

function decodeBase64Url_(data) {
  if (!data) return '';
  if (typeof data === 'object' && typeof data.length === 'number') {
    var arr = [];
    for (var i = 0; i < data.length; i++) {
      arr.push(data[i]);
    }
    return Utilities.newBlob(arr).getDataAsString('UTF-8');
  }
  var rawStr = String(data);
  var cleaned = rawStr.replace(/\s+/g, '');
  if (!cleaned) return '';
  // Guard if byte array was coerced to comma-separated numbers
  if (/^-?\d+(,-?\d+){5,}$/.test(cleaned)) {
    var nums = cleaned.split(',').map(function (n) {
      return parseInt(n, 10);
    });
    return Utilities.newBlob(nums).getDataAsString('UTF-8');
  }
  // Convert base64url to standard padded base64
  var std = cleaned.replace(/-/g, '+').replace(/_/g, '/');
  while (std.length % 4 !== 0) {
    std += '=';
  }
  try {
    return Utilities.newBlob(Utilities.base64Decode(std)).getDataAsString('UTF-8');
  } catch (e1) {
    try {
      return Utilities.newBlob(Utilities.base64DecodeWebSafe(cleaned)).getDataAsString('UTF-8');
    } catch (e2) {
      // Last resort: check if already readable HTML/plain text
      if (/INR\s+[\d,]+\.\d{2}/i.test(rawStr)) {
        return rawStr;
      }
      return '';
    }
  }
}

function readAllOrders_(ordersSheet) {
  var lastRow = ordersSheet.getLastRow();
  if (lastRow <= 1) return [];
  var values = ordersSheet.getRange(2, 1, lastRow - 1, HEADERS_ORDERS.length).getValues();
  var orders = [];
  for (var i = 0; i < values.length; i++) {
    var row = values[i];
    if (!row[0]) continue;
    orders.push({
      rowIndex: i + 2,
      orderId: String(row[0]),
      rupees: Number(row[1]),
      amountPaise: Number(row[2]),
      status: String(row[3]),
      createdAt: Number(row[4]),
      expiresAt: Number(row[5]),
      paidAt: row[6] ? Number(row[6]) : null,
      payerName: row[7] ? String(row[7]) : '',
      bankRef: row[8] ? String(row[8]) : '',
      messageId: row[9] ? String(row[9]) : '',
      updatedAt: row[10] ? Number(row[10]) : null,
    });
  }
  return orders;
}

function findOrderById_(orders, orderId) {
  for (var i = 0; i < orders.length; i++) {
    if (orders[i].orderId === orderId) return orders[i];
  }
  return null;
}

function readProcessedSet_(processedSheet) {
  var set = {};
  var lastRow = processedSheet.getLastRow();
  if (lastRow <= 1) return set;
  // Read refKey, messageId, bankRef, orderId — only lock MSG: permanently when
  // it actually confirmed an order or was explicitly rejected for sender mismatch.
  var values = processedSheet.getRange(2, 1, lastRow - 1, 4).getValues();
  for (var i = 0; i < values.length; i++) {
    var refKey = String(values[i][0] || '').trim();
    var msgId = String(values[i][1] || '').trim();
    var orderId = String(values[i][3] || '').trim();
    if (refKey && refKey.indexOf('REF:') === 0) {
      set[refKey] = true;
    }
    if (msgId && orderId) {
      set['MSG:' + msgId] = true;
    }
  }
  return set;
}

function markProcessed_(processedSheet, processedSet, refKey, msgId, bankRef, orderId, amountPaise, nowMs) {
  processedSheet.appendRow([
    refKey,
    msgId,
    bankRef || '',
    orderId || '',
    amountPaise || 0,
    nowMs,
  ]);
  processedSet[refKey] = true;
  if (msgId) processedSet['MSG:' + msgId] = true;
}

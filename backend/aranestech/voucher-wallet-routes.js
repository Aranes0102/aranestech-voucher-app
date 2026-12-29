'use strict';

const crypto = require('crypto');

const CONFIG_KEY = 'voucher-system-config';
const BATCHES_KEY = 'voucher-batches';
const VOUCHERS_KEY = 'vouchers';
const OP_WALLETS_KEY = 'suki-op-wallets';
const OP_WALLET_TXNS_KEY = 'suki-op-wallet-txns';
const OP_STATS_KEY = 'voucher-op-stats';
const OP_TXN_MAX = 500;
const TOPUP_URL = 'https://remote.aranestech.com/vpn-dashboard.html';
const REDEEM_MAX_FAILS = 5;
const REDEEM_FAIL_WINDOW_MS = 10 * 60 * 1000;
const DEFAULT_PREFIX = 'AT';

const DEFAULT_CONFIG = {
  minPiso: 5,
  maxPiso: 1000,
  maxBatchSize: 100,
  maxDailyVouchers: 500,
  expiryDays: 30,
  apkDownloadUrl: 'https://remote.aranestech.com/downloads/aranestech-voucher-latest.apk',
  apkVersion: '1.0.0',
  printerShopUrl: 'https://shop.aranestech.com',
};

function normalizeCode(raw) {
  return String(raw || '').trim().toUpperCase().replace(/\s+/g, '');
}

function sanitizePrefix(raw) {
  if (raw === undefined || raw === null || String(raw).trim() === '') {
    return { ok: true, prefix: DEFAULT_PREFIX };
  }
  const clean = String(raw).trim().toUpperCase();
  if (/^[A-Z]{2}$/.test(clean)) {
    return { ok: true, prefix: clean };
  }
  return { ok: false, error: 'Ang voucher prefix ay dapat eksaktong 2 letra (A-Z), hal. AT.' };
}

function generateVoucherCode(existing, prefix = DEFAULT_PREFIX) {
  for (let attempt = 0; attempt < 100; attempt += 1) {
    const digits = String(crypto.randomInt(0, 1000000)).padStart(6, '0');
    const code = `${prefix}-${digits}`;
    if (!existing[code]) return code;
  }
  throw new Error('Failed to generate unique voucher code.');
}

function toManilaDayKey(iso) {
  const ms = Date.parse(iso);
  if (!Number.isFinite(ms)) return '';
  return new Date(ms + 8 * 3600000).toISOString().slice(0, 10);
}

function isSameManilaDay(isoA, isoB) {
  return toManilaDayKey(isoA) === toManilaDayKey(isoB);
}

function isExpiredVoucher(v, nowMs = Date.now()) {
  if (!v || !v.expiresAt) return false;
  const expMs = Date.parse(v.expiresAt);
  return Number.isFinite(expMs) && expMs <= nowMs;
}

function effectiveStatus(v, nowMs = Date.now()) {
  if (!v) return 'expired';
  if (v.status === 'active' && isExpiredVoucher(v, nowMs)) return 'expired';
  return v.status;
}

function sanitizeUrl(raw, fallback) {
  const s = String(raw || '').trim();
  if (!s) return fallback;
  if (/^https:\/\//i.test(s)) return s.slice(0, 400);
  return fallback;
}

function registerVoucherWalletRoutes(app, deps) {
  const {
    dbStore,
    loadUsers,
    saveUsers,
    isVpnUser,
    vpnRoutersOf,
    vpnAktibo,
    vpnBuod,
    requireMobileOperator,
    requireSuki,
    requireSuperAdmin,
    getSukiUser = (req) => req.sukiUser || null,
    resolvePortalOwner = () => null,
    resolvePortalRouter = () => null,
    shopAuth = null,
    routerKeyForWebhookKey = null,
    savedRouterLabel = (rk) => rk,
    hsDeviceOnRouter = null,
    hsGrantTime = null,
    isValidMac = (m) => /^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(String(m || '').trim()),
    normMac = (m) => String(m || '').trim().toUpperCase(),
    getSukiDeviceMac = () => null,
    shopVoucherMaxMinutes = 180,
    shopVoucherExpiryDays = 7,
  } = deps;

  let voucherQueue = Promise.resolve();
  const opWalletQueues = new Map();
  const redeemRateCfg = deps.redeemRateLimit || {};
  const redeemMaxFails = Number.isInteger(Number(redeemRateCfg.maxFails)) && Number(redeemRateCfg.maxFails) >= 1
    ? Number(redeemRateCfg.maxFails) : REDEEM_MAX_FAILS;
  const redeemWindowMs = Number.isFinite(Number(redeemRateCfg.windowMs)) && Number(redeemRateCfg.windowMs) >= 1000
    ? Number(redeemRateCfg.windowMs) : REDEEM_FAIL_WINDOW_MS;
  const redeemFailures = new Map();

  function pruneRedeemFailures(username, nowMs) {
    const prev = redeemFailures.get(username);
    if (!prev || prev.length === 0) return [];
    const cutoff = nowMs - redeemWindowMs;
    const kept = prev.filter((ts) => ts > cutoff);
    if (kept.length === 0) redeemFailures.delete(username);
    else redeemFailures.set(username, kept);
    return kept;
  }

  function recordRedeemFailure(username, nowMs) {
    const kept = pruneRedeemFailures(username, nowMs);
    kept.push(nowMs);
    redeemFailures.set(username, kept);
    if (redeemFailures.size > 1000) {
      for (const key of redeemFailures.keys()) {
        pruneRedeemFailures(key, nowMs);
      }
    }
  }

  function withVoucherLock(fn) {
    const next = voucherQueue.catch(() => {}).then(fn);
    voucherQueue = next;
    return next;
  }

  async function withOpWalletLock(sukiUsername, ownerUsername, fn) {
    const key = String(sukiUsername || '') + '|' + String(ownerUsername || '');
    const prev = opWalletQueues.get(key) || Promise.resolve();
    const next = prev.catch(() => {}).then(fn);
    opWalletQueues.set(key, next);
    try {
      return await next;
    } finally {
      if (opWalletQueues.get(key) === next) opWalletQueues.delete(key);
    }
  }

  function loadConfig() {
    const raw = dbStore.loadJSON(CONFIG_KEY, {}) || {};
    return {
      minPiso: Number.isInteger(Number(raw.minPiso)) && Number(raw.minPiso) >= 1 ? Number(raw.minPiso) : DEFAULT_CONFIG.minPiso,
      maxPiso: Number.isInteger(Number(raw.maxPiso)) && Number(raw.maxPiso) >= 1 ? Number(raw.maxPiso) : DEFAULT_CONFIG.maxPiso,
      maxBatchSize: Number.isInteger(Number(raw.maxBatchSize)) && Number(raw.maxBatchSize) >= 1 && Number(raw.maxBatchSize) <= 500
        ? Number(raw.maxBatchSize) : DEFAULT_CONFIG.maxBatchSize,
      maxDailyVouchers: Number.isInteger(Number(raw.maxDailyVouchers)) && Number(raw.maxDailyVouchers) >= 1
        ? Number(raw.maxDailyVouchers) : DEFAULT_CONFIG.maxDailyVouchers,
      expiryDays: Number.isInteger(Number(raw.expiryDays)) && Number(raw.expiryDays) >= 1 && Number(raw.expiryDays) <= 365
        ? Number(raw.expiryDays) : DEFAULT_CONFIG.expiryDays,
      apkDownloadUrl: sanitizeUrl(raw.apkDownloadUrl, DEFAULT_CONFIG.apkDownloadUrl),
      apkVersion: String(raw.apkVersion || DEFAULT_CONFIG.apkVersion).trim().slice(0, 32) || DEFAULT_CONFIG.apkVersion,
      printerShopUrl: sanitizeUrl(raw.printerShopUrl, DEFAULT_CONFIG.printerShopUrl),
    };
  }

  function ownerLabelFor(username) {
    const u = loadUsers().find((x) => x && x.username === username);
    return (u && (u.fullName || u.username)) || username;
  }

  function provisionedRoutersFor(username) {
    return (vpnRoutersOf(username) || []).filter((r) => r && r.status !== 'pending');
  }

  function evaluateEligibility(user) {
    const isAdmin = user.role === 'super-admin';
    const vs = user.voucherSystem || {};
    const routers = provisionedRoutersFor(user.username);
    const buod = vpnBuod(user.username) || {};
    const credits = {
      aktibo: isAdmin ? true : !!vpnAktibo(user),
      kredito: Number(buod.kredito || 0),
      arawNatitira: isAdmin ? 999 : Number(buod.arawNatitira || 0),
      mungkahiPiso: Number(buod.mungkahiPiso || 0),
      topupUrl: TOPUP_URL,
    };

    const enabled = isAdmin ? true : !!vs.enabled;
    const frozen = isAdmin ? false : !!vs.frozen;
    const hasRouter = isAdmin ? true : routers.length > 0;
    const canMint = enabled && !frozen && hasRouter && credits.aktibo;

    let lockReason = '';
    if (frozen) lockReason = 'frozen';
    else if (!enabled) lockReason = 'pending_approval';
    else if (!hasRouter) lockReason = 'no_router';
    else if (!credits.aktibo) lockReason = 'credits_expired';

    return {
      enabled,
      frozen,
      hasRouter,
      routerCount: routers.length,
      routers: routers.map((r) => ({
        id: r.id,
        name: r.mikrotikName || r.pangalan || r.id,
        port: r.port || null,
        status: r.status || 'provisioned',
      })),
      credits,
      canMint,
      lockReason,
    };
  }

  function getOperatorBalance(sukiUsername, ownerUsername) {
    const wallets = dbStore.loadJSON(OP_WALLETS_KEY, {}) || {};
    const row = wallets[sukiUsername] && wallets[sukiUsername][ownerUsername];
    return Math.max(0, Math.round(Number(row && row.sentimo) || 0));
  }

  function getTotalVoucherBalance(sukiUsername) {
    const userWallets = (dbStore.loadJSON(OP_WALLETS_KEY, {}) || {})[sukiUsername] || {};
    let total = 0;
    for (const row of Object.values(userWallets)) {
      total += Math.max(0, Math.round(Number(row && row.sentimo) || 0));
    }
    return total;
  }

  function getMaxVoucherBucket(sukiUsername) {
    const userWallets = (dbStore.loadJSON(OP_WALLETS_KEY, {}) || {})[sukiUsername] || {};
    let maxVal = 0;
    for (const row of Object.values(userWallets)) {
      const val = Math.max(0, Math.round(Number(row && row.sentimo) || 0));
      if (val > maxVal) maxVal = val;
    }
    return maxVal;
  }

  function findSpendableVoucherOwner(sukiUsername, preferredOwner, costSentimo) {
    const need = Math.max(1, Math.round(Number(costSentimo) || 0));
    const userWallets = (dbStore.loadJSON(OP_WALLETS_KEY, {}) || {})[sukiUsername] || {};
    const balOf = (owner) => Math.max(0, Math.round(Number(userWallets[owner] && userWallets[owner].sentimo) || 0));

    if (preferredOwner && balOf(preferredOwner) >= need) {
      return preferredOwner;
    }
    if (balOf('admin') >= need) {
      return 'admin';
    }
    let bestOwner = null;
    let bestBal = 0;
    for (const [owner, row] of Object.entries(userWallets)) {
      const bal = Math.max(0, Math.round(Number(row && row.sentimo) || 0));
      if (bal >= need && bal > bestBal) {
        bestOwner = owner;
        bestBal = bal;
      }
    }
    return bestOwner;
  }

  function getVoucherTxns(sukiUsername) {
    const list = (dbStore.loadJSON(OP_WALLET_TXNS_KEY, {}) || {})[sukiUsername];
    return Array.isArray(list) ? list : [];
  }

  async function mutateOpWallet(sukiUsername, ownerUsername, txn) {
    return withOpWalletLock(sukiUsername, ownerUsername, async () => {
      const sentimo = Math.round(Number(txn && txn.sentimo) || 0);
      if (!sukiUsername || !ownerUsername || !sentimo) {
        return { ok: false, error: 'Walang halagang itatala.', sentimo: 0 };
      }
      await dbStore.refreshKey(OP_WALLETS_KEY);
      await dbStore.refreshKey(OP_WALLET_TXNS_KEY);
      const wallets = dbStore.loadJSON(OP_WALLETS_KEY, {}) || {};
      const txnsMap = dbStore.loadJSON(OP_WALLET_TXNS_KEY, {}) || {};
      const userTxns = txnsMap[sukiUsername] || [];
      const id = String((txn && txn.id) || '').trim();

      if (!wallets[sukiUsername]) wallets[sukiUsername] = {};
      const current = Math.max(0, Math.round(Number(wallets[sukiUsername][ownerUsername] && wallets[sukiUsername][ownerUsername].sentimo) || 0));

      if (id && userTxns.some((e) => e && e.id === id)) {
        return { ok: true, error: '', sentimo: current, ulit: true };
      }

      const nextBal = current + sentimo;
      if (nextBal < 0) {
        return { ok: false, error: 'Kulang ang Voucher Balance para sa operator na ito.', sentimo: current };
      }

      const nowIso = new Date().toISOString();
      const entry = {
        id: id || ('opw-' + crypto.randomBytes(6).toString('hex')),
        ownerUsername,
        uri: String((txn && txn.uri) || (sentimo > 0 ? 'redeem' : 'bili')),
        sentimo,
        natira: nextBal,
        piso: Number(txn && txn.piso) || Math.abs(sentimo) / 100,
        ref: String((txn && txn.ref) || ''),
        note: String((txn && txn.note) || '').slice(0, 120),
        at: nowIso,
      };
      if (txn && txn.mac) entry.mac = String(txn.mac);
      if (txn && Number(txn.minuto) > 0) entry.minuto = Math.round(Number(txn.minuto));

      txnsMap[sukiUsername] = [entry].concat(userTxns).slice(0, OP_TXN_MAX);
      wallets[sukiUsername][ownerUsername] = { sentimo: nextBal, binago: nowIso };
      dbStore.saveJSON(OP_WALLET_TXNS_KEY, txnsMap);
      dbStore.saveJSON(OP_WALLETS_KEY, wallets);

      // Update cumulative per-operator spend counters so totals never truncate past OP_TXN_MAX.
      if ((entry.uri === 'bili' || entry.uri === 'bayad') && entry.sentimo < 0) {
        const statsMap = dbStore.loadJSON(OP_STATS_KEY, {}) || {};
        const curSt = statsMap[ownerUsername] || { spentSentimo: 0, spentCount: 0 };
        statsMap[ownerUsername] = {
          spentSentimo: Math.max(0, Number(curSt.spentSentimo || 0)) + Math.abs(entry.sentimo),
          spentCount: Math.max(0, Number(curSt.spentCount || 0)) + 1,
        };
        dbStore.saveJSON(OP_STATS_KEY, statsMap);
      } else if (entry.uri === 'bawi' && entry.sentimo > 0) {
        const statsMap = dbStore.loadJSON(OP_STATS_KEY, {}) || {};
        const curSt = statsMap[ownerUsername] || { spentSentimo: 0, spentCount: 0 };
        statsMap[ownerUsername] = {
          spentSentimo: Math.max(0, Number(curSt.spentSentimo || 0) - Math.abs(entry.sentimo)),
          spentCount: Math.max(0, Number(curSt.spentCount || 0) - 1),
        };
        dbStore.saveJSON(OP_STATS_KEY, statsMap);
      }
      return { ok: true, error: '', sentimo: nextBal };
    });
  }

  async function debitOperatorBalance(sukiUsername, ownerUsername, txn) {
    const sentimo = Math.abs(Math.round(Number(txn && txn.sentimo) || 0));
    if (!sentimo) return { ok: false, error: 'Walang halagang ibabawas.', sentimo: 0 };
    return mutateOpWallet(sukiUsername, ownerUsername, Object.assign({}, txn, {
      uri: (txn && txn.uri) || 'bili',
      sentimo: -sentimo,
    }));
  }

  async function refundOperatorBalance(sukiUsername, ownerUsername, txn) {
    const sentimo = Math.abs(Math.round(Number(txn && txn.sentimo) || 0));
    if (!sentimo) return { ok: false, error: 'Walang halagang ibabalik.', sentimo: 0 };
    return mutateOpWallet(sukiUsername, ownerUsername, Object.assign({}, txn, {
      uri: 'bawi',
      sentimo,
    }));
  }

  function getOperatorSalesSummary(ownerUsername) {
    const vouchersMap = dbStore.loadJSON(VOUCHERS_KEY, {}) || {};
    const statsMap = dbStore.loadJSON(OP_STATS_KEY, {}) || {};
    const todayIso = new Date().toISOString();

    let issuedPiso = 0;
    let issuedCount = 0;
    let redeemedPiso = 0;
    let redeemedCount = 0;
    let todayIssuedPiso = 0;
    let todayIssuedCount = 0;

    for (const v of Object.values(vouchersMap)) {
      if (!v || v.ownerUsername !== ownerUsername) continue;
      if (v.status !== 'voided') {
        issuedPiso += Number(v.amountPiso || 0);
        issuedCount += 1;
        if (isSameManilaDay(v.createdAt, todayIso)) {
          todayIssuedPiso += Number(v.amountPiso || 0);
          todayIssuedCount += 1;
        }
      }
      if (v.status === 'redeemed') {
        redeemedPiso += Number(v.amountPiso || 0);
        redeemedCount += 1;
      }
    }

    let spentSentimo = 0;
    let spentCount = 0;
    if (statsMap[ownerUsername]) {
      spentSentimo = Math.max(0, Math.round(Number(statsMap[ownerUsername].spentSentimo) || 0));
      spentCount = Math.max(0, Math.round(Number(statsMap[ownerUsername].spentCount) || 0));
    } else {
      // Fallback signed sum (clamp once at end to avoid newest-first refund inflation).
      const txnsMap = dbStore.loadJSON(OP_WALLET_TXNS_KEY, {}) || {};
      for (const list of Object.values(txnsMap)) {
        if (!Array.isArray(list)) continue;
        for (const e of list) {
          if (!e || e.ownerUsername !== ownerUsername) continue;
          if ((e.uri === 'bili' || e.uri === 'bayad') && Number(e.sentimo) < 0) {
            spentSentimo += Math.abs(Number(e.sentimo));
            spentCount += 1;
          } else if (e.uri === 'bawi' && Number(e.sentimo) > 0) {
            spentSentimo -= Math.abs(Number(e.sentimo));
            spentCount -= 1;
          }
        }
      }
      spentSentimo = Math.max(0, spentSentimo);
      spentCount = Math.max(0, spentCount);
    }

    return {
      issuedPiso,
      issuedCount,
      redeemedPiso,
      redeemedCount,
      spentPiso: Math.round(spentSentimo) / 100,
      spentCount,
      todayIssuedPiso,
      todayIssuedCount,
    };
  }

  // ---- PUBLIC ----
  app.get('/api/voucher-app/public-info', (_req, res) => {
    const cfg = loadConfig();
    res.json({
      success: true,
      error: '',
      data: {
        apkDownloadUrl: cfg.apkDownloadUrl,
        apkVersion: cfg.apkVersion,
        printerShopUrl: cfg.printerShopUrl,
      },
    });
  });

  // ---- OPERATOR (Bearer mobile token) ----
  app.get('/api/voucher-app/me', requireMobileOperator, (req, res) => {
    const user = req.mobileUser;
    const cfg = loadConfig();
    const elig = evaluateEligibility(user);
    const sales = getOperatorSalesSummary(user.username);
    res.json({
      success: true,
      error: '',
      data: {
        user: {
          username: user.username,
          fullName: user.fullName || '',
          email: user.email || '',
          role: user.role,
        },
        eligibility: {
          enabled: elig.enabled,
          frozen: elig.frozen,
          hasRouter: elig.hasRouter,
          routerCount: elig.routerCount,
          canMint: elig.canMint,
          lockReason: elig.lockReason,
        },
        routers: elig.routers,
        credits: elig.credits,
        sales,
        limits: {
          minPiso: cfg.minPiso,
          maxPiso: cfg.maxPiso,
          maxBatchSize: cfg.maxBatchSize,
          maxDailyVouchers: cfg.maxDailyVouchers,
          expiryDays: cfg.expiryDays,
        },
      },
    });
  });

  app.post('/api/voucher-app/vouchers', requireMobileOperator, async (req, res) => {
    const b = req.body || {};
    const cfg = loadConfig();
    const amountPiso = Number(b.amountPiso);
    const quantity = b.quantity === undefined || b.quantity === null ? 1 : Number(b.quantity);
    const note = String(b.note || '').trim().slice(0, 120);
    const prefixCheck = sanitizePrefix(b.prefix);
    if (!prefixCheck.ok) {
      return res.status(400).json({
        success: false,
        error: prefixCheck.error,
      });
    }
    const prefix = prefixCheck.prefix;

    if (!Number.isInteger(amountPiso) || amountPiso < cfg.minPiso || amountPiso > cfg.maxPiso) {
      return res.status(400).json({
        success: false,
        error: `Ang halaga ay dapat buong numero mula ₱${cfg.minPiso} hanggang ₱${cfg.maxPiso}.`,
      });
    }
    if (!Number.isInteger(quantity) || quantity < 1 || quantity > cfg.maxBatchSize) {
      return res.status(400).json({
        success: false,
        error: `Ang dami ay dapat mula 1 hanggang ${cfg.maxBatchSize} piraso.`,
      });
    }

    const user = req.mobileUser;
    const elig = evaluateEligibility(user);
    if (!elig.canMint) {
      const messages = {
        frozen: 'Naka-freeze ang Voucher System ng account mo. Makipag-ugnayan sa AranesTech.',
        pending_approval: 'Hindi pa naka-enable ang Voucher System sa account mo. Hinihintay pa ang approval.',
        no_router: 'Kailangan may kahit isang active/provisioned MikroTik router sa account mo.',
        credits_expired: 'Ubos na ang credits mo sa remote.aranestech.com. Mag-top up muna para makagawa ulit ng voucher.',
      };
      return res.status(403).json({
        success: false,
        error: messages[elig.lockReason] || 'Hindi makagawa ng voucher ngayon.',
        data: { lockReason: elig.lockReason, topupUrl: TOPUP_URL },
      });
    }

    const result = await withVoucherLock(async () => {
      const freshUser = loadUsers().find((x) => x && x.username === user.username) || user;
      const freshElig = evaluateEligibility(freshUser);
      if (freshUser.status === 'disabled' || !freshElig.canMint) {
        return {
          status: 403,
          body: {
            success: false,
            error: 'Nagbago ang status ng account mo. I-refresh ang app.',
            data: { lockReason: freshUser.status === 'disabled' ? 'disabled' : freshElig.lockReason, topupUrl: TOPUP_URL },
          },
        };
      }
      await dbStore.refreshKey(VOUCHERS_KEY);
      await dbStore.refreshKey(BATCHES_KEY);
      const vouchersMap = dbStore.loadJSON(VOUCHERS_KEY, {}) || {};
      const batchesMap = dbStore.loadJSON(BATCHES_KEY, {}) || {};
      const nowMs = Date.now();
      const nowIso = new Date(nowMs).toISOString();
      const expiresAt = new Date(nowMs + cfg.expiryDays * 86400000).toISOString();

      let todayCount = 0;
      for (const v of Object.values(vouchersMap)) {
        if (v && v.ownerUsername === freshUser.username && isSameManilaDay(v.createdAt, nowIso)) {
          todayCount += 1;
        }
      }
      if (freshUser.role !== 'super-admin' && todayCount + quantity > cfg.maxDailyVouchers) {
        return {
          status: 429,
          body: {
            success: false,
            error: `Naabot na ang daily limit (${cfg.maxDailyVouchers} vouchers/araw). Subukan ulit bukas.`,
          },
        };
      }

      const batchId = 'BAT-' + nowMs.toString(36).toUpperCase() + '-' + crypto.randomBytes(2).toString('hex').toUpperCase();
      const created = [];
      for (let i = 0; i < quantity; i += 1) {
        const code = generateVoucherCode(vouchersMap, prefix);
        const item = {
          id: 'v_' + crypto.randomBytes(6).toString('hex'),
          code,
          batchId,
          ownerUsername: user.username,
          amountPiso,
          note,
          status: 'active',
          createdAt: nowIso,
          expiresAt,
          redeemedBy: null,
          redeemedAt: null,
          voidedAt: null,
        };
        vouchersMap[code] = item;
        created.push(item);
      }

      batchesMap[batchId] = {
        batchId,
        ownerUsername: user.username,
        amountPiso,
        quantity,
        note,
        createdAt: nowIso,
        expiresAt,
        codes: created.map((v) => v.code),
      };

      dbStore.saveJSON(VOUCHERS_KEY, vouchersMap);
      dbStore.saveJSON(BATCHES_KEY, batchesMap);

      return {
        status: 200,
        body: {
          success: true,
          error: '',
          data: {
            batchId,
            prefix,
            createdAt: nowIso,
            amountPiso,
            quantity,
            note,
            vouchers: created,
          },
        },
      };
    });

    res.status(result.status).json(result.body);
  });

  app.get('/api/voucher-app/vouchers', requireMobileOperator, (req, res) => {
    const user = req.mobileUser;
    const statusFilter = String((req.query && req.query.status) || 'all').toLowerCase();
    const batchFilter = String((req.query && req.query.batchId) || '').trim();
    const limit = Math.min(200, Math.max(1, parseInt((req.query && req.query.limit) || '50', 10) || 50));
    const offset = Math.max(0, parseInt((req.query && req.query.offset) || '0', 10) || 0);
    const nowMs = Date.now();

    const vouchersMap = dbStore.loadJSON(VOUCHERS_KEY, {}) || {};
    let list = Object.values(vouchersMap)
      .filter((v) => v && v.ownerUsername === user.username)
      .map((v) => Object.assign({}, v, { status: effectiveStatus(v, nowMs) }));

    if (batchFilter) list = list.filter((v) => v.batchId === batchFilter);
    if (statusFilter && statusFilter !== 'all') {
      list = list.filter((v) => v.status === statusFilter);
    }

    list.sort((a, b) => Date.parse(b.createdAt) - Date.parse(a.createdAt));
    const total = list.length;
    res.json({
      success: true,
      error: '',
      data: {
        total,
        limit,
        offset,
        vouchers: list.slice(offset, offset + limit),
      },
    });
  });

  app.get('/api/voucher-app/batches', requireMobileOperator, (req, res) => {
    const user = req.mobileUser;
    const nowMs = Date.now();
    const batchesMap = dbStore.loadJSON(BATCHES_KEY, {}) || {};
    const vouchersMap = dbStore.loadJSON(VOUCHERS_KEY, {}) || {};

    const list = Object.values(batchesMap)
      .filter((b) => b && b.ownerUsername === user.username)
      .map((b) => {
        const counts = { active: 0, redeemed: 0, voided: 0, expired: 0 };
        for (const code of b.codes || []) {
          const v = vouchersMap[code];
          const st = effectiveStatus(v, nowMs);
          if (counts[st] !== undefined) counts[st] += 1;
        }
        return {
          batchId: b.batchId,
          amountPiso: b.amountPiso,
          quantity: b.quantity,
          note: b.note || '',
          createdAt: b.createdAt,
          expiresAt: b.expiresAt,
          counts,
        };
      })
      .sort((a, b) => Date.parse(b.createdAt) - Date.parse(a.createdAt));

    res.json({ success: true, error: '', data: { batches: list } });
  });

  app.post('/api/voucher-app/vouchers/:id/void', requireMobileOperator, async (req, res) => {
    const user = req.mobileUser;
    const id = String((req.params && req.params.id) || '').trim();

    const result = await withVoucherLock(async () => {
      await dbStore.refreshKey(VOUCHERS_KEY);
      const vouchersMap = dbStore.loadJSON(VOUCHERS_KEY, {}) || {};
      const entry = Object.values(vouchersMap).find((v) => v && v.id === id && v.ownerUsername === user.username);
      if (!entry) {
        return { status: 404, body: { success: false, error: 'Hindi nahanap ang voucher.' } };
      }
      if (entry.status === 'redeemed') {
        return { status: 409, body: { success: false, error: 'Na-redeem na ang voucher na ito — hindi na puwedeng i-void.' } };
      }
      if (entry.status === 'voided') {
        return { status: 409, body: { success: false, error: 'Naka-void na ang voucher na ito.' } };
      }
      if (isExpiredVoucher(entry)) {
        return { status: 400, body: { success: false, error: 'Expired na ang voucher na ito.' } };
      }
      entry.status = 'voided';
      entry.voidedAt = new Date().toISOString();
      vouchersMap[entry.code] = entry;
      dbStore.saveJSON(VOUCHERS_KEY, vouchersMap);
      return { status: 200, body: { success: true, error: '', data: { voucher: entry } } };
    });

    res.status(result.status).json(result.body);
  });

  app.post('/api/voucher-app/batches/:batchId/void', requireMobileOperator, async (req, res) => {
    const user = req.mobileUser;
    const batchId = String((req.params && req.params.batchId) || '').trim();

    const result = await withVoucherLock(async () => {
      await dbStore.refreshKey(BATCHES_KEY);
      await dbStore.refreshKey(VOUCHERS_KEY);
      const batchesMap = dbStore.loadJSON(BATCHES_KEY, {}) || {};
      const vouchersMap = dbStore.loadJSON(VOUCHERS_KEY, {}) || {};
      const batch = batchesMap[batchId];
      if (!batch || batch.ownerUsername !== user.username) {
        return { status: 404, body: { success: false, error: 'Hindi nahanap ang batch.' } };
      }

      const nowIso = new Date().toISOString();
      const nowMs = Date.now();
      let voidedCount = 0;
      let skippedRedeemedCount = 0;
      for (const code of batch.codes || []) {
        const v = vouchersMap[code];
        if (!v) continue;
        if (v.status === 'redeemed') {
          skippedRedeemedCount += 1;
          continue;
        }
        if (v.status === 'active' && !isExpiredVoucher(v, nowMs)) {
          v.status = 'voided';
          v.voidedAt = nowIso;
          voidedCount += 1;
        }
      }
      dbStore.saveJSON(VOUCHERS_KEY, vouchersMap);
      return {
        status: 200,
        body: {
          success: true,
          error: '',
          data: { batchId, voidedCount, skippedRedeemedCount },
        },
      };
    });

    res.status(result.status).json(result.body);
  });

  // ---- SUKI ----
  app.post('/api/suki/voucher/redeem', requireSuki, async (req, res) => {
    const suki = getSukiUser(req);
    if (!suki || !suki.username) {
      return res.status(403).json({ success: false, error: 'Suki account lang ang pwede dito.' });
    }
    const code = normalizeCode(req.body && req.body.code);
    if (!code) {
      return res.status(400).json({ success: false, error: 'Ilagay ang voucher code.' });
    }

    const recentFails = pruneRedeemFailures(suki.username, Date.now());
    if (recentFails.length >= redeemMaxFails) {
      return res.status(429).json({
        success: false,
        error: 'Masyadong maraming maling voucher code. Subukan ulit makalipas ang 10 minuto.',
      });
    }

    const result = await withVoucherLock(async () => {
      await dbStore.refreshKey(VOUCHERS_KEY);
      const vouchersMap = dbStore.loadJSON(VOUCHERS_KEY, {}) || {};
      const voucher = vouchersMap[code];
      if (!voucher) {
        recordRedeemFailure(suki.username, Date.now());
        return { status: 404, body: { success: false, error: 'Walang ganyang voucher code.' } };
      }
      if (voucher.status === 'redeemed') {
        return { status: 409, body: { success: false, error: 'Nagamit na ang voucher code na ito.' } };
      }
      if (voucher.status === 'voided') {
        return { status: 409, body: { success: false, error: 'Kanselado/voided na ang voucher na ito.' } };
      }
      if (isExpiredVoucher(voucher)) {
        return { status: 400, body: { success: false, error: 'Expired na ang voucher code na ito.' } };
      }

      if (voucher.kind === 'wifi_time') {
        if (typeof hsGrantTime !== 'function') {
          return { status: 503, body: { success: false, error: 'Hindi available ang Wi-Fi Add Time ngayon.' } };
        }
        const rawMac = req.body && req.body.mac;
        const targetMac = (rawMac && isValidMac(rawMac))
          ? normMac(rawMac)
          : (getSukiDeviceMac ? getSukiDeviceMac(suki.username) : null);
        if (!targetMac || !isValidMac(targetMac)) {
          return {
            status: 400,
            body: {
              success: false,
              error: 'Ikonekta muna ang device mo sa PisoWiFi o buksan mula sa Wi-Fi portal para ma-add time ang voucher na ito.',
            },
          };
        }
        const rk = voucher.routerKey;
        const rl = voucher.routerLabel || savedRouterLabel(rk) || rk;
        if (typeof hsDeviceOnRouter === 'function') {
          const where = await hsDeviceOnRouter(rk, targetMac);
          if (where && where.known && !where.present) {
            return {
              status: 400,
              body: {
                success: false,
                error: 'Hindi makita ang device mo sa Wi-Fi router na "' + rl + '". Siguraduhing nakakonekta ka sa tamang Wi-Fi.',
              },
            };
          }
        }

        const prevStatus = voucher.status;
        voucher.status = 'redeemed';
        voucher.redeemedBy = suki.username;
        voucher.redeemedMac = targetMac;
        voucher.redeemedAt = new Date().toISOString();
        voucher.redeemedRouterKey = rk;
        voucher.redeemedRouterName = rl;
        vouchersMap[code] = voucher;
        dbStore.saveJSON(VOUCHERS_KEY, vouchersMap);

        let g;
        try {
          g = await hsGrantTime(rk, targetMac, voucher.minutes, 'wfv-' + voucher.code, 'wifi-voucher');
        } catch (e) {
          g = { ok: false, error: (e && e.message) || 'Hindi maabot ang router.' };
        }

        if (!g || g.ok === false) {
          voucher.status = prevStatus;
          voucher.redeemedBy = null;
          voucher.redeemedMac = null;
          voucher.redeemedAt = null;
          delete voucher.redeemedRouterKey;
          delete voucher.redeemedRouterName;
          vouchersMap[code] = voucher;
          dbStore.saveJSON(VOUCHERS_KEY, vouchersMap);
          return {
            status: 502,
            body: { success: false, error: (g && g.error) || 'Hindi maabot ang Wi-Fi router. Subukan ulit.' },
          };
        }

        redeemFailures.delete(suki.username);
        return {
          status: 200,
          body: {
            success: true,
            error: '',
            data: {
              kind: 'wifi_time',
              code: voucher.code,
              minutes: voucher.minutes,
              routerLabel: rl,
              mac: targetMac,
              voucher: g.code || targetMac,
              totalSeconds: g.seconds || 0,
              reconnected: !!g.reconnected,
            },
          },
        };
      }

      const addedSentimo = Math.round(Number(voucher.amountPiso) * 100);
      const prevStatus = voucher.status;
      const portalKey = String((req.body && req.body.key) || '').trim();
      const portalRouter = portalKey ? resolvePortalRouter(portalKey) : null;
      voucher.status = 'redeemed';
      voucher.redeemedBy = suki.username;
      voucher.redeemedAt = new Date().toISOString();
      if (portalRouter && portalRouter.routerKey) {
        voucher.redeemedRouterKey = String(portalRouter.routerKey);
        voucher.redeemedRouterName = String(portalRouter.routerLabel || portalRouter.routerKey);
      }
      vouchersMap[code] = voucher;
      dbStore.saveJSON(VOUCHERS_KEY, vouchersMap);

      let credit;
      try {
        credit = await mutateOpWallet(suki.username, voucher.ownerUsername, {
          id: 'voucher:' + voucher.id + ':redeem',
          uri: 'redeem',
          sentimo: addedSentimo,
          piso: voucher.amountPiso,
          ref: voucher.code,
          note: 'Voucher redeem',
        });
      } catch (e) {
        credit = { ok: false, error: (e && e.message) || 'Hindi naidagdag ang balanse.' };
      }

      if (!credit || !credit.ok) {
        // Revert voucher back to active so Suki never loses a paid voucher on wallet write failure.
        voucher.status = prevStatus;
        voucher.redeemedBy = null;
        voucher.redeemedAt = null;
        delete voucher.redeemedRouterKey;
        delete voucher.redeemedRouterName;
        vouchersMap[code] = voucher;
        dbStore.saveJSON(VOUCHERS_KEY, vouchersMap);
        return { status: 500, body: { success: false, error: (credit && credit.error) || 'Hindi naidagdag ang balanse.' } };
      }

      redeemFailures.delete(suki.username);

      return {
        status: 200,
        body: {
          success: true,
          error: '',
          data: {
            code: voucher.code,
            ownerUsername: voucher.ownerUsername,
            ownerLabel: ownerLabelFor(voucher.ownerUsername),
            addedSentimo,
            newBalanceSentimo: credit.sentimo,
          },
        },
      };
    });

    res.status(result.status).json(result.body);
  });

  app.get('/api/suki/voucher/balances', requireSuki, (req, res) => {
    const suki = getSukiUser(req);
    if (!suki || !suki.username) {
      return res.status(403).json({ success: false, error: 'Suki account lang ang pwede dito.' });
    }
    const wallets = (dbStore.loadJSON(OP_WALLETS_KEY, {}) || {})[suki.username] || {};
    const balances = Object.keys(wallets)
      .map((ownerUsername) => {
        const sentimo = Math.max(0, Math.round(Number(wallets[ownerUsername] && wallets[ownerUsername].sentimo) || 0));
        return {
          ownerUsername,
          ownerLabel: ownerLabelFor(ownerUsername),
          sentimo,
          piso: sentimo / 100,
          updatedAt: (wallets[ownerUsername] && wallets[ownerUsername].binago) || null,
        };
      })
      .filter((b) => b.sentimo > 0);

    const txns = ((dbStore.loadJSON(OP_WALLET_TXNS_KEY, {}) || {})[suki.username] || []).slice(0, 50);
    const portalKey = String((req.query && req.query.key) || '').trim();
    const portalOwner = portalKey ? resolvePortalOwner(portalKey) : null;
    const currentRouter = portalOwner && portalOwner.username
      ? {
          ownerUsername: portalOwner.username,
          ownerLabel: ownerLabelFor(portalOwner.username),
          routerName: portalOwner.pangalan || '',
          balanceSentimo: getOperatorBalance(suki.username, portalOwner.username),
        }
      : null;
    res.json({ success: true, error: '', data: { balances, txns, currentRouter } });
  });

  // ---- SHOP ORDER WI-FI TIME VOUCHERS (WF-XXXXXX) ----
  app.post('/api/hotspot/shop-voucher', async (req, res) => {
    if (typeof shopAuth !== 'function' || !shopAuth(req)) {
      return res.status(401).json({ success: false, error: 'Hindi kilalang tindahan.' });
    }
    const b = req.body || {};
    const key = String(b.key || '').trim();
    const routerKey = (key && typeof routerKeyForWebhookKey === 'function')
      ? routerKeyForWebhookKey(key)
      : null;
    if (!routerKey) {
      return res.status(401).json({ success: false, error: 'Walang router na may ganitong webhook key.' });
    }
    const minutes = Math.round(Number(b.minutes) || 0);
    if (!(minutes >= 1 && minutes <= shopVoucherMaxMinutes)) {
      return res.status(400).json({
        success: false,
        error: `Ang Wi-Fi voucher minutes ay dapat 1 hanggang ${shopVoucherMaxMinutes} min lang.`,
      });
    }
    const ref = String(b.ref || '').replace(/[^A-Za-z0-9._-]/g, '').slice(0, 64);
    if (!ref) {
      return res.status(400).json({ success: false, error: 'Walang sanggunian (ref) ang order.' });
    }
    const orderNumber = String(b.orderNumber || '').trim().slice(0, 40);
    const storeName = String(b.storeName || '').trim().slice(0, 80);
    const routerLabel = savedRouterLabel(routerKey) || routerKey;

    const result = await withVoucherLock(async () => {
      await dbStore.refreshKey(VOUCHERS_KEY);
      const vouchersMap = dbStore.loadJSON(VOUCHERS_KEY, {}) || {};

      // Idempotency: return existing active/redeemed wifi_time voucher for the same order ref.
      for (const existing of Object.values(vouchersMap)) {
        if (
          existing &&
          existing.kind === 'wifi_time' &&
          existing.shopRef === ref &&
          existing.routerKey === routerKey &&
          existing.status !== 'voided'
        ) {
          return {
            status: 200,
            body: {
              success: true,
              error: '',
              data: {
                code: existing.code,
                minutes: existing.minutes,
                routerKey: existing.routerKey,
                routerLabel: existing.routerLabel || routerLabel,
                expiresAt: existing.expiresAt,
                status: effectiveStatus(existing),
                alreadyExists: true,
              },
            },
          };
        }
      }

      const code = generateVoucherCode(vouchersMap, 'WF');
      const now = new Date();
      const expiresAt = new Date(now.getTime() + shopVoucherExpiryDays * 86400000).toISOString();
      const voucher = {
        id: 'wfv_' + crypto.randomBytes(6).toString('hex'),
        code,
        kind: 'wifi_time',
        minutes,
        amountPiso: 0,
        routerKey,
        routerLabel,
        ownerUsername: 'shop',
        shopRef: ref,
        orderNumber,
        storeName,
        status: 'active',
        createdAt: now.toISOString(),
        expiresAt,
        redeemedBy: null,
        redeemedMac: null,
        redeemedAt: null,
      };
      vouchersMap[code] = voucher;
      dbStore.saveJSON(VOUCHERS_KEY, vouchersMap);

      return {
        status: 201,
        body: {
          success: true,
          error: '',
          data: {
            code: voucher.code,
            minutes: voucher.minutes,
            routerKey: voucher.routerKey,
            routerLabel: voucher.routerLabel,
            expiresAt: voucher.expiresAt,
            status: 'active',
            alreadyExists: false,
          },
        },
      };
    });

    res.status(result.status).json(result.body);
  });

  app.post('/api/hotspot/shop-voucher/void', async (req, res) => {
    if (typeof shopAuth !== 'function' || !shopAuth(req)) {
      return res.status(401).json({ success: false, error: 'Hindi kilalang tindahan.' });
    }
    const b = req.body || {};
    const code = normalizeCode(b.code);
    const ref = String(b.ref || '').replace(/[^A-Za-z0-9._-]/g, '').slice(0, 64);
    if (!code && !ref) {
      return res.status(400).json({ success: false, error: 'Kailangan ng voucher code o ref.' });
    }

    const result = await withVoucherLock(async () => {
      await dbStore.refreshKey(VOUCHERS_KEY);
      const vouchersMap = dbStore.loadJSON(VOUCHERS_KEY, {}) || {};
      let target = code ? vouchersMap[code] : null;
      if (!target && ref) {
        target = Object.values(vouchersMap).find(
          (v) => v && v.kind === 'wifi_time' && v.shopRef === ref
        ) || null;
      }
      if (!target || target.kind !== 'wifi_time' || target.status !== 'active') {
        return {
          status: 200,
          body: { success: true, error: '', data: { voided: false, code: target ? target.code : (code || null) } },
        };
      }
      target.status = 'voided';
      target.voidedAt = new Date().toISOString();
      vouchersMap[target.code] = target;
      dbStore.saveJSON(VOUCHERS_KEY, vouchersMap);
      return {
        status: 200,
        body: { success: true, error: '', data: { voided: true, code: target.code } },
      };
    });

    res.status(result.status).json(result.body);
  });

  app.post('/api/hotspot/voucher/redeem', async (req, res) => {
    const b = req.body || {};
    const code = normalizeCode(b.code);
    const key = String(b.key || '').trim();
    const rawMac = String(b.mac || '').trim();

    if (!code) {
      return res.status(400).json({ success: false, error: 'Enter your Wi-Fi voucher code.' });
    }
    const routerKey = (key && typeof routerKeyForWebhookKey === 'function')
      ? routerKeyForWebhookKey(key)
      : null;
    if (!routerKey) {
      return res.status(400).json({ success: false, error: 'Invalid Wi-Fi portal link.' });
    }
    if (!isValidMac(rawMac)) {
      return res.status(400).json({ success: false, error: 'Cannot identify your device. Please open from the Wi-Fi login screen.' });
    }
    const mac = normMac(rawMac);
    const rateKey = 'portal:' + mac;
    if (pruneRedeemFailures(rateKey, Date.now()).length >= redeemMaxFails) {
      return res.status(429).json({
        success: false,
        error: 'Too many invalid voucher attempts. Please try again in 10 minutes.',
      });
    }
    if (typeof hsGrantTime !== 'function') {
      return res.status(503).json({ success: false, error: 'Wi-Fi voucher redemption is temporarily unavailable.' });
    }

    const routerLabel = savedRouterLabel(routerKey) || routerKey;

    const result = await withVoucherLock(async () => {
      await dbStore.refreshKey(VOUCHERS_KEY);
      const vouchersMap = dbStore.loadJSON(VOUCHERS_KEY, {}) || {};
      const voucher = vouchersMap[code];
      if (!voucher) {
        recordRedeemFailure(rateKey, Date.now());
        return { status: 404, body: { success: false, error: 'Invalid voucher code.' } };
      }
      if (voucher.kind !== 'wifi_time') {
        return {
          status: 400,
          body: { success: false, error: 'This is a Wallet voucher. Please redeem it in the Suki Dashboard.' },
        };
      }
      if (voucher.status === 'redeemed') {
        return { status: 409, body: { success: false, error: 'This voucher code has already been used.' } };
      }
      if (voucher.status === 'voided') {
        return { status: 409, body: { success: false, error: 'This voucher code has been cancelled.' } };
      }
      if (isExpiredVoucher(voucher)) {
        return { status: 400, body: { success: false, error: 'This voucher code has expired.' } };
      }
      if (voucher.routerKey !== routerKey) {
        return { status: 400, body: { success: false, error: 'This voucher is for a different PisoWiFi router.' } };
      }

      if (typeof hsDeviceOnRouter === 'function') {
        const where = await hsDeviceOnRouter(routerKey, mac);
        if (where && where.known && !where.present) {
          return {
            status: 400,
            body: { success: false, error: 'Device not found on "' + routerLabel + '". Make sure you are connected to the store Wi-Fi.' },
          };
        }
      }

      const prevStatus = voucher.status;
      voucher.status = 'redeemed';
      voucher.redeemedBy = rateKey;
      voucher.redeemedMac = mac;
      voucher.redeemedAt = new Date().toISOString();
      voucher.redeemedRouterKey = routerKey;
      voucher.redeemedRouterName = routerLabel;
      vouchersMap[code] = voucher;
      dbStore.saveJSON(VOUCHERS_KEY, vouchersMap);

      let g;
      try {
        g = await hsGrantTime(routerKey, mac, voucher.minutes, 'wfv-' + voucher.code, 'wifi-voucher');
      } catch (e) {
        g = { ok: false, error: (e && e.message) || 'Router unreachable.' };
      }

      if (!g || g.ok === false) {
        voucher.status = prevStatus;
        voucher.redeemedBy = null;
        voucher.redeemedMac = null;
        voucher.redeemedAt = null;
        delete voucher.redeemedRouterKey;
        delete voucher.redeemedRouterName;
        vouchersMap[code] = voucher;
        dbStore.saveJSON(VOUCHERS_KEY, vouchersMap);
        return {
          status: 502,
          body: { success: false, error: (g && g.error) || 'Could not reach the Wi-Fi router. Please try again.' },
        };
      }

      redeemFailures.delete(rateKey);
      return {
        status: 200,
        body: {
          success: true,
          error: '',
          data: {
            kind: 'wifi_time',
            code: voucher.code,
            minutes: voucher.minutes,
            router: routerLabel,
            totalSeconds: g.seconds || 0,
            voucher: g.code || mac,
            mac,
            reconnected: !!g.reconnected,
          },
        },
      };
    });

    res.status(result.status).json(result.body);
  });

  // ---- SUPER ADMIN ----
  app.get('/api/admin/voucher-system/config', requireSuperAdmin, (_req, res) => {
    res.json({ success: true, error: '', data: loadConfig() });
  });

  app.post('/api/admin/voucher-system/config', requireSuperAdmin, (req, res) => {
    const b = req.body || {};
    const cur = loadConfig();
    const parseIntField = (name, min, max, fallback) => {
      if (b[name] === undefined) return { ok: true, value: fallback };
      const num = Number(b[name]);
      if (!Number.isInteger(num) || num < min || num > max) {
        return { ok: false, error: `${name} must be an integer between ${min} and ${max}.` };
      }
      return { ok: true, value: num };
    };
    const rMin = parseIntField('minPiso', 1, 100000, cur.minPiso);
    const rMax = parseIntField('maxPiso', 1, 100000, cur.maxPiso);
    const rBatch = parseIntField('maxBatchSize', 1, 500, cur.maxBatchSize);
    const rDaily = parseIntField('maxDailyVouchers', 1, 100000, cur.maxDailyVouchers);
    const rExp = parseIntField('expiryDays', 1, 365, cur.expiryDays);
    for (const r of [rMin, rMax, rBatch, rDaily, rExp]) {
      if (!r.ok) return res.status(400).json({ success: false, error: r.error });
    }
    const next = {
      minPiso: rMin.value,
      maxPiso: rMax.value,
      maxBatchSize: rBatch.value,
      maxDailyVouchers: rDaily.value,
      expiryDays: rExp.value,
      apkDownloadUrl: b.apkDownloadUrl !== undefined ? sanitizeUrl(b.apkDownloadUrl, cur.apkDownloadUrl) : cur.apkDownloadUrl,
      apkVersion: b.apkVersion !== undefined ? String(b.apkVersion || '').trim().slice(0, 32) || cur.apkVersion : cur.apkVersion,
      printerShopUrl: b.printerShopUrl !== undefined ? sanitizeUrl(b.printerShopUrl, cur.printerShopUrl) : cur.printerShopUrl,
    };
    if (next.minPiso > next.maxPiso) {
      return res.status(400).json({ success: false, error: 'minPiso must not exceed maxPiso.' });
    }
    dbStore.saveJSON(CONFIG_KEY, next);
    res.json({ success: true, error: '', data: next });
  });

  app.get('/api/admin/voucher-system/operators', requireSuperAdmin, (req, res) => {
    const includeAdmins = req.query && (req.query.includeAdmins === '1' || req.query.includeAdmins === 'true');
    const operators = loadUsers()
      .filter((u) => u && (isVpnUser(u) || (includeAdmins && u.role === 'super-admin')))
      .map((u) => {
        const elig = evaluateEligibility(u);
        const sales = getOperatorSalesSummary(u.username);
        return {
          username: u.username,
          fullName: u.fullName || '',
          email: u.email || '',
          enabled: elig.enabled,
          frozen: elig.frozen,
          routerCount: elig.routerCount,
          creditsActive: elig.credits.aktibo,
          arawNatitira: elig.credits.arawNatitira,
          sales,
        };
      });
    res.json({ success: true, error: '', data: { operators } });
  });

  app.post('/api/admin/voucher-system/operators/:username/access', requireSuperAdmin, (req, res) => {
    const target = String((req.params && req.params.username) || '').trim();
    const users = loadUsers();
    const u = users.find((x) => x && x.username === target);
    if (!u) {
      return res.status(404).json({ success: false, error: 'Hindi nahanap ang operator.' });
    }
    const b = req.body || {};
    if (!u.voucherSystem || typeof u.voucherSystem !== 'object') {
      u.voucherSystem = { enabled: false, frozen: false };
    }
    if (b.enabled !== undefined) u.voucherSystem.enabled = !!b.enabled;
    if (b.frozen !== undefined) u.voucherSystem.frozen = !!b.frozen;
    saveUsers(users);
    res.json({
      success: true,
      error: '',
      data: { username: u.username, voucherSystem: u.voucherSystem },
    });
  });

  return {
    getOperatorBalance,
    getTotalVoucherBalance,
    getMaxVoucherBucket,
    findSpendableVoucherOwner,
    getVoucherTxns,
    debitOperatorBalance,
    refundOperatorBalance,
    getOperatorSalesSummary,
    ownerLabelFor,
  };
}

module.exports = { registerVoucherWalletRoutes, DEFAULT_CONFIG, normalizeCode };

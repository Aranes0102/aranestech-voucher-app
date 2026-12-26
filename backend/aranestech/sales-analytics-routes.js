'use strict';

const crypto = require('crypto');

function isVoucherSalesEvent(ev) {
  if (!ev || typeof ev !== 'object') return false;
  const src = String(ev.paymentSource || '').trim().toLowerCase();
  const vendo = String(ev.vendoName || '').trim().toLowerCase();
  return src === 'voucher' || vendo === 'voucher';
}

function round2(n) {
  return Math.round((Number(n) || 0) * 100) / 100;
}

function toPhDay(tsMs) {
  return new Date(tsMs + 8 * 3600 * 1000).toISOString().slice(0, 10);
}

function registerSalesAnalyticsRoutes(app, deps) {
  const {
    dbStore,
    loadUsers,
    saveUsers,
    bcrypt,
    otpMail,
    requireMobileOperator,
    coinPeriodRange,
    coinSeriesBuckets,
    todayPh,
    vpnOwnedRoutersForCoinBoard,
    shardKeysBetween,
    isHindiVendo = () => false,
    loadGcLedger,
    loadGcCashouts,
    saveGcCashouts,
    gcBuod,
    gcTalaan,
    isValidGcashNumber,
    voucherHooks,
    gcConstants = {},
  } = deps;

  const minCashout = Number(gcConstants.minCashout) || 100;
  const cashoutFee = Number(gcConstants.cashoutFee) || 15;
  const pinMaxTries = Number(gcConstants.pinMaxTries) || 5;

  const mobilePinOtps = new Map();
  const mobileCashOtps = new Map();

  function getFreshUser(username) {
    return (loadUsers() || []).find((x) => x && x.username === username) || null;
  }

  function ensureRouterRow(map, routerId, routerLabel) {
    const id = String(routerId || 'unknown');
    if (!map.has(id)) {
      map.set(id, {
        routerId: id,
        routerLabel: String(routerLabel || id),
        coinsAmount: 0,
        coinsCount: 0,
        gcashAmount: 0,
        gcashCount: 0,
        voucherAmount: 0,
        voucherCount: 0,
        redeemedCount: 0,
        totalAmount: 0,
      });
    } else if (routerLabel && map.get(id).routerLabel === id) {
      map.get(id).routerLabel = String(routerLabel);
    }
    return map.get(id);
  }

  function emptyBucketMap(keys) {
    const m = new Map();
    for (const k of keys) m.set(k, { coins: 0, gcash: 0, voucher: 0 });
    return m;
  }

  // ---- UNIFIED ANALYTICS (Coins + GCash + Voucher per Router) ----
  app.get('/api/voucher-app/sales-analytics', requireMobileOperator, async (req, res) => {
    const user = req.mobileUser;
    const uname = user.username;
    const periodName = String((req.query && req.query.period) || 'month').trim().toLowerCase() || 'month';
    const routerFilter = String((req.query && req.query.routerId) || '').trim();

    if (dbStore.refreshKey) {
      await Promise.all([
        Promise.resolve(dbStore.refreshKey('gcash-ledger')).catch(() => {}),
        Promise.resolve(dbStore.refreshKey('gcash-cashouts')).catch(() => {}),
        Promise.resolve(dbStore.refreshKey('vouchers')).catch(() => {}),
      ]);
    }

    const today = todayPh();
    const saklaw = coinPeriodRange(periodName, today) || coinPeriodRange('month', today);
    const bucketSpec = coinSeriesBuckets(saklaw, periodName);
    const ownedRouters = vpnOwnedRoutersForCoinBoard(uname, saklaw) || [];

    const routerMap = new Map();
    for (const r of ownedRouters) {
      if (!r || !r.id) continue;
      const lbl = r.label || (r.host && r.port ? `${r.host}:${r.port}` : r.id);
      ensureRouterRow(routerMap, r.id, lbl);
    }

    const buckets = emptyBucketMap(bucketSpec.keys);
    const recentCoins = [];
    const recentVoucher = [];

    let coinsAmount = 0;
    let coinsCount = 0;
    let gcashAmount = 0;
    let gcashCount = 0;
    let voucherAmount = 0;
    let voucherCount = 0;

    // 1. Sales-events shards -> strictly split Coins vs Voucher
    const shardKeys = shardKeysBetween(saklaw.from, saklaw.to) || [];
    const shards = shardKeys.map((k) => dbStore.loadJSON(k, null)).filter(Boolean);

    for (const r of ownedRouters) {
      if (!r || !r.id) continue;
      const rLabel = r.label || (r.host && r.port ? `${r.host}:${r.port}` : r.id);
      const rRow = ensureRouterRow(routerMap, r.id, rLabel);

      for (const shard of shards) {
        const events = shard[r.id];
        if (!Array.isArray(events)) continue;
        for (const ev of events) {
          const ts = new Date(ev && ev.timestamp ? ev.timestamp : 0).getTime();
          if (!Number.isFinite(ts) || ts <= 0) continue;
          const araw = toPhDay(ts);
          if (araw < saklaw.from || araw > saklaw.to) continue;

          const amt = Number(ev.amount) || 0;
          const matchesFilter = !routerFilter || routerFilter === r.id;
          const bk = bucketSpec.bucketKey(ts, araw);

          if (isVoucherSalesEvent(ev)) {
            rRow.voucherAmount += amt;
            rRow.voucherCount += 1;
            rRow.totalAmount += amt;
            if (matchesFilter) {
              voucherAmount += amt;
              voucherCount += 1;
              if (buckets.has(bk)) buckets.get(bk).voucher += amt;
              recentVoucher.push({
                timestamp: ev.timestamp,
                amount: amt,
                mac: ev.mac || '',
                vendoName: 'Voucher',
                routerId: r.id,
                routerLabel: rLabel,
                source: 'voucher',
              });
            }
          } else {
            const vName = String(ev.vendoName || '').trim();
            if (isHindiVendo(vName)) continue;
            rRow.coinsAmount += amt;
            rRow.coinsCount += 1;
            rRow.totalAmount += amt;
            if (matchesFilter) {
              coinsAmount += amt;
              coinsCount += 1;
              if (buckets.has(bk)) buckets.get(bk).coins += amt;
              recentCoins.push({
                timestamp: ev.timestamp,
                amount: amt,
                mac: ev.mac || '',
                vendoName: vName || 'Coin',
                routerId: r.id,
                routerLabel: rLabel,
                source: 'coins',
              });
            }
          }
        }
      }
    }

    // 2. Vouchers store -> per-router redeemed counts in selected period
    const vouchersMap = dbStore.loadJSON('vouchers', {}) || {};
    for (const v of Object.values(vouchersMap)) {
      if (!v || v.ownerUsername !== uname || v.status !== 'redeemed' || !v.redeemedAt) continue;
      const ts = Date.parse(v.redeemedAt);
      if (!Number.isFinite(ts) || ts <= 0) continue;
      const araw = toPhDay(ts);
      if (araw < saklaw.from || araw > saklaw.to) continue;
      if (v.redeemedRouterKey) {
        const rRow = ensureRouterRow(routerMap, v.redeemedRouterKey, v.redeemedRouterName || v.redeemedRouterKey);
        rRow.redeemedCount += 1;
      }
    }

    // 3. GCash ledger -> uri === 'benta' per router + series
    const gcAll = (loadGcLedger && loadGcLedger()) || {};
    const gcList = Array.isArray(gcAll[uname]) ? gcAll[uname] : [];
    for (const e of gcList) {
      if (!e || e.uri !== 'benta') continue;
      const ts = Date.parse(e.at || '');
      if (!Number.isFinite(ts) || ts <= 0) continue;
      const araw = toPhDay(ts);
      if (araw < saklaw.from || araw > saklaw.to) continue;
      const amt = Number(e.gross || e.net || 0);
      const rk = e.routerKey || 'gcash-unknown';
      const rLabel = e.routerName || rk;
      const rRow = ensureRouterRow(routerMap, rk, rLabel);
      rRow.gcashAmount += amt;
      rRow.gcashCount += 1;
      rRow.totalAmount += amt;

      if (!routerFilter || routerFilter === rk) {
        gcashAmount += amt;
        gcashCount += 1;
        const bk = bucketSpec.bucketKey(ts, araw);
        if (buckets.has(bk)) buckets.get(bk).gcash += amt;
      }
    }

    const routers = [...routerMap.values()]
      .map((row) => ({
        routerId: row.routerId,
        routerLabel: row.routerLabel,
        coinsAmount: round2(row.coinsAmount),
        coinsCount: row.coinsCount,
        gcashAmount: round2(row.gcashAmount),
        gcashCount: row.gcashCount,
        voucherAmount: round2(row.voucherAmount),
        voucherCount: row.voucherCount,
        redeemedCount: row.redeemedCount,
        totalAmount: round2(row.totalAmount),
      }))
      .sort((a, b) => b.totalAmount - a.totalAmount || a.routerLabel.localeCompare(b.routerLabel));

    recentCoins.sort((a, b) => (a.timestamp < b.timestamp ? 1 : a.timestamp > b.timestamp ? -1 : 0));
    recentVoucher.sort((a, b) => (a.timestamp < b.timestamp ? 1 : a.timestamp > b.timestamp ? -1 : 0));

    const freshUser = getFreshUser(uname) || user;
    const gcSummaryBase = (gcBuod && gcBuod(uname)) || {
      incoming: 0,
      withdrawable: 0,
      pending: 0,
      susunodNaCutoff: null,
    };
    const gcRecent = gcTalaan ? gcTalaan(uname, 40) : [];
    const voucherOverview = voucherHooks ? voucherHooks.getOperatorSalesSummary(uname) : {
      issuedPiso: 0,
      issuedCount: 0,
      redeemedPiso: 0,
      redeemedCount: 0,
      spentPiso: 0,
      spentCount: 0,
      todayIssuedPiso: 0,
      todayIssuedCount: 0,
    };

    const totalAmount = round2(coinsAmount + gcashAmount + voucherAmount);
    res.json({
      success: true,
      error: '',
      data: {
        period: {
          name: periodName,
          from: saklaw.from,
          to: saklaw.to,
          label: saklaw.label || `${saklaw.from} – ${saklaw.to}`,
        },
        routerId: routerFilter || null,
        totals: {
          totalAmount,
          coinsAmount: round2(coinsAmount),
          coinsCount,
          gcashAmount: round2(gcashAmount),
          gcashCount,
          voucherAmount: round2(voucherAmount),
          voucherCount,
        },
        series: {
          granularity: bucketSpec.granularity,
          keys: bucketSpec.keys,
          labels: bucketSpec.labels,
          coins: bucketSpec.keys.map((k) => round2(buckets.get(k).coins)),
          gcash: bucketSpec.keys.map((k) => round2(buckets.get(k).gcash)),
          voucher: bucketSpec.keys.map((k) => round2(buckets.get(k).voucher)),
        },
        routers,
        voucherOverview,
        gcashSummary: Object.assign({}, gcSummaryBase, {
          mayPin: !!(freshUser && freshUser.gcashPinHash),
          gcashNumber: (freshUser && freshUser.gcashNumber) || '',
          gcashName: (freshUser && freshUser.gcashName) || '',
          mayEmail: !!(freshUser && freshUser.email),
          minCashout,
          cashoutFee,
        }),
        recent: {
          coins: recentCoins.slice(0, 40),
          gcash: gcRecent,
          voucher: recentVoucher.slice(0, 40),
        },
      },
    });
  });

  // ---- MOBILE GCASH PIN SETUP (Email OTP) ----
  app.post('/api/voucher-app/gcash/pin/code', requireMobileOperator, async (req, res) => {
    const u = getFreshUser(req.mobileUser.username);
    if (!u || !u.email) {
      return res.status(400).json({
        success: false,
        error: 'Walang email sa account mo — doon ipapadala ang OTP code.',
      });
    }
    if (!otpMail.brevoHanda()) {
      return res.status(503).json({
        success: false,
        error: 'Hindi pa bukas ang pagpapadala ng code. Mag-message ka muna sa amin.',
      });
    }
    const hintay = otpMail.otpMasyadongMabilis(mobilePinOtps.get(u.username));
    if (hintay) {
      return res.status(429).json({
        success: false,
        error: `Maghintay ng ${hintay} segundo bago humingi ulit.`,
      });
    }
    const code = otpMail.gumawaNgCode();
    mobilePinOtps.set(u.username, otpMail.otpBagongTala(await otpMail.hashCode(code)));
    try {
      await otpMail.ipadalaAngCode({
        email: u.email,
        pangalan: u.fullName || u.username,
        code,
        layunin: 'gcashpin',
      });
    } catch (_e) {
      return res.status(502).json({ success: false, error: 'Hindi naipadala ang code. Subukan ulit.' });
    }
    res.json({ success: true, error: '', data: { email: otpMail.takpanAngEmail(u.email) } });
  });

  app.post('/api/voucher-app/gcash/pin', requireMobileOperator, async (req, res) => {
    const b = req.body || {};
    const pin = String(b.pin || '').trim();
    if (!/^[0-9]{6}$/.test(pin)) {
      return res.status(400).json({ success: false, error: 'Anim na numero ang PIN.' });
    }
    const uname = req.mobileUser.username;
    const tala = mobilePinOtps.get(uname);
    const s = await otpMail.otpSuriin(tala, b.code);
    if (!s.ok) {
      if (tala && !s.ubos) tala.tries = Number(tala.tries || 0) + 1;
      if (s.ubos) mobilePinOtps.delete(uname);
      return res.status(400).json({ success: false, error: s.dahilan });
    }
    mobilePinOtps.delete(uname);

    const users = loadUsers();
    const u = users.find((x) => x && x.username === uname);
    if (!u) return res.status(404).json({ success: false, error: 'Wala nang account.' });
    u.gcashPinHash = bcrypt.hashSync(pin, 10);
    u.gcashPinMali = 0;
    saveUsers(users);
    res.json({ success: true, error: '', data: [] });
  });

  // ---- MOBILE GCASH CASH OUT (2-step: PIN -> Email OTP) ----
  app.post('/api/voucher-app/gcash/cashout', requireMobileOperator, async (req, res) => {
    if (dbStore.refreshKey) {
      await Promise.resolve(dbStore.refreshKey('gcash-ledger')).catch(() => {});
      await Promise.resolve(dbStore.refreshKey('gcash-cashouts')).catch(() => {});
    }
    const b = req.body || {};
    const users = loadUsers();
    const u = users.find((x) => x && x.username === req.mobileUser.username);
    if (!u) return res.status(404).json({ success: false, error: 'Wala nang account.' });
    if (!u.gcashPinHash) return res.status(400).json({ success: false, error: 'Magtakda muna ng GCash PIN.' });
    if (!u.email) return res.status(400).json({ success: false, error: 'Walang email sa account mo.' });

    if (Number(u.gcashPinMali || 0) >= pinMaxTries) {
      return res.status(429).json({
        success: false,
        error: 'Naka-lock ang PIN mo dahil sa maraming maling subok. Mag-message ka sa amin.',
      });
    }
    if (!bcrypt.compareSync(String(b.pin || ''), u.gcashPinHash)) {
      u.gcashPinMali = Number(u.gcashPinMali || 0) + 1;
      saveUsers(users);
      if (u.gcashPinMali >= pinMaxTries) {
        return res.status(429).json({
          success: false,
          error: 'Naka-lock ang PIN mo dahil sa maraming maling subok. Mag-message ka sa amin.',
        });
      }
      return res.status(401).json({ success: false, error: 'Maling PIN.' });
    }
    u.gcashPinMali = 0;

    const numero = String(b.gcashNumber || u.gcashNumber || '').trim();
    const pangalan = String(b.gcashName || u.gcashName || '').trim().slice(0, 80);
    if (!isValidGcashNumber(numero)) {
      return res.status(400).json({ success: false, error: 'Ang numero ng GCash ay 11 digit na nagsisimula sa 09.' });
    }
    if (!pangalan) {
      return res.status(400).json({ success: false, error: 'Kailangan ang pangalan sa GCash account.' });
    }

    const hiningi = Math.round(Number(b.halaga) || 0);
    const d = gcBuod(u.username);
    if (d.pending > 0) {
      return res.status(409).json({ success: false, error: 'May hinihintay ka pang cash out. Isa lang sa bawat pagkakataon.' });
    }
    if (hiningi < minCashout) {
      return res.status(400).json({ success: false, error: `₱${minCashout} ang pinakamaliit na cash out.` });
    }
    if (hiningi > d.withdrawable) {
      return res.status(400).json({ success: false, error: `Mas malaki ito sa puwede mong kunin (₱${d.withdrawable}).` });
    }

    const hintay = otpMail.otpMasyadongMabilis(mobileCashOtps.get(u.username));
    if (hintay) {
      return res.status(429).json({ success: false, error: `Maghintay ng ${hintay} segundo bago humingi ulit.` });
    }
    const code = otpMail.gumawaNgCode();
    mobileCashOtps.set(
      u.username,
      Object.assign(otpMail.otpBagongTala(await otpMail.hashCode(code)), { hiningi, numero, pangalan }),
    );
    u.gcashNumber = numero;
    u.gcashName = pangalan;
    saveUsers(users);

    try {
      await otpMail.ipadalaAngCode({
        email: u.email,
        pangalan: u.fullName || u.username,
        code,
        layunin: 'cashout',
      });
    } catch (_e) {
      return res.status(502).json({ success: false, error: 'Hindi naipadala ang code. Subukan ulit.' });
    }

    res.json({
      success: true,
      error: '',
      data: {
        email: otpMail.takpanAngEmail(u.email),
        hiningi,
        bayad: cashoutFee,
        matatanggap: hiningi - cashoutFee,
      },
    });
  });

  app.post('/api/voucher-app/gcash/cashout/verify', requireMobileOperator, async (req, res) => {
    if (dbStore.refreshKey) {
      await Promise.resolve(dbStore.refreshKey('gcash-cashouts')).catch(() => {});
    }
    const uname = req.mobileUser.username;
    const tala = mobileCashOtps.get(uname);
    const s = await otpMail.otpSuriin(tala, (req.body || {}).code);
    if (!s.ok) {
      if (tala && !s.ubos) tala.tries = Number(tala.tries || 0) + 1;
      if (s.ubos) mobileCashOtps.delete(uname);
      return res.status(400).json({ success: false, error: s.dahilan });
    }

    const d = gcBuod(uname);
    if (d.pending > 0) {
      mobileCashOtps.delete(uname);
      return res.status(409).json({ success: false, error: 'May hinihintay ka nang cash out.' });
    }
    if (tala.hiningi > d.withdrawable) {
      mobileCashOtps.delete(uname);
      return res.status(400).json({ success: false, error: 'Nagbago ang balanse mo. Subukan ulit.' });
    }

    const id = 'co_' + crypto.randomBytes(6).toString('hex');
    const all = loadGcCashouts() || {};
    all[id] = {
      id,
      username: uname,
      hiningi: tala.hiningi,
      bayad: cashoutFee,
      net: tala.hiningi - cashoutFee,
      gcashNumber: tala.numero,
      gcashName: tala.pangalan,
      status: 'hinihintay',
      payoutRef: '',
      payoutError: '',
      at: new Date().toISOString(),
      tapos: '',
    };
    saveGcCashouts(all);
    mobileCashOtps.delete(uname);
    res.json({ success: true, error: '', data: { id, net: all[id].net } });
  });
}

module.exports = { registerSalesAnalyticsRoutes, isVoucherSalesEvent };

'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { registerSalesAnalyticsRoutes, isVoucherSalesEvent } = require('../aranestech/sales-analytics-routes');

function createMockApp() {
  const routes = new Map();
  const add = (m, p, h) => routes.set(`${m} ${p}`, h);
  return {
    get: (p, ...h) => add('GET', p, h),
    post: (p, ...h) => add('POST', p, h),
    async invoke(method, path, { body = {}, query = {}, user = null } = {}) {
      const matched = routes.get(`${method} ${path}`);
      assert.ok(matched, `Route missing: ${method} ${path}`);
      const req = { method, path, body, query, mobileUser: user };
      let statusCode = 200;
      let payload = null;
      const res = {
        status(code) { statusCode = code; return res; },
        json(obj) { payload = obj; return res; },
      };
      for (const h of matched) {
        let nextCalled = false;
        await h(req, res, () => { nextCalled = true; });
        if (!nextCalled) break;
      }
      return { status: statusCode, body: payload };
    },
  };
}

function setupHarness() {
  const users = [
    {
      username: 'opA',
      fullName: 'Operator A',
      email: 'opa@example.com',
      role: 'viewer',
      produkto: 'vpn',
      status: 'active',
      gcashPinHash: null,
      gcashPinMali: 0,
    },
  ];
  const shardData = {
    'r1': [
      { timestamp: '2026-12-26T02:00:00.000Z', amount: 10, vendoName: 'Vendo1', mac: 'AA:BB:CC:DD:EE:01' },
      { timestamp: '2026-12-26T03:00:00.000Z', amount: 20, vendoName: 'Voucher', paymentSource: 'voucher', mac: 'AA:BB:CC:DD:EE:02' },
    ],
    'r2': [
      { timestamp: '2026-12-26T04:00:00.000Z', amount: 50, vendoName: 'Vendo2', mac: 'AA:BB:CC:DD:EE:03' },
    ],
  };
  const vouchers = {
    'AT-111111': {
      code: 'AT-111111',
      ownerUsername: 'opA',
      status: 'redeemed',
      redeemedAt: '2026-12-26T02:30:00.000Z',
      redeemedRouterKey: 'r1',
      redeemedRouterName: 'Router One',
      amountPiso: 20,
    },
  };
  let gcLedger = {
    opA: [
      { id: 'g1', uri: 'benta', routerKey: 'r1', routerName: 'Router One', gross: 100, net: 100, at: '2026-12-26T05:00:00.000Z' },
      { id: 'g2', uri: 'benta', routerKey: 'r2', routerName: 'Router Two', gross: 150, net: 150, at: '2026-12-26T06:00:00.000Z' },
    ],
  };
  let gcCashouts = {};
  const store = new Map([
    ['sales-events:2026-12', shardData],
    ['vouchers', vouchers],
  ]);

  const fakeBcrypt = {
    hashSync: (s) => `hash:${s}`,
    compareSync: (s, h) => h === `hash:${s}`,
  };
  const fakeOtpMail = {
    brevoHanda: () => true,
    otpMasyadongMabilis: () => 0,
    gumawaNgCode: () => '123456',
    hashCode: async (c) => `otp:${c}`,
    otpBagongTala: (hash) => ({ hash, tries: 0, expiresAt: Date.now() + 600000 }),
    otpSuriin: async (tala, code) => {
      if (!tala) return { ok: false, ubos: true, dahilan: 'Walang OTP.' };
      if (code === '123456') return { ok: true };
      return { ok: false, ubos: tala.tries >= 4, dahilan: 'Maling code.' };
    },
    ipadalaAngCode: async () => {},
    takpanAngEmail: (e) => `***@${e.split('@')[1]}`,
  };

  const gcBuod = (uname) => {
    const pending = Object.values(gcCashouts)
      .filter((c) => c.username === uname && c.status === 'hinihintay')
      .reduce((s, c) => s + Number(c.hiningi || 0), 0);
    return {
      incoming: 50,
      withdrawable: Math.max(0, 250 - pending),
      pending,
      susunodNaCutoff: '2026-12-30T11:00:00.000Z',
    };
  };

  const app = createMockApp();
  registerSalesAnalyticsRoutes(app, {
    dbStore: {
      loadJSON: (k, f) => (store.has(k) ? JSON.parse(JSON.stringify(store.get(k))) : f),
      refreshKey: async () => {},
    },
    loadUsers: () => users,
    saveUsers: () => {},
    bcrypt: fakeBcrypt,
    otpMail: fakeOtpMail,
    requireMobileOperator: (req, res, next) => {
      if (!req.mobileUser) return res.status(401).json({ success: false });
      next();
    },
    coinPeriodRange: () => ({ from: '2026-12-01', to: '2026-12-31', label: 'Dec 2026' }),
    coinSeriesBuckets: () => ({
      granularity: 'day',
      keys: ['2026-12-26'],
      labels: ['Dec 26'],
      bucketKey: (_ts, araw) => araw,
    }),
    todayPh: () => '2026-12-26',
    vpnOwnedRoutersForCoinBoard: () => [
      { id: 'r1', label: 'Router One' },
      { id: 'r2', label: 'Router Two' },
    ],
    shardKeysBetween: () => ['sales-events:2026-12'],
    isHindiVendo: () => false,
    loadGcLedger: () => gcLedger,
    loadGcCashouts: () => gcCashouts,
    saveGcCashouts: (v) => { gcCashouts = v; },
    gcBuod,
    gcTalaan: () => [{ id: 'g1', uri: 'benta', net: 100, at: '2026-12-26T05:00:00.000Z' }],
    isValidGcashNumber: (n) => /^09\d{9}$/.test(String(n || '')),
    voucherHooks: {
      getOperatorSalesSummary: () => ({
        issuedPiso: 100, issuedCount: 5,
        redeemedPiso: 20, redeemedCount: 1,
        spentPiso: 20, spentCount: 1,
        todayIssuedPiso: 20, todayIssuedCount: 1,
      }),
    },
    gcConstants: { minCashout: 100, cashoutFee: 15, pinMaxTries: 5 },
  });

  return { app, users, getCashouts: () => gcCashouts };
}

test('isVoucherSalesEvent distinguishes voucher spends from coins', () => {
  assert.equal(isVoucherSalesEvent({ paymentSource: 'voucher', vendoName: 'Any' }), true);
  assert.equal(isVoucherSalesEvent({ vendoName: 'Voucher' }), true);
  assert.equal(isVoucherSalesEvent({ vendoName: 'Vendo1' }), false);
});

test('sales-analytics separates Coins, GCash, and Voucher per router and applies routerId filter', async () => {
  const { app, users } = setupHarness();
  const res = await app.invoke('GET', '/api/voucher-app/sales-analytics', {
    user: users[0],
    query: { period: 'month' },
  });
  assert.equal(res.status, 200);
  const d = res.body.data;
  assert.equal(d.totals.coinsAmount, 60);
  assert.equal(d.totals.coinsCount, 2);
  assert.equal(d.totals.voucherAmount, 20);
  assert.equal(d.totals.voucherCount, 1);
  assert.equal(d.totals.gcashAmount, 250);
  assert.equal(d.totals.gcashCount, 2);
  assert.equal(d.totals.totalAmount, 330);
  assert.deepEqual(d.series.coins, [60]);
  assert.deepEqual(d.series.voucher, [20]);
  assert.deepEqual(d.series.gcash, [250]);

  const r1 = d.routers.find((r) => r.routerId === 'r1');
  assert.equal(r1.coinsAmount, 10);
  assert.equal(r1.voucherAmount, 20);
  assert.equal(r1.gcashAmount, 100);
  assert.equal(r1.redeemedCount, 1);

  // Filter to r1 only -> totals shrink, routers list remains complete
  const filtered = await app.invoke('GET', '/api/voucher-app/sales-analytics', {
    user: users[0],
    query: { period: 'month', routerId: 'r1' },
  });
  assert.equal(filtered.body.data.totals.coinsAmount, 10);
  assert.equal(filtered.body.data.totals.gcashAmount, 100);
  assert.equal(filtered.body.data.totals.voucherAmount, 20);
  assert.equal(filtered.body.data.routers.length, 2);
});

test('mobile GCash PIN setup and 2-step Cash Out enforce security and create pending request', async () => {
  const { app, users, getCashouts } = setupHarness();
  const opA = users[0];

  // Set PIN flow
  const otpRes = await app.invoke('POST', '/api/voucher-app/gcash/pin/code', { user: opA });
  assert.equal(otpRes.status, 200);
  const badPinOtp = await app.invoke('POST', '/api/voucher-app/gcash/pin', {
    user: opA,
    body: { code: '000000', pin: '654321' },
  });
  assert.equal(badPinOtp.status, 400);
  const okPin = await app.invoke('POST', '/api/voucher-app/gcash/pin', {
    user: opA,
    body: { code: '123456', pin: '654321' },
  });
  assert.equal(okPin.status, 200);
  assert.equal(opA.gcashPinHash, 'hash:654321');

  // Min cashout check
  const tooLow = await app.invoke('POST', '/api/voucher-app/gcash/cashout', {
    user: opA,
    body: { halaga: 50, pin: '654321', gcashNumber: '09171234567', gcashName: 'Juan' },
  });
  assert.equal(tooLow.status, 400);

  // Valid cashout request -> OTP -> verify
  const reqRes = await app.invoke('POST', '/api/voucher-app/gcash/cashout', {
    user: opA,
    body: { halaga: 200, pin: '654321', gcashNumber: '09171234567', gcashName: 'Juan' },
  });
  assert.equal(reqRes.status, 200);
  assert.equal(reqRes.body.data.matatanggap, 185);

  const verRes = await app.invoke('POST', '/api/voucher-app/gcash/cashout/verify', {
    user: opA,
    body: { code: '123456' },
  });
  assert.equal(verRes.status, 200);
  const list = Object.values(getCashouts());
  assert.equal(list.length, 1);
  assert.equal(list[0].status, 'hinihintay');
  assert.equal(list[0].net, 185);

  // Second cashout blocked while pending > 0
  const dup = await app.invoke('POST', '/api/voucher-app/gcash/cashout', {
    user: opA,
    body: { halaga: 100, pin: '654321', gcashNumber: '09171234567', gcashName: 'Juan' },
  });
  assert.equal(dup.status, 409);

  // PIN lockout after 5 wrong tries (use a fresh user with withdrawable & no pending)
  users[0].gcashPinMali = 4;
  const lockRes = await app.invoke('POST', '/api/voucher-app/gcash/cashout', {
    user: opA,
    body: { halaga: 100, pin: '000000', gcashNumber: '09171234567', gcashName: 'Juan' },
  });
  assert.equal(lockRes.status, 429);
});

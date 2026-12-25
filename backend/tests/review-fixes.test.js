'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { executeVoucherHotspotSpend, executeVoucherLoanPayment } = require('../aranestech/suki-voucher-spend');
const { registerVoucherWalletRoutes } = require('../aranestech/voucher-wallet-routes');

function createMockDbStore(failOnKey = null) {
  const store = new Map();
  return {
    failOnKey,
    loadJSON(key, fallback) {
      if (!store.has(key)) return JSON.parse(JSON.stringify(fallback));
      return JSON.parse(JSON.stringify(store.get(key)));
    },
    saveJSON(key, val) {
      if (this.failOnKey === key) throw new Error('Simulated wallet write failure');
      store.set(key, JSON.parse(JSON.stringify(val)));
    },
    async refreshKey() {},
  };
}

function createMockApp() {
  const routes = new Map();
  const add = (method, path, handlers) => routes.set(`${method} ${path}`, handlers);
  return {
    get: (p, ...h) => add('GET', p, h),
    post: (p, ...h) => add('POST', p, h),
    async invoke(method, path, { body = {}, query = {}, params = {}, user = null, suki = null, admin = false } = {}) {
      let matched = routes.get(`${method} ${path}`);
      let extractedParams = { ...params };
      if (!matched) {
        for (const [k, handlers] of routes.entries()) {
          const [m, pattern] = k.split(' ');
          if (m !== method) continue;
          const match = new RegExp('^' + pattern.replace(/:([^/]+)/g, '(?<$1>[^/]+)') + '$').exec(path);
          if (match) {
            matched = handlers;
            extractedParams = { ...match.groups, ...params };
            break;
          }
        }
      }
      assert.ok(matched, `Route not found: ${method} ${path}`);
      const req = { method, path, body, query, params: extractedParams, mobileUser: user, sukiUser: suki, isAdmin: admin };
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

test('executeVoucherHotspotSpend fails closed when debit returns ulit=true (prevents free WiFi retry)', async () => {
  let grantCalls = 0;
  const res = await executeVoucherHotspotSpend({
    sukiUsername: 'suki1',
    ownerUsername: 'opA',
    ref: 'ref-dup',
    mac: 'AA:BB:CC:DD:EE:01',
    amount: 20,
    minuto: 60,
    routerKey: 'rA',
    debitOperatorBalance: async () => ({ ok: true, ulit: true, sentimo: 5000 }),
    refundOperatorBalance: async () => ({ ok: true }),
    applyHotspot: async () => { grantCalls += 1; return { ok: true }; },
    checkGranted: async () => ({ ok: true, naipatong: false }),
  });
  assert.equal(res.ok, false);
  assert.equal(grantCalls, 0);
});

test('executeVoucherLoanPayment fails closed on debit.ulit=true and refunds when payLoan throws', async () => {
  let payCalls = 0;
  const dup = await executeVoucherLoanPayment({
    sukiUsername: 'suki1',
    ownerUsername: 'opA',
    loanId: 'l1',
    kaltasId: 'l1:bayad',
    sentimo: 1000,
    piso: 10,
    mac: 'AA:BB:CC:DD:EE:01',
    minuto: 60,
    debitOperatorBalance: async () => ({ ok: true, ulit: true, sentimo: 5000 }),
    refundOperatorBalance: async () => ({ ok: true }),
    payLoan: async () => { payCalls += 1; return { ok: true }; },
  });
  assert.equal(dup.ok, false);
  assert.equal(payCalls, 0);

  let refunds = 0;
  const thrown = await executeVoucherLoanPayment({
    sukiUsername: 'suki1',
    ownerUsername: 'opA',
    loanId: 'l2',
    kaltasId: 'l2:bayad',
    sentimo: 1000,
    piso: 10,
    mac: 'AA:BB:CC:DD:EE:01',
    minuto: 60,
    debitOperatorBalance: async () => ({ ok: true, sentimo: 4000 }),
    refundOperatorBalance: async () => { refunds += 1; return { ok: true, sentimo: 5000 }; },
    payLoan: async () => { throw new Error('DB hiccup'); },
  });
  assert.equal(thrown.ok, false);
  assert.equal(refunds, 1);
});

test('executeVoucherHotspotSpend handles thrown checkGranted safely without refunding', async () => {
  let refunds = 0;
  const res = await executeVoucherHotspotSpend({
    sukiUsername: 'suki1',
    ownerUsername: 'opA',
    ref: 'ref-throw',
    mac: 'AA:BB:CC:DD:EE:01',
    amount: 20,
    minuto: 60,
    routerKey: 'rA',
    debitOperatorBalance: async () => ({ ok: true, sentimo: 3000 }),
    refundOperatorBalance: async () => { refunds += 1; return { ok: true }; },
    applyHotspot: async () => ({ ok: false, error: 'timeout' }),
    checkGranted: async () => { throw new Error('router unreachable'); },
  });
  assert.equal(res.ok, true);
  assert.equal(refunds, 0);
});

test('redeem reverts voucher to active when wallet credit throws so Suki never loses paid voucher', async () => {
  const dbStore = createMockDbStore();
  const users = [
    { username: 'opA', fullName: 'Op A', role: 'viewer', produkto: 'vpn', status: 'active', voucherSystem: { enabled: true, frozen: false } },
    { username: 'suki1', role: 'suki', status: 'active' },
  ];
  const app = createMockApp();
  registerVoucherWalletRoutes(app, {
    dbStore,
    loadUsers: () => users,
    saveUsers: () => {},
    isVpnUser: (u) => u.produkto === 'vpn',
    vpnRoutersOf: () => [{ id: 'r1', mikrotikName: 'Main', status: 'provisioned' }],
    vpnAktibo: () => true,
    vpnBuod: () => ({ aktibo: true, kredito: 300, arawNatitira: 10, mungkahiPiso: 300 }),
    requireMobileOperator: (req, _res, next) => next(),
    requireSuki: (req, _res, next) => next(),
    requireSuperAdmin: (req, _res, next) => next(),
  });

  const minted = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: users[0],
    body: { amountPiso: 50 },
  });
  const code = minted.body.data.vouchers[0].code;

  dbStore.failOnKey = 'suki-op-wallet-txns';
  const failedRedeem = await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki: users[1],
    body: { code },
  });
  assert.equal(failedRedeem.status, 500);
  assert.equal(dbStore.loadJSON('vouchers', {})[code].status, 'active');

  dbStore.failOnKey = null;
  const retryRedeem = await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki: users[1],
    body: { code },
  });
  assert.equal(retryRedeem.status, 200);
});

test('spentPiso/spentCount stay exact on refunded first purchase (no newest-first clamp bug)', async () => {
  const dbStore = createMockDbStore();
  const users = [
    { username: 'opA', fullName: 'Op A', role: 'viewer', produkto: 'vpn', status: 'active', voucherSystem: { enabled: true, frozen: false } },
    { username: 'suki1', role: 'suki', status: 'active' },
  ];
  const app = createMockApp();
  const hooks = registerVoucherWalletRoutes(app, {
    dbStore,
    loadUsers: () => users,
    saveUsers: () => {},
    isVpnUser: (u) => u.produkto === 'vpn',
    vpnRoutersOf: () => [{ id: 'r1', mikrotikName: 'Main', status: 'provisioned' }],
    vpnAktibo: () => true,
    vpnBuod: () => ({ aktibo: true, kredito: 300, arawNatitira: 10, mungkahiPiso: 300 }),
    requireMobileOperator: (req, _res, next) => next(),
    requireSuki: (req, _res, next) => next(),
    requireSuperAdmin: (req, _res, next) => next(),
  });

  const minted = await app.invoke('POST', '/api/voucher-app/vouchers', { user: users[0], body: { amountPiso: 100 } });
  await app.invoke('POST', '/api/suki/voucher/redeem', { suki: users[1], body: { code: minted.body.data.vouchers[0].code } });
  await hooks.debitOperatorBalance('suki1', 'opA', { id: 'p1', sentimo: 2000, piso: 20, ref: 'p1' });
  await hooks.refundOperatorBalance('suki1', 'opA', { id: 'p1:bawi', sentimo: 2000, piso: 20, ref: 'p1' });

  const sum = hooks.getOperatorSalesSummary('opA');
  assert.equal(sum.spentPiso, 0);
  assert.equal(sum.spentCount, 0);
});

test('admin config rejects non-numeric NaN values with 400', async () => {
  const dbStore = createMockDbStore();
  const app = createMockApp();
  registerVoucherWalletRoutes(app, {
    dbStore,
    loadUsers: () => [],
    saveUsers: () => {},
    isVpnUser: () => false,
    vpnRoutersOf: () => [],
    vpnAktibo: () => false,
    vpnBuod: () => ({}),
    requireMobileOperator: (_req, _res, next) => next(),
    requireSuki: (_req, _res, next) => next(),
    requireSuperAdmin: (_req, _res, next) => next(),
  });

  const bad = await app.invoke('POST', '/api/admin/voucher-system/config', {
    admin: true,
    body: { minPiso: 'abc' },
  });
  assert.equal(bad.status, 400);
});

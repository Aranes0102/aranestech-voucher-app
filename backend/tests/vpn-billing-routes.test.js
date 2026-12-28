'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { registerVpnBillingRoutes } = require('../aranestech/vpn-billing-routes');

function harness(over = {}) {
  const routes = new Map();
  const calls = { order: [], submit: [], expire: 0 };
  const app = {
    get: (p, ...h) => routes.set('GET ' + p, h),
    post: (p, ...h) => routes.set('POST ' + p, h),
  };
  const rows = over.rows || [];
  registerVpnBillingRoutes(app, Object.assign({
    requireMobileOperator: (req, res, next) =>
      req.mobileUser ? next() : res.status(401).json({ success: false, error: 'login' }),
    vpnBuod: (u) => (u === 'opA' ? {
      aktibo: true, kredito: 420, kaltasKadaAraw: 12, bilangRouter: 2, arawNatitira: 35,
      abisoAraw: 3, minPiso: 20, topupMax: 5000, mungkahiPiso: 40, qrBukas: true,
      hagdan: [{ piso: 20, kredito: 200, kada: 10 }, { piso: 100, kredito: 1500, kada: 15 }],
      routers: [{ script: 'SECRET-SCRIPT' }],
    } : null),
    loadVpnKreditoLog: () => ({
      opA: [
        { at: 'a', petsa: '2026-12-28', uri: 'kaltas', kredito: -12, natira: 420, bilang: 2, araw: 1 },
        { at: 'b', petsa: '2026-12-27', uri: 'topup', kredito: 600, natira: 432, piso: 50, ref: 'qr_1' },
      ],
      opB: [{ at: 'x', petsa: '2026-12-01', uri: 'topup', kredito: 9999, natira: 9999 }],
    }),
    qrPayments: {
      expireStale: async () => { calls.expire += 1; },
      listByUser: async (u) => rows.filter((r) => r.username === u),
    },
    qr: {
      getMerchantConfig: () => ({
        enabled: true, autoVerifyEnabled: true, merchantNumber: '09170000000',
        merchantName: 'TEST', qrDataUrl: 'data:image/png;base64,AA==', instructions: 'x',
      }),
      receiptUpload: { single: (f) => (req, _res, next) => { req.field = f; next(); } },
      handleVpnOrder: async (req, res) => { calls.order.push(req.body); res.json({ success: true }); },
      handleVpnSubmit: async (req, res) => { calls.submit.push(req.field); res.json({ success: true }); },
    },
  }, over.deps || {}));

  async function invoke(key, req = {}) {
    const hs = routes.get(key);
    assert.ok(hs, 'missing route ' + key);
    let status = 200;
    let body = null;
    const res = { status(c) { status = c; return res; }, json(o) { body = o; return res; } };
    for (const h of hs) {
      let next = false;
      await h(req, res, () => { next = true; });
      if (!next) break;
    }
    return { status, body };
  }
  return { invoke, calls, routes };
}

const opA = { username: 'opA' };

test('every billing route needs a signed-in operator', async () => {
  const h = harness();
  assert.equal(h.routes.size, 4);
  for (const key of h.routes.keys()) {
    assert.equal((await h.invoke(key, { body: {} })).status, 401, key);
  }
  assert.deepEqual(h.calls.order, []);
  assert.deepEqual(h.calls.submit, []);
});

test('billing summary has credits, prices and only own ledger, without router secrets', async () => {
  const h = harness();
  const r = await h.invoke('GET /api/voucher-app/billing', { mobileUser: opA });
  assert.equal(r.status, 200);
  assert.deepEqual(r.body.data.credits, {
    balance: 420, active: true, perDay: 12, routers: 2, daysLeft: 35, lowDays: 3,
  });
  assert.deepEqual(r.body.data.topup, {
    enabled: true, minPiso: 20, maxPiso: 5000, suggestedPiso: 40,
    tiers: [{ piso: 20, credits: 200, rate: 10 }, { piso: 100, credits: 1500, rate: 15 }],
  });
  assert.equal(r.body.data.ledger.length, 2);
  assert.deepEqual(r.body.data.ledger[0], {
    at: 'a', date: '2026-12-28', type: 'kaltas', credits: -12, balance: 420, routers: 2, days: 1, piso: 0, ref: '',
  });
  assert.ok(!JSON.stringify(r.body).includes('SECRET'));
  assert.ok(!JSON.stringify(r.body).includes('9999'));
});

test('no router means daysLeft stays null, not zero', async () => {
  const h = harness({ deps: { vpnBuod: () => ({ kredito: 50, arawNatitira: null, hagdan: [] }) } });
  const r = await h.invoke('GET /api/voucher-app/billing', { mobileUser: opA });
  assert.equal(r.body.data.credits.daysLeft, null);
});

test('payments list shows only VPN top-ups and gives the reject reason but not the internal mismatch note', async () => {
  const base = { username: 'opA', payload_json: '{"kredito":600}', expected_amount: 50, created_at: 'c', expires_at: 'e' };
  const h = harness({ rows: [
    { ...base, id: '1', purpose: 'vpn_topup', status: 'awaiting_receipt' },
    { ...base, id: '2', purpose: 'gcash_theme', status: 'verified' },
    { ...base, id: '3', purpose: 'vpn_topup', status: 'rejected', revoke_reason: 'Wrong amount', mismatch_reason: 'INTERNAL' },
    { ...base, id: '4', purpose: 'vpn_topup', status: 'pending_verification', mismatch_reason: 'INTERNAL', payload_json: 'broken' },
    { ...base, id: '5', purpose: 'vpn_topup', status: 'verified', username: 'opB' },
  ] });
  const r = await h.invoke('GET /api/voucher-app/billing', { mobileUser: opA });
  assert.equal(h.calls.expire, 1);
  assert.deepEqual(r.body.data.orders.map((o) => o.id), ['1', '3', '4']);
  assert.deepEqual(r.body.data.orders[0], {
    id: '1', piso: 50, credits: 600, status: 'awaiting_receipt', createdAt: 'c', expiresAt: 'e', reason: '',
  });
  assert.equal(r.body.data.orders[1].reason, 'Wrong amount');
  assert.equal(r.body.data.orders[2].credits, 0);
  assert.ok(!JSON.stringify(r.body).includes('INTERNAL'));
});

test('order is always a VPN top-up no matter what the app sends', async () => {
  const h = harness();
  await h.invoke('POST /api/voucher-app/billing/order', {
    mobileUser: opA, body: { purpose: 'gcash_theme', piso: 50, promo: 'FREE', username: 'opB' },
  });
  assert.deepEqual(h.calls.order, [{ purpose: 'vpn_topup', piso: 50 }]);
});

test('order without a numeric amount is refused instead of using the suggested amount', async () => {
  const h = harness();
  for (const piso of [undefined, null, '', 'abc', 20.5, true, [50]]) {
    const r = await h.invoke('POST /api/voucher-app/billing/order', { mobileUser: opA, body: { piso } });
    assert.equal(r.status, 400, String(piso));
  }
  assert.deepEqual(h.calls.order, []);
});

test('submit reads the receipt file field', async () => {
  const h = harness();
  await h.invoke('POST /api/voucher-app/billing/submit', { mobileUser: opA, body: {} });
  assert.deepEqual(h.calls.submit, ['receipt']);
});

test('a failure answers 500 instead of leaving the app waiting', async () => {
  const h = harness({ deps: { vpnBuod: () => { throw new Error('db path /opt/x'); } } });
  const r = await h.invoke('GET /api/voucher-app/billing', { mobileUser: opA });
  assert.equal(r.status, 500);
  assert.ok(!r.body.error.includes('/opt'));
});

test('account that is gone answers 404', async () => {
  const h = harness();
  const r = await h.invoke('GET /api/voucher-app/billing', { mobileUser: { username: 'gone' } });
  assert.equal(r.status, 404);
});

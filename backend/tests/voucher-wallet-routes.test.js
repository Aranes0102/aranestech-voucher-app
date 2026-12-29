'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { registerVoucherWalletRoutes } = require('../aranestech/voucher-wallet-routes');

function createMockDbStore() {
  const store = new Map();
  return {
    loadJSON(key, fallback) {
      if (!store.has(key)) return JSON.parse(JSON.stringify(fallback));
      return JSON.parse(JSON.stringify(store.get(key)));
    },
    saveJSON(key, val) {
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
          const regexStr = '^' + pattern.replace(/:([^/]+)/g, '(?<$1>[^/]+)') + '$';
          const rx = new RegExp(regexStr);
          const match = rx.exec(path);
          if (match) {
            matched = handlers;
            extractedParams = { ...match.groups, ...params };
            break;
          }
        }
      }
      assert.ok(matched, `Route not found: ${method} ${path}`);
      const req = {
        method,
        path,
        body,
        query,
        params: extractedParams,
        mobileUser: user,
        sukiUser: suki,
        isAdmin: admin,
      };
      let statusCode = 200;
      let payload = null;
      const res = {
        status(code) {
          statusCode = code;
          return res;
        },
        json(obj) {
          payload = obj;
          return res;
        },
      };
      for (const h of matched) {
        let nextCalled = false;
        await h(req, res, () => {
          nextCalled = true;
        });
        if (!nextCalled) break;
      }
      return { status: statusCode, body: payload };
    },
  };
}

function setupHarness(overrides = {}) {
  const dbStore = createMockDbStore();
  const users = overrides.users || [
    {
      username: 'opA',
      fullName: 'Operator Alpha',
      email: 'a@example.com',
      role: 'viewer',
      produkto: 'vpn',
      status: 'active',
      voucherSystem: { enabled: true, frozen: false },
    },
    {
      username: 'opB',
      fullName: 'Operator Beta',
      email: 'b@example.com',
      role: 'viewer',
      produkto: 'vpn',
      status: 'active',
      voucherSystem: { enabled: true, frozen: false },
    },
    {
      username: 'admin1',
      fullName: 'Super Admin',
      email: 'admin@example.com',
      role: 'super-admin',
      status: 'active',
    },
    {
      username: 'suki1',
      fullName: 'Suki One',
      email: 'suki1@example.com',
      role: 'suki',
      status: 'active',
    },
  ];
  const routersByUser = overrides.routersByUser || {
    opA: [{ id: 'r1', mikrotikName: 'MainA', status: 'provisioned', port: 18728 }],
    opB: [{ id: 'r2', mikrotikName: 'MainB', status: 'provisioned', port: 18729 }],
  };
  const creditsByUser = overrides.creditsByUser || {
    opA: { aktibo: true, kredito: 300, arawNatitira: 15, mungkahiPiso: 300 },
    opB: { aktibo: true, kredito: 300, arawNatitira: 15, mungkahiPiso: 300 },
  };

  const app = createMockApp();
  const hooks = registerVoucherWalletRoutes(app, {
    dbStore,
    loadUsers: () => users,
    saveUsers: () => {},
    isVpnUser: (u) => !!(u && u.produkto === 'vpn'),
    vpnRoutersOf: (username) => routersByUser[username] || [],
    vpnAktibo: (u) => !!(creditsByUser[u.username] && creditsByUser[u.username].aktibo),
    vpnBuod: (username) => creditsByUser[username] || { aktibo: false, kredito: 0, arawNatitira: 0, mungkahiPiso: 300 },
    gcMayAriNgRouter: (rk) => {
      if (rk === 'routerA') return { username: 'opA', pangalan: 'MainA' };
      if (rk === 'routerB') return { username: 'opB', pangalan: 'MainB' };
      return null;
    },
    requireMobileOperator: (req, res, next) => {
      if (!req.mobileUser) return res.status(401).json({ success: false });
      next();
    },
    requireSuki: (req, res, next) => {
      if (!req.sukiUser) return res.status(401).json({ success: false });
      next();
    },
    requireSuperAdmin: (req, res, next) => {
      if (!req.isAdmin) return res.status(403).json({ success: false });
      next();
    },
    resolvePortalOwner: (key) => (key === 'portalA' ? { username: 'opA', pangalan: 'MainA' } : null),
    resolvePortalRouter: (key) => (key === 'portalA' ? { routerKey: 'rA', routerLabel: 'MainA' } : null),
  });

  return { app, hooks, users, routersByUser, creditsByUser, dbStore };
}

test('single and batch minting generates AT-123456 codes with 6 digits and 0% fee', async () => {
  const { app, users } = setupHarness();
  const opA = users[0];

  const single = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 20, note: 'Walk-in' },
  });
  assert.equal(single.status, 200);
  assert.equal(single.body.data.quantity, 1);
  assert.equal(single.body.data.amountPiso, 20);
  assert.equal(single.body.data.prefix, 'AT');
  assert.match(single.body.data.vouchers[0].code, /^AT-\d{6}$/);

  const batch = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 50, quantity: 10 },
  });
  assert.equal(batch.status, 200);
  assert.equal(batch.body.data.quantity, 10);
  assert.equal(batch.body.data.vouchers.length, 10);
  const codes = new Set(batch.body.data.vouchers.map((v) => v.code));
  assert.equal(codes.size, 10);
  const expMs = Date.parse(batch.body.data.vouchers[0].expiresAt) - Date.now();
  assert.ok(expMs > 29 * 86400000 && expMs < 31 * 86400000);
});

test('supports custom 2-letter prefix and rejects invalid prefixes with 400', async () => {
  const { app, users } = setupHarness();
  const opA = users[0];

  const custom = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 20, prefix: 'jp' },
  });
  assert.equal(custom.status, 200);
  assert.equal(custom.body.data.prefix, 'JP');
  assert.match(custom.body.data.vouchers[0].code, /^JP-\d{6}$/);

  for (const prefix of ['A', 'ABC', '12', 'A1']) {
    const bad = await app.invoke('POST', '/api/voucher-app/vouchers', {
      user: opA,
      body: { amountPiso: 20, prefix },
    });
    assert.equal(bad.status, 400, `Expected 400 for prefix ${JSON.stringify(prefix)}`);
  }
});

test('legacy AT-XXXX-XXXX voucher still redeems cleanly', async () => {
  const { app, users, dbStore } = setupHarness();
  const suki = users[3];
  const nowIso = new Date().toISOString();
  const expIso = new Date(Date.now() + 86400000).toISOString();

  dbStore.saveJSON('vouchers', {
    'AT-ABCD-EFGH': {
      id: 'v_legacy1',
      code: 'AT-ABCD-EFGH',
      batchId: 'BAT-LEGACY',
      ownerUsername: 'opA',
      amountPiso: 50,
      note: '',
      status: 'active',
      createdAt: nowIso,
      expiresAt: expIso,
      redeemedBy: null,
      redeemedAt: null,
      voidedAt: null,
    },
  });

  const redeem = await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki,
    body: { code: 'at-abcd-efgh' },
  });
  assert.equal(redeem.status, 200);
  assert.equal(redeem.body.data.addedSentimo, 5000);
  assert.equal(redeem.body.data.code, 'AT-ABCD-EFGH');
});

test('redeem rate limits after 5 unknown codes per Suki, isolates users, and clears on success', async () => {
  const { app, users } = setupHarness();
  const opA = users[0];
  const suki1 = users[3];
  const suki2 = { username: 'suki2', fullName: 'Suki Two', role: 'suki', status: 'active' };

  const minted = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 20 },
  });
  const validCode = minted.body.data.vouchers[0].code;

  for (let i = 0; i < 5; i += 1) {
    const miss = await app.invoke('POST', '/api/suki/voucher/redeem', {
      suki: suki1,
      body: { code: `AT-00000${i}` },
    });
    assert.equal(miss.status, 404);
  }

  const blocked = await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki: suki1,
    body: { code: validCode },
  });
  assert.equal(blocked.status, 429);

  // Another Suki is unaffected and succeeds.
  const otherOk = await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki: suki2,
    body: { code: validCode },
  });
  assert.equal(otherOk.status, 200);

  // Verify successful redeem clears prior failures for a user.
  const minted2 = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 20 },
  });
  for (let i = 0; i < 4; i += 1) {
    const miss = await app.invoke('POST', '/api/suki/voucher/redeem', {
      suki: suki2,
      body: { code: `ZZ-99999${i}` },
    });
    assert.equal(miss.status, 404);
  }
  const ok2 = await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki: suki2,
    body: { code: minted2.body.data.vouchers[0].code },
  });
  assert.equal(ok2.status, 200);
  const missAfterReset = await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki: suki2,
    body: { code: 'ZZ-111111' },
  });
  assert.equal(missAfterReset.status, 404);
});

test('rejects invalid amountPiso, fractional amount, out-of-range quantity, and daily cap > 500', async () => {
  const { app, users } = setupHarness();
  const opA = users[0];

  for (const body of [
    { amountPiso: 4, quantity: 1 },
    { amountPiso: 1001, quantity: 1 },
    { amountPiso: 10.5, quantity: 1 },
    { amountPiso: 20, quantity: 0 },
    { amountPiso: 20, quantity: 101 },
  ]) {
    const res = await app.invoke('POST', '/api/voucher-app/vouchers', { user: opA, body });
    assert.equal(res.status, 400, `Expected 400 for ${JSON.stringify(body)}`);
  }

  for (let i = 0; i < 5; i += 1) {
    const ok = await app.invoke('POST', '/api/voucher-app/vouchers', {
      user: opA,
      body: { amountPiso: 10, quantity: 100 },
    });
    assert.equal(ok.status, 200);
  }
  const overCap = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 10, quantity: 1 },
  });
  assert.equal(overCap.status, 429);
});

test('enforces enabled, frozen, provisioned-router (status !== pending), and vpnAktibo gates; super-admin bypasses all', async () => {
  const { app, users, routersByUser, creditsByUser } = setupHarness();
  const opA = users[0];
  const admin = users[2];

  // pending router only
  routersByUser.opA = [{ id: 'rp', mikrotikName: 'Pending', status: 'pending', port: 18730 }];
  let res = await app.invoke('POST', '/api/voucher-app/vouchers', { user: opA, body: { amountPiso: 10 } });
  assert.equal(res.status, 403);
  let me = await app.invoke('GET', '/api/voucher-app/me', { user: opA });
  assert.equal(me.body.data.eligibility.hasRouter, false);

  // restore router, expire credits
  routersByUser.opA = [{ id: 'r1', mikrotikName: 'MainA', status: 'provisioned', port: 18728 }];
  creditsByUser.opA.aktibo = false;
  res = await app.invoke('POST', '/api/voucher-app/vouchers', { user: opA, body: { amountPiso: 10 } });
  assert.equal(res.status, 403);
  me = await app.invoke('GET', '/api/voucher-app/me', { user: opA });
  assert.equal(me.body.data.credits.aktibo, false);
  assert.equal(me.body.data.credits.topupUrl, 'https://remote.aranestech.com/vpn-dashboard.html');

  // restore credits, disable approval
  creditsByUser.opA.aktibo = true;
  opA.voucherSystem.enabled = false;
  res = await app.invoke('POST', '/api/voucher-app/vouchers', { user: opA, body: { amountPiso: 10 } });
  assert.equal(res.status, 403);

  // enable + freeze
  opA.voucherSystem.enabled = true;
  opA.voucherSystem.frozen = true;
  res = await app.invoke('POST', '/api/voucher-app/vouchers', { user: opA, body: { amountPiso: 10 } });
  assert.equal(res.status, 403);

  // super-admin bypasses all gates
  const adminRes = await app.invoke('POST', '/api/voucher-app/vouchers', { user: admin, body: { amountPiso: 10 } });
  assert.equal(adminRes.status, 200);
});

test('normalizes messy voucher code input and rejects expired codes', async () => {
  const { app, users, dbStore } = setupHarness();
  const opA = users[0];
  const suki = users[3];

  const created = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 50 },
  });
  const code = created.body.data.vouchers[0].code;

  const redeem = await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki,
    body: { code: `  ${code.toLowerCase()}  ` },
  });
  assert.equal(redeem.status, 200);
  assert.equal(redeem.body.data.addedSentimo, 5000);
  assert.equal(redeem.body.data.ownerUsername, 'opA');

  const created2 = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 20 },
  });
  const code2 = created2.body.data.vouchers[0].code;
  const all = dbStore.loadJSON('vouchers', {});
  all[code2].expiresAt = new Date(Date.now() - 60000).toISOString();
  dbStore.saveJSON('vouchers', all);

  const expiredRes = await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki,
    body: { code: code2 },
  });
  assert.equal(expiredRes.status, 400);
});

test('concurrent double-redeem allows exactly one winner and credits balance once', async () => {
  const { app, users, hooks } = setupHarness();
  const opA = users[0];
  const suki = users[3];

  const created = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 100 },
  });
  const code = created.body.data.vouchers[0].code;

  const [r1, r2] = await Promise.all([
    app.invoke('POST', '/api/suki/voucher/redeem', { suki, body: { code } }),
    app.invoke('POST', '/api/suki/voucher/redeem', { suki, body: { code } }),
  ]);

  const statuses = [r1.status, r2.status].sort();
  assert.deepEqual(statuses, [200, 409]);
  assert.equal(hooks.getOperatorBalance('suki1', 'opA'), 10000);
});

test('simultaneous redeem and void allows exactly one winner and never voids redeemed voucher', async () => {
  const { app, users, hooks, dbStore } = setupHarness();
  const opA = users[0];
  const suki = users[3];

  const created = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 50 },
  });
  const voucher = created.body.data.vouchers[0];

  const [redRes, voidRes] = await Promise.all([
    app.invoke('POST', '/api/suki/voucher/redeem', { suki, body: { code: voucher.code } }),
    app.invoke('POST', `/api/voucher-app/vouchers/${voucher.id}/void`, { user: opA }),
  ]);

  const stored = dbStore.loadJSON('vouchers', {})[voucher.code];
  const bal = hooks.getOperatorBalance('suki1', 'opA');
  assert.notEqual(redRes.status, voidRes.status);
  if (stored.status === 'redeemed') {
    assert.equal(bal, 5000);
    assert.equal(voidRes.status, 409);
  } else {
    assert.equal(stored.status, 'voided');
    assert.equal(bal, 0);
    assert.equal(redRes.status, 409);
  }
});

test('partial batch void on 10-voucher batch with 2 redeemed voids only 8', async () => {
  const { app, users } = setupHarness();
  const opA = users[0];
  const suki = users[3];

  const batch = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 10, quantity: 10 },
  });
  const batchId = batch.body.data.batchId;
  await app.invoke('POST', '/api/suki/voucher/redeem', { suki, body: { code: batch.body.data.vouchers[0].code } });
  await app.invoke('POST', '/api/suki/voucher/redeem', { suki, body: { code: batch.body.data.vouchers[1].code } });

  const voidBatch = await app.invoke('POST', `/api/voucher-app/batches/${batchId}/void`, { user: opA });
  assert.equal(voidBatch.status, 200);
  assert.equal(voidBatch.body.data.voidedCount, 8);
  assert.equal(voidBatch.body.data.skippedRedeemedCount, 2);
});

test('frozen or expired operator still allows Suki redeem and debit of existing vouchers/balances', async () => {
  const { app, users, creditsByUser, hooks } = setupHarness();
  const opA = users[0];
  const suki = users[3];

  const created = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 50 },
  });
  const code = created.body.data.vouchers[0].code;

  opA.voucherSystem.frozen = true;
  creditsByUser.opA.aktibo = false;

  const redeem = await app.invoke('POST', '/api/suki/voucher/redeem', { suki, body: { code } });
  assert.equal(redeem.status, 200);

  const debit = await hooks.debitOperatorBalance('suki1', 'opA', {
    id: 'spend-1',
    sentimo: 2000,
    piso: 20,
    ref: 'spend-1',
  });
  assert.equal(debit.ok, true);
  assert.equal(debit.sentimo, 3000);
});

test('operator voucher balance is strictly isolated across operators', async () => {
  const { app, users, hooks } = setupHarness();
  const opA = users[0];
  const suki = users[3];

  const created = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 50 },
  });
  await app.invoke('POST', '/api/suki/voucher/redeem', { suki, body: { code: created.body.data.vouchers[0].code } });

  const wrongOpDebit = await hooks.debitOperatorBalance('suki1', 'opB', {
    id: 'cross-1',
    sentimo: 1000,
    piso: 10,
    ref: 'cross-1',
  });
  assert.equal(wrongOpDebit.ok, false);
  assert.equal(hooks.getOperatorBalance('suki1', 'opA'), 5000);
  assert.equal(hooks.getOperatorBalance('suki1', 'opB'), 0);
});

test('sales summary reports issuedPiso, redeemedPiso, and spentPiso separately', async () => {
  const { app, users, hooks } = setupHarness();
  const opA = users[0];
  const suki = users[3];

  const created = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 100 },
  });
  await app.invoke('POST', '/api/suki/voucher/redeem', { suki, body: { code: created.body.data.vouchers[0].code } });
  await hooks.debitOperatorBalance('suki1', 'opA', { id: 'sp1', sentimo: 4000, piso: 40, ref: 'sp1' });

  const summary = hooks.getOperatorSalesSummary('opA');
  assert.equal(summary.issuedPiso, 100);
  assert.equal(summary.redeemedPiso, 100);
  assert.equal(summary.spentPiso, 40);
  assert.equal(summary.issuedCount, 1);
  assert.equal(summary.redeemedCount, 1);
  assert.equal(summary.spentCount, 1);
});

test('GET /api/suki/voucher/balances returns currentRouter balance when key resolves to owner', async () => {
  const { app, users } = setupHarness();
  const opA = users[0];
  const suki = users[3];

  const created = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 50 },
  });
  await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki,
    body: { code: created.body.data.vouchers[0].code },
  });

  const withKey = await app.invoke('GET', '/api/suki/voucher/balances', {
    suki,
    query: { key: 'portalA' },
  });
  assert.equal(withKey.status, 200);
  assert.deepEqual(withKey.body.data.currentRouter, {
    ownerUsername: 'opA',
    ownerLabel: 'Operator Alpha',
    routerName: 'MainA',
    balanceSentimo: 5000,
  });

  const withoutKey = await app.invoke('GET', '/api/suki/voucher/balances', {
    suki,
  });
  assert.equal(withoutKey.status, 200);
  assert.equal(withoutKey.body.data.currentRouter, null);
});

test('getTotalVoucherBalance, getMaxVoucherBucket, findSpendableVoucherOwner, and getVoucherTxns work accurately', async () => {
  const adminUser = {
    username: 'admin',
    fullName: 'Real Admin',
    email: 'realadmin@example.com',
    role: 'super-admin',
    status: 'active',
  };
  const { app, users, hooks } = setupHarness({
    users: [
      { username: 'opA', fullName: 'Operator Alpha', role: 'viewer', produkto: 'vpn', status: 'active', voucherSystem: { enabled: true, frozen: false } },
      { username: 'opB', fullName: 'Operator Beta', role: 'viewer', produkto: 'vpn', status: 'active', voucherSystem: { enabled: true, frozen: false } },
      adminUser,
      { username: 'suki1', fullName: 'Suki One', role: 'suki', status: 'active' },
    ],
  });
  const opA = users[0];
  const opB = users[1];
  const suki = users[3];

  const vA = await app.invoke('POST', '/api/voucher-app/vouchers', { user: opA, body: { amountPiso: 20 } });
  const vB = await app.invoke('POST', '/api/voucher-app/vouchers', { user: opB, body: { amountPiso: 50 } });
  const vAdmin = await app.invoke('POST', '/api/voucher-app/vouchers', { user: adminUser, body: { amountPiso: 10 } });

  await app.invoke('POST', '/api/suki/voucher/redeem', { suki, body: { code: vA.body.data.vouchers[0].code } });
  await app.invoke('POST', '/api/suki/voucher/redeem', { suki, body: { code: vB.body.data.vouchers[0].code } });
  await app.invoke('POST', '/api/suki/voucher/redeem', { suki, body: { code: vAdmin.body.data.vouchers[0].code } });

  assert.equal(hooks.getTotalVoucherBalance('suki1'), 8000);
  assert.equal(hooks.getMaxVoucherBucket('suki1'), 5000);

  // Preferred owner wins when sufficient
  assert.equal(hooks.findSpendableVoucherOwner('suki1', 'opA', 2000), 'opA');
  // Falls back to 'admin' when preferred owner is null or insufficient and 'admin' covers it
  assert.equal(hooks.findSpendableVoucherOwner('suki1', null, 1000), 'admin');
  // Falls back to largest covering bucket when 'admin' is insufficient
  assert.equal(hooks.findSpendableVoucherOwner('suki1', 'opA', 2500), 'opB');
  assert.equal(hooks.findSpendableVoucherOwner('suki1', null, 3000), 'opB');
  // Null when no single bucket covers cost
  assert.equal(hooks.findSpendableVoucherOwner('suki1', null, 6000), null);

  const txns = hooks.getVoucherTxns('suki1');
  assert.equal(txns.length, 3);
  assert.equal(txns[0].uri, 'redeem');
});

test('redeem records redeemedRouterKey and redeemedRouterName when portal key is provided', async () => {
  const { app, users, dbStore } = setupHarness();
  const opA = users[0];
  const suki = users[3];

  const created = await app.invoke('POST', '/api/voucher-app/vouchers', {
    user: opA,
    body: { amountPiso: 30 },
  });
  const code = created.body.data.vouchers[0].code;

  const redeem = await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki,
    body: { code, key: 'portalA' },
  });
  assert.equal(redeem.status, 200);
  const stored = dbStore.loadJSON('vouchers', {})[code];
  assert.equal(stored.redeemedRouterKey, 'rA');
  assert.equal(stored.redeemedRouterName, 'MainA');
});

test('shop wifi_time voucher: create, idempotent, redeem on portal & suki without wallet credit, void, rollback on router error', async () => {
  const dbStore = createMockDbStore();
  const app = createMockApp();
  const grantedCalls = [];
  let failRouter = false;

  const hooks = registerVoucherWalletRoutes(app, {
    dbStore,
    loadUsers: () => [{ username: 'suki1', role: 'suki', status: 'active' }],
    saveUsers: () => {},
    isVpnUser: () => false,
    vpnRoutersOf: () => [],
    vpnAktibo: () => false,
    vpnBuod: () => ({ aktibo: false, kredito: 0, arawNatitira: 0, mungkahiPiso: 300 }),
    requireMobileOperator: (_req, res) => res.status(401).json({ success: false }),
    requireSuki: (req, res, next) => (req.sukiUser ? next() : res.status(401).json({ success: false })),
    requireSuperAdmin: (_req, res) => res.status(403).json({ success: false }),
    shopAuth: (req) => !!(req.body && req.body._shopOk),
    routerKeyForWebhookKey: (k) => (k === 'wkA' ? 'rA' : (k === 'wkB' ? 'rB' : null)),
    savedRouterLabel: (rk) => (rk === 'rA' ? 'CafeWiFi' : rk),
    hsDeviceOnRouter: async () => ({ known: true, present: true }),
    hsGrantTime: async (rk, mac, minutes, ref) => {
      if (failRouter) return { ok: false, error: 'Router offline' };
      grantedCalls.push({ rk, mac, minutes, ref });
      return { ok: true, code: mac, seconds: minutes * 60, reconnected: true };
    },
    getSukiDeviceMac: (u) => (u === 'suki1' ? 'AA:BB:CC:DD:EE:11' : null),
  });

  // Unauthorized rejected
  const unauth = await app.invoke('POST', '/api/hotspot/shop-voucher', {
    body: { key: 'wkA', minutes: 60, ref: 'shop-order-1' },
  });
  assert.equal(unauth.status, 401);

  // Over max cap rejected
  const overCap = await app.invoke('POST', '/api/hotspot/shop-voucher', {
    body: { _shopOk: true, key: 'wkA', minutes: 240, ref: 'shop-order-1' },
  });
  assert.equal(overCap.status, 400);

  // Create + idempotent same ref
  const c1 = await app.invoke('POST', '/api/hotspot/shop-voucher', {
    body: { _shopOk: true, key: 'wkA', minutes: 60, ref: 'shop-order-1', orderNumber: 'ORD-1' },
  });
  assert.equal(c1.status, 201);
  assert.match(c1.body.data.code, /^WF-\d{6}$/);
  assert.equal(c1.body.data.alreadyExists, false);

  const c2 = await app.invoke('POST', '/api/hotspot/shop-voucher', {
    body: { _shopOk: true, key: 'wkA', minutes: 60, ref: 'shop-order-1', orderNumber: 'ORD-1' },
  });
  assert.equal(c2.status, 200);
  assert.equal(c2.body.data.code, c1.body.data.code);
  assert.equal(c2.body.data.alreadyExists, true);

  // Wrong router rejected
  const wrongRouter = await app.invoke('POST', '/api/hotspot/voucher/redeem', {
    body: { code: c1.body.data.code, key: 'wkB', mac: 'AA:BB:CC:DD:EE:01' },
  });
  assert.equal(wrongRouter.status, 400);

  // Router offline rolls voucher back to active
  failRouter = true;
  const offline = await app.invoke('POST', '/api/hotspot/voucher/redeem', {
    body: { code: c1.body.data.code, key: 'wkA', mac: 'AA:BB:CC:DD:EE:01' },
  });
  assert.equal(offline.status, 502);
  assert.equal(dbStore.loadJSON('vouchers', {})[c1.body.data.code].status, 'active');

  // Portal redeem succeeds & grants time directly
  failRouter = false;
  const okPortal = await app.invoke('POST', '/api/hotspot/voucher/redeem', {
    body: { code: c1.body.data.code, key: 'wkA', mac: 'AA:BB:CC:DD:EE:01' },
  });
  assert.equal(okPortal.status, 200);
  assert.equal(okPortal.body.data.minutes, 60);
  assert.equal(grantedCalls.length, 1);
  assert.equal(grantedCalls[0].mac, 'AA:BB:CC:DD:EE:01');

  // Second redeem returns 409
  const dup = await app.invoke('POST', '/api/hotspot/voucher/redeem', {
    body: { code: c1.body.data.code, key: 'wkA', mac: 'AA:BB:CC:DD:EE:02' },
  });
  assert.equal(dup.status, 409);

  // Suki Dashboard redeem grants time directly with ZERO Wallet credit
  const cSuki = await app.invoke('POST', '/api/hotspot/shop-voucher', {
    body: { _shopOk: true, key: 'wkA', minutes: 30, ref: 'shop-order-2', orderNumber: 'ORD-2' },
  });
  const okSuki = await app.invoke('POST', '/api/suki/voucher/redeem', {
    suki: { username: 'suki1' },
    body: { code: cSuki.body.data.code },
  });
  assert.equal(okSuki.status, 200);
  assert.equal(okSuki.body.data.kind, 'wifi_time');
  assert.equal(okSuki.body.data.minutes, 30);
  assert.equal(grantedCalls.length, 2);
  assert.equal(grantedCalls[1].mac, 'AA:BB:CC:DD:EE:11');
  assert.equal(hooks.getTotalVoucherBalance('suki1'), 0);

  // Void cancels unused active voucher
  const cVoid = await app.invoke('POST', '/api/hotspot/shop-voucher', {
    body: { _shopOk: true, key: 'wkA', minutes: 45, ref: 'shop-order-3', orderNumber: 'ORD-3' },
  });
  const vRes = await app.invoke('POST', '/api/hotspot/shop-voucher/void', {
    body: { _shopOk: true, code: cVoid.body.data.code },
  });
  assert.equal(vRes.status, 200);
  assert.equal(vRes.body.data.voided, true);
  assert.equal(dbStore.loadJSON('vouchers', {})[cVoid.body.data.code].status, 'voided');
});

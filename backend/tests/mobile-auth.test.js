'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { createMobileAuth } = require('../aranestech/mobile-auth');

function createMockApp() {
  const routes = new Map();
  return {
    post(path, ...handlers) {
      routes.set(`POST ${path}`, handlers);
    },
    get(path, ...handlers) {
      routes.set(`GET ${path}`, handlers);
    },
    async invoke(method, path, { body = {}, headers = {} } = {}) {
      const handlers = routes.get(`${method} ${path}`);
      assert.ok(handlers, `Route not registered: ${method} ${path}`);
      const req = { body, headers, method, path };
      let statusCode = 200;
      let payload = null;
      const resHeaders = {};
      const res = {
        setHeader(k, v) {
          resHeaders[String(k).toLowerCase()] = v;
        },
        status(code) {
          statusCode = code;
          return res;
        },
        json(obj) {
          payload = obj;
          return res;
        },
      };
      for (const h of handlers) {
        let nextCalled = false;
        await h(req, res, () => {
          nextCalled = true;
        });
        if (!nextCalled) break;
      }
      return { status: statusCode, body: payload, headers: resHeaders, req };
    },
  };
}

function makeDeps(overrides = {}) {
  const users = overrides.users || [
    {
      username: 'owner1',
      fullName: 'Juan Dela Cruz',
      email: 'juan@example.com',
      role: 'viewer',
      produkto: 'vpn',
      status: 'active',
      tokenVersion: 1,
    },
    {
      username: 'admin1',
      fullName: 'Aranes Admin',
      email: 'admin@example.com',
      role: 'super-admin',
      status: 'active',
      tokenVersion: 2,
    },
    {
      username: 'suki1',
      fullName: 'Suki User',
      email: 'suki@example.com',
      role: 'suki',
      status: 'active',
    },
    {
      username: 'staff1',
      fullName: 'Staff User',
      email: 'staff@example.com',
      role: 'staff',
      status: 'active',
    },
    {
      username: 'disabled1',
      fullName: 'Disabled Owner',
      email: 'disabled@example.com',
      role: 'viewer',
      produkto: 'vpn',
      status: 'disabled',
    },
  ];
  let saveCalls = 0;
  return {
    users,
    getSaveCalls: () => saveCalls,
    deps: {
      googleClientId: 'test-client-id.apps.googleusercontent.com',
      tokenSecret: 'test-secret-key-for-unit-tests-only',
      loadUsers: () => users,
      saveUsers: () => {
        saveCalls += 1;
      },
      hanapinSaGoogle: (list, g) =>
        list.find((u) => u.role !== 'suki' && u.googleSub && u.googleSub === g.sub) ||
        list.find((u) => u.role !== 'suki' && u.email === g.email) ||
        null,
      isVpnUser: (u) => !!(u && u.produkto === 'vpn'),
      verifyGoogleIdToken: async (idToken, aud) => {
        assert.equal(aud, 'test-client-id.apps.googleusercontent.com');
        if (idToken === 'valid-owner') {
          return { sub: 'sub-123', email: 'juan@example.com', name: 'Juan', picture: '' };
        }
        if (idToken === 'valid-admin') {
          return { sub: 'sub-admin', email: 'admin@example.com', name: 'Admin', picture: '' };
        }
        if (idToken === 'valid-suki') {
          return { sub: 'sub-suki', email: 'suki@example.com', name: 'Suki', picture: '' };
        }
        if (idToken === 'valid-staff') {
          return { sub: 'sub-staff', email: 'staff@example.com', name: 'Staff', picture: '' };
        }
        if (idToken === 'valid-unknown') {
          return { sub: 'sub-unknown', email: 'nobody@example.com', name: 'Nobody', picture: '' };
        }
        if (idToken === 'valid-disabled') {
          return { sub: 'sub-dis', email: 'disabled@example.com', name: 'Dis', picture: '' };
        }
        if (idToken === 'bad-aud') {
          const err = new Error('Invalid token audience.');
          err.status = 401;
          throw err;
        }
        if (idToken === 'unverified-email') {
          const err = new Error('Google email is not verified.');
          err.status = 401;
          throw err;
        }
        throw new Error('Invalid Google ID token.');
      },
      ...overrides.deps,
    },
  };
}

test('POST /api/mobile/auth/google binds googleSub on first sign-in for VPN Owner and issues 1-year token', async () => {
  const ctx = makeDeps();
  const auth = createMobileAuth(ctx.deps);
  const app = createMockApp();
  auth.registerMobileAuthRoutes(app);

  const before = Date.now();
  const res = await app.invoke('POST', '/api/mobile/auth/google', {
    body: { idToken: 'valid-owner' },
  });

  assert.equal(res.status, 200);
  assert.equal(res.body.success, true);
  assert.equal(typeof res.body.data.token, 'string');
  assert.equal(ctx.users[0].googleSub, 'sub-123');
  assert.equal(ctx.getSaveCalls(), 1);
  assert.equal(res.body.data.user.username, 'owner1');

  const verified = auth.verifyToken(res.body.data.token);
  assert.ok(verified);
  assert.equal(verified.u, 'owner1');
  assert.equal(verified.tv, 1);
  const oneYearMs = 365 * 24 * 60 * 60 * 1000;
  assert.ok(verified.exp - before >= oneYearMs - 5000);
  assert.ok(verified.exp - before <= oneYearMs + 5000);
});

test('requireMobileOperator sends X-Renewed-Token on /api/voucher-app/me and on older tokens', async () => {
  const ctx = makeDeps();
  const auth = createMobileAuth(ctx.deps);
  const app = createMockApp();
  app.get('/api/voucher-app/me', auth.requireMobileOperator, (req, res) => {
    res.json({ success: true, username: req.mobileUser.username });
  });
  app.post('/other', auth.requireMobileOperator, (req, res) => {
    res.json({ success: true });
  });

  const before = Date.now();
  const freshToken = auth.issueToken(ctx.users[0]);
  const meRes = await app.invoke('GET', '/api/voucher-app/me', {
    headers: { authorization: `Bearer ${freshToken}` },
  });
  assert.equal(meRes.status, 200);
  assert.ok(meRes.headers['x-renewed-token']);
  const renewed = auth.verifyToken(meRes.headers['x-renewed-token']);
  const oneYearMs = 365 * 24 * 60 * 60 * 1000;
  assert.ok(renewed && renewed.exp - before >= oneYearMs - 5000);

  // Token with < 364 days left also renews on non-/me routes
  const olderToken = auth.issueToken(ctx.users[0], 300 * 24 * 60 * 60 * 1000);
  const otherRes = await app.invoke('POST', '/other', {
    headers: { authorization: `Bearer ${olderToken}` },
  });
  assert.equal(otherRes.status, 200);
  assert.ok(otherRes.headers['x-renewed-token']);
});

test('rejects suki, staff, unknown, and disabled accounts with 403', async () => {
  const ctx = makeDeps();
  const auth = createMobileAuth(ctx.deps);
  const app = createMockApp();
  auth.registerMobileAuthRoutes(app);

  for (const token of ['valid-suki', 'valid-staff', 'valid-unknown', 'valid-disabled']) {
    const res = await app.invoke('POST', '/api/mobile/auth/google', {
      body: { idToken: token },
    });
    assert.equal(res.status, 403, `Expected 403 for ${token}`);
    assert.equal(res.body.success, false);
  }
});

test('rejects wrong aud or unverified email with 401', async () => {
  const ctx = makeDeps();
  const auth = createMobileAuth(ctx.deps);
  const app = createMockApp();
  auth.registerMobileAuthRoutes(app);

  for (const token of ['bad-aud', 'unverified-email']) {
    const res = await app.invoke('POST', '/api/mobile/auth/google', {
      body: { idToken: token },
    });
    assert.equal(res.status, 401, `Expected 401 for ${token}`);
    assert.equal(res.body.success, false);
  }
});

test('allows super-admin sign-in even when isVpnUser returns false', async () => {
  const ctx = makeDeps();
  const auth = createMobileAuth(ctx.deps);
  const app = createMockApp();
  auth.registerMobileAuthRoutes(app);

  const res = await app.invoke('POST', '/api/mobile/auth/google', {
    body: { idToken: 'valid-admin' },
  });
  assert.equal(res.status, 200);
  assert.equal(res.body.success, true);
  assert.equal(res.body.data.user.role, 'super-admin');
});

test('requireMobileOperator accepts valid token, rejects tampered/expired/tokenVersion-mismatch with 401, and rejects newly disabled user with 403', async () => {
  const ctx = makeDeps();
  const auth = createMobileAuth(ctx.deps);
  const app = createMockApp();
  app.post('/protected', auth.requireMobileOperator, (req, res) => {
    res.json({ success: true, username: req.mobileUser.username });
  });

  const goodToken = auth.issueToken(ctx.users[0]);
  const okRes = await app.invoke('POST', '/protected', {
    headers: { authorization: `Bearer ${goodToken}` },
  });
  assert.equal(okRes.status, 200);
  assert.equal(okRes.body.username, 'owner1');

  const noHeader = await app.invoke('POST', '/protected');
  assert.equal(noHeader.status, 401);

  const tampered = await app.invoke('POST', '/protected', {
    headers: { authorization: `Bearer ${goodToken.slice(0, -1)}X` },
  });
  assert.equal(tampered.status, 401);

  // Expired token
  const expiredToken = auth.issueToken(ctx.users[0], -1000);
  const expRes = await app.invoke('POST', '/protected', {
    headers: { authorization: `Bearer ${expiredToken}` },
  });
  assert.equal(expRes.status, 401);

  // tokenVersion mismatch
  ctx.users[0].tokenVersion = 2;
  const tvRes = await app.invoke('POST', '/protected', {
    headers: { authorization: `Bearer ${goodToken}` },
  });
  assert.equal(tvRes.status, 401);

  // Newly disabled user with matching tokenVersion
  const freshToken = auth.issueToken(ctx.users[0]);
  ctx.users[0].status = 'disabled';
  const disRes = await app.invoke('POST', '/protected', {
    headers: { authorization: `Bearer ${freshToken}` },
  });
  assert.equal(disRes.status, 403);
});

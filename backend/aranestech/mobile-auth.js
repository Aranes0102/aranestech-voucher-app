'use strict';

const crypto = require('crypto');
const https = require('https');

const TOKEN_TTL_MS = 365 * 24 * 60 * 60 * 1000;
const VALID_ISSUERS = new Set(['accounts.google.com', 'https://accounts.google.com']);

function toBase64Url(input) {
  return Buffer.from(input)
    .toString('base64')
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/g, '');
}

function fromBase64Url(str) {
  const normalized = String(str || '').replace(/-/g, '+').replace(/_/g, '/');
  const pad = normalized.length % 4;
  return Buffer.from(pad ? normalized + '='.repeat(4 - pad) : normalized, 'base64');
}

function defaultVerifyGoogleIdToken(idToken, expectedAud) {
  if (!expectedAud) {
    const err = new Error('Google Sign-In is not configured on this server.');
    err.status = 503;
    return Promise.reject(err);
  }
  const path = '/tokeninfo?id_token=' + encodeURIComponent(String(idToken || ''));
  return new Promise((resolve, reject) => {
    const req = https.request(
      {
        hostname: 'oauth2.googleapis.com',
        port: 443,
        path,
        method: 'GET',
        timeout: 15000,
      },
      (res) => {
        let body = '';
        res.on('data', (c) => (body += c));
        res.on('end', () => {
          let parsed = null;
          try {
            parsed = JSON.parse(body);
          } catch (_e) {
            parsed = null;
          }
          if (res.statusCode < 200 || res.statusCode >= 300 || !parsed) {
            const err = new Error('Invalid Google ID token.');
            err.status = 401;
            return reject(err);
          }
          if (String(parsed.aud || '') !== String(expectedAud)) {
            const err = new Error('Google token is not for this app.');
            err.status = 401;
            return reject(err);
          }
          if (!VALID_ISSUERS.has(String(parsed.iss || ''))) {
            const err = new Error('Invalid Google token issuer.');
            err.status = 401;
            return reject(err);
          }
          if (parsed.email_verified !== true && parsed.email_verified !== 'true') {
            const err = new Error('Google email is not verified.');
            err.status = 401;
            return reject(err);
          }
          const expMs = Number(parsed.exp) * 1000;
          if (!Number.isFinite(expMs) || expMs <= Date.now()) {
            const err = new Error('Google token has expired.');
            err.status = 401;
            return reject(err);
          }
          if (!parsed.sub || !parsed.email) {
            const err = new Error('Incomplete Google token payload.');
            err.status = 401;
            return reject(err);
          }
          resolve({
            sub: String(parsed.sub),
            email: String(parsed.email).toLowerCase(),
            name: String(parsed.name || parsed.given_name || '').trim(),
            picture: String(parsed.picture || ''),
          });
        });
      }
    );
    req.on('timeout', () => {
      req.destroy();
      const err = new Error('Google verification timed out.');
      err.status = 504;
      reject(err);
    });
    req.on('error', (e) => {
      const err = new Error((e && e.message) || 'Failed to verify Google token.');
      err.status = 502;
      reject(err);
    });
    req.end();
  });
}

function createMobileAuth(deps) {
  const {
    googleClientId,
    tokenSecret,
    verifyGoogleIdToken = defaultVerifyGoogleIdToken,
    loadUsers,
    saveUsers,
    hanapinSaGoogle,
    isVpnUser,
  } = deps;

  if (!tokenSecret || String(tokenSecret).length < 16) {
    throw new Error('mobile-auth requires a tokenSecret of at least 16 characters.');
  }
  const secretStr = String(tokenSecret);

  function signPayload(payloadB64) {
    return toBase64Url(
      crypto.createHmac('sha256', secretStr).update(payloadB64).digest()
    );
  }

  function issueToken(user, ttlMs = TOKEN_TTL_MS) {
    const payload = {
      u: String(user.username || ''),
      tv: Number(user.tokenVersion || 0),
      exp: Date.now() + ttlMs,
    };
    const payloadB64 = toBase64Url(JSON.stringify(payload));
    return payloadB64 + '.' + signPayload(payloadB64);
  }

  function verifyToken(token) {
    if (typeof token !== 'string') return null;
    const parts = token.split('.');
    if (parts.length !== 2 || !parts[0] || !parts[1]) return null;
    const [payloadB64, sigB64] = parts;
    const expectedSig = signPayload(payloadB64);
    const a = Buffer.from(sigB64);
    const b = Buffer.from(expectedSig);
    if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return null;
    let payload;
    try {
      payload = JSON.parse(fromBase64Url(payloadB64).toString('utf8'));
    } catch (_e) {
      return null;
    }
    if (!payload || typeof payload.u !== 'string' || !payload.u) return null;
    if (!Number.isFinite(Number(payload.exp)) || Number(payload.exp) <= Date.now()) {
      return null;
    }
    return {
      u: payload.u,
      tv: Number(payload.tv || 0),
      exp: Number(payload.exp),
    };
  }

  function isAllowedOperator(user) {
    return !!(user && (isVpnUser(user) || user.role === 'super-admin'));
  }

  function requireMobileOperator(req, res, next) {
    const authHeader = String((req.headers && (req.headers.authorization || req.headers.Authorization)) || '');
    const m = /^Bearer\s+(.+)$/i.exec(authHeader.trim());
    if (!m) {
      return res.status(401).json({ success: false, error: 'Kailangan mag-sign in muna.' });
    }
    const parsed = verifyToken(m[1].trim());
    if (!parsed) {
      return res.status(401).json({ success: false, error: 'Nag-expire o hindi wasto ang session. Mag-sign in ulit.' });
    }
    const users = loadUsers();
    const user = users.find((x) => x && x.username === parsed.u);
    if (!user) {
      return res.status(401).json({ success: false, error: 'Hindi na mahanap ang account.' });
    }
    if (Number(user.tokenVersion || 0) !== parsed.tv) {
      return res.status(401).json({ success: false, error: 'Nag-expire na ang login token. Mag-sign in ulit.' });
    }
    if (user.status === 'disabled') {
      return res.status(403).json({ success: false, error: 'Naka-disable ang account na ito.' });
    }
    if (!isAllowedOperator(user)) {
      return res.status(403).json({
        success: false,
        error: 'Para lang sa remote.aranestech.com Owner account ang Voucher App.',
      });
    }
    req.mobileUser = user;
    const shouldRenew =
      req.path === '/api/voucher-app/me' ||
      (parsed.exp - Date.now()) < (TOKEN_TTL_MS - 24 * 60 * 60 * 1000);
    if (shouldRenew && typeof res.setHeader === 'function') {
      res.setHeader('X-Renewed-Token', issueToken(user));
    }
    next();
  }

  function registerMobileAuthRoutes(app) {
    app.post('/api/mobile/auth/google', async (req, res) => {
      const idToken = String((req.body && req.body.idToken) || '').trim();
      if (!idToken) {
        return res.status(400).json({ success: false, error: 'Walang Google ID token.' });
      }
      let g;
      try {
        g = await verifyGoogleIdToken(idToken, String(googleClientId || '').trim());
      } catch (e) {
        const status = Number(e && e.status) || 401;
        return res.status(status).json({
          success: false,
          error: (e && e.message) || 'Hindi napatunayan ang Google account.',
        });
      }

      const users = loadUsers();
      const user = hanapinSaGoogle(users, g);
      if (!user) {
        return res.status(403).json({
          success: false,
          error: 'Walang remote.aranestech.com Owner account na nakatali sa Google na iyan.',
        });
      }
      if (user.status === 'disabled') {
        return res.status(403).json({
          success: false,
          error: 'Naka-disable ang account na ito.',
        });
      }
      if (!isAllowedOperator(user)) {
        return res.status(403).json({
          success: false,
          error: 'Para lang sa remote.aranestech.com Owner account ang Voucher App.',
        });
      }
      if (!user.googleSub) {
        user.googleSub = g.sub;
        saveUsers(users);
      }

      const token = issueToken(user);
      return res.json({
        success: true,
        error: '',
        data: {
          token,
          user: {
            username: user.username,
            fullName: user.fullName || '',
            email: user.email || g.email,
            role: user.role,
          },
        },
      });
    });
  }

  return {
    registerMobileAuthRoutes,
    requireMobileOperator,
    issueToken,
    verifyToken,
    isAllowedOperator,
  };
}

module.exports = { createMobileAuth, defaultVerifyGoogleIdToken, TOKEN_TTL_MS };

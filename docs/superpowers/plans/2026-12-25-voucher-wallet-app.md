# AranesTech Wallet Top-Up Voucher App Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the AranesTech Wallet Top-Up Voucher Flutter app (`com.aranestech.voucher`, GitHub + Shorebird OTA, PT-210 / Fun Print BLE / Bond Paper PDF printing) and its modular `/opt/aranestech` backend add-on (`remote.aranestech.com` Owner + Credits gate, 0% voucher fee, operator-scoped Suki Wallet redemption keeping Voucher Sales out of GCash `incoming`, dashboard APK/Printer card, and Admin controls).

**Architecture:** Modular Express add-ons (`mobile-auth.js`, `voucher-wallet-routes.js`) are authored and unit-tested locally in `backend/` under Git tracking, then deployed to `/opt/aranestech/` and mounted via minimal hooks in `server.js` sharing the existing SQLite-backed `dbStore` and queued locking. The Flutter app uses a feature-first layout (`flutter_riverpod`, `dio`, `go_router`, `google_sign_in`) with a unified 3-driver `PrinterService` (ESC/POS Bluetooth Classic, BLE 384px 1-bit raster, A4/Letter PDF grid) shipped as a sideloaded Shorebird Android APK hosted at `https://remote.aranestech.com/downloads/aranestech-voucher-latest.apk`.

**Tech Stack:** Node.js (Express 4, `db.js` SQLite `dbStore`, `node:test`), Flutter 3.50.3 / Dart 3.14.3, `flutter_riverpod`, `dio`, `go_router`, `google_sign_in`, `flutter_secure_storage`, `shared_preferences`, `qr_flutter`, `share_plus`, `url_launcher`, `intl`, `shorebird_code_push`, `print_bluetooth_thermal`, `esc_pos_utils_plus`, `flutter_blue_plus`, `image`, `pdf`, `printing`, `permission_handler`, Shorebird CLI, Git/GitHub.

**Spec:** `docs/superpowers/specs/2026-12-25-voucher-wallet-app-design.md`

## Global Constraints

- Android `applicationId`: `com.aranestech.voucher` (Android-first, direct sideloaded APK distribution).
- Flutter API base URL: `https://remote.aranestech.com`.
- APK direct download URL: `https://remote.aranestech.com/downloads/aranestech-voucher-latest.apk` (stored at `/opt/aranestech/public/downloads/`, excluded from `.bak-*` backups).
- Printer shop URL: `https://shop.aranestech.com`.
- Voucher fee: `0%` (no processing fee, no ₱50 cap, no fee billing system).
- Allowed operator accounts: `isVpnUser(u)` (`remote.aranestech.com` Owners) and `u.role === 'super-admin'` (bypassing operator gates); `staff` and `suki` accounts are rejected.
- Denominations: integer pesos `minPiso = 5` to `maxPiso = 1000`, quick chips `₱10, ₱20, ₱50, ₱100`.
- Batch size: `1..100` (`maxBatchSize = 100`), anti-spam daily limit `maxDailyVouchers = 500`.
- Code format: `AT-XXXX-XXXX` (8 CSPRNG uppercase characters from `23456789ABCDEFGHJKMNPQRSTUVWXYZ`), default expiry `30 days`.
- QR payload: `https://aranestech.com/suki-dashboard.html?voucher=AT-XXXX-XXXX`.
- Bearer token TTL: `30 days`, HMAC-SHA256 signed with `tokenVersion` check.
- Voucher spending rule: Operator-scoped `suki-op-wallets` usable ONLY on routers owned by `voucher.ownerUsername` (`gcMayAriNgRouter`), single-source spend (prefer matching operator voucher balance unless `source: 'pitaka'`), `vendoName: 'Voucher'` + `paymentSource: 'voucher'`, NEVER calls `gcItalaAngBenta` (`₱0` to `incoming`).
- Operator expiry/freeze rule: blocks ONLY *new* voucher creation; existing active vouchers remain redeemable and redeemed balances remain spendable.
- Droplet `/opt/aranestech` is NOT a Git repo: create timestamped `.bak-YYYYMMDD-HHMMSS` backups before every edit; restart via `systemctl restart aranestech-dashboard.service`.
- Shorebird constraint: bundle all native plugins + Android Bluetooth permissions (`BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`, `BLUETOOTH` maxSdkVersion=30, `BLUETOOTH_ADMIN` maxSdkVersion=30, `ACCESS_FINE_LOCATION` maxSdkVersion=30) in the initial `shorebird release android --artifact apk` build.

## Review Focus

1. Concurrent double-redemption or simultaneous redeem-and-void on one `AT-XXXX-XXXX` code → exactly one succeeds, loser receives `409`, balance is credited at most once, and a redeemed voucher is never voided (pinned in Task 2).
2. Cross-operator / `incoming` double-payout leak → Operator A's voucher balance cannot pay on Operator B's router, and spending on Operator A's router calls `gcItalaAngBenta` 0 times while logging `vendoName: 'Voucher'` + `paymentSource: 'voucher'` (pinned in Task 2 & Task 3).
3. Revoked/frozen/expired operator enforcement vs. Suki safety → disabled/frozen/out-of-credits operator is blocked immediately on the next API call even with a valid Bearer token (`tokenVersion` mismatch returns `401`), while Suki redemption & spending of previously issued vouchers continue succeeding (pinned in Task 1 & Task 2).
4. Messy code input, invalid batch bounds, and partial-batch voiding → `" at-ab23-cd45 "` normalizes cleanly on redeem, `quantity` outside `1..100` or fractional `amountPiso` returns `400`, and voiding a 10-voucher batch with 2 already redeemed voids only 8 and returns `{ voidedCount: 8, skippedRedeemedCount: 2 }` (pinned in Task 2).
5. Fun Print 384px bitmap row alignment & 100-card A4 bond paper pagination → long shop names / `₱1,000` cards stay strictly 384px wide (`48 bytes/row`, zero skew), and a 100-voucher batch renders exactly 5 A4 pages (`24+24+24+24+4`) with valid PDF bytes (pinned in Task 9).

## File Structure

- `backend/aranestech/mobile-auth.js` — Native Google ID token verification, 30-day HMAC-SHA256 Bearer token issuing, `requireMobileOperator` middleware.
- `backend/aranestech/voucher-wallet-routes.js` — Voucher minting (single/batch), voiding (single/batch), atomic Suki redemption, operator-scoped wallet balances/debit/refund, Sales metrics (`issuedPiso`, `redeemedPiso`, `spentPiso`), Admin config/access routes.
- `backend/tests/mobile-auth.test.js` — Unit tests for Google token verification and `requireMobileOperator`.
- `backend/tests/voucher-wallet-routes.test.js` — Unit/concurrency tests for minting, caps, voids, redemptions, cross-operator isolation, and sales summaries.
- `backend/tests/server-hooks.test.js` — Integration test confirming `wallet/bili` and `credit/bayad` voucher-source hooks skip `gcItalaAngBenta` and tag `vendoName: 'Voucher'` + `paymentSource: 'voucher'`.
- Droplet deployment targets: `/opt/aranestech/mobile-auth.js`, `/opt/aranestech/voucher-wallet-routes.js`, `/opt/aranestech/server.js`, `/opt/aranestech/pages/{suki-dashboard,vpn-dashboard,admin}.html`, `/opt/aranestech/public/voucher-app.html`, `/opt/aranestech/public/downloads/`.
- Flutter app root (`c:\Users\Admin\Downloads\Mikrotik Voucher APP\`):
  - `lib/main.dart`, `lib/core/{config,network,storage,theme,router}/`
  - `lib/features/auth/{domain,data,presentation}/`
  - `lib/features/voucher/{domain,data,presentation}/`
  - `lib/features/history/presentation/`
  - `lib/features/printing/{printer_models,bond_pdf_generator,escpos_pt210_driver,funprint_ble_driver,printer_service,printer_settings_screen}.dart`
  - `test/` mirroring `core/`, `auth/`, `voucher/`, `history/`, and `printing/`.

---

### Task 1: Mobile Google Auth Module (`backend/aranestech/mobile-auth.js`)

**Files:**
- Create: `backend/aranestech/mobile-auth.js`
- Test: `backend/tests/mobile-auth.test.js`

**Interfaces:**
- Consumes: injected `{ googleClientId, tokenSecret, verifyGoogleIdToken?, loadUsers, saveUsers, hanapinSaGoogle, isVpnUser }`.
- Produces: `createMobileAuth(deps)` returning:
  - `registerMobileAuthRoutes(app)` — mounts `POST /api/mobile/auth/google`
  - `requireMobileOperator(req, res, next)` — sets `req.mobileUser` (`users` record) on valid Bearer token
  - `issueToken(user) -> string` — HMAC-SHA256 base64url token carrying `{ u, tv, exp }` (`exp = now + 30d`)
  - `verifyToken(token) -> { u, tv, exp } | null`

- [ ] **Step 1: Write the failing test in `backend/tests/mobile-auth.test.js`**

Use `node:test` and `node:assert/strict`. Cover:
- `test('POST /api/mobile/auth/google binds googleSub on first sign-in for VPN Owner and issues 30-day token')` — asserts HTTP `200`, `token` present, `user.googleSub === 'sub-123'`, `saveUsers` called once, decoded `exp - now` ≈ 30 days.
- `test('rejects suki, staff, unknown, and disabled accounts with 403')` — asserts HTTP `403` and `success: false` for each role/status.
- `test('rejects wrong aud or unverified email with 401')` — asserts HTTP `401`.
- `test('allow super-admin sign-in even when isVpnUser returns false')` — asserts HTTP `200`.
- `test('requireMobileOperator accepts valid token, rejects tampered/expired/tokenVersion-mismatch with 401, and rejects newly disabled user with 403')` — pins Review Focus #3.

- [ ] **Step 2: Run test to verify it fails**

Run: `node --test backend/tests/mobile-auth.test.js`
Expected: FAIL with `Cannot find module '../aranestech/mobile-auth.js'`.

- [ ] **Step 3: Implement `createMobileAuth(deps)` in `backend/aranestech/mobile-auth.js`**

- Default `verifyGoogleIdToken(idToken, expectedAud)` calls `https://oauth2.googleapis.com/tokeninfo?id_token=...` over TLS, checks `aud === expectedAud`, `email_verified === 'true' || email_verified === true`, valid `iss` (`accounts.google.com` or `https://accounts.google.com`), and `Number(exp) * 1000 > Date.now()`, returning `{ sub, email, name, picture }`.
- `issueToken(user)` signs base64url JSON `{ u: user.username, tv: Number(user.tokenVersion || 0), exp }` with HMAC-SHA256 using `tokenSecret`.
- `verifyToken(token)` verifies signature using `crypto.timingSafeEqual`, checks `exp > Date.now()`.
- `requireMobileOperator` reads `Authorization: Bearer <token>`, verifies token, loads fresh user record, returns `401` on missing/invalid/expired/tokenVersion-mismatch, returns `403` if `status === 'disabled'` or `!(isVpnUser(u) || u.role === 'super-admin')`.
- `POST /api/mobile/auth/google` accepts `{ idToken }`, resolves via `hanapinSaGoogle(users, g)`, enforces role & active status, binds `u.googleSub = g.sub` if missing, returns `{ success: true, data: { token, user: { username, fullName, email, role } } }`.

- [ ] **Step 4: Run test to verify it passes**

Run: `node --test backend/tests/mobile-auth.test.js`
Expected: PASS (5/5 tests).

- [ ] **Step 5: Note commit point**

*(Git repo is initialized in Task 5; files stay staged in workspace until then.)*

---

### Task 2: Voucher Engine, Operator-Scoped Suki Wallet & Routes (`backend/aranestech/voucher-wallet-routes.js`)

**Files:**
- Create: `backend/aranestech/voucher-wallet-routes.js`
- Test: `backend/tests/voucher-wallet-routes.test.js`

**Interfaces:**
- Consumes: `requireMobileOperator` (from Task 1) + `{ dbStore, loadUsers, saveUsers, isVpnUser, vpnBuod, vpnAktibo, vpnRoutersOf, gcMayAriNgRouter, requireSuki, requireSuperAdmin }`.
- Produces: `registerVoucherWalletRoutes(app, deps)` returning:
  - `getOperatorBalance(sukiUsername, ownerUsername) -> number` (sentimo)
  - `debitOperatorBalance(sukiUsername, ownerUsername, txn) -> Promise<{ ok, sentimo, ulit?, error? }>`
  - `refundOperatorBalance(sukiUsername, ownerUsername, txn) -> Promise<{ ok, sentimo, ulit?, error? }>`
  - `getOperatorSalesSummary(ownerUsername) -> { issuedPiso, issuedCount, redeemedPiso, redeemedCount, spentPiso, spentCount, todayIssuedPiso, todayIssuedCount }`
  - Routes:
    - Public: `GET /api/voucher-app/public-info`
    - Operator (`requireMobileOperator`): `GET /api/voucher-app/me`, `POST /api/voucher-app/vouchers`, `GET /api/voucher-app/vouchers`, `GET /api/voucher-app/batches`, `POST /api/voucher-app/vouchers/:id/void`, `POST /api/voucher-app/batches/:batchId/void`
    - Suki (`requireSuki`): `POST /api/suki/voucher/redeem`, `GET /api/suki/voucher/balances`
    - Super-Admin (`requireSuperAdmin`): `GET /api/admin/voucher-system/config`, `POST /api/admin/voucher-system/config`, `GET /api/admin/voucher-system/operators`, `POST /api/admin/voucher-system/operators/:username/access`

- [ ] **Step 1: Write the failing tests in `backend/tests/voucher-wallet-routes.test.js`**

Build a minimal in-memory `dbStore` mock (`loadJSON`, `saveJSON`, `refreshKey`) and test harness covering:
- `test('single and batch minting generates AT-XXXX-XXXX codes with unambiguous alphabet and 0% fee')` — checks regex `/^AT-[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{4}-[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{4}$/`, `batchId`, `quantity: 10`, `expiresAt ≈ now + 30d`.
- `test('rejects invalid amountPiso, fractional amount, out-of-range quantity, and daily cap > 500')` — asserts HTTP `400` / `429` (pins Review Focus #4).
- `test('enforces enabled, frozen, provisioned-router (status !== pending), and vpnAktibo gates; super-admin bypasses all')` — asserts exact `eligibility` flags in `/me` (`credits.topupUrl === 'https://remote.aranestech.com/vpn-dashboard.html'`) and HTTP `403` on mint when blocked (pins Review Focus #3).
- `test('normalizes messy voucher code input and rejects expired codes')` — `" at-ab23-cd45 "` redeems cleanly; expired returns `400` (pins Review Focus #4).
- `test('concurrent double-redeem allows exactly one winner and credits balance once')` — `Promise.all` two redeem calls on same code → one `200`, one `409`, balance equals `1 * amountPiso * 100` (pins Review Focus #1).
- `test('simultaneous redeem and void allows exactly one winner and never voids redeemed voucher')` — asserts invariant: either `(status === 'redeemed' && balance === amount)` or `(status === 'voided' && balance === 0)` (pins Review Focus #1).
- `test('partial batch void on 10-voucher batch with 2 redeemed voids only 8')` — asserts `{ voidedCount: 8, skippedRedeemedCount: 2 }` (pins Review Focus #4).
- `test('frozen or expired operator still allows Suki redeem and debit of existing vouchers/balances')` — pins Review Focus #3.
- `test('operator voucher balance is strictly isolated across operators')` — Operator A balance cannot debit for Operator B; returns `{ ok: false }` (pins Review Focus #2).
- `test('sales summary reports issuedPiso, redeemedPiso, and spentPiso separately')` — mint 100, redeem 100, debit 40 → `{ issuedPiso: 100, redeemedPiso: 100, spentPiso: 40 }`.

- [ ] **Step 2: Run test to verify it fails**

Run: `node --test backend/tests/voucher-wallet-routes.test.js`
Expected: FAIL with `Cannot find module '../aranestech/voucher-wallet-routes.js'`.

- [ ] **Step 3: Implement `backend/aranestech/voucher-wallet-routes.js`**

- Storage keys via `dbStore`:
  - `voucher-system-config`: defaults `{ minPiso: 5, maxPiso: 1000, maxBatchSize: 100, maxDailyVouchers: 500, expiryDays: 30, apkDownloadUrl: 'https://remote.aranestech.com/downloads/aranestech-voucher-latest.apk', apkVersion: '1.0.0', printerShopUrl: 'https://shop.aranestech.com' }`.
  - `voucher-batches`: map/list keyed by `batchId`.
  - `vouchers`: map keyed by normalized `code` (each row: `{ id, code, batchId, ownerUsername, amountPiso, note, status, createdAt, expiresAt, redeemedBy, redeemedAt, voidedAt }`).
  - `suki-op-wallets`: `{ [sukiUsername]: { [ownerUsername]: { sentimo, binago } } }`.
  - `suki-op-wallet-txns`: `{ [sukiUsername]: [...] }` (with idempotency `id` check matching `sukiItalaTxnImpl`).
- Serialize all mutating voucher operations behind a single promise queue (`withVoucherLock`) and per-`(suki, owner)` wallet queue (`withOpWalletLock`) so concurrent mint/redeem/void/debit/refund are atomic.
- Default `admin/voucher-system/operators` filters to `isVpnUser(u)` (excludes `super-admin` unless `?includeAdmins=1`).

- [ ] **Step 4: Run tests to verify they pass**

Run: `node --test backend/tests/voucher-wallet-routes.test.js`
Expected: PASS (10/10 tests).

---

### Task 3: Deploy Backend Modules & Wire Minimal Hooks into `/opt/aranestech/server.js`

**Files:**
- Deploy: `backend/aranestech/mobile-auth.js` → `/opt/aranestech/mobile-auth.js`
- Deploy: `backend/aranestech/voucher-wallet-routes.js` → `/opt/aranestech/voucher-wallet-routes.js`
- Modify: `/opt/aranestech/server.js` (requires ~11–15, `OPEN_PATHS` ~1060–1112, auth bypass ~1364, `/api/suki/wallet/bili` ~18406–18508, `sukiBayaranAngUtang` ~18732–18762, `/api/suki/credit/bayad` ~18764–18830, mounts ~23842)
- Test: `backend/tests/server-hooks.test.js`

**Interfaces:**
- Consumes: `createMobileAuth` (Task 1), `registerVoucherWalletRoutes` (Task 2), existing `server.js` helpers (`dbStore`, `loadUsers`, `saveUsers`, `hanapinSaGoogle`, `isVpnUser`, `vpnBuod`, `vpnAktibo`, `vpnRoutersOf`, `gcMayAriNgRouter`, `pmApplyHotspot`, `hsGrantNaipatongBa`, `appendSalesEvent`, `requireSuki`, `requireSuperAdmin`).
- Produces: live endpoints on `https://remote.aranestech.com` + `sukiBayaranAngUtang(username, loanId, pinagkunan, opts)` accepting `{ skipGcashLedger: boolean }`.

- [ ] **Step 1: Write `backend/tests/server-hooks.test.js` covering the `bili` / `bayad` spending selection helper**

Verify (using an extracted helper or contract test):
- Single-source preference chooses matching `suki-op-wallets[me][owner]` when balance `>= cost` and `source !== 'pitaka'`.
- When funded by Operator Voucher Balance: calls `debitOperatorBalance`, sets `vendoName: 'Voucher'` and `paymentSource: 'voucher'` on `appendSalesEvent`, calls `gcItalaAngBenta` **0 times**, and calls `refundOperatorBalance` only when `hsGrantNaipatongBa` confirms not granted (pins Review Focus #2).
- When `source === 'pitaka'` or router belongs to a different operator: uses Universal Pitaka and calls `gcItalaAngBenta` normally.

- [ ] **Step 2: Run local backend test suite**

Run: `node --test backend/tests/*.test.js`
Expected: PASS (all backend unit + hook tests green).

- [ ] **Step 3: Back up `/opt/aranestech/server.js`, create `/opt/aranestech/public/downloads/`, and upload both modules**

Via SSH (`id_ed25519_droplet` → `root@178.128.115.190`):
1. `TS=$(date +%Y%m%d-%H%M%S); cp /opt/aranestech/server.js /opt/aranestech/server.js.bak-$TS`
2. `mkdir -p /opt/aranestech/public/downloads`
3. `scp` `mobile-auth.js` and `voucher-wallet-routes.js` to `/opt/aranestech/`.

- [ ] **Step 4: Apply minimal hooks in `/opt/aranestech/server.js`**

- Require `createMobileAuth` and `registerVoucherWalletRoutes`.
- Add `'/api/mobile/auth/google'`, `'/api/voucher-app/public-info'`, and `'/voucher-app.html'` to `OPEN_PATHS`.
- Allow `req.path.startsWith('/api/voucher-app/')` and `req.path.startsWith('/downloads/')` past the cookie-session check at line ~1364 (`/api/voucher-app/*` is enforced by `requireMobileOperator`, except `public-info`).
- Derive `mobileTokenSecret` from `process.env.MOBILE_TOKEN_SECRET || crypto.createHmac('sha256', process.env.SESSION_SECRET || 'fallback').update('mobile-bearer-v1').digest('hex')` (never hardcode a real secret).
- Update `sukiBayaranAngUtang(username, loanId, pinagkunan, opts = {})`: skip `gcItalaAngBenta` when `opts.skipGcashLedger === true`, accept `'voucher'` for `pinagkunan`, and call `appendSalesEvent(loan.routerKey, { amount: loan.piso, mac: normMac(loan.mac), ip: '', vendoName: 'Voucher', paymentSource: 'voucher', timestamp })` when `pinagkunan === 'voucher'`.
- Update `/api/suki/wallet/bili` and `/api/suki/credit/bayad`: resolve `owner = gcMayAriNgRouter(routerKey)`, prefer `voucherHooks.debitOperatorBalance` unless `req.body.source === 'pitaka'`, pass `vendoName: 'Voucher'` / `paymentSource: 'voucher'` and skip `gcItalaAngBenta` on voucher funding.
- Mount `mobileAuth.registerMobileAuthRoutes(app)` and `voucherHooks = registerVoucherWalletRoutes(app, { ... })` right after `registerShopWalletRoutes(...)`.
- In `GET /api/vpn/me` (~line 12527), include `voucherSales: voucherHooks.getOperatorSalesSummary(currentUser(req).username)` so `vpn-dashboard.html` renders the 3 Voucher Sales metrics in a single request.

- [ ] **Step 5: Syntax-check, restart systemd service, and verify live endpoint**

Run:
1. `node --check /opt/aranestech/server.js && node --check /opt/aranestech/mobile-auth.js && node --check /opt/aranestech/voucher-wallet-routes.js`
2. `systemctl restart aranestech-dashboard.service && sleep 2 && systemctl is-active aranestech-dashboard.service`
3. `curl -sf https://remote.aranestech.com/api/voucher-app/public-info`
Expected: `active`, HTTP `200`, JSON containing `apkDownloadUrl`, `apkVersion`, and `printerShopUrl`.

---

### Task 4: Web UI Touchpoints (`suki-dashboard.html`, `vpn-dashboard.html`, `admin.html`, `voucher-app.html`)

**Files:**
- Modify: `/opt/aranestech/pages/suki-dashboard.html` (backup `.bak-YYYYMMDD-HHMMSS` first)
- Modify: `/opt/aranestech/pages/vpn-dashboard.html` (backup `.bak-YYYYMMDD-HHMMSS` first)
- Modify: `/opt/aranestech/pages/admin.html` (backup `.bak-YYYYMMDD-HHMMSS` first)
- Create: `/opt/aranestech/public/voucher-app.html` (lightweight promo page, no duplicate login/dashboard)

**Interfaces:**
- Consumes: Task 2/3 live endpoints (`/api/suki/voucher/redeem`, `/api/suki/voucher/balances`, `/api/voucher-app/public-info`, `/api/admin/voucher-system/*`, `/api/vpn/me` extended with optional `voucherSales` summary).

- [ ] **Step 1: Back up the 3 target HTML files on Droplet**

Run: `TS=$(date +%Y%m%d-%H%M%S); for f in suki-dashboard.html vpn-dashboard.html admin.html; do cp /opt/aranestech/pages/$f /opt/aranestech/pages/$f.bak-$TS; done`

- [ ] **Step 2: Add Redeem Voucher card & Operator Voucher Balances to `pages/suki-dashboard.html`**

- Inside `#panel-pitaka`: compact **Redeem Voucher** input (`AT-XXXX-XXXX`, auto-prefilled from `new URLSearchParams(location.search).get('voucher')`) + Redeem button calling `POST /api/suki/voucher/redeem`.
- Render any non-zero rows from `GET /api/suki/voucher/balances` labeled `"Magagamit sa WiFi ni <ownerLabel>"`, visually separate from Universal Pitaka balance.

- [ ] **Step 3: Add Voucher App card to `pages/vpn-dashboard.html`**

- Display the 3 Voucher Sales metrics (`Issued`, `Redeemed`, `Spent` — clearly distinct from GCash `incoming`).
- **"Download APK"** button pointing to `apkDownloadUrl` from `/api/voucher-app/public-info`.
- **"Bumili ng Thermal Printer (PT-210 / Fun Print)"** button linking to `https://shop.aranestech.com` (`target="_blank" rel="noopener"`).

- [ ] **Step 4: Add Voucher System admin panel to `pages/admin.html`**

- Global config form (`minPiso`, `maxPiso`, `maxBatchSize`, `maxDailyVouchers`, `expiryDays`, `apkDownloadUrl`, `apkVersion`, `printerShopUrl`) wired to `GET/POST /api/admin/voucher-system/config`.
- Table of `remote.aranestech.com` Owner operators from `GET /api/admin/voucher-system/operators` with Enable/Disable and Freeze/Unfreeze toggles calling `POST /api/admin/voucher-system/operators/:username/access` plus `Issued / Redeemed / Spent` columns.

- [ ] **Step 5: Create lightweight promo page `/opt/aranestech/public/voucher-app.html`**

- Mobile-friendly single page showcasing Voucher App + 3 printing modes (Goojprt PT-210, Fun Print BLE, Bond Paper A4/Letter PDF), fetching `/api/voucher-app/public-info`, linking to `remote.aranestech.com` login and `shop.aranestech.com`.

- [ ] **Step 6: Verify live HTTP responses & HTML script syntax**

Run: `curl -sI https://remote.aranestech.com/voucher-app.html | head -n 5` and verify each modified HTML's inline `<script>` block parses with `new Function(...)` via Node without syntax errors.

---

### Task 5: Flutter App Scaffold (`com.aranestech.voucher`), Git Repo & Core Layer

**Files:**
- Create: Flutter Android project files in `c:\Users\Admin\Downloads\Mikrotik Voucher APP\` (preserving `docs/` and `backend/`)
- Modify: `pubspec.yaml`, `android/app/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml`, `.gitignore`
- Create: `lib/main.dart`, `lib/core/config/app_config.dart`, `lib/core/storage/token_storage.dart`, `lib/core/storage/printer_prefs.dart`, `lib/core/network/api_client.dart`, `lib/core/theme/app_theme.dart`, `lib/core/router/app_router.dart`
- Test: `test/core/api_client_test.dart`

**Interfaces:**
- Produces: `AppConfig` (`apiBaseUrl = 'https://remote.aranestech.com'`, `googleServerClientId` via `--dart-define=GOOGLE_SERVER_CLIENT_ID=...` with safe empty check), `TokenStorage`, `PrinterPrefs`, `ApiClient` (with Bearer interceptor + `onUnauthorized` callback), `AppTheme`, `appRouterProvider`.

- [ ] **Step 1: Scaffold Flutter Android project & initialize Git**

Run:
1. `flutter create --org com.aranestech --project-name aranestech_voucher --platforms android .`
2. Ensure `.gitignore` ignores `android/key.properties`, `*.jks`, `*.keystore`, `.env`, `build/`.
3. `git init -b main`

- [ ] **Step 2: Add dependencies & configure AndroidManifest + `applicationId`**

Add packages to `pubspec.yaml`: `flutter_riverpod`, `dio`, `go_router`, `google_sign_in`, `flutter_secure_storage`, `shared_preferences`, `qr_flutter`, `share_plus`, `url_launcher`, `intl`, `shorebird_code_push`, `print_bluetooth_thermal`, `esc_pos_utils_plus`, `flutter_blue_plus`, `image`, `pdf`, `printing`, `permission_handler`.
Set `applicationId = "com.aranestech.voucher"` and `minSdk = 23` in `android/app/build.gradle.kts`.
Add permissions in `AndroidManifest.xml`: `INTERNET`, `BLUETOOTH` (`maxSdkVersion="30"`), `BLUETOOTH_ADMIN` (`maxSdkVersion="30"`), `ACCESS_FINE_LOCATION` (`maxSdkVersion="30"`), `BLUETOOTH_SCAN` (`usesPermissionFlags="neverForLocation"`), `BLUETOOTH_CONNECT`, plus a `<queries>` intent for `android.intent.action.VIEW` with `android:scheme="https"` so `url_launcher` can open `remote.aranestech.com` on Android 11+.
Run `flutter pub get`.

- [ ] **Step 3: Write failing test `test/core/api_client_test.dart`**

Assert `ApiClient` attaches `Authorization: Bearer <token>` when `TokenStorage.read()` returns a token, omits it when null, and invokes `onUnauthorized` + clears token on HTTP `401`.

- [ ] **Step 4: Run test to verify it fails**

Run: `flutter test test/core/api_client_test.dart`
Expected: FAIL (`lib/core/network/api_client.dart` missing).

- [ ] **Step 5: Implement `lib/core/` files and minimal `lib/main.dart`**

Implement `AppConfig`, `TokenStorage` (`flutter_secure_storage`), `PrinterPrefs` (`shared_preferences` storing shop header, default mode, PT-210 MAC, Fun Print BLE ID + variant), `ApiClient` (`dio`), `AppTheme` (Material 3), and `appRouterProvider` (`go_router` routes: `/login`, `/gate`, `/`, `/history`, `/settings/printer`).

- [ ] **Step 6: Verify & commit**

Run: `flutter analyze; flutter test test/core/api_client_test.dart`
Expected: 0 analyzer errors, test PASS.
Commit: `git add . && git commit -m "chore: scaffold flutter app and core layer"`

---

### Task 6: Google Sign-In Auth, Eligibility Gate & Credits Top-Up Notification (`lib/features/auth/`)

**Files:**
- Create: `lib/features/auth/domain/operator_session.dart`
- Create: `lib/features/auth/data/auth_repository.dart`
- Create: `lib/features/auth/presentation/auth_controller.dart`
- Create: `lib/features/auth/presentation/login_screen.dart`
- Create: `lib/features/auth/presentation/gate_screen.dart`
- Test: `test/features/auth/auth_controller_test.dart`, `test/features/auth/gate_screen_test.dart`

**Interfaces:**
- Consumes: `ApiClient`, `TokenStorage`, `AppConfig`.
- Produces: `EligibilityStatus` enum (`ready`, `pendingApproval`, `noRouter`, `frozen`, `creditsExpired`), `OperatorSession`, `CreditsSummary`, `authControllerProvider`.

- [ ] **Step 1: Write failing tests for auth controller & gate screen**

- Controller test: maps `/api/voucher-app/me` JSON into all 5 `EligibilityStatus` values (`frozen` checked before `pendingApproval`, then `noRouter`, then `creditsExpired`, then `ready`), handles sign-out clearing token.
- Widget test: `GateScreen` renders exact message + **Top Up Credits** button launching `credits.topupUrl` when `creditsExpired`, **Refresh Status**, and **Sign Out**.

- [ ] **Step 2: Run tests to verify failure**

Run: `flutter test test/features/auth/`
Expected: FAIL (missing files).

- [ ] **Step 3: Implement `lib/features/auth/` & wire redirect guard in `app_router.dart`**

`AuthRepository` wraps `GoogleSignIn(serverClientId: AppConfig.googleServerClientId)` → `POST /api/mobile/auth/google` → persists token → fetches `GET /api/voucher-app/me`.

- [ ] **Step 4: Run tests & commit**

Run: `flutter analyze; flutter test test/features/auth/`
Expected: PASS.
Commit: `git add lib/features/auth lib/core/router test/features/auth && git commit -m "feat: add google sign-in, eligibility gate, and credits alert"`

---

### Task 7: Single & Batch Voucher Creation + Receipt Bottom Sheet (`lib/features/voucher/`)

**Files:**
- Create: `lib/features/voucher/domain/voucher_models.dart`
- Create: `lib/features/voucher/data/voucher_repository.dart`
- Create: `lib/features/voucher/presentation/voucher_controller.dart`
- Create: `lib/features/voucher/presentation/home_create_screen.dart`
- Create: `lib/features/voucher/presentation/voucher_receipt_sheet.dart`
- Test: `test/features/voucher/voucher_models_test.dart`, `test/features/voucher/home_create_screen_test.dart`

**Interfaces:**
- Consumes: `ApiClient`, `authControllerProvider`, `printerServiceProvider` (from Task 9; use stub override in Task 7 widget tests until Task 9 lands).
- Produces: `VoucherItem` (including `String get qrPayload => 'https://aranestech.com/suki-dashboard.html?voucher=$code'`), `VoucherBatch`, `VoucherSalesSummary`, `voucherRepositoryProvider`, `VoucherReceiptSheet`.

- [ ] **Step 1: Write failing tests**

- `voucher_models_test.dart`: asserts `qrPayload` exact URL format, JSON parsing for single & batch responses, and status enum mapping.
- `home_create_screen_test.dart`: asserts quick chips (`₱10`, `₱20`, `₱50`, `₱100`), validation rejects `< 5`, `> 1000`, quantity `< 1` or `> 100`, displays soft Top-Up reminder banner when `credits.arawNatitira <= 3` and hides it when `>= 4`, and displays `Issued / Redeemed / Spent` metrics cleanly.

- [ ] **Step 2: Run tests to verify failure**

Run: `flutter test test/features/voucher/`
Expected: FAIL.

- [ ] **Step 3: Implement `lib/features/voucher/`**

`HomeCreateScreen`: connected router badge, optional low-credits reminder banner with 1-tap `url_launcher` to `credits.topupUrl`, today's Voucher Sales summary bar, Single vs Batch (`1..100`) toggle, quick denomination chips + custom integer input, optional note, Generate button → opens `VoucherReceiptSheet` (large Code, `qr_flutter` QR, Copy, Share via `share_plus`, and Print button opening PT-210 / Fun Print / Bond Paper PDF chooser).

- [ ] **Step 4: Run tests & commit**

Run: `flutter analyze; flutter test test/features/voucher/`
Expected: PASS.
Commit: `git add lib/features/voucher test/features/voucher && git commit -m "feat: add single and batch voucher creation with receipt sheet"`

---

### Task 8: Voucher & Batch History, Sales Totals, Reprint & Void (`lib/features/history/`)

**Files:**
- Create: `lib/features/history/presentation/history_controller.dart`
- Create: `lib/features/history/presentation/history_screen.dart`
- Test: `test/features/history/history_screen_test.dart`

**Interfaces:**
- Consumes: `voucherRepositoryProvider`, `VoucherReceiptSheet`, `printerServiceProvider`.
- Produces: `HistoryScreen` wired to `/history` route.

- [ ] **Step 1: Write failing test `test/features/history/history_screen_test.dart`**

Cover: status filter chips (`All`, `Active`, `Redeemed`, `Voided`, `Expired`), switching between `Batches` and `Vouchers` tabs, confirming single void calls `voidVoucher(id)`, and confirming batch void displays `"Na-void: 8 • Redeemed (hindi na-void): 2"` from `{ voidedCount: 8, skippedRedeemedCount: 2 }`.

- [ ] **Step 2: Run test to verify failure**

Run: `flutter test test/features/history/`
Expected: FAIL.

- [ ] **Step 3: Implement `lib/features/history/` and wire bottom/top navigation between Create (`/`), History (`/history`), and Printer Settings (`/settings/printer`)**

- [ ] **Step 4: Run tests & commit**

Run: `flutter analyze; flutter test test/features/history/`
Expected: PASS.
Commit: `git add lib/features/history lib/core/router test/features/history && git commit -m "feat: add voucher and batch history with reprint and void"`

---

### Task 9: 3-Mode Printing Subsystem (`lib/features/printing/`)

**Files:**
- Create: `lib/features/printing/printer_models.dart`
- Create: `lib/features/printing/bond_pdf_generator.dart`
- Create: `lib/features/printing/escpos_pt210_driver.dart`
- Create: `lib/features/printing/funprint_ble_driver.dart`
- Create: `lib/features/printing/printer_service.dart`
- Create: `lib/features/printing/printer_settings_screen.dart`
- Test: `test/printing/bond_pdf_generator_test.dart`
- Test: `test/printing/funprint_ble_driver_test.dart`
- Test: `test/printing/escpos_pt210_driver_test.dart`

**Interfaces:**
- Consumes: `VoucherItem`, `PrinterPrefs`.
- Produces: `PrinterMode` (`pt210EscPos`, `funPrintBle`, `bondPaperPdf`), `FunPrintProtocolVariant` (`gb01Mx06`, `mxw01`), `BondPdfGenerator.buildBatchPdf`, `EscPosPt210Driver.buildReceiptBytes`, `FunPrintBleDriver.renderVoucherBitmap384` + `encodePackets`, `PrinterService`, `printerServiceProvider`, `PrinterSettingsScreen`.

- [ ] **Step 1: Write failing tests (pinning Review Focus #5)**

- `bond_pdf_generator_test.dart`:
  - `1` voucher produces non-empty PDF bytes starting with `%PDF` and containing `1` page.
  - `100` vouchers produces valid PDF bytes containing exactly `5` A4 pages (`24+24+24+24+4` card grid).
- `funprint_ble_driver_test.dart`:
  - Very long shop name + `₱1,000` voucher renders strictly 384px wide (`monoBytes.length == height * 48`, zero row skew).
  - `encodePackets(..., FunPrintProtocolVariant.gb01Mx06)` emits frames beginning with `0x51 0x78` and matching CRC8 byte.
  - `encodePackets(..., FunPrintProtocolVariant.mxw01)` emits frames beginning with `0x22 0x21`.
- `escpos_pt210_driver_test.dart`:
  - `buildReceiptBytes` contains ESC/POS init (`0x1B 0x40`), voucher code ASCII bytes, QR payload bytes, and trailing paper feed bytes.

- [ ] **Step 2: Run tests to verify failure**

Run: `flutter test test/printing/`
Expected: FAIL.

- [ ] **Step 3: Implement the 3 drivers, `PrinterService`, and `PrinterSettingsScreen`**

- `BondPdfGenerator`: `Future<Uint8List> buildBatchPdf(List<VoucherItem> vouchers, { required String shopName, PdfPageFormat format = PdfPageFormat.a4 })` — 3×8 grid (24 cards/page) with dashed cut lines, shop name, `₱amount`, bold code, QR widget, expiry date. Print via `Printing.layoutPdf` or share via `Printing.sharePdf`.
- `EscPosPt210Driver`: `buildReceiptBytes(VoucherItem voucher, { required String shopName })` using `esc_pos_utils_plus` (`PaperSize.mm58`) + Bluetooth Classic SPP send via `print_bluetooth_thermal`.
- `FunPrintBleDriver`: pure Dart `image` canvas rendering a crisp 384px-wide 1-bit monochrome bitmap (Shop Name truncated safely to fit width, `₱amount`, QR matrix, `AT-XXXX-XXXX`, expiry), packet encoders for `gb01Mx06` (`0x51 0x78`, GATT `0xAE30` / write `0xAE01`) and `mxw01` (`0x22 0x21`), chunked BLE transmission via `flutter_blue_plus` honoring negotiated MTU.
- `PrinterSettingsScreen`: Bluetooth permission requests (`permission_handler`), paired PT-210 / BLE Fun Print device picker, Fun Print variant selector, Shop Name header field, 1-tap **Test Print**, and current Shorebird patch number via `ShorebirdUpdater`.

- [ ] **Step 4: Run tests & commit**

Run: `flutter analyze; flutter test`
Expected: 0 analyzer errors, full Flutter test suite PASS.
Commit: `git add lib/features/printing test/printing && git commit -m "feat: add PT-210 ESC/POS, Fun Print BLE, and A4 bond PDF printers"`

---

### Task 10: Release Keystore, GCP Android OAuth, Fun Print Hardware Spike, Shorebird Baseline APK & GitHub Push

**Files:**
- Modify: `android/app/build.gradle.kts` (release signingConfig reading gitignored `android/key.properties`)
- Create (local, gitignored): `android/key.properties`, `android/aranestech-voucher-release.jks`
- Create (via `shorebird init`): `shorebird.yaml` (bundled in `pubspec.yaml` assets)

- [ ] **Step 1: Generate local Android release keystore & extract SHA-1 fingerprints**

Generate `android/aranestech-voucher-release.jks` via `keytool`, create `android/key.properties` (verify both are gitignored), wire `signingConfigs.release` in `android/app/build.gradle.kts`.
Print debug & release SHA-1 fingerprints and read `GOOGLE_CLIENT_ID` name/value from `/opt/aranestech/.env` (never print `GOOGLE_CLIENT_SECRET` or keystore passwords).

- [ ] **Step 2: Complete 2-minute GCP Android OAuth Client ID setup with user**

Provide the user the exact package name (`com.aranestech.voucher`) and debug/release SHA-1s to register in their GCP project containing `GOOGLE_CLIENT_ID`. Confirm `GOOGLE_SERVER_CLIENT_ID` is passed via `--dart-define`.

- [ ] **Step 3: Install Shorebird CLI, login & initialize**

Install Shorebird CLI on Windows, run `shorebird login`, run `shorebird init`, confirm `shorebird.yaml` is registered under `flutter.assets` in `pubspec.yaml`.

- [ ] **Step 4: Physical-device Fun Print BLE test-print spike, PT-210 test-print & Google Sign-In E2E check**

Install a debug/profile build on a physical Android phone:
1. Verify Google Sign-In against `https://remote.aranestech.com` (and verify ineligible Gate + Credits alert states).
2. Test print a sample voucher on **Goojprt PT-210** (confirm crisp QR scan opens `suki-dashboard.html?voucher=AT-XXXX-XXXX`).
3. Test print a sample voucher on the user's **Fun Print** unit; adjust `FunPrintProtocolVariant` / energy / feed lines if needed.
4. Test **Bond Paper A4 PDF** preview/share.

- [ ] **Step 5: Run full verification suites**

Run: `node --test backend/tests/*.test.js` and `flutter analyze; flutter test`
Expected: all tests green.

- [ ] **Step 6: Cut baseline Shorebird APK & publish to Droplet**

Run: `shorebird release android --artifact apk -- --dart-define=GOOGLE_SERVER_CLIENT_ID=<WEB_CLIENT_ID>`
Upload signed APK via `scp` to `/opt/aranestech/public/downloads/aranestech-voucher-latest.apk`.
Verify: `curl -sI https://remote.aranestech.com/downloads/aranestech-voucher-latest.apk | head -n 5` returns `200 OK` with `application/vnd.android.package-archive` (or binary download headers), and tapping **Download APK** on `remote.aranestech.com` works cleanly.

- [ ] **Step 7: Create private GitHub repository & push `main`**

Confirm exact GitHub repo name with user (default: `aranestech-voucher-app`, private), verify `git status` excludes `*.jks`, `key.properties`, and `.env`, then push `main` branch (`git remote add origin ... && git push -u origin main`).

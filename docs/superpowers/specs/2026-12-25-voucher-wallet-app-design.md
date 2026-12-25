# AranesTech Wallet Top-Up Voucher App — Design Document

- **Date:** 2026-12-25
- **Sizing:** Full project (Flutter Android-first app with PT-210 / Fun Print / Bond Paper printing + dedicated GitHub repo + Shorebird OTA + modular `/opt/aranestech` backend add-on + `suki-dashboard.html` redemption + `remote.aranestech.com` dashboard APK/Printer card & optional promo page + Admin controls)
- **Status:** Ready for User Approval

---

## 1. Intent & Why

AranesTech sells a Voucher System to PisoWiFi/MikroTik operators who use **`remote.aranestech.com`** (VPN Owner accounts) with at least one connected MikroTik router. Today, Suki end-users can only top up their **AranesTech Pitaka** (`suki-dashboard.html`) through PayMongo/QRPH. Customers who prefer paying cash at an operator's counter have no voucher top-up path, and operators need a fast mobile helper tool to generate and print vouchers directly against the AranesTech Droplet system.

This project builds a focused **Flutter helper app** that lets approved `remote.aranestech.com` Owner accounts sign in with Google, generate **single or batch Wallet Top-Up Vouchers** directly on `/opt/aranestech`, and print or share them immediately using a **Goojprt PT-210 (orange 58mm receipt)**, a **Fun Print mini printer (BLE)**, or **bond paper (A4/Letter PDF)** for bulk batches.

The **voucher feature carries a 0% fee** because operators already pay monthly VPN credits on `remote.aranestech.com`, and AranesTech continues earning 3% on GCash/QRPH `incoming` cashouts. To prevent double-payouts or cross-operator losses, money flow is strictly separated by top-up source:
- **GCash / QRPH top-up (Universal Pitaka):** When spent by a Suki, credits the operator's **`incoming` (GCash cashout ledger)**.
- **Voucher top-up (Operator-Scoped Voucher Balance):** When spent by a Suki, credits **₱0 to `incoming`**, logs strictly under **Voucher Sales**, and can only be spent on the issuing operator's own router(s).

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- Dedicated **Flutter** mobile app (Android-first, `applicationId: com.aranestech.voucher`, direct sideloaded APK distribution) in its own GitHub repository with **Shorebird** OTA patch setup.
- Native **Google Sign-In** tied to **`remote.aranestech.com` Owner accounts only** (`isVpnUser(u)` plus `super-admin` for admin/testing; no `staff`, no `suki`), gated by:
  1. Super-Admin Voucher System approval (`enabled === true`, `frozen !== true`),
  2. At least one connected MikroTik router (`vpnRoutersOf(username).length > 0`), and
  3. Active `remote.aranestech.com` credits (`vpnAktibo(u) === true`). When credits are depleted/expired, minting pauses and the app notifies the operator to **Top Up Credits** (1-tap link to `https://remote.aranestech.com/vpn-dashboard.html`).
- **Single & Batch** voucher creation (`1..100` pcs per batch) with Code, QR, Copy, Share, and **3 Printer Modes**:
  1. **Goojprt PT-210 (Orange 58mm Receipt):** Bluetooth Classic (SPP) **ESC/POS**.
  2. **Fun Print Mini Printer:** Bluetooth Low Energy (**BLE**) **384px 1-bit raster bitmap protocol** (NOT ESC/POS; supports common Cat/FunPrint BLE firmware variants such as `0x51 0x78` GB01/MX06 and newer `MXW01`, verified via a physical-unit test spike).
  3. **Bond Paper (A4 / Letter) Batch Sheet:** Cuttable voucher grid PDF via the Android Print Framework (`pdf` + `printing`) for Wi-Fi/USB inkjet/laser printers (Epson/Canon/HP/Brother), plus Save/Share PDF.
- Operator-scoped Suki Wallet redemption (`suki-op-wallets`) usable in `/api/suki/wallet/bili` and `/api/suki/credit/bayad` **only** on routers owned by the issuing operator (`gcMayAriNgRouter`), skipping `gcItalaAngBenta` (`₱0` to `incoming`) and tagging sales as `Voucher` (**Voucher Sales**).
- **`remote.aranestech.com` (`pages/vpn-dashboard.html`) Voucher App card** with **"Download APK"** and **"Bumili ng Thermal Printer (PT-210 / Fun Print)"** buttons (linked to `https://shop.aranestech.com`), plus an optional lightweight public promo landing page (`public/voucher-app.html`, no duplicate login/dashboard).
- Super-Admin controls in `pages/admin.html` for global voucher config, APK/printer shop URLs, and per-operator Enable/Disable & Freeze/Unfreeze switches.

### Non-Goals (Deferred to v2+)
- iOS builds / App Store or Google Play Store release (v1 is direct sideloaded Android APK).
- `staff` / sub-account logins in the Voucher App.
- Suki end-user redemption, wallet browsing, or WiFi purchasing inside this Flutter app (Suki continues using `suki-dashboard.html`).
- Cross-operator voucher spending or spending operator-issued vouchers on `shop.aranestech.com`.
- Building a separate standalone website with its own login and dashboard.

### Anti-Goals
- **Zero Double-Payout (`incoming` Leakage):** Because operators collect cash directly for vouchers, spending a redeemed operator voucher must **never** add to `incoming` (`gcItalaAngBenta`), and must **never** be spendable on another operator's router or `shop.aranestech.com`.
- **Zero Unapproved / Expired / Routerless Minting:** Voucher creation must fail closed if the operator lacks Voucher System approval, is frozen, has depleted `remote.aranestech.com` credits, or has zero connected routers.
- **Zero Harm to Paying Sukis on Operator Lock/Expiry *(Confirmed 2A)*:** Depleted credits or admin freeze blocks **only** *new* voucher creation. Already-issued active vouchers remain redeemable and already-redeemed `suki-op-wallets` balances remain spendable.
- **Zero Double-Redeem / Post-Redeem Void:** Redemption is atomic and single-use. Once redeemed, a voucher can never be voided or refunded.
- **Zero `server.js` Bloat:** All new backend logic lives in separate modules (`mobile-auth.js`, `voucher-wallet-routes.js`) with only minimal mount/hook lines in `/opt/aranestech/server.js`.

---

## 3. Constraints & Existing Environment

- **Droplet:** `178.128.115.190` running `/opt/aranestech` (Node.js, Express 4, SQLite-backed `db.js` `dbStore`, behind Caddy). Caddy routes both `aranestech.com` and `remote.aranestech.com` to the same `127.0.0.1:3000` Node process. *(Our call: Flutter API base URL is `https://remote.aranestech.com`.)*
  - **Runtime & Deployment:** Managed by systemd unit `aranestech-dashboard.service` (restart via `systemctl restart aranestech-dashboard.service`). `/opt/aranestech` is **not** a Git repository; production edits are backed up with timestamped `.bak-*` files (plus `/opt/backups/`) for rollback. Backend planning/implementation accesses `/opt/aranestech` via SSH (`root@178.128.115.190` with `id_ed25519_droplet`) and inspects exact middleware/HTML hooks immediately before editing.
- **Verified Existing Backend Primitives to Reuse:**
  - Data/auth: `dbStore`, `loadUsers`, `saveUsers`, `hanapinSaGoogle`, `requireSuki`, `requireSuperAdmin`.
  - `remote.aranestech.com` VPN Owner helpers: `isVpnUser`, `vpnBuod`, `vpnAktibo`, `vpnKreditoNg`, `vpnKaltasKadaAraw`, `vpnArawNatitira`, `vpnRoutersOf`.
  - Routers/ownership: `gcMayAriNgRouter` (already covers both `saved-routers` and `vpn-connection-requests` matched by `VPN_SERVER_HOST` and `port`).
  - Grants & ledger: `pmApplyHotspot` (verified **does not** call `gcItalaAngBenta`; it calls `hsGrantTime`, `appendSalesEvent`, `sukiItalaAngBayad`, and `spinAwardPoints`), `hsGrantNaipatongBa`, `sukiBayaranAngUtang`, `gcItalaAngBenta`.
  - Existing Google auth: `google-auth.js` uses `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` (browser redirect flow); no mobile bearer-token endpoint exists yet.
- **Local Workstation:** Windows with Flutter `3.50.3` (Dart `3.14.3`) and Git `2.55.0` installed. `shorebird` CLI and `gh` CLI are not currently installed in `PATH` and must be installed/authenticated during setup.
- **Google Cloud Console:** The existing Web Client ID (`GOOGLE_CLIENT_ID`) is owned by the project's GCP console (already configured in `/opt/aranestech/.env`). During setup, add an **Android OAuth Client ID** for `com.aranestech.voucher` (with debug and newly generated release keystore SHA-1 fingerprints) in that same GCP project so Flutter `google_sign_in` can mint ID tokens targeting `serverClientId = GOOGLE_CLIENT_ID`. *(Our call: We will read `GOOGLE_CLIENT_ID` from `.env` without exposing secrets and guide the user through the 2-minute GCP console step before end-to-end auth testing and baseline APK release.)*
- **Shorebird Native Constraint:** Bundle all native plugins (`google_sign_in`, Bluetooth Classic `print_bluetooth_thermal`, BLE `flutter_blue_plus`, PDF `printing`, `permission_handler`, `flutter_secure_storage`, etc.) and Android Bluetooth permissions (`BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`, `ACCESS_FINE_LOCATION` for Android <= 11) in the initial `shorebird release android --artifact apk` build so subsequent Dart/UI, receipt/PDF layout, and Fun Print packet updates deploy over-the-air via `shorebird patch android`.
- **No Regressions:** Existing `aranestech.com`, `remote.aranestech.com`, `suki-dashboard.html`, Universal Pitaka, PayLater, PayMongo webhooks, and GCash cashout ledger remain unaffected.

---

## 4. Approaches Considered

### Approach 1 — Modular Add-on in `/opt/aranestech` + Native Flutter App + Existing `remote.aranestech.com` Dashboard *(Selected)*
- **Design:** Add `mobile-auth.js` and `voucher-wallet-routes.js` directly inside `/opt/aranestech` with minimal hooks in `server.js`. Build a feature-first Flutter app (`com.aranestech.voucher`) with native Google Sign-In, PT-210 / Fun Print / Bond Paper printing, and Shorebird OTA in its own GitHub repo. Surface APK download and Thermal Printer shop buttons right inside the existing `remote.aranestech.com` dashboard (`pages/vpn-dashboard.html`), linking printer purchases to `https://shop.aranestech.com`.
- **Trade-offs:** Safest for money because voucher minting, redemption, operator-scoped balances, PayLater payment, and sales tagging all share one process and one `dbStore`/SQLite layer (atomic locks, zero cross-service sync bugs). Smooth native 1-tap Google Sign-In UX. Operators keep one login/dashboard (`remote.aranestech.com`). Requires adding an Android OAuth Client ID (SHA-1) in Google Cloud Console.
- **Why Chosen:** Lowest financial/consistency risk, fastest launch, zero duplicate dashboards, and cleanest mobile + printing experience.

### Approach 2 — Separate Microservice (`/opt/voucher-api`) + Flutter App *(Rejected)*
- **Design:** Standalone Node/Express service behind Caddy (`voucher.aranestech.com`) talking to `/opt/aranestech` over internal HTTP.
- **Trade-offs:** Separate deploys, but high consistency risk across router/credits checks and Suki spending/refunds when either service restarts or times out.

### Approach 3 — Modular Add-on + Browser OAuth Custom Tab Redirect in Flutter *(Rejected)*
- **Design:** Same backend as Approach 1, but Flutter opens a Chrome Custom Tab to `/api/auth/google/start` instead of native `google_sign_in`.
- **Trade-offs:** Avoids adding an Android SHA-1 OAuth Client ID upfront, but delivers a slower, clunkier login UX.

### Rejected Web Alternative — Separate Standalone Voucher Website with Own Login/Dashboard *(Rejected)*
- **Design:** Build a new website with its own login, dashboard, and landing page.
- **Trade-offs:** Confuses operators (two logins/dashboards for routers, credits, and GCash `incoming`) and duplicates `remote.aranestech.com` and `shop.aranestech.com`. Replaced by adding a Voucher App card inside `vpn-dashboard.html` plus an optional lightweight public promo page (`/voucher-app.html`).

---

## 5. Detailed Design

### 5.1 Voucher Rules, Batches & Anti-Spam Guardrails
- **Fee:** `0%` on vouchers (included in the operator's monthly `remote.aranestech.com` VPN credits subscription).
- **Denominations *(Our call)*:** Integer peso amounts from `minPiso` (default `₱5`) to `maxPiso` (default `₱1,000`). Quick chips: `₱10`, `₱20`, `₱50`, `₱100`, plus custom integer input.
- **Batch Creation:** Accepts `quantity` from `1` to `maxBatchSize` (default `100`, configurable). Every request returns `{ batchId, createdAt, amountPiso, quantity, note, vouchers: [...] }` so the app can immediately display, share, or print the batch (including multi-card A4/Letter PDF sheets).
- **Anti-Spam Daily Cap *(Our call)*:** Configurable `maxDailyVouchersPerOperator` (default `500` vouchers/day) solely to guard against accidental repeat taps or database bloat.
- **Voucher Code Format & Expiry *(Our call)*:**
  - Format: `AT-XXXX-XXXX` — 8 CSPRNG uppercase characters from unambiguous alphabet `23456789ABCDEFGHJKMNPQRSTUVWXYZ` (excludes `0, O, 1, I, L`).
  - Default expiry: `30 days` from creation (configurable globally).
- **Voiding Rule:**
  - Operator may void any single `active` (unredeemed, unexpired) voucher, or all remaining `active` vouchers in a batch.
  - Already-`redeemed` vouchers can never be voided (`409 Conflict`).

### 5.2 Operator Eligibility & `remote.aranestech.com` Credits Notification Gate
Every sign-in and every voucher-creation request verifies:
1. **Owner Account Only:** `isVpnUser(u)` (`remote.aranestech.com` Owner) OR `u.role === 'super-admin'` (for admin/testing). `staff` and `suki` accounts are rejected. Matched via `hanapinSaGoogle(users, g)` (binds `googleSub` on first successful Google Sign-In).
2. **Active Account & Voucher System Access:** `u.status !== 'disabled'`, `u.voucherSystem.enabled === true`, and `u.voucherSystem.frozen !== true` (managed in `pages/admin.html`).
3. **Connected Router *(Our call)*:** `vpnRoutersOf(u.username)` contains at least one **provisioned/approved router** (`status !== 'pending'`). Live real-time ping reachability is **not** required so a brief ISP/power blip never blocks issuing cash vouchers at the counter.
4. **Active Monthly Credits:** `vpnAktibo(u) === true`.

**`super-admin` Bypass *(Our call)*:**
- Accounts with `u.role === 'super-admin'` bypass `voucherSystem.enabled`, `frozen`, `vpnRoutersOf`, and `vpnAktibo` gates so AranesTech can sign in and test minting even without a VPN credit plan. Their vouchers use their own `username` as `ownerUsername`, and `super-admin` rows are excluded from the regular operator list in `admin.html` unless explicitly toggled.

**Low / Expired Credits Notification *(Confirmed 2A)*:**
- `GET /api/voucher-app/me` returns:
  `credits: { aktibo, kredito, arawNatitira, mungkahiPiso, topupUrl: 'https://remote.aranestech.com/vpn-dashboard.html' }`.
- When `!aktibo`: **new voucher creation is locked**, and the app displays a prominent **Top Up Credits** gate/banner with a 1-tap button launching `topupUrl` via `url_launcher`.
- When `aktibo && arawNatitira <= 3`: app shows a soft reminder banner prompting the operator to top up credits soon *(Our call)*.
- **Suki protection:** Depleted credits, account freeze, disabled status, or router removal **never** blocks Suki redemption or spending of already-issued active vouchers.

### 5.3 Suki Redemption & `incoming` vs `Voucher Sales` Separation
- **Scoped Balance Storage:** `suki-op-wallets` keyed by `(sukiUsername, ownerUsername)` in sentimo, with an atomic transaction log and idempotency ID guard (matching the pattern of `sukiItalaTxn` / `sukiTxnIds`).
- **Redemption (`POST /api/suki/voucher/redeem`):**
  - Normalizes code (`trim().toUpperCase()`).
  - Atomically checks voucher exists, `status === 'active'`, and `Date.now() <= expiresAt`.
  - Marks voucher `status = 'redeemed'`, `redeemedBy = me.username`, `redeemedAt = now`.
  - Credits `voucher.amountPiso * 100` sentimo into `suki-op-wallets[me.username][voucher.ownerUsername]` with idempotency key `voucher:<voucher.id>:redeem`.
  - Returns `{ ownerUsername, ownerLabel, addedSentimo, newBalanceSentimo }`.
- **Spending for MikroTik Time (`POST /api/suki/wallet/bili`):**
  - Resolves `owner = gcMayAriNgRouter(routerKey)`.
  - **Single-source rule *(Our call)*:** No split tender per purchase (keeps atomic rollback clean). Unless the caller passes `source: 'pitaka'`, the server prefers `suki-op-wallets[me.username][owner.username]` when balance `>= costSentimo`; otherwise it uses Universal Pitaka.
  - When funded by **Operator Voucher Balance**:
    - Deducts atomically from `suki-op-wallets[me.username][owner.username]`.
    - Calls `pmApplyHotspot(rec)` with `vendoName: 'Voucher'` (so sales/income reports tag it explicitly under **Voucher Sales**, separate from `PayMongo` / coin sales).
    - **Skips `gcItalaAngBenta(rec)`** — **₱0** added to `incoming` / GCash cashout ledger.
    - On router grant error, runs the exact existing `hsGrantNaipatongBa` safety check; refunds back to `suki-op-wallets[me.username][owner.username]` only if confirmed not granted.
  - When funded by **Universal Pitaka (GCash / QRPH top-up)**: existing behavior unchanged (calls `gcItalaAngBenta(rec)` so it enters **`incoming`**).
- **Paying WifiNow PayLater Utang (`POST /api/suki/credit/bayad`):**
  - Resolves `owner = gcMayAriNgRouter(loan.routerKey)`.
  - Same single-source preference (`source: 'pitaka'` optional override; otherwise prefer matching `suki-op-wallets[me.username][owner.username]` when balance `>= loan.natira`).
  - When funded by **Operator Voucher Balance**:
    - Deducts atomically from `suki-op-wallets[me.username][owner.username]`.
    - Calls `sukiBayaranAngUtang(me.username, loan.id, 'voucher', { skipGcashLedger: true })` (skips `gcItalaAngBenta`, records a `Voucher` sales event for **Voucher Sales**, awards loyalty points, and closes the loan).
    - On failure, refunds atomically to `suki-op-wallets`.
- **Voucher Sales Definitions & Revenue Reporting *(Our call)*:**
  - Summaries in `GET /api/voucher-app/me`, `vpn-dashboard.html`, and `admin.html` expose **3 distinct metrics** so operators never confuse cash collected vs. balance redeemed vs. WiFi consumed:
    1. `issuedPiso` / `issuedCount` — non-voided vouchers created (cash collected at counter).
    2. `redeemedPiso` / `redeemedCount` — vouchers redeemed into `suki-op-wallets`.
    3. `spentPiso` / `spentCount` — value actually spent by Sukis on MikroTik WiFi time or PayLater utang.
  - Existing `appendSalesEvent` calls for Voucher spends set `vendoName: 'Voucher'` and `paymentSource: 'voucher'` so sales/income reports can display **Voucher Sales** separately without inflating GCash `incoming` totals or mixing with Coin/PayMongo revenue KPIs.
- **Suki Web UI (`pages/suki-dashboard.html`):**
  - Add a compact **Redeem Voucher** card (auto-prefills from `?voucher=AT-XXXX-XXXX` query param).
  - Display any non-zero Operator Voucher Balances clearly labeled `"Magagamit sa WiFi ni <Owner>"`, separate from Universal Pitaka balance.

### 5.4 Backend API Contracts & Web Touchpoints (`/opt/aranestech`)

#### New File: `/opt/aranestech/mobile-auth.js`
- `POST /api/mobile/auth/google` (public):
  - Accepts `{ idToken }`.
  - Verifies Google ID token (`aud === GOOGLE_CLIENT_ID`, `email_verified === true`, valid `iss`/`exp`, signature verified against Google's JWKS/certs or tokeninfo TLS endpoint).
  - Resolves user via `hanapinSaGoogle(users, g)` (binds `googleSub` on first sign-in).
  - Enforces Owner role: `isVpnUser(u) || u.role === 'super-admin'` (rejects `staff`, `suki`, unknown, or `disabled` accounts with explicit error).
  - Issues an **HMAC-SHA256** signed Bearer token (`username`, `tv` = user's `tokenVersion`, `exp` = **30 days** *(Our call)*) using a dedicated env secret (or securely derived fallback if unset).
- Middleware `requireMobileOperator`: validates `Authorization: Bearer <token>`, checks signature (`timingSafeEqual`), expiry, active status, Owner role, and `tokenVersion`.

#### New File: `/opt/aranestech/voucher-wallet-routes.js`
- **Public Endpoint:**
  - `GET /api/voucher-app/public-info` — Returns `{ apkDownloadUrl, apkVersion, printerShopUrl }` for `vpn-dashboard.html` and optional `public/voucher-app.html`.
- **Operator Endpoints (`requireMobileOperator`):**
  - `GET /api/voucher-app/me` — Operator profile, routers list, eligibility gates (`enabled`, `frozen`, `hasRouter`, `routerCount`), `credits` summary (with `topupUrl`), today/total **Voucher Sales** summary, and config limits (`minPiso`, `maxPiso`, `maxBatchSize`, `maxDailyVouchers`, `expiryDays`).
  - `POST /api/voucher-app/vouchers` — Body `{ amountPiso, quantity?, note? }` (`quantity` defaults to `1`, range `1..maxBatchSize`). Enforces approval, active router, active credits, daily anti-spam cap; atomically mints batch; returns `{ batchId, createdAt, amountPiso, quantity, note, vouchers: [...] }`.
  - `GET /api/voucher-app/vouchers` — Query `status` (`all|active|redeemed|voided|expired`), `batchId`, `limit`, `offset`.
  - `GET /api/voucher-app/batches` — Recent batches with counts (`active`, `redeemed`, `voided`, `expired`) for quick Bond Paper reprinting.
  - `POST /api/voucher-app/vouchers/:id/void` — Atomically voids a single `active` voucher owned by the caller.
  - `POST /api/voucher-app/batches/:batchId/void` — Atomically voids all remaining `active` vouchers in the caller's batch (leaves `redeemed` untouched; returns `{ voidedCount, skippedRedeemedCount }`).
- **Suki Endpoints (`requireSuki`):**
  - `POST /api/suki/voucher/redeem` — Body `{ code }`. Atomic single-use redemption into `suki-op-wallets`.
  - `GET /api/suki/voucher/balances` — Returns operator-scoped balances for the logged-in Suki with owner display labels and recent voucher transactions.
- **Super-Admin Endpoints (`requireSuperAdmin`):**
  - `GET /api/admin/voucher-system/config` & `POST /api/admin/voucher-system/config` — Global settings (`minPiso`, `maxPiso`, `maxBatchSize`, `maxDailyVouchers`, `expiryDays`, `apkDownloadUrl`, `apkVersion`, `printerShopUrl`).
  - `GET /api/admin/voucher-system/operators` — List of `remote.aranestech.com` Owner accounts with Voucher System access status, router count, credits status, voucher counts, and Voucher Sales totals.
  - `POST /api/admin/voucher-system/operators/:username/access` — Update `enabled` and `frozen`.

#### Minimal Hooks in `/opt/aranestech/server.js`
1. Require and mount `mobile-auth.js` and `voucher-wallet-routes.js` with injected dependencies (`dbStore`, `loadUsers`, `saveUsers`, `hanapinSaGoogle`, `isVpnUser`, `vpnBuod`, `vpnAktibo`, `vpnRoutersOf`, `gcMayAriNgRouter`, `pmApplyHotspot`, `hsGrantNaipatongBa`, `sukiBayaranAngUtang`, `requireSuki`, `requireSuperAdmin`).
2. Allow `/api/mobile/auth/google`, `/api/voucher-app/*`, `/api/voucher-app/public-info`, and `/voucher-app.html` past the web cookie-session gate (`/api/voucher-app/*` protected by `requireMobileOperator`, except `public-info`).
3. In `/api/suki/wallet/bili`, `/api/suki/credit/bayad`, and `sukiBayaranAngUtang`: add Operator Voucher Balance selection branch + `{ skipGcashLedger: true }` option + `'Voucher'` sales tag.

#### Web UI Touchpoints
- **`pages/vpn-dashboard.html`:** Add a **Voucher App** card displaying the 3 Voucher Sales metrics (Issued / Redeemed / Spent), a **"Download APK"** button pointing to the directly hosted signed APK (`https://remote.aranestech.com/downloads/aranestech-voucher-latest.apk`, stored under `/opt/aranestech/public/downloads/` so private GitHub repo visibility never causes 404s; exclude `public/downloads/*.apk` from `.bak-*` backups *(Our call)*), and a **"Bumili ng Thermal Printer (PT-210 / Fun Print)"** button linking to `https://shop.aranestech.com`.
- **`public/voucher-app.html` *(Optional promo landing page)*:** Single lightweight public page showcasing the Voucher App + 3 printing modes (PT-210, Fun Print, Bond Paper), linking to `remote.aranestech.com` login and `shop.aranestech.com` (no duplicate login/dashboard).
- **`pages/admin.html`:** Add a **Voucher System** panel for global config (limits, expiry, APK URL/version, printer shop URL) and per-operator Enable/Disable & Freeze/Unfreeze controls.

### 5.5 Flutter App Architecture, 3-Mode Printing, GitHub Repo & Shorebird
- **Workspace & GitHub Repo:** `c:\Users\Admin\Downloads\Mikrotik Voucher APP` in its own dedicated GitHub repository (private recommended). Release keystore generated locally *(Our call)* and strictly gitignored.
- **Android Package Name:** `com.aranestech.voucher`.
- **Feature-First Folder Structure:**
  ```text
  lib/
    main.dart
    core/
      config/       # API base URL, Google serverClientId, app metadata
      network/      # Dio client, Bearer token interceptor, 401 handler
      storage/      # flutter_secure_storage + local printer preferences (shop header, default printer)
      theme/        # Material 3 theme
      router/       # go_router routes + auth/eligibility redirect guard
    features/
      auth/         # Login screen, Gate screen (Pending / No Router / Frozen / Top Up Credits)
      voucher/      # Home Create screen (Single & Batch 1..100), Receipt Sheet (Code, QR, Copy, Share, Print)
      history/      # Vouchers & Batches history, Voucher Sales totals, Reprint, Void
      printing/
        printer_service.dart         # Unified facade selecting PT-210 / Fun Print / Bond Paper PDF
        escpos_pt210_driver.dart     # Bluetooth Classic SPP + ESC/POS 58mm receipt driver
        funprint_ble_driver.dart     # BLE GATT 384px 1-bit raster bitmap driver (Cat/FunPrint protocol)
        bond_pdf_generator.dart      # A4/Letter cuttable voucher grid PDF via pdf + printing
        printer_settings_screen.dart # Pair/select PT-210 or Fun Print, Test Print, Shop Name, Shorebird version
  ```
- **Packages *(Our call)*:** `flutter_riverpod` (no codegen), `dio`, `go_router`, `google_sign_in`, `flutter_secure_storage`, `shared_preferences`, `qr_flutter`, `share_plus`, `url_launcher`, `intl`, `shorebird_code_push`, `print_bluetooth_thermal`, `esc_pos_utils_plus`, `flutter_blue_plus`, `image` (pure Dart monochrome bitmap encoding for Fun Print BLE), `pdf`, `printing`, `permission_handler`.
- **3 Printer Modes Detail:**
  1. **Goojprt PT-210 (Orange 58mm Receipt):** Bluetooth Classic SPP using `print_bluetooth_thermal` + `esc_pos_utils_plus` (384px width, Shop Header, `₱AMOUNT`, large voucher code, scannable QR to `https://aranestech.com/suki-dashboard.html?voucher=AT-XXXX-XXXX`, expiry date, cut spacing). Prints single vouchers or sequential receipts for small batches.
  2. **Fun Print Mini Printer (BLE):** Uses `flutter_blue_plus` + pure Dart `image` to rasterize each voucher card (Shop Header, `₱AMOUNT`, code, QR, expiry) into a 384px-wide 1-bit monochrome bitmap and transmit via BLE GATT packets. Supports common Cat/FunPrint firmware variants (`0x51 0x78` GB01/MX06 and newer `MXW01`).
     - **Hardware Verification Spike *(Our call)*:** Because Fun Print mini printers ship with differing BLE firmware revisions, run a short physical-device test-print spike against the user's actual Fun Print unit **before** cutting the public baseline Shorebird APK (`shorebird release android --artifact apk`) so exact GATT characteristic UUIDs, permissions, packet framing, energy/density, and paper feed lines are locked in upfront (with `0x51 0x78` GB01/MX06 as default and a pluggable `MXW01` strategy so packet-level tweaks can ship via `shorebird patch android`).
  3. **Bond Paper (A4 / Letter) Batch Sheet:** Uses `pdf` + `printing` to render cuttable voucher grids (default A4 3×8 = 24 cards/page *(Our call)*; dashed cut lines, Shop Header, `₱AMOUNT`, code, QR, expiry) sent directly to Wi-Fi/USB printers via Android Print Framework (Epson/Canon/HP/Brother) or saved/shared as a PDF file.
- **QR Deep-Fill Convenience *(Our call)*:** Every printed/displayed QR code encodes `https://aranestech.com/suki-dashboard.html?voucher=AT-XXXX-XXXX` so scanning opens `suki-dashboard.html` with the voucher code pre-filled.
- **Shorebird OTA Setup:**
  1. Install Shorebird CLI on Windows and authenticate (`shorebird login`).
  2. Run `shorebird init` in the Flutter project root and bundle `shorebird.yaml` in `pubspec.yaml` assets.
  3. Build baseline sideloaded APK via `shorebird release android --artifact apk` (initial release and whenever native plugins/manifest/Android config change), upload to the `apkDownloadUrl` linked from `remote.aranestech.com`.
  4. Ship Dart/UI, receipt/PDF layout, and Fun Print protocol tweaks over-the-air via `shorebird patch android`.

---

## 6. What's Left to the Builder
- Exact Material 3 visual polish, color tokens, typography scale, spacing, and iconography.
- Optional extra A4/Letter grid density choices (e.g., 24 vs 32 cards/page) in `bond_pdf_generator.dart`.
- Internal helper decomposition inside `mobile-auth.js`, `voucher-wallet-routes.js`, and the 3 printer drivers.
- Exact persistence choice (SQLite tables via `db.js` vs `dbStore` JSON keys with synchronous/queued locks) provided voucher mint, void, redeem, and operator-wallet debit/refund operations are strictly atomic under concurrent requests.
- Exact test suite layout (Node backend unit/integration tests covering Owner-only/credits gates, batch minting, daily cap, single-use redeem, void rules, `incoming` vs **Voucher Sales** separation, and cross-operator isolation; Flutter unit/widget tests covering fee-free voucher flows, gate states, PDF generation, and 1-bit bitmap encoding).
- Exact GitHub repository name and visibility (default private, confirm before creating remote repo).

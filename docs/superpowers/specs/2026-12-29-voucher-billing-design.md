# Billing for VPN credits (Voucher app)

Approved by the owner on 2026-12-29.

**Why:** operators run out of VPN credits and today must leave the app and sign in to the web dashboard to top up. They also cannot see where credits went.

## Approaches
1. **Picked: native Billing tab, GCash QR + receipt upload.** Reuses the server's price, receipt check and ledger.
2. Open the web dashboard from the app: smallest change, but needs a second login and shows no ledger in the app.
3. PayMongo: turned off on the server; 44 of 48 past VPN top-ups failed with 404.

## What it does
- **Billing tab:** balance, credits per day, routers, days left, low-credit warning, Top Up, unfinished and recent payments, ledger (All / Top-ups / Used).
- **Out of credits:** Billing is reachable from the gate screen (`/gate/billing`). Frozen, unapproved and no-router accounts stay at the gate.
- **Pay:** amount -> GCash QR (save, copy number) -> receipt image + last 4 digits of the reference number -> accepted at once, or waiting for manual review. An unfinished payment can be continued until it expires (24 hours).
- **Ledger:** server keeps 400 entries per account (was 60), about one year.

## Rules
- Prices, limits, credits and verification come only from the server.
- The receipt is sent as is, not recompressed: the server uses the image hash to catch reused receipts. 5 MB limit.
- UI text is in English.
- After a lost connection while submitting, never assume failure: re-read the payment's status.

## Server
`backend/aranestech/vpn-billing-routes.js`, all behind `requireMobileOperator`:

| Route | Purpose |
|---|---|
| `GET /api/voucher-app/billing` | credits, prices, ledger, VPN payments |
| `GET /api/voucher-app/billing/qr` | GCash QR, number, name |
| `POST /api/voucher-app/billing/order` | `{piso}`; purpose is always `vpn_topup` |
| `POST /api/voucher-app/billing/submit` | multipart `receipt`, `orderId`, `last4Ref` |

`qr-routes.js` shares its existing order and submit handlers with these routes; `server.js` registers the module and raises `VPN_LOG_MAX`.

## Release
Needs a new APK (image picker and gallery plugins) and a short restart of the main server. Both wait for the owner's go-ahead.

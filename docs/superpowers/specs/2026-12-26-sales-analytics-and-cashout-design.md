# Sales Analytics (Coins + GCash + Voucher per Router), Interactive Graph & Mobile GCash Cash Out

Date: 2026-12-26
Status: Approved by user

## Approach Chosen: Approach A (Unified Analytics API + Pure-Flutter Interactive Graph + Web Filters)
- **Single unified backend endpoint (`GET /api/voucher-app/sales-analytics`)** returning 3-way separated **Coins**, **GCash**, and **Voucher** metrics, per-router breakdowns, time-series buckets (`coins[]`, `gcash[]`, `voucher[]`), `voucherOverview`, `gcashSummary`, and recent logs in 1 fast request.
- **Pure-Flutter interactive graph** (`CustomPainter` + tap/drag selection tooltip) — zero new native plugins, ships cleanly via **Shorebird OTA Patch #3** (`1.0.0+1`).
- **Web Dashboard (`remote.aranestech.com` Sales tab)** gains `Lahat | Coins | Voucher | GCash` filter pills so Voucher events no longer mix with Coins.
- **Mobile GCash Cash Out** mirrors the web dashboard's exact 2-step security flow (`6-digit PIN + 6-digit Brevo Email OTP`, min `₱100`, `₱15` transfer fee, `max 5` wrong PIN attempts, 1 pending cashout at a time).

## 3-Way Data Separation
- **Coins:** `sales-events` shards where event is NOT a voucher event (`paymentSource !== 'voucher'` and `vendoName.toLowerCase() !== 'voucher'`) and `!isHindiVendo(vendoName)`.
- **Voucher:** `sales-events` shards tagged `paymentSource === 'voucher'` or `vendoName === 'voucher'`, plus per-router redeem counts tracked via `redeemedRouterKey`/`redeemedRouterName` when redeemed from a WiFi portal (`key` passed in `/api/suki/voucher/redeem`), plus cumulative `Issued / Redeemed / Spent` overview.
- **GCash:** `gcash-ledger` entries with `uri === 'benta'` grouped by `routerKey`, plus `Incoming`, `Withdrawable`, `Pending` cashout balances.

## Rejected Alternative
- **Approach B (Mobile-only + 3 separate API calls + external chart package):** Slower on mobile, leaves Voucher mixed into Coins on Web Dashboard, and risks native/Flutter dependency issues.

## Security
- All mobile endpoints require `requireMobileOperator`.
- GCash PIN setup & Cash Out enforce server-side Brevo Email OTP verification, cooldown, 10-min expiry, 5-try PIN lockout, pending-cashout exclusivity, and fresh balance re-check on OTP verify.
- Voucher balance continues passing `skipGcashLedger: true` (`₱0` to GCash `incoming`).

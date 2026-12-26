# Voucher Design Settings, Code Format (`XX-123456`), and Wallet Rename

Date: 2026-12-26
Status: Approved by user

## Goals
- Add shared **Voucher Design Settings** with **Live Preview** (Thermal 58mm vs Bond Card) applied to all 3 printers (`Goojprt PT-210`, `Fun Print BLE`, `Bond Paper A4 PDF`).
- Provide 3 ready-made presets:
  - **Tipid Papel**: text-only (`showQr: false`), `textSize: small`, `showShopName: false`, `footerText: ''`, `showExpiry: true`, compact feed, **40 cards/page (4×10)** on A4 PDF.
  - **Katamtaman**: `showQr: true` (small), `textSize: medium`, `showShopName: true`, `footerText: ''`, `showExpiry: true`, medium feed, **24 cards/page (3×8)** on A4 PDF.
  - **Default**: `showQr: true` (large), `textSize: large`, `showShopName: true`, `footerText: 'Redeem sa AranesTech Wallet'`, `showExpiry: true`, standard feed, **24 cards/page (3×8)** on A4 PDF.
- Allow editing `voucherPrefix` (2 uppercase ASCII letters `A–Z`, default `AT`), `showQr` (ON/OFF for text-only), `textSize` (`Maliit` / `Katamtaman` / `Malaki`), `showShopName`, `shopName`, `footerText`, and `showExpiry`.
- Change newly generated voucher code format from `AT-XXXX-XXXX` to `XX-123456` (2-letter prefix + 6 cryptographically random digits). Keep redeeming legacy `AT-XXXX-XXXX` vouchers working.
- Protect `POST /api/suki/voucher/redeem` with a per-Suki brute-force rate limit (5 unknown-code `404` attempts within 10 minutes → HTTP `429`).
- Rename user-facing `"AranesTech Pitaka"` / `"Pitaka"` copy to `"AranesTech Wallet"` / `"Wallet"` in the Flutter app, `suki-dashboard.html`, `suki.html`, and `voucher-app.html` (`wifi.html` already uses `wallet`). Internal API keys, database keys, tab IDs, and JS variable names stay unchanged.

## Approach Chosen: Approach A (Smart Shared Template + Native Print per Printer)
- **Chosen**: One shared `VoucherTemplateConfig` stored locally via `SharedPreferences` (`printer_prefs.dart`), rendered natively by each printer driver (fast ESC/POS commands on PT-210, dynamic-height 384px 1-bit bitmap on Fun Print BLE, 40/24-card grid PDF on Bond Paper) with a close live Flutter preview. Ships cleanly via **Shorebird OTA** with zero native plugin changes.
- **Rejected (Approach B — Image-based unified print)**: Pixel-for-pixel preview on thermal printers, but noticeably slower for batch printing on PT-210 and heavier over Bluetooth.

## Security & Compatibility
- Backend validates `prefix` against `/^[A-Z]{2}$/` (empty/omitted defaults to `'AT'`).
- Existing `AT-XXXX-XXXX` codes remain redeemable with no migration.
- Redeem rate limiter tracks only unknown-code `404` attempts per Suki username in a 10-minute sliding window (max 5 failed attempts → `429`); successful redeem clears prior failures.
- `printer_shop_name` preference key is preserved for seamless upgrades.

## Out of Scope
- Changing operator approval state (remains user-controlled).
- Renaming internal API/DB identifiers containing `pitaka`.

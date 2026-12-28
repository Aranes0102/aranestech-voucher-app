'use strict';

// Billing ng VPN credits para sa Voucher App. Ang presyo, pagsuri ng resibo at
// pagdagdag ng kredito ay nasa qr-routes.js at server.js pa rin; daan lang ito.

function parsePayload(row) {
  try {
    return JSON.parse(String(row.payload_json || '{}')) || {};
  } catch (_e) {
    return {};
  }
}

const num = (v) => Number(v) || 0;

function registerVpnBillingRoutes(app, deps) {
  const { requireMobileOperator, vpnBuod, loadVpnKreditoLog, qrPayments, qr } = deps;

  const safe = (fn) => async (req, res) => {
    try {
      await fn(req, res);
    } catch (e) {
      console.error('[voucher-billing] ' + ((e && e.message) || e));
      if (!res.headersSent) {
        res.status(500).json({ success: false, error: 'May problema sa server. Subukan ulit.' });
      }
    }
  };

  app.get('/api/voucher-app/billing', requireMobileOperator, safe(async (req, res) => {
    const username = req.mobileUser.username;
    const d = vpnBuod(username);
    if (!d) return res.status(404).json({ success: false, error: 'Wala nang account.' });

    await qrPayments.expireStale(new Date().toISOString());
    const rows = await qrPayments.listByUser(username, 100, { kasamaBukas: true });

    res.json({
      success: true,
      error: '',
      data: {
        credits: {
          balance: num(d.kredito),
          active: Boolean(d.aktibo),
          perDay: num(d.kaltasKadaAraw),
          routers: num(d.bilangRouter),
          daysLeft: d.arawNatitira == null ? null : num(d.arawNatitira),
          lowDays: num(d.abisoAraw),
        },
        topup: {
          enabled: Boolean(d.qrBukas),
          minPiso: num(d.minPiso),
          maxPiso: num(d.topupMax),
          suggestedPiso: num(d.mungkahiPiso),
          tiers: (d.hagdan || []).map((x) => ({ piso: x.piso, credits: x.kredito, rate: x.kada })),
        },
        ledger: ((loadVpnKreditoLog() || {})[username] || []).map((x) => ({
          at: x.at || '',
          date: x.petsa || '',
          type: x.uri || '',
          credits: num(x.kredito),
          balance: num(x.natira),
          routers: num(x.bilang),
          days: num(x.araw),
          piso: num(x.piso),
          ref: x.ref || '',
        })),
        orders: rows.filter((r) => r.purpose === 'vpn_topup').slice(0, 20).map((r) => ({
          id: r.id,
          piso: num(r.expected_amount),
          credits: num(parsePayload(r).kredito),
          status: r.status,
          createdAt: r.created_at,
          expiresAt: r.expires_at,
          reason: r.status === 'rejected' ? String(r.revoke_reason || '') : '',
        })),
      },
    });
  }));

  app.get('/api/voucher-app/billing/qr', requireMobileOperator, safe(async (_req, res) => {
    const c = qr.getMerchantConfig();
    if (!c.enabled) return res.status(400).json({ success: false, error: 'Hindi pa bukas ang Pay Via QR.' });
    res.json({
      success: true,
      error: '',
      data: { number: c.merchantNumber || '', name: c.merchantName || '', qrDataUrl: c.qrDataUrl || '' },
    });
  }));

  app.post('/api/voucher-app/billing/order', requireMobileOperator, safe(async (req, res) => {
    const piso = req.body && req.body.piso;
    // Ang walang halaga ay nagiging mungkahi sa lumang ruta; dito, tinatanggihan.
    if (!Number.isInteger(piso)) {
      return res.status(400).json({ success: false, error: 'Buong numero dapat ang halaga.' });
    }
    req.body = { purpose: 'vpn_topup', piso };
    await qr.handleVpnOrder(req, res);
  }));

  app.post(
    '/api/voucher-app/billing/submit',
    requireMobileOperator,
    qr.receiptUpload.single('receipt'),
    safe((req, res) => qr.handleVpnSubmit(req, res))
  );
}

module.exports = { registerVpnBillingRoutes };

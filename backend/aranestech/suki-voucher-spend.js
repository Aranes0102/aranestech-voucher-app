'use strict';

/**
 * Single-source funding decision for Suki WiFi purchases and PayLater payments.
 * Prefers the matching operator's Voucher Balance when sufficient, unless caller
 * explicitly requests Universal Pitaka (`source: 'pitaka'`).
 */
function decideFundingSource({ opBalanceSentimo, costSentimo, requestedSource }) {
  const req = String(requestedSource || '').trim().toLowerCase();
  if (req === 'pitaka') return 'pitaka';
  if (Math.round(Number(opBalanceSentimo) || 0) >= Math.round(Number(costSentimo) || 0) && Number(costSentimo) > 0) {
    return 'voucher';
  }
  return 'pitaka';
}

/**
 * Atomic debit -> hotspot grant -> safe rollback using operator voucher balance.
 * Never calls recordGcashSale (gcItalaAngBenta); tags vendoName='Voucher' and paymentSource='voucher'.
 */
async function executeVoucherHotspotSpend({
  sukiUsername,
  ownerUsername,
  ref,
  mac,
  amount,
  minuto,
  routerKey,
  spinPoints = 0,
  debitOperatorBalance,
  refundOperatorBalance,
  applyHotspot,
  checkGranted,
  // Explicitly accepted only so tests can verify it is never called.
  recordGcashSale: _ignored,
}) {
  const sentimo = Math.round(Number(amount) * 100);
  const debit = await debitOperatorBalance(sukiUsername, ownerUsername, {
    id: ref,
    uri: 'bili',
    sentimo,
    piso: Number(amount),
    ref,
    mac,
    minuto,
  });
  if (!debit || !debit.ok) {
    return { ok: false, source: 'voucher', error: (debit && debit.error) || 'Kulang ang Voucher Balance.' };
  }

  const rec = {
    id: ref,
    purpose: 'suki_op_voucher',
    routerKey,
    mac,
    minutes: minuto,
    amount: String(amount),
    username: mac,
    sukiUser: sukiUsername,
    spinPoints,
    vendoName: 'Voucher',
    paymentSource: 'voucher',
    skipGcashLedger: true,
  };

  let g;
  try {
    g = await applyHotspot(rec);
  } catch (e) {
    g = { ok: false, error: (e && e.message) || String(e) };
  }

  if (!g || !g.ok) {
    const tingin = await checkGranted(routerKey, mac, ref);
    if (tingin && (tingin.naipatong || !tingin.ok)) {
      return {
        ok: true,
        source: 'voucher',
        natira: debit.sentimo,
        note: tingin.naipatong
          ? ''
          : 'Hindi namin masiguro kung dumating ang oras. Nakaltas ang Voucher Balance — sabihin sa amin kung walang WiFi.',
      };
    }
    const bawi = await refundOperatorBalance(sukiUsername, ownerUsername, {
      id: ref + ':bawi',
      sentimo,
      piso: Number(amount),
      ref,
      mac,
    });
    return {
      ok: false,
      source: 'voucher',
      refunded: !!(bawi && bawi.ok),
      error: 'Hindi maabot ang router ngayon.' + (bawi && bawi.ok ? ' Naibalik ang Voucher Balance.' : ''),
    };
  }

  return {
    ok: true,
    source: 'voucher',
    natira: debit.sentimo,
    note: rec.grantNote || '',
  };
}

/**
 * Atomic debit -> PayLater loan payment with skipGcashLedger: true -> refund on failure.
 */
async function executeVoucherLoanPayment({
  sukiUsername,
  ownerUsername,
  loanId,
  kaltasId,
  sentimo,
  piso,
  mac,
  minuto,
  debitOperatorBalance,
  refundOperatorBalance,
  payLoan,
}) {
  const debit = await debitOperatorBalance(sukiUsername, ownerUsername, {
    id: kaltasId,
    uri: 'bayad',
    sentimo,
    piso,
    ref: loanId,
    mac,
    minuto,
  });
  if (!debit || !debit.ok) {
    return { ok: false, source: 'voucher', error: (debit && debit.error) || 'Kulang ang Voucher Balance.' };
  }

  const paid = await payLoan(sukiUsername, loanId, 'voucher', { skipGcashLedger: true });
  if (!paid || !paid.ok) {
    const bawi = await refundOperatorBalance(sukiUsername, ownerUsername, {
      id: kaltasId + ':bawi',
      sentimo,
      piso,
      ref: loanId,
      mac,
    });
    return {
      ok: false,
      source: 'voucher',
      refunded: !!(bawi && bawi.ok),
      error: ((paid && paid.error) || 'Nabigo ang pagbayad.') + (bawi && bawi.ok ? ' Naibalik ang Voucher Balance.' : ''),
    };
  }

  return { ok: true, source: 'voucher', natira: debit.sentimo };
}

module.exports = { decideFundingSource, executeVoucherHotspotSpend, executeVoucherLoanPayment };

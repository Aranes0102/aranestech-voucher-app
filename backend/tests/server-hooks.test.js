'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const { decideFundingSource, executeVoucherHotspotSpend, executeVoucherLoanPayment } = require('../aranestech/suki-voucher-spend');

test('decideFundingSource prefers matching operator voucher balance unless source is pitaka', () => {
  assert.equal(decideFundingSource({ opBalanceSentimo: 5000, costSentimo: 2000, requestedSource: '' }), 'voucher');
  assert.equal(decideFundingSource({ opBalanceSentimo: 5000, costSentimo: 2000, requestedSource: 'pitaka' }), 'pitaka');
  assert.equal(decideFundingSource({ opBalanceSentimo: 1000, costSentimo: 2000, requestedSource: '' }), 'pitaka');
  assert.equal(decideFundingSource({ opBalanceSentimo: 0, costSentimo: 2000, requestedSource: '' }), 'pitaka');
});

test('executeVoucherHotspotSpend skips gcItalaAngBenta, logs Voucher sales tag, and refunds only if confirmed not granted', async () => {
  let gcCalls = 0;
  let refunds = 0;
  let salesEvents = [];

  const resOk = await executeVoucherHotspotSpend({
    sukiUsername: 'suki1',
    ownerUsername: 'opA',
    ref: 'ref1',
    mac: 'AA:BB:CC:DD:EE:01',
    amount: 20,
    minuto: 120,
    routerKey: 'routerA',
    debitOperatorBalance: async () => ({ ok: true, sentimo: 3000 }),
    refundOperatorBalance: async () => { refunds += 1; return { ok: true, sentimo: 5000 }; },
    applyHotspot: async (rec) => {
      salesEvents.push(rec);
      return { ok: true };
    },
    checkGranted: async () => ({ ok: true, naipatong: false }),
    recordGcashSale: () => { gcCalls += 1; },
  });

  assert.equal(resOk.ok, true);
  assert.equal(resOk.source, 'voucher');
  assert.equal(gcCalls, 0);
  assert.equal(refunds, 0);
  assert.equal(salesEvents[0].vendoName, 'Voucher');
  assert.equal(salesEvents[0].paymentSource, 'voucher');
  assert.equal(salesEvents[0].skipGcashLedger, true);

  // Router grant fails and confirmed NOT granted -> refund called, gcCalls still 0
  const resFail = await executeVoucherHotspotSpend({
    sukiUsername: 'suki1',
    ownerUsername: 'opA',
    ref: 'ref2',
    mac: 'AA:BB:CC:DD:EE:01',
    amount: 20,
    minuto: 120,
    routerKey: 'routerA',
    debitOperatorBalance: async () => ({ ok: true, sentimo: 3000 }),
    refundOperatorBalance: async () => { refunds += 1; return { ok: true, sentimo: 5000 }; },
    applyHotspot: async () => ({ ok: false, error: 'Router timeout' }),
    checkGranted: async () => ({ ok: true, naipatong: false }),
    recordGcashSale: () => { gcCalls += 1; },
  });
  assert.equal(resFail.ok, false);
  assert.equal(refunds, 1);
  assert.equal(gcCalls, 0);

  // Router grant errors BUT checkGranted says naipatong=true -> NO refund
  const resAmbiguous = await executeVoucherHotspotSpend({
    sukiUsername: 'suki1',
    ownerUsername: 'opA',
    ref: 'ref3',
    mac: 'AA:BB:CC:DD:EE:01',
    amount: 20,
    minuto: 120,
    routerKey: 'routerA',
    debitOperatorBalance: async () => ({ ok: true, sentimo: 3000 }),
    refundOperatorBalance: async () => { refunds += 1; return { ok: true, sentimo: 5000 }; },
    applyHotspot: async () => ({ ok: false, error: 'Timeout' }),
    checkGranted: async () => ({ ok: true, naipatong: true }),
    recordGcashSale: () => { gcCalls += 1; },
  });
  assert.equal(resAmbiguous.ok, true);
  assert.equal(refunds, 1);
  assert.equal(gcCalls, 0);
});

test('executeVoucherLoanPayment pays loan with skipGcashLedger true and refunds on failure', async () => {
  let payCalls = [];
  let refunds = 0;

  const ok = await executeVoucherLoanPayment({
    sukiUsername: 'suki1',
    ownerUsername: 'opA',
    loanId: 'loan-1',
    kaltasId: 'loan-1:bayad',
    sentimo: 1000,
    piso: 10,
    mac: 'AA:BB:CC:DD:EE:01',
    minuto: 60,
    debitOperatorBalance: async () => ({ ok: true, sentimo: 4000 }),
    refundOperatorBalance: async () => { refunds += 1; return { ok: true, sentimo: 5000 }; },
    payLoan: async (u, id, src, opts) => {
      payCalls.push({ u, id, src, opts });
      return { ok: true, piso: 10 };
    },
  });
  assert.equal(ok.ok, true);
  assert.equal(refunds, 0);
  assert.equal(payCalls[0].src, 'voucher');
  assert.deepEqual(payCalls[0].opts, { skipGcashLedger: true });

  const fail = await executeVoucherLoanPayment({
    sukiUsername: 'suki1',
    ownerUsername: 'opA',
    loanId: 'loan-2',
    kaltasId: 'loan-2:bayad',
    sentimo: 1000,
    piso: 10,
    mac: 'AA:BB:CC:DD:EE:01',
    minuto: 60,
    debitOperatorBalance: async () => ({ ok: true, sentimo: 4000 }),
    refundOperatorBalance: async () => { refunds += 1; return { ok: true, sentimo: 5000 }; },
    payLoan: async () => ({ ok: false, error: 'Loan closed' }),
  });
  assert.equal(fail.ok, false);
  assert.equal(refunds, 1);
});

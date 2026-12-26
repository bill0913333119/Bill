// 執行：node --test onefx/web/verify.cjs
const test = require('node:test'), assert = require('node:assert/strict'), fs = require('fs'), path = require('path');
const FX = require('./core.js'), V = JSON.parse(fs.readFileSync(path.join(__dirname, '../shared/test-vectors.json')));
const { Dec } = FX;
test('400 組換算與 Python decimal 獨立計算結果逐位一致', () => {
  for (const c of V.conversions) {
    const ctx = { rates: V.rates, bank: V.bank, mode: c.mode, custom: c.custom }, a = Dec.of(c.amount);
    const r = c.fee ? FX.convertNet(ctx, a, c.from, c.to, c.fee) : FX.convert(ctx, a, c.from, c.to);
    assert.equal(r.fixed(c.places), c.expect, JSON.stringify(c));
  }
});
test('四則運算', () => { for (const c of V.expressions) { const r = FX.evaluate(c.expr); assert.equal(r && r.round(8).toString(), c.expect, c.expr); } });
test('鍵盤輸入', () => { for (const c of V.keypresses) assert.equal(c.keys.reduce(FX.press, { expr: '0' }).expr, c.expr, c.keys.join(' ')); });
test('除以零顯示錯誤而非數值', () => assert.equal(['9', '/', '0', '='].reduce(FX.press, { expr: '0' }).error, '無法除以零'));
test('千分位與負數', () => {
  assert.equal(FX.formatAmount(Dec.of('1000000'), 2), '1,000,000.00');
  assert.equal(FX.formatAmount(Dec.of('-1234.565'), 2), '-1,234.57');
  assert.equal(FX.formatAmount(Dec.of('0.005'), 2), '0.01');
  assert.equal(FX.formatExpression('1000+500*'), '1,000 + 500 ×');
  assert.equal(FX.formatRate(Dec.of('0.000123456789')), '0.000123457');
  assert.equal(FX.formatRate(Dec.of('31.4275')), '31.4275');
  assert.equal(FX.formatRate(Dec.of('26315.4471')), '26,315.4');
  assert.equal(FX.formatRate(Dec.of('1000000')), '1,000,000');
});
test('科學記號數字可正確解析', () => assert.equal(Dec.of('1.5e-7').toString(), '0.00000015'));
test('缺少匯率時不給數字', () => {
  assert.equal(FX.convert({ rates: {}, mode: 'market' }, Dec.of('1'), 'USD', 'TWD'), null);
  assert.equal(FX.convert({ rates: V.rates, bank: V.bank, mode: 'buy' }, Dec.of('1'), 'VND', 'TWD'), null);
});
test('API 異常回應一律拒絕', () => {
  for (const bad of [null, {}, { result: 'error' }, { result: 'success', base_code: 'USD', time_last_update_unix: 1, rates: { TWD: 0 } }]) assert.throws(() => FX.parseErApi(bad));
  assert.throws(() => FX.parseCurrencyApi({ date: '2026-01-01', usd: { twd: 31 } }));
});
test('走勢與漲跌幅', () => {
  const h = FX.parseHistory([{ date: '2026-01-01', base: 'USD', quote: 'TWD', rate: 30 }, { date: '2026-01-02', base: 'USD', quote: 'TWD', rate: 33 }]);
  const s = FX.series(h, 'USD', 'TWD', 7, '2026-01-03');
  assert.equal(s.length, 2); assert.ok(Math.abs(FX.changePct(s) - 10) < 1e-9);
});

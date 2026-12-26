/* OneFX 換算核心：以 BigInt 實作十進位運算，不使用浮點數計算金額。
   與 iOS 版 Core/*.swift 採相同規則，並以同一份 shared/test-vectors.json 驗證。 */
(function (root) {
  'use strict';
  const P10 = n => 10n ** BigInt(n);
  const abs = n => (n < 0n ? -n : n);
  const DIGITS = 40; // 除法有效位數

  class Dec {
    constructor(n, e) { this.n = n; this.e = e; } // 值 = n / 10^e
    static of(v) {
      if (v instanceof Dec) return v;
      const m = /^([+-]?)(\d*)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$/.exec(String(v).trim());
      if (!m || !(m[2] || m[3])) return null;
      let e = (m[3] || '').length - Number(m[4] || 0);
      let n = BigInt((m[2] || '') + (m[3] || ''));
      if (e < 0) { n *= P10(-e); e = 0; }
      return new Dec(m[1] === '-' ? -n : n, e);
    }
    add(o) { const e = Math.max(this.e, o.e); return new Dec(this.n * P10(e - this.e) + o.n * P10(e - o.e), e); }
    neg() { return new Dec(-this.n, this.e); }
    sub(o) { return this.add(o.neg()); }
    mul(o) { return new Dec(this.n * o.n, this.e + o.e); }
    div(o) {
      if (o.n === 0n) return null;
      const lead = abs(this.n).toString().length - abs(o.n).toString().length;
      const k = Math.max(0, DIGITS - lead);
      let n = this.n * P10(k) / o.n, e = this.e + k - o.e;
      if (e < 0) { n *= P10(-e); e = 0; }
      return new Dec(n, e);
    }
    round(p) { // 四捨五入（遠離零）
      if (this.e <= p) return this;
      const d = P10(this.e - p), a = abs(this.n);
      const q = (a + d / 2n) / d;
      return new Dec(this.n < 0n ? -q : q, p);
    }
    cmp(o) { const d = this.sub(o).n; return d > 0n ? 1 : d < 0n ? -1 : 0; }
    get zero() { return this.n === 0n; }
    fixed(p) {
      const r = this.round(p), a = (abs(r.n) * P10(p - r.e)).toString().padStart(p + 1, '0');
      const s = p ? a.slice(0, -p) + '.' + a.slice(-p) : a;
      return (r.n < 0n ? '-' : '') + s;
    }
    toString() { const s = this.fixed(this.e); return s.includes('.') ? s.replace(/\.?0+$/, '') : s; }
    toNumber() { return Number(this.toString()); }
  }
  const ONE = Dec.of('1'), HUNDRED = Dec.of('100');

  /* ---------- 格式 ---------- */
  const group = s => { const [i, f] = s.split('.'); return i.replace(/\B(?=(\d{3})+(?!\d))/g, ',') + (f === undefined ? '' : '.' + f); };
  const formatAmount = (d, places) => group(d.fixed(places));
  function formatRate(d, sig = 6) { // 預設六位有效數字
    if (d.zero) return '0';
    const s = d.toString().replace('-', ''), [i, f = ''] = s.split('.');
    const places = i !== '0' ? Math.max(0, sig - i.length) : Math.min(16, /^0*/.exec(f)[0].length + sig);
    return group(d.round(places).toString());
  }
  const OPS = { '+': '+', '-': '−', '*': '×', '/': '÷' };
  function formatExpression(x) {
    return x.replace(/\d+(\.\d*)?/g, group).replace(/[+\-*/]/g, (o, i) => (i === 0 ? '−' : ' ' + OPS[o] + ' ')).trimEnd();
  }

  /* ---------- 計算機 ---------- */
  const isOp = c => c !== undefined && '+-*/'.includes(c) && c !== '';
  function evaluate(x) {
    while (x.length > 1 && isOp(x[x.length - 1])) x = x.slice(0, -1);
    const t = []; let i = 0, m;
    while (i < x.length) {
      if ((m = /^\d+(\.\d*)?/.exec(x.slice(i)))) { t.push(Dec.of(m[0])); i += m[0].length; }
      else if (i === 0 && x[0] === '-' && (m = /^-\d+(\.\d*)?/.exec(x))) { t.push(Dec.of(m[0])); i += m[0].length; }
      else { t.push(x[i]); i++; }
    }
    if (t.length % 2 === 0 || !t.every((v, k) => (k % 2 ? typeof v === 'string' : v instanceof Dec))) return null;
    const sum = [t[0]];
    for (let k = 1; k < t.length; k += 2) {
      const o = t[k], b = t[k + 1];
      if (o === '+') sum.push(b);
      else if (o === '-') sum.push(b.neg());
      else { const a = sum.pop(), r = o === '*' ? a.mul(b) : a.div(b); if (!r) return null; sum.push(r); }
    }
    return sum.reduce((a, b) => a.add(b));
  }
  /* calc = {expr, fresh, error}；key: 0-9 00 000 . + - * / = DEL AC */
  function press(calc, key) {
    let { expr, fresh } = calc;
    const done = (e, f = false, error = null) => ({ expr: e === '' || e === '-' ? '0' : e, fresh: f, error });
    if (key === 'AC') return done('0');
    if (key === 'DEL') return done(expr.slice(0, -1));
    if (key === '=') {
      const v = evaluate(expr);
      return v ? done(v.round(8).toString(), true) : { expr, fresh: false, error: '無法除以零' };
    }
    if (isOp(key)) {
      if (expr.endsWith('.')) expr = expr.slice(0, -1);
      if (isOp(expr[expr.length - 1])) expr = expr.slice(0, -1);
      return expr.length > 60 ? calc : done(expr + key);
    }
    if (fresh) expr = '';
    const cur = /[\d.]*$/.exec(expr)[0];
    if (key === '.') return cur.includes('.') ? done(expr) : done(expr + (cur ? '.' : '0.'));
    const head = expr.slice(0, expr.length - cur.length);
    let next = cur;
    for (const d of key) {
      const [a, b] = (next === '0' ? '' : next).split('.');
      if (b === undefined ? a.length >= 15 : b.length >= 8) break;
      next = (next === '0' ? '' : next) + d;
    }
    return done(head + next);
  }

  /* ---------- 匯率 ----------
     ctx = {rates:{USD:'1',TWD:'31.9',...}（1 USD 可兌換多少）, mode:'market'|'buy'|'sell',
            bank:{USD:{buy,sell}}（1 外幣 = 多少 TWD）, custom:{USD:'32'}（1 外幣 = 多少 TWD）} */
  function quote(ctx, code) { // 回傳 1 單位 code 的 TWD 價值，以分數表示避免重複捨入
    const c = code !== 'TWD' && ctx.custom && ctx.custom[code];
    if (c) return { num: Dec.of(c), den: ONE, kind: 'custom' };
    if (ctx.mode === 'buy' || ctx.mode === 'sell') {
      if (code === 'TWD') return { num: ONE, den: ONE, kind: 'bank' };
      const b = ctx.bank && ctx.bank[code] && ctx.bank[code][ctx.mode];
      return b ? { num: Dec.of(b), den: ONE, kind: 'bank' } : null;
    }
    const r = ctx.rates && ctx.rates[code], t = ctx.rates && ctx.rates.TWD;
    return r && t ? { num: Dec.of(t), den: Dec.of(r), kind: 'market' } : null;
  }
  function convert(ctx, amount, from, to) {
    if (from === to) return amount;
    const a = quote(ctx, from), b = quote(ctx, to);
    if (!a || !b) return null;
    if (a.kind === 'market' && b.kind === 'market') return amount.mul(b.den).div(a.den);
    return amount.mul(a.num).mul(b.den).div(a.den.mul(b.num));
  }
  const rate = (ctx, from, to) => convert(ctx, ONE, from, to);
  /* fee = {percent, fixedTWD, spread}：先扣手續費，再以扣除匯差後的匯率兌換 */
  function convertNet(ctx, amount, from, to, fee) {
    if (from === to) return amount;
    let net = amount.sub(amount.mul(Dec.of(fee.percent || 0)).div(HUNDRED));
    const fixed = Dec.of(fee.fixedTWD || 0);
    if (!fixed.zero) { const f = convert(ctx, fixed, 'TWD', from); if (!f) return null; net = net.sub(f); }
    if (net.n < 0n) net = Dec.of('0');
    const out = convert(ctx, net, from, to);
    return out && out.mul(HUNDRED.sub(Dec.of(fee.spread || 0))).div(HUNDRED);
  }

  /* ---------- API 回應解析（格式或數值不合理就丟出錯誤，不以假資料替代） ---------- */
  function clean(raw) {
    const out = {};
    for (const [k, v] of Object.entries(raw || {})) if (typeof v === 'number' && isFinite(v) && v > 0) out[k.toUpperCase()] = String(v);
    if (Object.keys(out).length < 30 || !out.TWD || !out.EUR) throw new Error('匯率資料不完整');
    out.USD = '1';
    return out;
  }
  function parseErApi(j) {
    if (!j || j.result !== 'success' || j.base_code !== 'USD') throw new Error('匯率服務回應異常');
    const t = j.time_last_update_unix ? j.time_last_update_unix * 1000 : Date.parse(j.time_last_update_utc);
    if (!(t > 0)) throw new Error('缺少更新時間');
    return { rates: clean(j.rates), updated: t, source: 'ExchangeRate-API', url: 'https://www.exchangerate-api.com' };
  }
  function parseCurrencyApi(j) {
    const t = Date.parse((j && j.date) + 'T00:00:00Z');
    if (!(t > 0)) throw new Error('缺少更新時間');
    return { rates: clean(j.usd), updated: t, dateOnly: true, source: 'Currency-API', url: 'https://github.com/fawazahmed0/exchange-api' };
  }
  function parseHistory(rows) { // Frankfurter v2：[{date, base:'USD', quote, rate}]
    if (!Array.isArray(rows)) throw new Error('走勢資料格式異常');
    const out = {};
    for (const r of rows) if (r && r.base === 'USD' && /^\d{4}-\d\d-\d\d$/.test(r.date) && r.rate > 0) (out[r.date] ||= { USD: 1 })[r.quote] = Number(r.rate);
    return out;
  }
  function series(hist, code, base, days, today) { // 1 code = ? base
    const from = days ? new Date(Date.parse(today) - days * 864e5).toISOString().slice(0, 10) : '';
    return Object.keys(hist).filter(d => d >= from).sort()
      .filter(d => hist[d][code] && hist[d][base]).map(d => ({ d, v: hist[d][base] / hist[d][code] }));
  }
  const changePct = s => (s.length > 1 ? (s[s.length - 1].v / s[0].v - 1) * 100 : null);

  const api = { Dec, formatAmount, formatRate, formatExpression, evaluate, press, quote, convert, rate, convertNet, parseErApi, parseCurrencyApi, parseHistory, series, changePct };
  if (typeof module !== 'undefined' && module.exports) module.exports = api; else root.FX = api;
})(typeof globalThis !== 'undefined' ? globalThis : this);

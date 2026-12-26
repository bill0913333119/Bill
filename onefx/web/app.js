{
const { Dec } = FX, $ = id => document.getElementById(id), BY = Object.fromEntries(CURRENCIES.map(c => [c.code, c]));
const esc = s => String(s).replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const SNAP = globalThis.ONEFX_SNAPSHOT || null; // 只有無法連線的展示環境才會附帶
const store = {
  get(k) { try { return JSON.parse(localStorage.getItem('onefx.' + k)); } catch { return null; } },
  set(k, v) { try { localStorage.setItem('onefx.' + k, JSON.stringify(v)); } catch {} }
};
const DEFAULTS = { order: ['TWD', 'USD', 'JPY', 'CNY', 'SGD', 'EUR'], active: 'TWD', anchor: 'TWD', expr: '10000', favs: ['TWD', 'USD', 'JPY', 'CNY', 'SGD', 'EUR', 'HKD', 'KRW'], places: 2, theme: 'auto',
  custom: {}, mode: 'market', bank: {}, bankAt: 0, fee: { on: false, percent: '0', fixedTWD: '0', spread: '0' }, alerts: [], days: 30, trend: 'USD' };
const S = { ...structuredClone(DEFAULTS), ...(store.get('prefs') || {}) };
if (S.order.length !== 6 || !S.order.every(c => BY[c])) S.order = DEFAULTS.order.slice();
let calc = { expr: S.expr, fresh: true, error: null }, data = store.get('rates'), hist = store.get('hist'), status = 'loading', histState = '';
const save = () => { S.expr = calc.expr; store.set('prefs', S); };
const ctx = () => ({ rates: data && data.rates, mode: S.mode, bank: S.bank, custom: S.custom });
const market = () => ({ rates: data && data.rates, mode: 'market' }), MODES = [['market', '市場'], ['buy', '買入'], ['sell', '賣出']];
const today = () => { const d = new Date(); return new Date(d - d.getTimezoneOffset() * 6e4).toISOString().slice(0, 10); };
const icon = p => `<svg class="i" viewBox="0 0 24 24" aria-hidden="true">${p}</svg>`;

/* ---------- 換算 ---------- */
const amount = () => FX.evaluate(calc.expr);
function valueOf(code) {
  const a = amount(); if (!a) return null;
  return S.fee.on ? FX.convertNet(ctx(), a, S.anchor, code, S.fee) : FX.convert(ctx(), a, S.anchor, code);
}
const shown = code => { const v = valueOf(code); return v ? FX.formatAmount(v, S.places) : '—'; };
function takeOver() { // 使用者開始在新選取的幣別輸入時，才把它變成輸入來源，避免只是點選就產生捨入誤差
  if (S.anchor === S.active) return;
  const v = valueOf(S.active); S.anchor = S.active;
  calc = { expr: v ? v.round(S.places).toString() : '0', fresh: true, error: null };
}
function key(k) { takeOver(); calc = FX.press(calc, k); if (calc.error) toast(calc.error); save(); render(); }

/* ---------- 主畫面 ---------- */
$('pad').innerHTML = [['7'], ['8'], ['9'], ['DEL', 'o', '倒退刪除', icon('<path d="M9 5h11v14H9l-6-7zM12.5 9.5l5 5M17.5 9.5l-5 5"/>')], ['AC', 'ac', '全部清除'], ['4'], ['5'], ['6'], ['*', 'o', '乘', '×'], ['/', 'o', '除', '÷'],
  ['1'], ['2'], ['3'], ['+', 'o', '加'], ['-', 'o', '減', '−'], ['0'], ['00'], ['000'], ['.', '', '小數點'], ['=', 'eq', '等於']]
  .map(([k, c = '', l = k, t = k]) => `<button data-k="${k}" class="${c}" aria-label="${l}">${t}</button>`).join('');
$('pad').onclick = e => { const b = e.target.closest('[data-k]'); if (b) key(b.dataset.k); };
$('quick').innerHTML = [['1千', 1000], ['1萬', 10000], ['10萬', 100000], ['100萬', 1000000]].map(([t, v]) => `<button data-v="${v}">${t}</button>`).join('') + '<button class="line" id="btnShare">LINE 分享</button>';
$('quick').onclick = e => {
  if (e.target.id === 'btnShare') return openShare();
  const v = e.target.dataset.v; if (!v) return;
  S.anchor = S.active; calc = { expr: v, fresh: true, error: null }; save(); render();
};
document.addEventListener('keydown', e => {
  if ($('dlg').open || e.metaKey || e.ctrlKey || e.altKey) return;
  const k = { Backspace: 'DEL', Escape: 'AC', Enter: '=' }[e.key] || e.key;
  if (e.key === 'Enter' && e.target.closest('button')) return;
  if (/^(\d|[.+\-*/=]|DEL|AC)$/.test(k)) { e.preventDefault(); key(k); }
});
function buildCards() {
  $('cards').innerHTML = S.order.map(c => { const m = BY[c]; return `<li data-c="${c}"><button class="cur" aria-label="更換 ${m.zh}"><span class="flag">${m.flag}</span><span><strong>${c}${icon('<path d="M5 9l7 7 7-7"/>')}</strong><em>${m.zh}</em></span></button><button class="val"><div class="amt"><span></span></div><div class="sub"><span></span><span></span></div></button><button class="copy" aria-label="複製 ${m.zh} 金額">${icon('<rect x="8.5" y="8.5" width="12" height="12" rx="2.5"/><path d="M15.5 5.5v-1a1.5 1.5 0 00-1.500-1.500H5A1.500 1.500 0 003.500 4.500V14A1.500 1.500 0 005 15.500h.5"/>')}</button></li>`; }).join('');
  render();
}
function dayPct(code) { if (!hist || code === S.active) return null; return FX.changePct(FX.series(hist.rows, code, S.active, 14, today()).slice(-2)); }
const flat = p => Math.abs(p) < .005, pctText = p => (flat(p) ? '' : p > 0 ? '▲' : '▼') + Math.abs(p).toFixed(2) + '%', pctClass = p => (flat(p) ? '' : p > 0 ? 'up' : 'down');
function render() {
  const a = amount();
  for (const li of $('cards').children) {
    const c = li.dataset.c, on = c === S.active, typing = c === S.anchor, [s1, s2] = li.querySelectorAll('.sub span'), t = li.querySelector('.amt>span');
    li.classList.toggle('on', on);
    const text = typing ? FX.formatExpression(calc.expr) : shown(c);
    t.textContent = text; t.style.transform = '';
    const w = t.parentNode.clientWidth, sw = t.offsetWidth; if (sw > w && sw) t.style.transform = `translateX(${w - sw}px) scale(${w / sw})`;
    li.querySelector('.val').setAttribute('aria-label', `${BY[c].zh} ${text}${on ? '，輸入中' : ''}`);
    s2.textContent = ''; s2.className = '';
    if (on) s1.textContent = typing && /\d[+\-*/]/.test(calc.expr) && a ? '= ' + FX.formatAmount(a, S.places) : '基準貨幣';
    else {
      const r = FX.rate(ctx(), c, S.active);
      s1.textContent = r ? `1 ${c} = ${FX.formatRate(r, 5)} ${S.active}` : '無匯率資料';
      const p = dayPct(c);
      if (S.custom[c] || S.custom[S.active]) { s2.textContent = '自訂'; s2.className = 'down'; }
      else if (r && p !== null && S.mode === 'market') { s2.textContent = pctText(p); s2.className = pctClass(p); s2.title = '最近兩個報價日的漲跌'; if (s1.scrollWidth > s1.clientWidth) s2.textContent = ''; }
    }
  }
  renderStatus(); drawTrend($('trendSide'));
}
const when = d => { if (!d) return ''; const o = { month: 'numeric', day: 'numeric' }; if (!d.dateOnly) Object.assign(o, { hour: '2-digit', minute: '2-digit', hour12: false }); return new Date(d.updated).toLocaleString('zh-TW', o); };
function renderStatus() {
  const el = $('status'), src = data ? `<a href="${esc(data.url)}" target="_blank" rel="noopener">${esc(data.source)}</a>` : '';
  const m = { loading: ['更新中', data ? `${src} ${when(data)}` : '正在取得匯率'], live: ['市場參考', `${src} · ${when(data)} 更新`], offline: ['離線', data ? `沿用 ${when(data)} 的匯率 · ${src}` : ''],
    snapshot: ['非即時', `${when(data)} 的真實匯率存檔 · ${src}`], none: ['無法連線', '尚未取得匯率，連線後請按重新整理'] }[status];
  el.className = 'st' + (status === 'live' || status === 'loading' ? '' : ' off');
  if (S.mode !== 'market') m.splice(0, 2, `銀行${S.mode === 'buy' ? '買入' : '賣出'}`, `自行輸入 · ${new Date(S.bankAt).toLocaleDateString('zh-TW', { month: 'numeric', day: 'numeric' })} 牌價`);
  const bank = Object.keys(S.bank).length ? `<div class="seg mode">${MODES.map(([v, t]) => `<button data-m="${v}" aria-pressed="${v === S.mode}">${t}</button>`).join('')}</div>` : '';
  el.innerHTML = `<i></i><p><b>${m[0]}</b>　${m[1]}</p>${bank}${S.fee.on ? '<span>已扣手續費</span>' : ''}`;
  $('btnRefresh').classList.toggle('spin', status === 'loading');
}

$('status').onclick = e => { const m = e.target.dataset.m; if (m) { S.mode = m; save(); render(); } };
/* ---------- 卡片操作：點選、更換、複製、長按拖曳 ---------- */
let drag = null, suppress = false;
$('cards').onclick = e => {
  if (suppress) { suppress = false; return; }
  const li = e.target.closest('li'); if (!li) return; const c = li.dataset.c;
  if (e.target.closest('.cur')) return openPicker(c);
  if (e.target.closest('.copy')) { const v = valueOf(c); return v ? copy(FX.formatAmount(v, S.places), `已複製 ${c} ${FX.formatAmount(v, S.places)}`) : toast('目前沒有可複製的金額'); }
  S.active = c; if (S.trend === c) S.trend = S.order.find(x => x !== c); save(); render();
};
$('cards').onpointerdown = e => {
  suppress = false; const li = e.target.closest('li'); if (!li || e.button) return;
  drag = { li, y: e.clientY, x: e.clientX, on: false, id: e.pointerId };
  drag.t = setTimeout(() => { if (!drag) return; drag.on = true; li.classList.add('drag'); try { li.setPointerCapture(drag.id); } catch {} navigator.vibrate?.(12); }, 380);
};
$('cards').onpointermove = e => {
  if (!drag) return; const dy = e.clientY - drag.y;
  if (!drag.on) { if (Math.hypot(dy, e.clientX - drag.x) > 9) { clearTimeout(drag.t); drag = null; } return; }
  const { li } = drag, step = li.offsetHeight + parseFloat(getComputedStyle($('cards')).rowGap);
  let d = dy;
  if (d > step / 2 && li.nextElementSibling) { li.nextElementSibling.after(li); drag.y += step; d -= step; }
  else if (d < -step / 2 && li.previousElementSibling) { li.previousElementSibling.before(li); drag.y -= step; d += step; }
  li.style.transform = `translateY(${d}px)`;
};
const drop = () => {
  if (!drag) return; clearTimeout(drag.t);
  if (drag.on) { drag.li.classList.remove('drag'); drag.li.style.transform = ''; S.order = [...$('cards').children].map(l => l.dataset.c); suppress = true; setTimeout(() => suppress = false, 60); save(); }
  drag = null;
};
addEventListener('pointerup', drop); addEventListener('pointercancel', drop);
document.addEventListener('touchmove', e => { if (drag && drag.on) e.preventDefault(); }, { passive: false });
$('cards').oncontextmenu = e => e.preventDefault();

let tt; function toast(m, ms = 2200) { const t = $('toast'); t.textContent = m; t.hidden = false; clearTimeout(tt); tt = setTimeout(() => t.hidden = true, ms); }
async function copy(text, msg) {
  try { await navigator.clipboard.writeText(text); toast(msg); }
  catch { const t = document.createElement('textarea'); t.value = text; ($('dlg').open ? $('dlg') : document.body).append(t); t.select(); const ok = document.execCommand('copy'); t.remove(); toast(ok ? msg : '此瀏覽器不允許複製'); }
}

/* ---------- 匯率更新 ---------- */
async function getJSON(url) {
  const c = new AbortController(), t = setTimeout(() => c.abort(), 9000);
  try { const r = await fetch(url, { signal: c.signal, cache: 'no-cache' }); if (!r.ok) throw new Error('HTTP ' + r.status); return await r.json(); } finally { clearTimeout(t); }
}
const SOURCES = [['https://open.er-api.com/v6/latest/USD', FX.parseErApi], ['https://latest.currency-api.pages.dev/v1/currencies/usd.min.json', FX.parseCurrencyApi], ['https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/usd.min.json', FX.parseCurrencyApi]];
let busy = false;
async function refresh(manual) {
  if (busy) return; busy = true; status = 'loading'; renderStatus();
  let got = null;
  for (const [u, p] of SOURCES) { try { got = p(await getJSON(u)); break; } catch {} }
  if (got) { data = { ...got, fetched: Date.now() }; store.set('rates', data); status = 'live'; }
  else if (SNAP && (!data || data.snapshot || data.updated <= SNAP.rates.updated)) { data = { ...SNAP.rates, snapshot: true }; status = 'snapshot'; }
  else status = data ? 'offline' : 'none';
  busy = false; render();
  if (manual) toast(got ? '匯率已更新' : status === 'snapshot' ? '此預覽頁無法連線，顯示匯率存檔' : '更新失敗，請檢查網路');
  if (got) checkAlerts();
  loadHistory();
}
async function loadHistory() {
  const need = [...new Set(['TWD', ...S.order])].filter(c => c !== 'USD');
  if (hist && hist.day === today() && need.every(c => hist.codes.includes(c))) return;
  histState = 'loading';
  const from = new Date(Date.now() - 372 * 864e5).toISOString().slice(0, 10), url = q => `https://api.frankfurter.dev/v2/rates?base=USD&quotes=${q}&from=${from}`;
  let rows = null;
  try { rows = await getJSON(url(need.join(','))); FX.parseHistory(rows); }
  catch { const all = await Promise.allSettled(need.map(c => getJSON(url(c)))); rows = all.flatMap(r => (r.status === 'fulfilled' && Array.isArray(r.value) ? r.value : [])); }
  if (rows.length) { hist = { day: today(), codes: need, rows: FX.parseHistory(rows) }; store.set('hist', hist); }
  else if (!hist && SNAP && SNAP.hist) hist = { day: '', codes: [], rows: SNAP.hist };
  histState = hist ? '' : 'fail'; render(); if ($('dlg').dataset.v === 'trend' && $('dlg').open) drawTrend($('trendDlg'));
}
addEventListener('online', () => refresh()); addEventListener('offline', () => { if (data && !data.snapshot) { status = 'offline'; renderStatus(); } });
setInterval(() => { if (!document.hidden) refresh(); }, 30 * 6e4);

/* ---------- 走勢圖 ---------- */
let hover = null;
function drawTrend(el) {
  if (!el || !el.offsetParent) return;
  if (!S.order.includes(S.trend) || S.trend === S.active) S.trend = S.order.find(x => x !== S.active);
  const s = hist ? FX.series(hist.rows, S.trend, S.active, S.days, today()) : [], p = FX.changePct(s), last = s[s.length - 1], cur = hover !== null && s[hover] || last;
  const f = v => FX.formatRate(Dec.of(v.toPrecision(12)));
  if (!el.firstChild) {
    el.innerHTML = `<div class="top"><strong></strong><em></em></div><svg class="c" role="img"></svg><p></p><div class="seg" data-s="days"></div><div class="seg" data-s="trend"></div>`;
    el.onclick = e => { const b = e.target.closest('.seg button'); if (!b) return; const k = b.parentNode.dataset.s; S[k] = k === 'days' ? +b.dataset.v : b.dataset.v; hover = null; save(); drawTrend(el); };
    const g = el.querySelector('svg'), mv = e => { const n = +g.dataset.n; if (n < 2) return; const r = g.getBoundingClientRect(); hover = Math.max(0, Math.min(n - 1, Math.round((e.clientX - r.left) / r.width * (n - 1)))); drawTrend(el); };
    g.onpointermove = mv; g.onpointerdown = mv; g.onpointerleave = () => { hover = null; drawTrend(el); };
  }
  const [days, codes] = el.querySelectorAll('.seg'), seg = (list, v) => list.map(([k, t]) => `<button data-v="${k}" aria-pressed="${k === v}">${t}</button>`).join('');
  days.innerHTML = seg([[7, '7 天'], [30, '30 天'], [90, '90 天'], [365, '1 年']], S.days);
  codes.innerHTML = seg(S.order.filter(c => c !== S.active).map(c => [c, c]), S.trend);
  el.querySelector('strong').textContent = cur ? `1 ${S.trend} = ${f(cur.v)} ${S.active}` : `${S.trend} / ${S.active}`;
  const em = el.querySelector('em'); em.textContent = p === null ? '' : pctText(p); em.className = p === null ? '' : pctClass(p);
  const g = el.querySelector('svg'), note = el.querySelector('p'); g.dataset.n = s.length;
  if (s.length < 2) { g.innerHTML = ''; note.textContent = histState === 'loading' ? '走勢載入中…' : hist ? '這個幣別組合沒有歷史資料' : '走勢資料需要連線取得'; return; }
  const W = g.clientWidth, H = g.clientHeight, lo = Math.min(...s.map(x => x.v)), hi = Math.max(...s.map(x => x.v)), sp = hi - lo || hi * .01;
  const X = i => i / (s.length - 1) * (W - 8) + 4, Y = v => 12 + (1 - (v - lo) / sp) * (H - 24), L = s.map((x, i) => `${i ? 'L' : 'M'}${X(i).toFixed(1)} ${Y(x.v).toFixed(1)}`).join('');
  const hi_ = hover !== null && s[hover] ? hover : s.length - 1;
  g.setAttribute('viewBox', `0 0 ${W} ${H}`); g.setAttribute('aria-label', `${S.trend} 對 ${S.active} ${S.days} 天走勢`);
  g.innerHTML = [lo, hi].map(v => `<line x1="0" x2="${W}" y1="${Y(v)}" y2="${Y(v)}" stroke="var(--line)" stroke-dasharray="3 4"/>`).join('') + `<path d="${L}L${X(s.length - 1)} ${H}L${X(0)} ${H}Z" fill="var(--em)" opacity=".13"/><path d="${L}" fill="none" stroke="var(--em)" stroke-width="2.5" stroke-linejoin="round"/>` + (hover !== null ? `<line x1="${X(hi_)}" x2="${X(hi_)}" y1="0" y2="${H}" stroke="var(--mute)"/>` : '') + `<circle cx="${X(hi_)}" cy="${Y(s[hi_].v)}" r="5" fill="var(--em)" stroke="var(--bg)" stroke-width="2"/>`;
  note.textContent = `${cur.d}　最高 ${f(hi)}　最低 ${f(lo)}　來源 Frankfurter 每日參考匯率`;
}

/* ---------- 對話框 ---------- */
const dlg = $('dlg');
function open_(view, title, html) { dlg.dataset.v = view; $('dlgT').textContent = title; $('dlgB').innerHTML = html; $('q').hidden = view !== 'picker'; $('dlgB').onclick = $('dlgB').oninput = $('dlgB').onchange = null; if (!dlg.open) dlg.showModal(); $('dlgB').scrollTop = 0; }
$('dlgX').onclick = () => dlg.close(); dlg.onclick = e => { if (e.target === dlg) dlg.close(); };
dlg.onclose = () => { hover = null; render(); };

function openPicker(old) {
  const norm = s => s.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/臺/g, '台');
  const draw = () => {
    const q = norm($('q').value.trim()), hit = CURRENCIES.filter(c => !q || norm([c.code, c.zh, c.places, c.en, c.countries].join(' ')).includes(q));
    const row = c => `<li><button class="go" data-go="${c.code}"><span class="f">${c.flag}</span><span><b>${c.code}</b>　${c.zh}${S.order.includes(c.code) ? ' <small style="display:inline;color:var(--emt)">使用中</small>' : ''}<small>${c.places.split(' ')[0]} · ${c.en}</small></span></button><button class="star ${S.favs.includes(c.code) ? 'on' : ''}" data-star="${c.code}" aria-label="收藏 ${c.zh}" aria-pressed="${S.favs.includes(c.code)}">${icon('<path d="M12 3.500l2.600 5.400 5.900.8-4.300 4.100 1 5.900L12 16.900l-5.200 2.800 1-5.900L3.500 9.700l5.900-.8z"/>')}</button></li>`;
    const fav = hit.filter(c => S.favs.includes(c.code)), rest = hit.filter(c => !S.favs.includes(c.code));
    $('dlgB').innerHTML = `<ul class="pk">${fav.length ? '<h3>收藏</h3>' + fav.map(row).join('') : ''}${rest.length ? `<h3>${q ? '搜尋結果' : `所有貨幣（共 ${CURRENCIES.length} 種）`}</h3>` + rest.map(row).join('') : ''}</ul>${hit.length ? '' : '<p class="note">找不到符合的貨幣，請試試國家名稱或三碼代號。</p>'}`;
  };
  $('q').value = ''; open_('picker', `更換 ${old} ${BY[old].zh}`, ''); draw(); $('q').oninput = draw;
  $('dlgB').onclick = e => {
    const s = e.target.closest('[data-star]'), g = e.target.closest('[data-go]');
    if (s) { const c = s.dataset.star, y = $('dlgB').scrollTop; S.favs = S.favs.includes(c) ? S.favs.filter(x => x !== c) : [...S.favs, c]; save(); draw(); $('dlgB').scrollTop = y; }
    if (g) { swap(old, g.dataset.go); dlg.close(); }
  };
}
function swap(old, nu) {
  if (old === nu) return;
  const i = S.order.indexOf(old), j = S.order.indexOf(nu);
  if (j >= 0) S.order[j] = old; // 已在畫面上：兩者對調位置
  else { if (S.anchor === old && S.active !== old) takeOver(); if (S.active === old) { takeOver(); S.active = S.anchor = nu; } if (S.trend === old) S.trend = nu; }
  S.order[i] = nu; save(); buildCards(); loadHistory();
}
function shareText() {
  return ['一匯五 OneFX 匯率換算', ...S.order.map(c => `${BY[c].flag} ${c} ${BY[c].zh}　${shown(c)}`), `匯率：${Object.keys(S.custom).some(c => S.order.includes(c)) ? '含自訂匯率' : S.mode === 'market' ? '市場參考' : '銀行' + (S.mode === 'buy' ? '買入' : '賣出') + '（自行輸入牌價）'}${S.fee.on ? '，已扣手續費與匯差' : ''}${S.mode === 'market' ? `｜${data.source}｜${new Date(data.updated).toLocaleDateString('zh-TW')}${status === 'live' ? '' : '（非最新）'}` : ''}`].join('\n');
}
function openShare() {
  if (!data) return toast('尚未取得匯率，無法分享');
  const t = shareText();
  open_('share', '分享換算結果', `<pre>${esc(t)}</pre><a class="big g" target="_blank" rel="noopener" href="https://line.me/R/share?text=${encodeURIComponent(t)}">用 LINE 傳送</a><button class="big" id="cpAll">複製全部文字</button>`);
  $('cpAll').onclick = () => copy(t, '已複製六種貨幣換算結果');
}
$('btnTrend').onclick = () => { open_('trend', '匯率走勢', '<div class="tr" id="trendDlg" style="height:min(420px,60vh)"></div>'); drawTrend($('trendDlg')); if (!hist) loadHistory(); };
$('btnRefresh').onclick = () => refresh(true);

const numOK = v => { const d = Dec.of(v); return d && d.n >= 0n ? d : null; };
$('btnSet').onclick = () => {
  const others = S.order.filter(c => c !== 'TWD');
  open_('set', '設定', `<h3>顯示</h3>
<div class="row"><label for="fP">小數點位數</label><select id="fP">${[0, 1, 2, 3, 4, 5, 6].map(n => `<option ${n === S.places ? 'selected' : ''}>${n}</option>`).join('')}</select></div>
<div class="row"><label for="fT">外觀</label><select id="fT">${[['auto', '跟隨系統'], ['light', '淺色'], ['dark', '深色']].map(([v, t]) => `<option value="${v}" ${v === S.theme ? 'selected' : ''}>${t}</option>`).join('')}</select></div>
<h3>手續費與匯差</h3>
<div class="row"><label for="fOn">套用到主畫面換算</label><input type="checkbox" id="fOn" ${S.fee.on ? 'checked' : ''}></div>
${[['percent', '手續費 %'], ['fixedTWD', '固定手續費（台幣）'], ['spread', '匯差 %']].map(([k, t]) => `<div class="row"><label for="f_${k}">${t}</label><input id="f_${k}" data-fee="${k}" inputmode="decimal" value="${esc(S.fee[k])}"></div>`).join('')}
<p class="note" id="feeOut"></p>
<h3>自訂匯率</h3><p class="note">填入後優先使用你的匯率，清空即恢復市場參考匯率。</p>
${others.map(c => { const r = FX.rate(market(), c, 'TWD'); return `<div class="row"><label for="c_${c}">${BY[c].flag} 1 ${c} = ? TWD</label><input id="c_${c}" data-cus="${c}" inputmode="decimal" value="${esc(S.custom[c] || '')}" placeholder="${r ? FX.formatRate(r) : ''}"></div>`; }).join('')}
<h3>銀行牌價（1 外幣 = ? 台幣）</h3><p class="note">填入往來銀行公布的牌價後，主畫面會出現「市場／買入／賣出」切換。買入是銀行向你買外幣，賣出是銀行賣外幣給你。可參考<a href="https://rate.bot.com.tw/xrt?Lang=zh-TW" target="_blank" rel="noopener">臺灣銀行牌告</a>。</p>
${others.map(c => `<div class="row bank"><span>${BY[c].flag} ${c}</span>${['buy', 'sell'].map(k => `<input id="b_${c}_${k}" data-bank="${c}" data-side="${k}" inputmode="decimal" aria-label="${c} ${k === 'buy' ? '買入' : '賣出'}" placeholder="${k === 'buy' ? '買入' : '賣出'}" value="${esc((S.bank[c] || {})[k] || '')}">`).join('')}</div>`).join('')}
<h3>匯率資料</h3>
<p class="note">${data ? `目前來源：<a href="${esc(data.url)}" target="_blank" rel="noopener">${esc(data.source)}</a>，資料時間 ${new Date(data.updated).toLocaleString('zh-TW')}。` : '尚未取得匯率。'}市場參考匯率每日更新，不是逐秒報價，實際成交以銀行為準。走勢圖來源為 <a href="https://frankfurter.dev" target="_blank" rel="noopener">Frankfurter</a>。</p>

<button class="big" id="reset">恢復預設六種貨幣與設定</button>`);
  const out = () => { const a = amount(), to = S.order.find(c => c !== S.active), from = S.active, v = S.anchor === from ? a : valueOf(from), n = v && FX.convertNet(ctx(), v, from, to, S.fee), g = v && FX.convert(ctx(), v, from, to); $('feeOut').textContent = n && g ? `試算：${FX.formatAmount(v, 2)} ${from} 實際可換 ${FX.formatAmount(n, 2)} ${to}，因費用少 ${FX.formatAmount(g.sub(n), 2)} ${to}。` : ''; };
  out();
  $('dlgB').oninput = $('dlgB').onchange = e => {
    const t = e.target;
    if (t.id === 'fP') S.places = +t.value;
    else if (t.id === 'fT') { S.theme = t.value; theme(); }
    else if (t.id === 'fOn') S.fee.on = t.checked;
    else if (t.dataset.fee) { const d = numOK(t.value || '0'), bad = !d || (t.dataset.fee !== 'fixedTWD' && d.cmp(Dec.of('100')) > 0); t.setAttribute('aria-invalid', bad); if (bad) return toast('請輸入正確的數字'); S.fee[t.dataset.fee] = t.value || '0'; }
    else if (t.dataset.cus) { const d = t.value && numOK(t.value); if (t.value && (!d || d.zero)) { if (e.type === 'change') toast('匯率必須大於 0'); delete S.custom[t.dataset.cus]; } else if (t.value) S.custom[t.dataset.cus] = t.value; else delete S.custom[t.dataset.cus]; }
    else if (t.dataset.bank) {
      const c = t.dataset.bank, d = t.value && numOK(t.value); if (t.value && (!d || d.zero)) { if (e.type === 'change') toast('牌價必須大於 0'); }
      const b = { ...S.bank[c] }; if (d && !d.zero) b[t.dataset.side] = t.value; else delete b[t.dataset.side];
      if (b.buy || b.sell) S.bank[c] = b; else delete S.bank[c];
      S.bankAt = Date.now(); if (!Object.keys(S.bank).length) S.mode = 'market';
    }
    save(); out(); render();
  };
  $('reset').onclick = () => { const keep = { alerts: S.alerts }; Object.assign(S, structuredClone(DEFAULTS), keep); calc = { expr: S.expr, fresh: true, error: null }; theme(); save(); buildCards(); dlg.close(); toast('已恢復預設'); };
};
/* ---------- 到價提醒 ---------- */
$('btnAlert').onclick = () => {
  const opts = v => S.order.map(c => `<option ${c === v ? 'selected' : ''}>${c}</option>`).join(''), from = S.order.find(c => c !== S.active);
  const draw = () => {
    open_('alert', '到價通知', `<div class="row"><label for="aF">幣別</label><select id="aF">${opts(from)}</select></div><div class="row"><label for="aT">計價貨幣</label><select id="aT">${opts(S.active)}</select></div>
<div class="row"><label for="aD">條件</label><select id="aD"><option value="ge">漲到（含）以上</option><option value="le">跌到（含）以下</option></select></div><div class="row"><label for="aR">目標匯率</label><input id="aR" inputmode="decimal"></div><p class="note" id="aN"></p><button class="big" id="aAdd">新增通知</button>
<h3>已設定</h3>${S.alerts.length ? S.alerts.map((a, i) => `<div class="row"><span>1 ${esc(a.from)} ${a.dir === 'ge' ? '≥' : '≤'} ${esc(a.target)} ${esc(a.to)}<small class="note" style="display:block;margin:0">${a.hit ? '已到價 ' + new Date(a.hit).toLocaleString('zh-TW') : '監看中'}</small></span><button class="del" data-i="${i}">刪除</button></div>`).join('') : '<p class="note">還沒有設定任何通知。</p>'}
<p class="note">網頁版只在頁面開啟時檢查並顯示提醒；iOS App 會在背景定時檢查並發送系統通知。</p>`);
    const cur = () => { const r = FX.rate(market(), $('aF').value, $('aT').value); $('aN').textContent = r && $('aF').value !== $('aT').value ? `目前 1 ${$('aF').value} = ${FX.formatRate(r)} ${$('aT').value}` : '請選擇兩種不同的貨幣'; };
    cur(); $('dlgB').onchange = cur;
    $('aAdd').onclick = () => { const d = numOK($('aR').value); if (!d || d.zero || $('aF').value === $('aT').value) return toast('請選兩種貨幣並輸入大於 0 的匯率'); S.alerts.push({ from: $('aF').value, to: $('aT').value, dir: $('aD').value, target: d.toString() }); save(); draw(); if (status === 'live') checkAlerts(); };
    $('dlgB').onclick = e => { const i = e.target.dataset.i; if (i !== undefined) { S.alerts.splice(+i, 1); save(); draw(); } };
  };
  draw();
};
function checkAlerts() {
  const msg = [];
  for (const a of S.alerts) { if (a.hit) continue; const r = FX.rate(market(), a.from, a.to); if (!r) continue; const c = r.cmp(Dec.of(a.target)); if (a.dir === 'ge' ? c >= 0 : c <= 0) { a.hit = Date.now(); msg.push(`1 ${a.from} = ${FX.formatRate(r)} ${a.to}`); } }
  if (msg.length) { save(); toast('到價通知：' + msg.join('、'), 8000); }
}
const theme = () => { const r = document.documentElement; if (S.theme !== 'auto') r.dataset.theme = S.theme; else if (r.dataset.own) delete r.dataset.theme; if (S.theme !== 'auto') r.dataset.own = 1; else delete r.dataset.own; };
theme(); buildCards(); new ResizeObserver(() => render()).observe($('cards')); refresh();
}

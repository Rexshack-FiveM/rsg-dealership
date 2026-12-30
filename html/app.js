(() => {
'use strict';
const app = document.getElementById('app');
let T = {}, S = null, tab = 'showroom', A = null, previewing = null;
const F = { q: '', cls: '', sort: 'name', stocked: false };

const t = (k, ...a) => { let s = T[k] || k, i = 0; return s.replace(/%s/g, () => (a[i] !== undefined ? a[i++] : '')); };
const h = (tag, attrs, ...kids) => {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (k === 'class') e.className = v; else if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
    else if (v === true) e.setAttribute(k, ''); else if (v !== false && v != null) e.setAttribute(k, v);
  }
  for (const c of kids.flat()) if (c != null && c !== false) e.append(c.nodeType ? c : document.createTextNode(String(c)));
  return e;
};
const NS = 'http://www.w3.org/2000/svg';
const ICONS = {
  search: 'M11 19a8 8 0 1 1 0-16 8 8 0 0 1 0 16zM21 21l-4.3-4.3', fuel: 'M4 21V5a2 2 0 0 1 2-2h6a2 2 0 0 1 2 2v16M3 21h12M14 9h2a2 2 0 0 1 2 2v5a1.5 1.5 0 0 0 3 0V8l-3-3',
  wrench: 'M14.7 6.3a4 4 0 0 0-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 0 0 5.4-5.4l-2.4 2.4-2.6-.6-.6-2.6z', eye: 'M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z',
  car: 'M5 17h14M3 13l2-6a2 2 0 0 1 2-1.4h10A2 2 0 0 1 19 7l2 6v4a1 1 0 0 1-1 1h-2v-2H6v2H4a1 1 0 0 1-1-1zM7 13h.01M17 13h.01',
  wallet: 'M3 7a2 2 0 0 1 2-2h13v4M3 7v10a2 2 0 0 0 2 2h14a1 1 0 0 0 1-1V9a1 1 0 0 0-1-1H5a2 2 0 0 1-2-2zM16 14h.01', clock: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 7v5l3 2',
  lock: 'M6 11V8a6 6 0 0 1 12 0v3M5 11h14v10H5z', truck: 'M2 6h12v10H2zM14 9h4l3 3v4h-7M6 19a2 2 0 1 0 0-4 2 2 0 0 0 0 4zM17 19a2 2 0 1 0 0-4 2 2 0 0 0 0 4z',
  x: 'M6 6l12 12M18 6L6 18', dollar: 'M12 2v20M17 6H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6', box: 'M21 8l-9-5-9 5v8l9 5 9-5zM3 8l9 5 9-5M12 13v8',
};
const ico = (n, size = 16) => {
  const s = document.createElementNS(NS, 'svg');
  for (const [k, v] of Object.entries({ viewBox: '0 0 24 24', width: size, height: size, fill: 'none', stroke: 'currentColor', 'stroke-width': 1.8, 'stroke-linecap': 'round', 'stroke-linejoin': 'round', 'aria-hidden': 'true' })) s.setAttribute(k, v);
  const p = document.createElementNS(NS, 'path'); p.setAttribute('d', ICONS[n] || ''); s.append(p); return s;
};
const post = (name, body) => fetch('https://' + GetParentResourceName() + '/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).then(r => r.json()).catch(() => ({ ok: false, err: 'err_generic' }));
const money = n => '$' + Math.floor(n || 0).toLocaleString('en-US');
const cap = s => (s || '').charAt(0).toUpperCase() + (s || '').slice(1);
const toast = (msg, err) => { const e = h('div', { class: 'toast' + (err ? ' err' : '') }, msg); document.getElementById('toasts').append(e); setTimeout(() => e.remove(), 3500); };
const dur = s => { s = Math.max(0, Math.floor(s)); const d = Math.floor(s / 86400), hr = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60); return d ? d + 'd ' + hr + 'h' : hr ? hr + 'h ' + m + 'm' : m + 'm'; };
const meter = (pct, kind) => h('div', { class: 'meter ' + (kind || '') }, h('i', { style: 'width:' + Math.max(0, Math.min(100, pct)) + '%' }));
const pill = (txt, kind) => h('span', { class: 'pill ' + (kind || '') }, txt);

const act = async (name, body, okMsg) => {
  const r = await post(name, body);
  if (!r.ok) { toast(t(r.err || 'err_generic'), true); return false; }
  if (okMsg) toast(okMsg);
  if (r.vehicles) S = r; else if (r.stock && r.shipments) A = r;
  else if (name !== 'admin' && name !== 'adminImport' && name !== 'adminFunds') {
    // the server only answered ok (a purchase, for example): fetch the new state so My cars and the balance are current
    const fresh = await post('state');
    if (fresh && fresh.ok && fresh.vehicles) S = fresh;
  }
  render(); return true;
};
const modal = (title, sub, body, buttons) => {
  const bg = h('div', { class: 'modalbg' }, h('div', { class: 'modal', role: 'dialog', 'aria-label': title },
    h('div', { class: 'mhead' }, h('div', null, h('h2', null, title), sub ? h('div', { class: 'mut' }, sub) : null)), body, h('div', { class: 'mfoot' }, buttons)));
  document.body.append(bg); return () => bg.remove();
};

/* ---------- finance ---------- */
function quote(price, pct, ti) {
  if (pct >= 100) return { deposit: price, financed: 0, n: 0, instalment: 0, total: price, rate: 0 };
  const term = S.terms[ti], deposit = Math.ceil(price * pct / 100), fin = price - deposit;
  const inst = Math.ceil(Math.ceil(fin * (1 + term.rate / 100)) / term.n);
  return { deposit, financed: fin, n: term.n, rate: term.rate, instalment: inst, total: deposit + inst * term.n };
}
function chips(items, get, set) {
  const wrap = h('div', { class: 'chips' });
  const draw = () => wrap.replaceChildren(...items.map((it, i) => h('button', { class: 'chip' + (get() === i ? ' on' : ''), type: 'button', onclick: () => { set(i); draw(); } }, it)));
  draw(); return wrap;
}
function financeModal(v) {
  let di = Math.min(1, S.deposits.length - 1), ti = 0;
  const sum = h('div', { class: 'sum' });
  const canPay = d => S.cash >= d || S.bank >= d;
  const go = h('button', { class: 'btn pri', onclick: async () => { go.disabled = true; if (await act('buy', { model: v.model, pct: S.deposits[di], term: ti + 1 }, t('confirm'))) close(); else go.disabled = false; } }, t('buy'));
  const upd = () => {
    const p = S.deposits[di], q = quote(v.price, p, ti);
    termWrap.classList.toggle('dim', p >= 100);
    sum.replaceChildren(...[
      h('div', { class: 'big' }, q.n ? h('span', null, q.n + ' × ', h('b', null, money(q.instalment))) : h('b', null, money(q.total)), q.n ? h('small', null, t('every') + ' ' + S.hours + 'h') : null),
      h('div', { class: 'line' }, h('span', null, t('deposit')), h('b', { class: canPay(q.deposit) ? '' : 'bad' }, money(q.deposit))),
      q.n ? h('div', { class: 'line' }, h('span', null, t('financed')), h('b', null, money(q.financed))) : null,
      q.n ? h('div', { class: 'line' }, h('span', null, t('interest')), h('b', null, q.rate + '%')) : null,
      h('div', { class: 'line total' }, h('span', null, t('total')), h('b', null, money(q.total)))].filter(Boolean));
    go.disabled = !canPay(q.deposit);
  };
  const depWrap = chips(S.deposits.map(p => p >= 100 ? t('pay_in_full') : p + '%'), () => di, i => { di = i; upd(); });
  const termWrap = chips(S.terms.map(x => x.n + ' × · ' + x.rate + '%'), () => ti, i => { ti = i; upd(); });
  let close;
  close = modal(v.label, money(v.price),
    h('div', { class: 'mbody' }, h('label', { class: 'lbl' }, t('deposit')), depWrap, h('label', { class: 'lbl' }, t('term')), termWrap, sum),
    [h('button', { class: 'btn', onclick: () => close() }, t('cancel')), go]);
  upd();
}

/* ---------- showroom ---------- */
function toolbar(onChange) {
  const classes = [...new Set(S.vehicles.map(v => v.class))].sort();
  const q = h('input', { type: 'search', placeholder: t('search'), value: F.q, 'aria-label': t('search'), oninput: e => { F.q = e.target.value; onChange(); } });
  const sort = h('select', { 'aria-label': t('sort_name'), onchange: e => { F.sort = e.target.value; onChange(); } },
    [['name', 'sort_name'], ['low', 'sort_price_low'], ['high', 'sort_price_high']].map(([v, k]) => h('option', { value: v, selected: F.sort === v }, t(k))));
  const cls = h('div', { class: 'chips' });
  const drawCls = () => cls.replaceChildren(...['', ...classes].map(c => h('button', { class: 'chip' + (F.cls === c ? ' on' : ''), type: 'button', onclick: () => { F.cls = c; drawCls(); onChange(); } }, c ? cap(c) : t('all_classes'))));
  drawCls();
  const only = h('label', { class: 'toggle' }, h('input', { type: 'checkbox', checked: F.stocked, onchange: e => { F.stocked = e.target.checked; onChange(); } }), h('span', null, t('only_in_stock')));
  return h('div', { class: 'toolbar' }, h('div', { class: 'search' }, ico('search'), q), cls, h('div', { class: 'grow' }), only, sort);
}
function card(v) {
  const stocked = v.stock > 0, low = stocked && v.stock <= 1;
  return h('article', { class: 'card' + (stocked ? '' : ' soldout') },
    h('div', { class: 'thumb' },
      v.image ? h('img', { src: v.image, alt: v.label, loading: 'lazy', onerror: e => e.target.remove() }) : null,
      h('span', { class: 'cls' }, cap(v.class)),
      h('span', { class: 'stk ' + (stocked ? (low ? 'warn' : 'ok') : 'bad') }, stocked ? (low ? t('low_stock') : t('in_stock') + ' · ' + v.stock) : t('out_of_stock'))),
    h('div', { class: 'cbody' },
      h('h3', null, v.label),
      h('div', { class: 'price' }, money(v.price), v.was ? h('small', { class: 'mut' }, '  ' + t('coupon_off', S.coupon) + ' · ' + money(v.was)) : null),
      meter(100 * v.stock / Math.max(1, v.max), stocked ? (low ? 'warn' : '') : 'bad'),
      h('div', { class: 'mut small' }, ico('truck', 13), ' ', v.eta != null ? t('arriving') + ' ' + dur(v.eta) : (stocked ? v.stock + ' / ' + v.max : t('no_import')))),
    h('div', { class: 'cfoot' },
      h('button', { class: 'btn', onclick: () => { previewing = v; post('preview', { model: v.model }); } }, ico('eye'), t('preview')),
      h('button', { class: 'btn pri', disabled: !stocked, onclick: () => financeModal(v) }, t('buy'))));
}
function showroom() {
  const grid = h('div', { class: 'grid' });
  const draw = () => {
    const q = F.q.trim().toLowerCase();
    let list = S.vehicles.filter(v => (!F.cls || v.class === F.cls) && (!F.stocked || v.stock > 0) && (!q || (v.label + ' ' + v.model + ' ' + v.class).toLowerCase().includes(q)));
    list = list.slice().sort((a, b) => F.sort === 'low' ? a.price - b.price : F.sort === 'high' ? b.price - a.price : a.label.localeCompare(b.label));
    grid.replaceChildren(...(list.length ? list.map(card) : [h('div', { class: 'empty' }, ico('car', 28), h('div', null, t('none')))]));
  };
  const wrap = h('div', null, toolbar(draw), grid);
  draw(); return wrap;
}

/* ---------- my cars ---------- */
function tile(icon, label, value) { return h('div', { class: 'tile' }, h('div', { class: 'ti' }, ico(icon, 18)), h('div', null, h('div', { class: 'mut small' }, label), h('div', { class: 'tv' }, value))); }
function mine() {
  if (!S.mine.length) return h('div', { class: 'empty' }, ico('car', 28), h('div', null, t('none')));
  const fin = S.mine.filter(m => m.status === 'financed');
  const next = fin.length ? Math.min(...fin.map(m => m.nextIn ?? 1e9)) : null;
  const tiles = h('div', { class: 'tiles' }, tile('car', t('cars_label'), S.mine.length), tile('wallet', t('balance_label'), money(fin.reduce((a, m) => a + m.balance, 0))), tile('clock', t('next_due'), next != null && next < 1e9 ? dur(next) : '-'));
  const list = h('div', { class: 'list' }, S.mine.map(m => {
    const owned = m.status === 'owned';
    return h('article', { class: 'mcar' },
      h('div', { class: 'mhd' }, h('div', null, h('h3', null, m.label), h('span', { class: 'plate' }, m.plate)),
        h('div', { class: 'row' }, m.out ? pill(t('out_label'), 'info') : pill(m.here ? t('where_dealer') : t('where_' + m.where.kind, m.where.label || ''), 'info'), m.locked ? pill(t('locked'), 'info') : null, pill(t('status_' + m.status), owned ? 'ok' : (m.missed ? 'warn' : 'info')))),
      !owned ? h('div', { class: 'prog' }, h('div', { class: 'row between small' }, h('span', { class: 'mut' }, t('paid_label') + ' ' + m.paid + ' / ' + m.terms), h('span', null, m.left + ' × ' + money(m.instalment))), meter(100 * m.paid / Math.max(1, m.terms))) : null,
      m.missed ? h('div', { class: 'warnbox' }, t('missed_label') + ' ' + m.missed + ' / ' + S.maxMissed) : null,
      h('div', { class: 'stats' },
        h('div', null, h('div', { class: 'mut small' }, ico('fuel', 13), ' ', t('fuel_col')), meter(m.fuel, m.fuel < 15 ? 'bad' : ''), h('b', { class: 'small' }, m.fuel + '%')),
        h('div', null, h('div', { class: 'mut small' }, ico('wrench', 13), ' ', t('condition_col')), meter(m.health, m.health < 50 ? 'bad' : m.health < 80 ? 'warn' : ''), h('b', { class: 'small' }, m.health + '%')),
        !owned ? h('div', null, h('div', { class: 'mut small' }, ico('clock', 13), ' ', t('next_due')), h('b', null, m.nextIn != null ? dur(m.nextIn) : '-'), h('div', { class: 'mut small' }, t('remaining') + ' ' + money(m.balance))) : null),
      h('div', { class: 'mfoot2' },
        m.out ? h('button', { class: 'btn', onclick: () => act('returnCar', { id: m.id }, t('returned')) }, t('return_car')) : m.here ? h('button', { class: 'btn pri', onclick: () => act('collect', { id: m.id }) }, t('collect')) : h('span', { class: 'mut small' }, t('stored_elsewhere')),
        !m.out && m.repair > 0 ? h('button', { class: 'btn', onclick: () => act('repair', { id: m.id }) }, ico('wrench'), t('repair') + ' ' + money(m.repair)) : null,
        h('div', { class: 'grow' }),
        !owned ? [h('button', { class: 'btn', onclick: () => act('payNow', { id: m.id }) }, t('pay_now')), h('button', { class: 'btn', onclick: () => act('settle', { id: m.id }) }, t('settle'))] : null));
  }));
  return h('div', null, tiles, list);
}

/* ---------- imports (staff) ---------- */
async function imports() {
  if (!A) { const r = await post('admin'); if (!r.ok) return h('div', { class: 'empty' }, h('div', null, t(r.err))); A = r; }
  const model = h('select', null, A.stock.map(s => h('option', { value: s.model }, s.label)));
  const qty = h('input', { type: 'number', min: 1, max: 50, value: 1 }), min = h('input', { type: 'number', min: 1, placeholder: t('minutes') });
  const fund = h('input', { type: 'number', placeholder: '+ / −' });
  return h('div', { class: 'cols' },
    h('div', { class: 'panel' }, h('h3', null, t('funds')), h('div', { class: 'price' }, money(A.funds)), h('label', { class: 'lbl' }, t('funds')), fund,
      h('button', { class: 'btn pri', onclick: () => fund.value && act('adminFunds', { delta: +fund.value }) }, t('confirm'))),
    h('div', { class: 'panel' }, h('h3', null, t('order_import')), h('label', { class: 'lbl' }, t('model')), model, h('label', { class: 'lbl' }, t('quantity')), qty, h('label', { class: 'lbl' }, t('minutes')), min,
      h('button', { class: 'btn pri', onclick: () => act('adminImport', { model: model.value, qty: +qty.value, minutes: min.value ? +min.value : null }) }, t('order'))),
    h('div', { class: 'panel' }, h('h3', null, t('shipments')),
      A.shipments.length ? A.shipments.map(s => h('div', { class: 'line' }, h('span', null, s.qty + ' × ' + s.label), h('b', null, dur(s.eta)))) : h('div', { class: 'mut' }, t('none'))),
    h('div', { class: 'panel wide' }, h('h3', null, t('tab_imports')),
      h('table', null, h('tbody', null, A.stock.map(s => h('tr', null, h('td', null, s.label), h('td', null, s.stock + ' / ' + s.max), h('td', { class: 'r' }, money(s.price)))))))); 
}

/* ---------- frame ---------- */
async function render() {
  if (!S) return;
  const tabs = [['showroom', t('tab_showroom'), 'car'], ['mine', t('tab_mine'), 'wallet']];
  if (S.admin) tabs.push(['imports', t('tab_imports'), 'box']);
  const body = h('main');
  app.replaceChildren(
    h('header', null,
      h('div', { class: 'logo' }, ico('car', 22)),
      h('div', { class: 'grow' }, h('h1', null, S.dealer), h('div', { class: 'mut small' }, t('tagline'))),
      h('div', { class: 'bal' }, ico('dollar', 15), h('span', null, t('cash')), h('b', null, money(S.cash))),
      h('div', { class: 'bal' }, ico('wallet', 15), h('span', null, t('bank')), h('b', null, money(S.bank))),
      h('button', { class: 'iconbtn', 'aria-label': t('close'), onclick: () => post('close') }, ico('x', 18))),
    h('nav', null, tabs.map(([k, l, ic]) => h('button', { class: 'tab' + (tab === k ? ' on' : ''), onclick: () => { tab = k; A = null; render(); } }, ico(ic), l))), body);
  const el = tab === 'showroom' ? showroom() : tab === 'mine' ? mine() : await imports();
  body.append(el);
}

/* ---------- preview bar ---------- */
const bar = h('div', { class: 'previewbar hidden' });
document.body.append(bar);
let drag = false, acc = { dx: 0, dy: 0, zoom: 0 };
setInterval(() => { if (previewing && (acc.dx || acc.dy || acc.zoom)) { post('previewMove', acc); acc = { dx: 0, dy: 0, zoom: 0 }; } }, 50);
document.addEventListener('mousedown', e => { if (previewing && !e.target.closest('button')) drag = true; });
document.addEventListener('mouseup', () => { drag = false; });
document.addEventListener('mousemove', e => { if (previewing && drag) { acc.dx += e.movementX; acc.dy += e.movementY; } });
document.addEventListener('wheel', e => { if (previewing) acc.zoom += Math.sign(e.deltaY); });
const endPreview = () => { const v = previewing; previewing = null; post('previewEnd'); return v; };

/* ---------- a car from one player to another ---------- */
let sale = null; // { page, data, box, busy } while a window is open
const endSale = () => { if (sale) { sale.box.remove(); sale = null; } };
async function sendSale(name, body) {
  const s = sale;
  if (!s || s.busy) return null;
  s.busy = true; s.box.classList.add('dim');
  const r = await post(name, body);
  s.busy = false; s.box.classList.remove('dim');
  if (sale === s && !r.ok) toast(t(r.err || 'err_generic'), true);
  return sale === s ? r : null;
}
const saleCar = d => h('div', { class: 'row between' }, h('b', null, d.label), h('span', { class: 'plate' }, d.plate));
const saleWindow = (title, body, buttons) => { const box = h('div', { class: 'modalbg' }, h('div', { class: 'modal', role: 'dialog', 'aria-label': title }, h('div', { class: 'mhead' }, h('h2', null, title)), h('div', { class: 'mbody' }, body), h('div', { class: 'mfoot' }, buttons))); document.body.append(box); return box; };
function sellWindow(d) {
  let buyer = d.people.length === 1 ? d.people[0].id : null, gift = false;
  const people = h('div', { class: 'chips' }), amount = h('div', { class: 'field' }), note = h('div', { class: 'mut small' });
  const price = h('input', { type: 'text', inputmode: 'numeric', id: 'sale-price', maxlength: 9, autocomplete: 'off', placeholder: '$',
    oninput: () => { price.value = price.value.replace(/[^0-9]/g, ''); upd(); }, onfocus: () => post('saleTyping', { on: true }), onblur: () => post('saleTyping', { on: false }) });
  const value = () => gift ? 0 : parseInt(price.value, 10) || 0;
  const go = h('button', { class: 'btn pri', onclick: () => sendSale('saleOffer', { buyer, price: value() }) }, t('sale_ask'));
  const upd = () => {
    amount.classList.toggle('hidden', gift);
    const over = value() > d.max;
    note.textContent = gift ? t('sale_gift_note') : over ? t('sale_max', money(d.max)) : value() > 0 ? money(value()) : d.list ? t('sale_list', money(d.list)) : '';
    go.disabled = buyer == null || over || (!gift && value() < 1);
  };
  const drawPeople = () => people.replaceChildren(...(d.people.length ? d.people.map(p => h('button', { class: 'chip' + (buyer === p.id ? ' on' : ''), type: 'button', 'aria-pressed': String(buyer === p.id), onclick: () => { buyer = p.id; drawPeople(); upd(); } }, p.name + ' (' + p.id + ')')) : [h('span', { class: 'mut small' }, t('sale_nobody'))]));
  const again = h('button', { class: 'btn', onclick: async () => {
    const r = await sendSale('saleInfo');
    if (!r || !r.ok) return;
    d.people = r.people;
    if (!d.people.some(p => p.id === buyer)) buyer = d.people.length === 1 ? d.people[0].id : null;
    drawPeople(); upd();
  } }, t('sale_refresh'));
  amount.append(h('label', { class: 'lbl', for: 'sale-price' }, t('sale_price')), price);
  drawPeople();
  const box = saleWindow(t('sale_title'), [saleCar(d), h('div', { class: 'row between' }, h('span', { class: 'lbl' }, t('sale_who')), again), people,
    h('span', { class: 'lbl' }, t('sale_how')), chips([t('sale_sell'), t('sale_give')], () => gift ? 1 : 0, i => { gift = i === 1; upd(); }), amount, note, h('div', { class: 'warnbox' }, t('sale_trunk'))],
    [h('button', { class: 'btn', onclick: () => post('saleClose') }, t('cancel')), go]);
  upd();
  return box;
}
function offerWindow(d) {
  const pay = account => sendSale('saleAnswer', { account });
  const total = d.price + d.fee, no = h('button', { class: 'btn', onclick: () => post('saleClose') }, t('sale_no'));
  const box = saleWindow(t(d.price ? 'sale_offer' : 'sale_offer_gift', d.seller), [saleCar(d),
    h('div', { class: 'stats' }, h('div', null, h('div', { class: 'mut small' }, t('fuel_col')), meter(d.fuel, d.fuel < 15 ? 'bad' : ''), h('b', { class: 'small' }, d.fuel + '%')),
      h('div', null, h('div', { class: 'mut small' }, t('condition_col')), meter(d.health, d.health < 50 ? 'bad' : d.health < 80 ? 'warn' : ''), h('b', { class: 'small' }, d.health + '%'))),
    h('div', { class: 'sum' }, h('div', { class: 'big' }, h('b', null, d.price ? money(d.price) : t('sale_free'))),
      d.fee ? h('div', { class: 'line' }, h('span', null, t('sale_fee')), h('b', null, money(d.fee))) : null,
      d.price ? h('div', { class: 'line' }, h('span', null, t('bank')), h('b', { class: d.bank < total ? 'bad' : '' }, money(d.bank))) : null,
      d.price ? h('div', { class: 'line' }, h('span', null, t('cash')), h('b', { class: d.cash < d.price ? 'bad' : '' }, money(d.cash))) : null)],
    d.price ? [no, h('button', { class: 'btn pri', onclick: () => pay('cash') }, t('sale_pay_cash', money(d.price))), h('button', { class: 'btn pri', onclick: () => pay('bank') }, t('sale_pay_bank', money(total)))]
      : [no, h('button', { class: 'btn pri', onclick: () => pay('cash') }, t('sale_take'))]);
  no.focus(); // so a stray Enter buys nothing
  return box;
}

window.addEventListener('message', e => {
  const d = e.data;
  if (d.action === 'openSale') { endSale(); T = d.labels || {}; sale = { page: d.page, busy: false }; sale.box = d.page === 'sell' ? sellWindow(d.data) : offerWindow(d.data); return; }
  if (d.action === 'closeSale') { endSale(); return; }
  if (d.action === 'preview') {
    if (d.on && previewing) {
      app.classList.add('hidden');
      const v = previewing;
      bar.replaceChildren(h('div', { class: 'grow' }, h('b', null, v.label), h('div', { class: 'mut small' }, money(v.price) + '  ·  ' + t('preview_hint'))),
        h('button', { class: 'btn', onclick: endPreview }, t('back')),
        h('button', { class: 'btn pri', disabled: v.stock < 1, onclick: () => { const x = endPreview(); setTimeout(() => financeModal(x), 50); } }, t('buy')));
      bar.classList.remove('hidden');
    } else { bar.classList.add('hidden'); previewing = null; if (S) app.classList.remove('hidden'); }
    return;
  }
  if (d.action === 'show') { T = d.labels || {}; S = d.data; tab = 'showroom'; A = null; app.classList.remove('hidden'); render(); }
  else if (d.action === 'hide') { app.classList.add('hidden'); bar.classList.add('hidden'); previewing = null; drag = false; document.querySelectorAll('.modalbg').forEach(x => x.remove()); S = null; }
});
document.addEventListener('keydown', e => { if (e.key === 'Escape') { if (sale) post('saleClose'); else if (previewing) endPreview(); else post('close'); } });
})();

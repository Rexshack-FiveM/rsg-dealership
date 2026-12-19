(() => {
'use strict';
const app = document.getElementById('app');
let T = {}, S = null, tab = 'showroom', A = null;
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
const post = (name, body) => fetch('https://' + GetParentResourceName() + '/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).then(r => r.json()).catch(() => ({ ok: false, err: 'err_generic' }));
const money = n => '$' + Math.floor(n || 0).toLocaleString('en-US');
const toast = (msg, err) => { const e = h('div', { class: 'toast' + (err ? ' err' : '') }, msg); document.getElementById('toasts').append(e); setTimeout(() => e.remove(), 3500); };
const dur = s => { s = Math.max(0, Math.floor(s)); const d = Math.floor(s / 86400), hr = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60); return d ? d + 'd ' + hr + 'h' : hr ? hr + 'h ' + m + 'm' : m + 'm'; };
const act = async (name, body, okMsg) => {
  const r = await post(name, body);
  if (!r.ok) { toast(t(r.err || 'err_generic'), true); return false; }
  if (okMsg) toast(okMsg);
  if (r.vehicles) S = r; else if (r.stock && r.shipments) A = r;
  render(); return true;
};
const modal = (title, body, buttons) => {
  const bg = h('div', { class: 'modalbg' }, h('div', { class: 'modal', role: 'dialog' }, h('h2', null, title), body, h('div', { class: 'row' }, buttons)));
  document.body.append(bg); return () => bg.remove();
};

function quote(price, pct, ti) {
  if (pct >= 100) return { deposit: price, n: 0, instalment: 0, total: price };
  const term = S.terms[ti], deposit = Math.ceil(price * pct / 100), fin = price - deposit;
  const inst = Math.ceil(Math.ceil(fin * (1 + term.rate / 100)) / term.n);
  return { deposit, n: term.n, rate: term.rate, instalment: inst, total: deposit + inst * term.n };
}

function financeModal(v) {
  const pct = h('select', null, S.deposits.map(p => h('option', { value: p }, p >= 100 ? t('pay_in_full') : p + '%')));
  const term = h('select', null, S.terms.map((x, i) => h('option', { value: i }, x.n + ' × (' + x.rate + '%)')));
  const sum = h('div', { class: 'sum' });
  const upd = () => {
    const p = +pct.value, q = quote(v.price, p, +term.value);
    term.disabled = p >= 100;
    sum.replaceChildren(
      h('div', null, h('span', null, t('deposit')), h('b', null, money(q.deposit))),
      q.n ? h('div', null, h('span', null, t('instalments')), h('b', null, q.n + ' × ' + money(q.instalment))) : null,
      h('div', null, h('span', null, t('total')), h('b', null, money(q.total))));
  };
  pct.addEventListener('change', upd); term.addEventListener('change', upd); upd();
  let close;
  const go = h('button', { class: 'pri', onclick: async () => { go.disabled = true; if (await act('buy', { model: v.model, pct: +pct.value, term: +term.value + 1 }, t('confirm'))) close(); else go.disabled = false; } }, t('buy'));
  close = modal(v.label, h('div', { class: 'row' }, h('label', { class: 'grow' }, t('deposit'), pct), h('label', { class: 'grow' }, t('term'), term), sum),
    [go, h('button', { onclick: () => close() }, t('cancel'))]);
}

function showroom() {
  return h('div', { class: 'grid' }, S.vehicles.map(v => {
    const stocked = v.stock > 0;
    return h('div', { class: 'card' },
      h('div', { class: 'row' }, h('h3', { class: 'grow' }, v.label), h('span', { class: 'tag' }, v.class)),
      h('div', { class: 'price' }, money(v.price)),
      h('div', { class: 'bar' }, h('i', { style: 'width:' + Math.round(100 * v.stock / Math.max(1, v.max)) + '%' })),
      h('div', { class: 'row' }, h('span', { class: 'tag ' + (stocked ? 'ok' : 'bad') }, stocked ? t('in_stock') + ': ' + v.stock : t('out_of_stock')),
        v.eta != null ? h('span', { class: 'mut' }, t('arriving') + ' ' + dur(v.eta)) : (!stocked ? h('span', { class: 'mut' }, t('no_import')) : null)),
      h('button', { class: 'pri', disabled: !stocked, onclick: () => financeModal(v) }, t('buy')));
  }));
}

function mine() {
  if (!S.mine.length) return h('div', { class: 'mut' }, t('none'));
  return h('table', null, h('thead', null, h('tr', null, [t('model'), t('plate'), t('status'), t('fuel_col'), t('condition_col'), t('remaining'), t('next_due'), ''].map(x => h('th', null, x)))),
    h('tbody', null, S.mine.map(m => h('tr', null,
      h('td', null, m.label), h('td', null, m.plate),
      h('td', null, h('span', { class: 'tag ' + (m.status === 'owned' ? 'ok' : m.missed ? 'warn' : '') }, t('status_' + m.status)), m.missed ? h('span', { class: 'mut' }, ' ' + t('missed_label') + ' ' + m.missed + '/' + S.maxMissed) : null),
      h('td', null, m.fuel + '%'), h('td', null, h('span', { class: 'tag ' + (m.health >= 80 ? 'ok' : m.health >= 50 ? 'warn' : 'bad') }, m.health + '%')),
      h('td', null, m.status === 'financed' ? m.left + ' × ' + money(m.instalment) : '-'),
      h('td', null, m.nextIn != null ? dur(m.nextIn) : '-'),
      h('td', null, h('div', { class: 'row' },
        m.out ? h('button', { onclick: () => act('returnCar', { id: m.id }, t('returned')) }, t('return_car')) : h('button', { class: 'pri', onclick: () => act('collect', { id: m.id }) }, t('collect')),
        !m.out && m.repair > 0 ? h('button', { onclick: () => act('repair', { id: m.id }) }, t('repair') + ' ' + money(m.repair)) : null,
        m.status === 'financed' ? [h('button', { onclick: () => act('payNow', { id: m.id }) }, t('pay_now')), h('button', { onclick: () => act('settle', { id: m.id }) }, t('settle'))] : null))))));
}

async function imports() {
  if (!A) { const r = await post('admin'); if (!r.ok) return h('div', { class: 'mut' }, t(r.err)); A = r; }
  const model = h('select', null, A.stock.map(s => h('option', { value: s.model }, s.label)));
  const qty = h('input', { type: 'number', min: 1, max: 50, value: 1 }), min = h('input', { type: 'number', min: 1, placeholder: t('minutes') });
  const fund = h('input', { type: 'number', placeholder: '+/-' });
  return h('div', { class: 'grid' },
    h('div', { class: 'card' }, h('h3', null, t('funds')), h('div', { class: 'price' }, money(A.funds)),
      fund, h('button', { onclick: () => fund.value && act('adminFunds', { delta: +fund.value }) }, t('confirm'))),
    h('div', { class: 'card' }, h('h3', null, t('order_import')), h('label', null, t('model'), model), h('label', null, t('quantity'), qty), h('label', null, t('minutes'), min),
      h('button', { class: 'pri', onclick: () => act('adminImport', { model: model.value, qty: +qty.value, minutes: min.value ? +min.value : null }) }, t('order'))),
    h('div', { class: 'card' }, h('h3', null, t('shipments')), A.shipments.length ? A.shipments.map(s => h('div', { class: 'row' }, h('span', { class: 'grow' }, s.qty + ' × ' + s.label), h('span', { class: 'mut' }, dur(s.eta)))) : h('div', { class: 'mut' }, t('none'))));
}

async function render() {
  if (!S) return;
  const tabs = [['showroom', t('tab_showroom')], ['mine', t('tab_mine')]];
  if (S.admin) tabs.push(['imports', t('tab_imports')]);
  const body = h('main');
  app.replaceChildren(
    h('header', null, h('h1', null, S.dealer), h('span', { class: 'bal' }, t('cash') + ' ', h('b', null, money(S.cash)), '  ' + t('bank') + ' ', h('b', null, money(S.bank))), h('button', { onclick: () => post('close') }, t('close'))),
    h('nav', null, tabs.map(([k, l]) => h('button', { class: tab === k ? 'on' : '', onclick: () => { tab = k; A = null; render(); } }, l))), body);
  body.append(tab === 'showroom' ? showroom() : tab === 'mine' ? mine() : await imports());
}

window.addEventListener('message', e => {
  const d = e.data;
  if (d.action === 'show') { T = d.labels || {}; S = d.data; tab = 'showroom'; A = null; app.classList.remove('hidden'); render(); }
  else if (d.action === 'hide') { app.classList.add('hidden'); document.querySelectorAll('.modalbg').forEach(x => x.remove()); S = null; }
});
document.addEventListener('keydown', e => { if (e.key === 'Escape') post('close'); });
})();

'use strict';
const $ = (s, el = document) => el.querySelector(s), $$ = (s, el = document) => [...el.querySelectorAll(s)];
const calm = matchMedia('(prefers-reduced-motion: reduce)');
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));

// ---------- a spring, in Apple's two terms: response and damping ----------
class Spring {
  constructor(x, response = 0.42, damping = 0.78) { this.x = this.to = x; this.v = 0; this.set(response, damping); }
  set(response, damping) { this.k = (2 * Math.PI / response) ** 2; this.c = 4 * Math.PI * damping / response; return this; }
  jump(x) { this.x = this.to = x; this.v = 0; }
  // Small steps keep a stiff spring steady on a slow screen. Turning round halfway keeps its speed.
  step(dt) {
    if (calm.matches) { this.x = this.to; this.v = 0; return false; }
    for (let left = dt; left > 0; left -= 1 / 240) { const h = Math.min(left, 1 / 240); this.v += (-this.k * (this.x - this.to) - this.c * this.v) * h; this.x += this.v * h; }
    if (Math.abs(this.x - this.to) < 0.05 && Math.abs(this.v) < 2) { this.x = this.to; this.v = 0; return false; }
    return true;
  }
}

// ---------- drawings ----------
const icon = (d, extra = '') => `<svg viewBox="0 0 20 20" aria-hidden="true">${d.split('|').map((p) => `<path d="${p}"/>`).join('')}${extra}</svg>`;
const APPS = [
  ['Search', '#28345a', 'M9 14.5a5.5 5.5 0 1 0 0-11 5.5 5.5 0 0 0 0 11zM13 13l3.8 3.8'],
  ['Files', '#2f8ff0', 'M3 6.5A1.5 1.5 0 0 1 4.5 5h3l1.7 2h6.3A1.5 1.5 0 0 1 17 8.5v5A1.5 1.5 0 0 1 15.5 15h-11A1.5 1.5 0 0 1 3 13.5z', 1],
  ['Calendar', '#e5484d', 'M4 5.5h12v10H4zM4 8.7h12M7.2 3.5v3M12.8 3.5v3'],
  ['Mail', '#3d63dd', 'M3 5.5h14v9.5H3zM3.5 6.2L10 11l6.5-4.8', 1],
  ['Messages', '#30a46c', 'M10 4c4 0 7 2.3 7 5.3s-3 5.3-7 5.3c-.8 0-1.5-.1-2.2-.2L4.5 16l.7-2.9C3.8 12.1 3 10.8 3 9.3 3 6.3 6 4 10 4z', 1, 4],
  ['Notes', '#d99a06', 'M5 3.5h10v13H5zM7.5 7h5M7.5 10h5M7.5 13h3'],
  ['Editor', '#6e56cf', 'M7.5 6L3.5 10l4 4M12.5 6l4 4-4 4', 1],
  ['Photos', '#0d9b8a', 'M3.5 5h13v10h-13zM3.5 13l3.7-3.5 3 2.5 2.3-2 4 3.5M7 8h.01'],
  ['Settings', '#6b7387', 'M10 12.7a2.7 2.7 0 1 0 0-5.4 2.7 2.7 0 0 0 0 5.4zM10 3v2.2M10 14.8V17M3 10h2.2M14.8 10H17M5.050 5.050l1.550 1.550M13.4 13.4l1.550 1.550M5.050 14.950l1.550-1.550M13.4 6.6l1.550-1.550'],
];
const ring = (a, b) => { const c = (r, v, s) => `<circle cx="10" cy="10" r="${r}" stroke="rgb(255 255 255 / .16)"/><circle cx="10" cy="10" r="${r}" stroke="${s}" stroke-dasharray="${2 * Math.PI * r * v} 99" transform="rotate(-90 10 10)"/>`; return `<svg class="ring" viewBox="0 0 20 20" stroke-width="2.6" aria-hidden="true">${c(8.4, a, '#8fb0f5')}${c(4.7, b, '#fff')}</svg>`; };
const CARDS = { today: [400, 672], ai: [416, 424], screen: [364, 412], colours: [348, 352], ports: [372, 292], controls: [364, 368] };
const NAMES = { today: 'Your day', ai: 'AI limits', screen: 'Screen time', colours: 'Colours', ports: 'Localhost', controls: 'Controls' };
const ISLES = [
  ['ai', 'ai', `${ring(0.58, 0.34)}<span>34%</span>`],
  ['status', 'controls', `${icon('M6.5 15h8a3.2 3.2 0 0 0 .3-6.4A4.8 4.8 0 0 0 5.7 9.6 2.8 2.8 0 0 0 6.5 15z')}<span>18°</span>${icon('M3 8.5a10 10 0 0 1 14 0M5.5 11.3a6.3 6.3 0 0 1 9 0M10 14.5h.01')}`],
  ['time', 'today', '<small></small><span></span>'],
  ['apps', null, ''],
  ['ports', 'ports', '<svg viewBox="0 0 20 20" style="width:9px" aria-hidden="true"><circle cx="10" cy="10" r="9" fill="#3ecf8e" stroke="none"/></svg><span>:3000</span><small>+2</small>'],
  ['picker', 'colours', '<svg viewBox="0 0 20 20" aria-hidden="true"><circle cx="10" cy="10" r="8" fill="#5c8cf2" stroke="rgb(255 255 255 / .35)"/></svg><span>#5C8CF2</span>'],
  ['screen', 'screen', `${icon('M6 3.5h8M6 16.5h8M7 3.5c0 3.5 6 4.5 6 6.5s-6 3-6 6.5M13 3.5c0 3.5-6 4.5-6 6.5s6 3 6 6.5')}<span>4h 11m</span>`],
];

// ---------- the working sample ----------
class Dock {
  constructor(el) {
    this.el = el; this.gap = 10; this.isles = []; this.order = []; this.open = null; this.running = false; this.poured = false;
    this.goo = el.appendChild(Object.assign(document.createElement('div'), { className: 'goo' }));
    const cardBlob = this.blob();
    for (const [id, card, html] of ISLES) {
      const node = document.createElement(card ? 'button' : 'div');
      node.className = `isle isle-${id}`; node.innerHTML = html;
      if (card) { node.type = 'button'; node.setAttribute('aria-expanded', 'false'); node.setAttribute('aria-label', NAMES[card]); }
      else node.innerHTML = APPS.map(([n, c, d, on, badge]) => `<button class="app${on ? ' on' : ''}" type="button" aria-label="${n}${badge ? `, ${badge} unread` : ''}" data-name="${n}"><i style="background:${c}">${icon(d)}</i>${badge ? `<b>${badge}</b>` : ''}</button>`).join('');
      el.appendChild(node);
      const isle = { id, card, node, blob: this.blob(), x: new Spring(0, 0.46, 0.74), w: new Spring(60, 0.42, 0.8), o: new Spring(0, 0.3, 1), shown: true };
      this.isles.push(isle); this.order.push(isle);
      if (card) this.press(isle);
    }
    this.apps = this.isles.find((i) => i.id === 'apps'); this.icons = $$('.app', this.apps.node);
    this.card = { node: el.appendChild(Object.assign(document.createElement('div'), { className: 'card' })), blob: cardBlob, s: ['x', 'y', 'w', 'h', 'r'].reduce((o, k) => (o[k] = new Spring(0), o), {}), up: false, root: null };
    this.pictures = {};
    this.tip = { node: el.appendChild(Object.assign(document.createElement('div'), { className: 'tip' })), blob: this.blob(), y: new Spring(0, 0.3, 0.74), w: new Spring(40, 0.24, 0.9), o: new Spring(0, 0.16, 1), x: 0 };
    this.swell = new Spring(0, 0.22, 1); this.px = 0; this.named = null;
    this.clock(); setInterval(() => this.clock(), 5000);
    this.follow();
    addEventListener('resize', () => this.arrange(true)); document.fonts?.ready.then(() => this.arrange(true));
    this.arrange(true);
  }
  blob() { return this.goo.appendChild(Object.assign(document.createElement('div'), { className: 'blob' })); }
  clock() {
    const n = this.isles.find((i) => i.id === 'time').node, now = new Date(), d = now.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric' }), t = now.toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' });
    if (n.lastElementChild.textContent !== t) { n.firstElementChild.textContent = d; n.lastElementChild.textContent = t; if (this.poured) this.arrange(); }
  }

  // Every island is as wide as what is in it. On a narrow page the shyest step off.
  arrange(now) {
    const W = this.el.clientWidth, H = this.el.clientHeight; this.W = W; this.H = H;
    this.h = this.apps.node.offsetHeight; this.y = H - this.h - (W < 640 ? 14 : 18);
    this.icons.forEach((n, i) => { n.style.display = W < 520 && i > 5 ? 'none' : ''; });
    for (const i of this.isles) { i.shown = true; i.width = i.node.offsetWidth; }
    const total = () => this.order.filter((i) => i.shown).reduce((s, i) => s + i.width + this.gap, -this.gap);
    for (const shy of ['ports', 'picker', 'screen', 'status', 'ai']) { if (total() <= W - 24) break; this.isles.find((i) => i.id === shy).shown = false; }
    let x = (W - total()) / 2;
    for (const i of this.order) {
      i.node.style.visibility = i.shown ? '' : 'hidden';
      i.home = i.shown ? x : this.homeOf(this.apps) + 20; if (i.shown) x += i.width + this.gap;
      const inside = !this.poured && i !== this.apps;
      if (i !== this.held) i.x.to = inside ? this.middle() - i.width * 0.2 : i.home;
      i.w.to = inside ? i.width * 0.4 : i.width; i.o.to = inside || !i.shown ? 0 : 1;
      if (now) { i.x.jump(i.x.to); i.w.jump(i.w.to); i.o.jump(i.o.to); }
    }
    if (this.open) this.place();
    if (!this.tip.up) this.tip.y.jump(this.y + 14);
    this.wake();
  }
  homeOf(i) { return i.home ?? 0; }
  middle() { return this.homeOf(this.apps) + this.apps.width / 2; }

  // It arrives as one Dock, and comes apart into islands.
  pour() {
    this.close(); this.poured = false; this.arrange(true);
    this.apps.x.jump((this.W - this.apps.width) / 2);
    for (const i of this.order) if (i !== this.apps) { i.x.jump(this.apps.x.x + this.apps.width / 2 - i.width * 0.2); }
    this.wake();
    clearTimeout(this.later);
    this.later = setTimeout(() => { this.poured = true; this.arrange(); }, calm.matches ? 0 : 520);
  }

  // ---- cards ----
  picture(name) {
    if (!this.pictures[name]) { const img = new Image(); img.src = `assets/cards/${name}.webp`; img.alt = `${NAMES[name]}, as Brim shows it, with sample figures`; img.decoding = 'async'; this.card.node.appendChild(img); this.pictures[name] = img; }
    return this.pictures[name];
  }
  toggle(name, root) { if (this.open === name) this.close(); else this.show(name, root); }
  show(name, root) {
    if (!this.poured) { this.poured = true; this.arrange(); }
    const img = this.picture(name), c = this.card;
    root = root || this.isles.find((i) => i.card === name && i.shown) || this.apps;
    if (!c.up) { const s = c.s, r = root; c.blob.style.visibility = ''; for (const [k, v] of [['x', r.home + 6], ['y', this.y + 4], ['w', r.width - 12], ['h', this.h - 8], ['r', this.h / 2 - 4]]) if (!c.moving) s[k].jump(v); }
    this.open = name; c.root = root; c.up = true; c.node.classList.add('up');
    for (const k in c.s) c.s[k].set(0.44, 0.78);
    this.place();
    for (const n in this.pictures) this.pictures[n].classList.toggle('on', n === name);
    void img.offsetWidth; img.classList.add('on');
    this.tell(); this.leaveApps(); this.wake();
  }
  place() {
    const [w, h] = CARDS[this.open], k = Math.min(1, (this.H - this.h - 62) / h, (this.W - 24) / w), cw = Math.round(w * k), ch = Math.round(h * k), r = this.card.root, s = this.card.s;
    s.x.to = clamp(r.home + r.width / 2 - cw / 2, 12, this.W - 12 - cw); s.y.to = this.y - this.gap - ch; s.w.to = cw; s.h.to = ch; s.r.to = 24 * k;
    const img = this.pictures[this.open]; img.style.width = `${cw}px`; img.style.height = `${ch}px`; this.card.at = [s.x.to, s.y.to];
  }
  close() {
    if (!this.open) return;
    const c = this.card, r = c.root, s = c.s; this.open = null; c.up = false; c.node.classList.remove('up');
    for (const k in s) s[k].set(0.34, 1);
    s.x.to = r.home + 6; s.y.to = this.y + 4; s.w.to = r.width - 12; s.h.to = this.h - 8; s.r.to = this.h / 2 - 4;
    for (const n in this.pictures) this.pictures[n].classList.remove('on');
    this.tell(); this.wake();
  }
  tell() { for (const i of this.isles) if (i.card) i.node.setAttribute('aria-expanded', String(i.card === this.open)); this.el.dispatchEvent(new CustomEvent('card', { detail: this.open })); }

  // ---- click, or carry it somewhere else ----
  press(isle) {
    const n = isle.node; let from = null;
    n.addEventListener('pointerdown', (e) => { if (e.button) return; from = { x: e.clientX, grab: e.clientX - isle.x.x }; n.setPointerCapture(e.pointerId); });
    n.addEventListener('pointermove', (e) => {
      if (!from) return;
      if (!this.held && Math.abs(e.clientX - from.x) > 6) { this.held = isle; n.classList.add('held'); this.close(); }
      if (this.held !== isle) return;
      isle.x.jump(clamp(e.clientX - from.grab, 4, this.W - isle.width - 4));
      const mid = isle.x.x + isle.width / 2, rest = this.order.filter((i) => i !== isle);
      let at = rest.findIndex((i) => i.shown && i.home + i.width / 2 > mid); if (at < 0) at = rest.length;
      rest.splice(at, 0, isle);
      if (rest.some((i, k) => i !== this.order[k])) { this.order = rest; this.arrange(); }
      this.wake();
    });
    const end = () => { if (!from) return; from = null; if (this.held === isle) { this.held = null; n.classList.remove('held'); isle.dragged = true; for (const i of this.order) this.el.insertBefore(i.node, this.card.node); this.arrange(); setTimeout(() => { isle.dragged = false; }); } };
    n.addEventListener('pointerup', end); n.addEventListener('pointercancel', end);
    n.addEventListener('click', () => { if (!isle.dragged) this.toggle(isle.card, isle); });
  }

  // ---- along the apps ----
  follow() {
    const a = this.apps.node;
    a.addEventListener('pointermove', (e) => { if (e.pointerType === 'touch' || this.open || this.held) return; this.px = e.clientX - this.el.getBoundingClientRect().left - this.apps.x.x; this.swell.to = 1; this.name(this.at(this.px)); this.wake(); });
    a.addEventListener('pointerleave', () => this.leaveApps());
    this.icons.forEach((n, k) => {
      n.addEventListener('focus', () => { if (n.matches(':focus-visible')) { this.px = n.offsetLeft + n.offsetWidth / 2; this.swell.to = 1; this.name(k); this.wake(); } });
      n.addEventListener('blur', () => this.leaveApps());
      n.addEventListener('click', () => { if (!calm.matches) $('i', n).animate([{ transform: 'none' }, { transform: 'translateY(-15px)', easing: 'cubic-bezier(.6,0,.9,.3)' }, { transform: 'none' }], { duration: 480, easing: 'cubic-bezier(.1,.7,.4,1)' }); });
    });
  }
  at(x) { const w = this.icons[0].offsetWidth, n = this.icons.filter((i) => i.offsetWidth).length; return clamp(Math.floor((x - 8) / w), 0, n - 1); }
  name(k) { if (k === this.named) return; this.named = k; const t = this.tip; t.node.textContent = this.icons[k].dataset.name; t.width = t.node.offsetWidth; t.w.to = t.width; if (!t.up) { t.up = true; t.w.jump(t.width * 0.5); t.y.jump(this.y + 14); } t.o.to = 1; }
  leaveApps() { if (this.named === null && !this.swell.to) return; this.swell.to = 0; this.named = null; const t = this.tip; t.up = false; t.o.to = 0; t.y.to = this.y + 14; t.w.to = 30; this.wake(); }

  // ---- drawing: nothing runs while nothing moves ----
  wake() { if (this.running) return; this.running = true; this.last = performance.now(); requestAnimationFrame((t) => this.frame(t)); }
  frame(t) {
    const dt = clamp((t - this.last) / 1000, 0.001, 0.05); this.last = t; let busy = false;
    const put = (b, x, y, w, h, r) => { b.style.transform = `translate3d(${x}px,${y}px,0)`; b.style.width = `${Math.max(0, w)}px`; b.style.height = `${Math.max(0, h)}px`; b.style.borderRadius = `${r}px`; };
    for (const i of this.isles) {
      busy = i.x.step(dt) | i.w.step(dt) | i.o.step(dt) || busy;
      put(i.blob, i.x.x, this.y, i.w.x, this.h, this.h / 2);
      i.node.style.transform = `translate3d(${i.x.x + (i.w.x - i.width) / 2}px,${this.y}px,0)`; i.node.style.opacity = i.o.x;
      i.blob.style.visibility = !i.shown && i.o.x < 0.02 && this.poured ? 'hidden' : '';
    }
    busy = this.swell.step(dt) || busy;
    const s = this.swell.x, pitch = this.icons[0].offsetWidth || 41, n = this.icons.filter((i) => i.offsetWidth).length; let lean = 0, rise = 0;
    for (let k = 0; k < n; k++) {
      const d = (8 + pitch * (k + 0.5) - this.px) / pitch, room = Math.min(1, ((d > 0 ? n - 1 - k : k) + 0.3) / 1.6), g = 1 + 0.38 * s * Math.exp(-d * d / 1.6), m = 0.32 * pitch * s * d * Math.exp(-d * d / 4) * room;
      this.icons[k].style.transform = `translate3d(${m}px,${-(g - 1) * 7}px,0) scale(${g})`;
      if (k === this.named) { lean = m; rise = (g - 1) * 34; this.tip.x = this.apps.x.x + 8 + pitch * (k + 0.5) + lean; }
    }
    const tip = this.tip; if (tip.up) tip.y.to = this.y - 43 - rise;
    busy = tip.y.step(dt) | tip.w.step(dt) | tip.o.step(dt) || busy;
    const out = tip.up || tip.y.x < this.y + 6; tip.blob.style.visibility = out ? '' : 'hidden';
    const th = tip.up ? 32 : clamp(32 - (tip.y.x - (this.y - 43)) * 0.25, 18, 32); put(tip.blob, tip.x - tip.w.x / 2, tip.y.x, tip.w.x, th, th / 2);
    tip.node.style.transform = `translate3d(${tip.x - (tip.width || 0) / 2}px,${tip.y.x}px,0)`; tip.node.style.opacity = tip.o.x;
    const c = this.card, q = c.s; c.moving = false; for (const k in q) c.moving = q[k].step(dt) || c.moving; busy = c.moving || busy;
    c.blob.style.visibility = c.up || c.moving ? '' : 'hidden';
    put(c.blob, q.x.x, q.y.x, q.w.x, q.h.x, Math.max(0, q.r.x));
    c.node.style.transform = `translate3d(${q.x.x}px,${q.y.x}px,0)`; c.node.style.width = `${Math.max(0, q.w.x)}px`; c.node.style.height = `${Math.max(0, q.h.x)}px`; c.node.style.borderRadius = `${Math.max(0, q.r.x)}px`;
    // The picture stays where it will be while the shape opens over it.
    if (c.at) for (const k in this.pictures) this.pictures[k].style.transform = `translate3d(${c.at[0] - q.x.x}px,${c.at[1] - q.y.x}px,0)`;
    if (busy || this.held) requestAnimationFrame((u) => this.frame(u)); else this.running = false;
  }
}

// ---------- sliding tabs ----------
function tabs(bar, pick, attr = 'aria-pressed') {
  const pill = $('.t-tabs-pill', bar), all = $$('.t-tab', bar), on = () => all.find((t) => t.getAttribute(attr) === 'true');
  const move = (animate) => {
    const t = on(); if (!t) { pill.dataset.off = ''; return; }
    const from = 'off' in pill.dataset; delete pill.dataset.off;
    if (!animate || from) pill.style.transition = 'opacity 160ms ease';
    pill.style.transform = `translateX(${t.offsetLeft}px)`; pill.style.width = `${t.offsetWidth}px`;
    if (!animate || from) { void pill.offsetWidth; pill.style.transition = ''; }
  };
  const set = (t) => { all.forEach((x) => (x === t ? x.setAttribute(attr, 'true') : attr === 'aria-current' ? x.removeAttribute(attr) : x.setAttribute(attr, 'false'))); move(true); };
  if (pick) all.forEach((t) => t.addEventListener('click', () => pick(t, set)));
  move(false); addEventListener('resize', () => move(false)); document.fonts?.ready.then(() => move(false));
  return set;
}

// ---------- the opening ----------
const dock = new Dock($('#dock')), hint = $('#hint');
const setCard = tabs($('#switch'), (t) => dock.toggle(t.dataset.card));
dock.el.addEventListener('card', (e) => { const t = $(`#switch [data-card="${e.detail}"]`); setCard(t); if (t) { const b = t.parentElement; b.scrollTo({ left: t.offsetLeft - b.clientWidth / 2 + t.offsetWidth / 2, behavior: 'smooth' }); } if (e.detail) hint.classList.add('gone'); });
document.addEventListener('keydown', (e) => { if (e.key === 'Escape') dock.close(); });
$('#stage').addEventListener('pointerdown', (e) => { if (!e.target.closest('.isle, .card')) dock.close(); });
$('#pour').addEventListener('click', () => { dock.pour(); drip(); $('#stage').scrollIntoView({ behavior: calm.matches ? 'auto' : 'smooth', block: 'center' }); });

// A drop lets go of the word, falls, and another gathers.
function drip() {
  if (calm.matches) return;
  $$('.drop').forEach((d, i) => d.animate([{ transform: 'translateY(-14px)' }, { transform: 'translateY(0)', offset: 0.35 }, { transform: 'translateY(54px) scale(.9)', opacity: 1, offset: 0.8, easing: 'ease-in' }, { transform: 'translateY(66px) scale(.4)', opacity: 0 }], { duration: 1100, delay: 180 + i * 260, easing: 'cubic-bezier(.45,0,.75,.4)' }));
  $$('.run').forEach((r, i) => r.animate([{ transform: 'scaleY(.55)' }, { transform: 'scaleY(1.18)', offset: 0.4 }, { transform: 'scaleY(.92)', offset: 0.62 }, { transform: 'scaleY(1)' }], { duration: 1200, delay: i * 260, easing: 'ease-out' }));
}
$('.sticker').addEventListener('pointerenter', drip);
const once = (el, fn, margin = '0px') => { const o = new IntersectionObserver((es) => { if (es.some((e) => e.isIntersecting)) { o.disconnect(); fn(); } }, { rootMargin: margin }); o.observe(el); };
once($('#stage'), () => { dock.pour(); setTimeout(drip, 300); });
if ('requestIdleCallback' in window) requestIdleCallback(() => Object.keys(CARDS).forEach((n) => dock.picture(n)));

// The header says where you are.
{ const links = $$('.nav .t-tab'), set = tabs($('.nav'), null, 'aria-current'); let now = null;
  const look = () => { const y = innerHeight * 0.4; let at = null; for (const l of links) if ($(l.hash).getBoundingClientRect().top < y) at = l; if ($('#get').getBoundingClientRect().top < y) at = null; if (at !== now) { now = at; set(at); } };
  addEventListener('scroll', look, { passive: true }); look(); }

// ---------- the wall ----------
{ const all = { ai: 'AI limits', screen: 'Screen time', colours: 'Colour picker', github: 'GitHub', world: 'World clock', tasks: 'To do', today: 'Your day', ports: 'Localhost', controls: 'Controls', vitals: 'This Mac', shelf: 'Shelf' };
  const art = ['twilight', 'wave', 'sierra', 'blossom', 'fuji'];
  const wide = { github: 1.75, vitals: 1.5, today: 0.86, shelf: 1.12 }, rows = [['ai', 'screen', 'github', 'colours', 'world', 'tasks'], ['ports', 'vitals', 'today', 'controls', 'shelf']];
  $$('.belt').forEach((belt, r) => {
    const ul = $('ul', belt), one = (n, i) => `<li><div class="tile" style="--r:${wide[n] || 1};--art:url(assets/art/${art[(i + r * 3) % 5]}.webp);--at:${(i * 37 + r * 20) % 100}% 50%"><img src="assets/cards/${n}.webp" alt="${all[n]} card" loading="lazy" decoding="async"></div><span>${all[n]}</span></li>`;
    ul.innerHTML = rows[r].map(one).join('') + rows[r].map((n, i) => one(n, i).replace('<li>', '<li aria-hidden="true">').replace(/alt="[^"]*"/, 'alt=""')).join('');
    if (calm.matches) return;
    let a; const go = () => { const w = ul.scrollWidth / 2, at = a?.currentTime || 0; a?.cancel(); a = ul.animate(r ? [{ transform: `translateX(${-w}px)` }, { transform: 'none' }] : [{ transform: 'none' }, { transform: `translateX(${-w}px)` }], { duration: belt.dataset.speed * 1000, iterations: Infinity }); a.currentTime = at; };
    go(); addEventListener('resize', go);
    // Slows down to be looked at, rather than stopping dead.
    let rate = 1, want = 1, on = false; const ease = () => { rate += (want - rate) * 0.09; a.playbackRate = rate; if (Math.abs(want - rate) > 0.01) requestAnimationFrame(ease); else on = false; };
    const to = (v) => { want = v; if (!on) { on = true; ease(); } };
    belt.addEventListener('pointerenter', () => to(0.12)); belt.addEventListener('pointerleave', () => to(1));
    new IntersectionObserver(([e]) => (e.isIntersecting ? a.play() : a.pause())).observe(belt);
  }); }

// ---------- film ----------
{ const v = $('#film'), strip = $('#strip'), btn = $('#film-play'); let stopped = calm.matches;
  const show = () => { btn.classList.toggle('paused', v.paused); btn.setAttribute('aria-label', v.paused ? 'Play' : 'Pause'); };
  v.addEventListener('play', show); v.addEventListener('pause', show); show();
  btn.addEventListener('click', () => { stopped = !v.paused; v.paused ? v.play() : v.pause(); });
  tabs($('#film-speed'), (t, set) => { set(t); v.playbackRate = +t.dataset.rate; if (v.paused) { stopped = false; v.play(); } });
  for (const x of [v, strip]) new IntersectionObserver(([e]) => { if (e.isIntersecting && !(x === v ? stopped : calm.matches)) x.play().catch(() => {}); else x.pause(); }, { threshold: 0.25 }).observe(x); }

// ---------- colour ----------
const colour = { r: 92, g: 140, b: 242 };
const FORMATS = {
  hex: ({ r, g, b }) => '#' + [r, g, b].map((v) => v.toString(16).padStart(2, '0')).join('').toUpperCase(),
  rgb: ({ r, g, b }) => `rgb(${r} ${g} ${b})`,
  hsl: ({ r, g, b }) => { const [R, G, B] = [r, g, b].map((v) => v / 255), hi = Math.max(R, G, B), lo = Math.min(R, G, B), l = (hi + lo) / 2, d = hi - lo, s = d ? d / (1 - Math.abs(2 * l - 1)) : 0, h = !d ? 0 : hi === R ? ((G - B) / d + 6) % 6 : hi === G ? (B - R) / d + 2 : (R - G) / d + 4; return `hsl(${Math.round(h * 60)} ${Math.round(s * 100)}% ${Math.round(l * 100)}%)`; },
  oklch: (c) => { const [r, g, b] = lin(c), l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b), m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b), s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b), L = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s, A = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s, B = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s, C = Math.hypot(A, B); return `oklch(${(L * 100).toFixed(1)}% ${C.toFixed(3)} ${C < 0.0005 ? 0 : Math.round((Math.atan2(B, A) * 180 / Math.PI + 360) % 360)})`; },
  swift: ({ r, g, b }) => `Color(red: ${(r / 255).toFixed(3)}, green: ${(g / 255).toFixed(3)}, blue: ${(b / 255).toFixed(3)})`,
};
const lin = ({ r, g, b }) => [r, g, b].map((v) => (v /= 255) <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
let format = 'hex';
function paint() {
  const [r, g, b] = lin(colour), y = 0.2126 * r + 0.7152 * g + 0.0722 * b, say = (c) => `${c.toFixed(1)} ${c >= 7 ? 'AAA' : c >= 4.5 ? 'AA' : c >= 3 ? 'large only' : 'too low'}`;
  $('#chip').style.backgroundColor = FORMATS.hex(colour); $('#value').textContent = FORMATS[format](colour); $('#on-white').textContent = say(1.05 / (y + 0.05)); $('#on-black').textContent = say((y + 0.05) / 0.05);
}
tabs($('#format'), (t, set) => { set(t); format = t.dataset.f; paint(); }); paint();
once($('#easel'), () => {
  const canvas = $('#canvas'), ctx = canvas.getContext('2d', { willReadFrequently: true }), loupe = $('#loupe'), lens = $('canvas', loupe).getContext('2d'), art = new Image();
  let ready = false, reader = ctx, at = { x: 840, y: 160 };
  art.onload = () => { ctx.drawImage(art, 0, 0, canvas.width, canvas.height); ready = true; }; art.src = 'assets/starry-night-small.jpg';
  const read = () => {
    if (!ready) return;
    try { const k = reader.canvas.width / canvas.width, [r, g, b] = reader.getImageData(at.x * k, at.y * k, 1, 1).data; Object.assign(colour, { r, g, b }); paint(); } catch {
      // Opened from a folder, a browser will not let a page read its own pictures. One written into a script it will.
      if ($('#painting')) return;
      const s = Object.assign(document.createElement('script'), { id: 'painting', src: 'assets/painting.js' });
      s.onload = () => { const i = new Image(); i.onload = () => { const c = Object.assign(document.createElement('canvas'), { width: i.width, height: i.height }); reader = c.getContext('2d', { willReadFrequently: true }); reader.drawImage(i, 0, 0); read(); }; i.src = window.PAINTING; };
      document.head.append(s);
    }
  };
  const look = () => { const b = canvas.getBoundingClientRect(); loupe.style.transform = `translate3d(${at.x / canvas.width * b.width}px,${at.y / canvas.height * b.height}px,0)`; lens.imageSmoothingEnabled = false; lens.fillRect(0, 0, 110, 110); lens.drawImage(canvas, at.x - 4.5, at.y - 4.5, 10, 10, 0, 0, 110, 110); };
  const from = (e) => { const b = canvas.getBoundingClientRect(); at = { x: clamp(Math.floor((e.clientX - b.left) / b.width * canvas.width), 0, canvas.width - 1), y: clamp(Math.floor((e.clientY - b.top) / b.height * canvas.height), 0, canvas.height - 1) }; look(); };
  canvas.addEventListener('pointermove', (e) => { from(e); loupe.classList.add('on'); }); canvas.addEventListener('pointerleave', () => loupe.classList.remove('on'));
  canvas.addEventListener('click', (e) => { from(e); read(); });
  canvas.addEventListener('keydown', (e) => { const d = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key], n = e.shiftKey ? 60 : 12; if (d) { e.preventDefault(); at = { x: clamp(at.x + d[0] * n, 0, canvas.width - 1), y: clamp(at.y + d[1] * n, 0, canvas.height - 1) }; look(); loupe.classList.add('on'); } else if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); read(); } });
  canvas.addEventListener('blur', () => loupe.classList.remove('on'));
}, '400px');

// ---------- the window switcher ----------
{ const desk = $('#desk'), board = $('#board'), list = $('.board-list', board), frame = $('.board-frame', board), find = $('#board-find'), front = $('#front');
  const art = (f, at = '50% 50%') => `<div class="pane" style="--bg:url(assets/${f});--at:${at}"></div>`;
  const lines = (rows, bg, c) => `<div class="pane pane-text" style="--bg:${bg}">${rows.map(([w, l = 0, x = c]) => `<i style="--w:${w}%;--l:${l}%;--c:${x}"></i>`).join('')}</div>`;
  const app = (n) => APPS.find((a) => a[0] === n);
  const WINDOWS = [
    ['Trip to Lyon', 'Notes', lines([[46, 0, '#d99a06'], [88], [80], [92], [54], [76]], '#fffdf5', '#d8d3c2')],
    ['The Great Wave', 'Files', art('art/wave.webp', '40% 50%')],
    ['dock.css', 'Editor', lines([[34, 0, '#c792ea'], [48, 8, '#82aaff'], [40, 8, '#c3e88d'], [56, 8, '#82aaff'], [28, 8, '#f78c6c'], [12, 0, '#c792ea']], '#151b2e', '#82aaff')],
    ['Mount Fuji, clear day', 'Files', art('art/fuji.webp')],
    ['Inbox, two new', 'Mail', lines([[92, 0, '#aebfee'], [84], [88], [78], [90], [66]], '#fff', '#dde1ea')],
    ['Almond Blossom', 'Files', art('art/blossom.webp')],
  ];
  const whole = ([title, , pane]) => `<div class="bar3"><i></i><i></i><i></i><span>${title}</span></div>${pane}`;
  const cards = WINDOWS.map((w, i) => { const b = Object.assign(document.createElement('button'), { type: 'button', className: 'pick-card', tabIndex: -1, innerHTML: `<div class="pick-shot"><div class="win">${whole(w)}</div><b>${i + 1}</b></div><div class="pick-name"><i style="background:${app(w[1])[1]}">${icon(app(w[1])[2])}</i><span>${w[0]}<small>${w[1]}</small></span></div>` }); b.setAttribute('role', 'option'); list.append(b); return b; });
  let shown = cards.map((_, i) => i), at = 1, open = true, size, touched = false;
  const spot = (n) => { const { cols, w, h } = size; return [14 + (n % cols) * (w + 8), 14 + Math.floor(n / cols) * (h + 8)]; };
  function lay() {
    const wide = board.clientWidth, cols = wide < 560 ? 2 : 3, w = (wide - 28 - 8 * (cols - 1)) / cols, h = cols === 2 ? 148 : 176, rows = 6 / cols; size = { cols, w, h };
    for (const [k, v] of [['--cw', w], ['--ch', h], ['--h', 14 + rows * (h + 8)]]) list.style.setProperty(k, v + 'px'); draw();
  }
  function draw() {
    cards.forEach((c, i) => { const n = shown.indexOf(i); c.classList.toggle('gone', n < 0); c.classList.toggle('on', n === at); c.setAttribute('aria-selected', String(n === at)); if (n >= 0) { const [x, y] = spot(n); c.style.transform = `translate3d(${x}px,${y}px,0)`; $('b', c).textContent = n + 1; } });
    const [x, y] = spot(Math.max(0, at)); frame.style.transform = `translate3d(${x}px,${y}px,0)`; frame.style.opacity = shown.length ? 1 : 0;
  }
  const choose = (n) => { if (!shown.length) return; at = (n + shown.length) % shown.length; draw(); };
  const narrow = () => { const q = find.value.trim().toLowerCase(); shown = cards.map((_, i) => i).filter((i) => !q || WINDOWS[i].slice(0, 2).join(' ').toLowerCase().split(' ').some((x) => x.startsWith(q)) || WINDOWS[i][0].toLowerCase().includes(q)); at = q ? 0 : Math.min(1, shown.length - 1); draw(); };
  const show = () => { open = true; find.value = ''; narrow(); board.classList.remove('away'); };
  const hide = () => { open = false; board.classList.add('away'); };
  // The chosen window grows out of its card to the front.
  function pick(n) {
    const i = shown[n]; if (i === undefined) return;
    const from = $('.win', cards[i]).getBoundingClientRect(); front.innerHTML = whole(WINDOWS[i]); const to = front.getBoundingClientRect(); hide();
    if (!calm.matches) front.animate([{ transform: `translate(${from.left - to.left}px,${from.top - to.top}px) scale(${from.width / to.width},${from.height / to.height})`, opacity: 0.4 }, { transform: 'none', opacity: 1 }], { duration: 380, easing: 'cubic-bezier(.22,1,.36,1)' });
  }
  const mine = () => { touched = true; };
  list.addEventListener('pointermove', (e) => { if (e.pointerType !== 'mouse' || (!e.movementX && !e.movementY)) return; mine(); const c = e.target.closest('.pick-card'); if (c) { const n = shown.indexOf(cards.indexOf(c)); if (n >= 0 && n !== at) choose(n); } });
  list.addEventListener('click', (e) => { const c = e.target.closest('.pick-card'); if (c) { mine(); pick(shown.indexOf(cards.indexOf(c))); } });
  find.addEventListener('input', () => { mine(); narrow(); });
  find.addEventListener('keydown', (e) => {
    const d = { ArrowRight: 1, ArrowLeft: -1, ArrowDown: size.cols, ArrowUp: -size.cols }[e.key];
    if (d && !(find.value && Math.abs(d) === 1)) { e.preventDefault(); mine(); choose(at + d); } else if (e.key === 'Enter') { e.preventDefault(); mine(); pick(at); $('#tab-key').focus(); } else if (e.key === 'Escape') { e.preventDefault(); mine(); if (find.value) { find.value = ''; narrow(); } else { hide(); $('#tab-key').focus(); } } else if (!find.value && /^[1-6]$/.test(e.key) && +e.key <= shown.length) { e.preventDefault(); mine(); pick(+e.key - 1); $('#tab-key').focus(); }
  });
  const key = $('#tab-key'), press = (k) => { k.classList.add('down'); setTimeout(() => k.classList.remove('down'), 130); };
  const tap = () => { press($('.wide', key)); if (open) choose(at + 1); else show(); };
  key.addEventListener('click', () => { mine(); tap(); });
  $('.desk-art', desk).addEventListener('click', () => { if (!open) show(); }); front.addEventListener('click', () => { if (!open) show(); });
  front.innerHTML = whole(WINDOWS[0]); lay(); new ResizeObserver(lay).observe(board);
  // Shows itself once, and stops the moment someone joins in.
  once(desk, async () => {
    if (calm.matches) return;
    const wait = (t) => new Promise((r) => setTimeout(r, t)), go = async (t, f) => { await wait(t); if (!touched) f(); };
    await go(900, tap); await go(420, tap); await go(420, tap); for (const s of ['f', 'fu']) await go(s === 'f' ? 900 : 160, () => { find.value = s; narrow(); });
    await go(900, () => pick(at)); await go(1500, show);
  }, '-35% 0px'); }

// ---------- answers ----------
{ const box = $('#finder'), list = $('ul', box), field = $('input', box), chips = $$('#asks button'); let typing;
  const words = (s) => s.replace(/([a-z0-9])([A-Z])/g, '$1 $2').split(/[^A-Za-z0-9]+/).filter(Boolean).map((w) => w.toLowerCase());
  const code = 'M7.5 6L3.5 10l4 4M12.5 6l4 4-4 4';
  function answers(t) {
    t = t.trim(); const [, w = '', rest = ''] = t.match(/^(\S+)\s*(.*)$/) || [], k = w.toLowerCase(); let m;
    if ((m = t.match(/^#([0-9a-f]{6}|[0-9a-f]{3})$/i))) { const h = m[1].length === 3 ? [...m[1]].map((x) => x + x).join('') : m[1], c = { r: parseInt(h.slice(0, 2), 16), g: parseInt(h.slice(2, 4), 16), b: parseInt(h.slice(4), 16) }; return [['hex', 'HEX'], ['rgb', 'RGB'], ['hsl', 'HSL'], ['swift', 'SwiftUI']].map(([f, n]) => [FORMATS[f](c), n, '', '#' + h]); }
    if ((m = t.match(/^([\d.]+)\s*% of ([\d.]+)$/i))) return [[String(+(m[1] * m[2] / 100).toFixed(4)), t + ' =', 'M5 8h10M5 12h10']];
    if (/^[\d\s.+\-*/()]+$/.test(t) && /\d\s*[+\-*/]\s*[\d(]/.test(t)) { try { const v = Function(`"use strict";return (${t})`)(); if (Number.isFinite(v)) return [[String(+v.toFixed(8)), t + ' =', 'M5 8h10M5 12h10']]; } catch { return []; } }
    if (!rest) {
      if (k === 'uuid') return [[crypto.randomUUID?.() || [...crypto.getRandomValues(new Uint8Array(16))].map((b, i) => (i === 6 ? b & 15 | 64 : i === 8 ? b & 63 | 128 : b).toString(16).padStart(2, '0') + ([3, 5, 7, 9].includes(i) ? '-' : '')).join(''), 'A new UUID']];
      if (k === 'now' || k === 'timestamp') return [[String(Math.floor(Date.now() / 1000)), 'Seconds since 1970'], [new Date().toISOString().replace(/\.\d+/, ''), 'ISO 8601, UTC']];
      return [];
    }
    if (k === 'base64') return [[btoa(String.fromCharCode(...new TextEncoder().encode(rest))), 'Base64']];
    if (k === 'snake') return [[words(rest).join('_'), 'snake_case']]; if (k === 'slug') return [[words(rest).join('-'), 'kebab-case']];
    if (k === 'camel') return [[words(rest).map((x, i) => i ? x[0].toUpperCase() + x.slice(1) : x).join(''), 'camelCase']];
    if (k === 'hex' && /^\d{1,15}$/.test(rest)) return [['0x' + (+rest).toString(16), 'Hexadecimal']];
    if ((k === 'kill' || k === 'port') && /^\d{2,5}$/.test(rest)) return [[`${k === 'kill' ? 'Stop' : 'Open'} localhost:${rest}`, 'node in storefront', k === 'kill' ? 'M6.5 6.5h7v7h-7z' : code, '', k === 'kill' ? 'Stop' : 'Open']];
    return [];
  }
  let last = '';
  function draw() {
    const a = answers(field.value), sum = a.map((x) => x[1]).join() + a.length, same = sum === last; last = sum;
    list.style.setProperty('--rows', a.length ? a.length * 60 + 12 + 'px' : '0px');
    if (same) { $$('li', list).forEach((li, i) => { $('span', li).firstChild.data = a[i][0]; }); return; }
    list.innerHTML = a.map(([v, d, p, c, act], i) => `<li style="--i:${i}"><button type="button"><i style="${c ? `--c:${c}` : ''}">${c ? '' : icon(p || code)}</i><span>&nbsp;<small>${d.replace(/[<&]/g, '')}</small></span>${act ? `<em>${act} ↩</em>` : '<em>Copy ↩</em>'}</button></li>`).join('');
    $$('li', list).forEach((li, i) => { $('span', li).firstChild.data = a[i][0]; });
  }
  const copy = async (li) => { const e = $('em', li), v = $('span', li).firstChild.data; if (!/^Copy/.test(e.textContent)) { e.textContent = 'Only in Brim'; return; } try { await navigator.clipboard.writeText(v); e.textContent = 'Copied'; } catch { e.textContent = 'Press ⌘C'; } setTimeout(() => { e.textContent = 'Copy ↩'; }, 1300); };
  list.addEventListener('click', (e) => { const li = e.target.closest('li'); if (li) copy(li); });
  field.addEventListener('input', () => { clearInterval(typing); chips.forEach((c) => c.classList.remove('on')); draw(); });
  field.addEventListener('keydown', (e) => { if (e.key === 'Enter' && list.firstElementChild) copy(list.firstElementChild); });
  const type = (c) => { clearInterval(typing); chips.forEach((x) => x.classList.toggle('on', x === c)); const t = c.textContent; let n = 0; if (calm.matches) { field.value = t; return draw(); } field.value = ''; typing = setInterval(() => { field.value = t.slice(0, ++n); if (n >= t.length) { clearInterval(typing); draw(); } }, 34); };
  chips.forEach((c) => c.addEventListener('click', () => type(c)));
  once(box, () => type(chips[0]), '-20% 0px'); }

// ---------- coming into focus ----------
if (!calm.matches) {
  const seen = new IntersectionObserver((es) => es.filter((e) => e.isIntersecting).forEach((e, i) => { e.target.style.setProperty('--d', `${Math.min(i, 3) * 70}ms`); e.target.classList.add('in'); seen.unobserve(e.target); e.target.addEventListener('transitionend', (t) => { if (t.target === e.target && t.propertyName === 'transform') e.target.classList.remove('rise', 'in'); }); }), { rootMargin: '0px 0px -8% 0px' });
  // Only what is still below the fold: nothing already on screen should blink.
  for (const el of $$('main section:not(.hero) h2, .split > p, .narrow p, .trio > div, .build figure, .keys li, .desk')) if (el.getBoundingClientRect().top > innerHeight) { el.classList.add('rise'); seen.observe(el); }
}

// ---------- copying ----------
$$('.t-copy').forEach((box) => {
  const btn = $('.t-copy-btn', box), tip = $('.t-copy-tip', box), word = $('span', tip); let back, open;
  const fit = () => tip.style.setProperty('--tip-w', `${word.offsetWidth + 24}px`);
  const say = (s) => { word.classList.add('is-swap'); setTimeout(() => { word.textContent = s; fit(); word.classList.remove('is-swap'); }, 120); };
  btn.addEventListener('pointerenter', () => { clearTimeout(open); open = setTimeout(() => { fit(); tip.dataset.state = 'open'; }, 150); });
  btn.addEventListener('pointerleave', () => { clearTimeout(open); if (box.dataset.state !== 'copied') tip.dataset.state = 'closed'; });
  btn.addEventListener('click', async () => {
    let ok = true; try { await navigator.clipboard.writeText($('code', box).textContent); } catch { ok = false; const r = document.createRange(); r.selectNodeContents($('code', box)); const s = getSelection(); s.removeAllRanges(); s.addRange(r); }
    clearTimeout(back); if (ok) box.dataset.state = 'copied'; tip.dataset.state = 'open'; say(ok ? 'Copied' : 'Press ⌘C');
    back = setTimeout(() => { box.dataset.state = 'idle'; if (!btn.matches(':hover')) tip.dataset.state = 'closed'; say('Copy'); }, 1600);
  });
});

// ---------- freezing ----------
{ const sys = $('.runner-sys'), js = $('#runner'), btn = $('#freeze'), track = $('.track'), far = () => track.clientWidth - 12 - 128; let a, seen = false;
  const go = () => { const at = a?.currentTime || 0; a?.cancel(); a = sys.animate([{ transform: 'none' }, { transform: `translateX(${far()}px)` }], { duration: 1500, iterations: Infinity, direction: 'alternate', easing: 'cubic-bezier(.65,0,.35,1)' }); a.currentTime = at; if (!seen) a.pause(); };
  const draw = () => { if (!seen) return; js.style.transform = `translateX(${a.effect.getComputedTiming().progress * far()}px)`; requestAnimationFrame(draw); };
  go(); addEventListener('resize', go);
  new IntersectionObserver(([e]) => { const was = seen; seen = e.isIntersecting; if (seen) { if (!calm.matches) a.play(); if (!was) draw(); } else a.pause(); }).observe($('.race'));
  btn.addEventListener('click', () => {
    if (calm.matches) a.play();
    btn.textContent = 'Frozen'; btn.style.minWidth = `${btn.offsetWidth}px`;
    requestAnimationFrame(() => setTimeout(() => { const end = performance.now() + 2000; while (performance.now() < end); btn.textContent = 'Freeze it again'; }, 60));
  }); }

// ---------- keys press themselves as you reach them ----------
$$('.keys li').forEach((li) => { const k = $$('kbd', li), go = () => k.forEach((x, i) => { setTimeout(() => x.classList.add('down'), i * 70); setTimeout(() => x.classList.remove('down'), 320 + i * 20); }); li.addEventListener('pointerenter', go); });

// ---------- the Dock comes back ----------
{ const m = $('#mini'), goo = $('.mini-goo', m), icons = $('.mini-icons', m);
  icons.innerHTML = APPS.slice(1).map(([, c, d]) => `<i style="background:${c}">${icon(d)}</i>`).join('');
  const words = $('.mini-words', m), lay = () => { const w = icons.offsetWidth, s = m.clientWidth < 640 ? [[-1, 60, '18°'], [1, 60, '34%']] : [[-1, 124, 'Thu 24'], [-2, 84, '18°'], [1, 104, '4h 11m'], [2, 80, '34%']]; let l = -w / 2, r = w / 2; words.innerHTML = ''; goo.innerHTML = `<i style="width:${w}px;margin-left:${-w / 2}px"></i>` + s.map(([side, sw, word]) => { const x = side < 0 ? (l -= 10 + sw) : (r += 10) && (r += sw) - sw; if (Math.abs(x) + (side > 0 ? sw : 0) > m.clientWidth / 2 - 10) return ''; words.innerHTML += `<span style="width:${sw}px;margin-left:${x}px">${word}</span>`; return `<i style="width:${sw}px;margin-left:${x}px;--in:${-x - sw / 2}px"></i>`; }).join(''); };
  lay(); addEventListener('resize', lay);
  tabs($('#mini-switch'), (t, set) => { set(t); m.classList.toggle('stopped', t.dataset.on === '0'); }); }

// ---------- questions ----------
$$('.t-acc').forEach((a) => $('.t-acc-head', a).addEventListener('click', () => { const open = a.dataset.open === 'true'; a.dataset.open = String(!open); $('.t-acc-head', a).setAttribute('aria-expanded', String(!open)); }));
document.addEventListener('touchstart', () => {}, { passive: true });

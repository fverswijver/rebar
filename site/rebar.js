// Rebar launch page: a working copy of the taskbar, in the browser.
// The rules follow the app (Sources/RebarKit): what a click does, when the
// thumbnail picker opens, how windows clear the taskbar. Plain JavaScript, no build step.
(() => {
  'use strict';

  const REPO = 'https://github.com/fverswijver/rebar';
  const root = document.documentElement;
  const desk = document.getElementById('desk');
  const $ = (sel, el = document) => el.querySelector(sel);
  const canHover = matchMedia('(hover: hover)').matches;
  const compact = () => matchMedia('(max-width: 760px)').matches;
  if (!canHover) root.classList.add('touch');

  // Timing, from Win11 in Tokens.swift.
  const HOVER = 400, WARM = 100, LEAVE = 200, PEEK = 500, DRAG_START = 6, LONG_PRESS = 500;

  /** Makes an element. Keys starting with "on" are listeners, "html" is innerHTML. */
  function h(tag, attrs = {}, ...kids) {
    const el = document.createElement(tag);
    for (const [key, value] of Object.entries(attrs)) {
      if (value == null || value === false) continue;
      if (key === 'class') el.className = value;
      else if (key === 'html') el.innerHTML = value;
      else if (key.startsWith('on')) el.addEventListener(key.slice(2), value);
      else el.setAttribute(key, value === true ? '' : value);
    }
    for (const kid of kids.flat()) if (kid != null && kid !== false) el.append(kid);
    return el;
  }

  // ---------- Icons: drawn here, stand-ins for real app icons ----------

  const BAND = 'M2.5 9A6.5 6.5 0 0 1 9 2.5h14A6.5 6.5 0 0 1 29.5 9v2.5h-27z';
  const ART = {
    files: ['#3b9cf5', '<path fill="#fff" d="M8 11.5A1.5 1.5 0 0 1 9.5 10h4l1.8 2h7.2a1.5 1.5 0 0 1 1.5 1.5v7a1.5 1.5 0 0 1-1.5 1.5h-13A1.5 1.5 0 0 1 8 20.500z"/>'],
    browser: ['#fff', '<circle cx="16" cy="16" r="9" fill="#2f8cf0"/><path fill="#fff" d="M21 11l-3.4 6.600L11 21l3.400-6.600z"/><circle cx="16" cy="16" r="1.200" fill="#2f8cf0"/>'],
    mail: ['#2f8cf0', '<rect x="8" y="11" width="16" height="10.500" rx="2" fill="#fff"/><path d="M8.800 12.200l7.200 5.300 7.200-5.300" fill="none" stroke="#2f8cf0" stroke-width="1.400"/>'],
    notes: ['#fff', `<path d="${BAND}" fill="#ffd54a"/><path d="M8 16h16M8 20h16M8 24h10" stroke="#c9c9c9" stroke-width="1.200"/>`],
    calendar: ['#fff', `<path d="${BAND}" fill="#f2473f"/><text x="16" y="24.500" text-anchor="middle" font-family="-apple-system,system-ui,sans-serif" font-size="11" font-weight="600" fill="#333">${new Date().getDate()}</text>`],
    music: ['#fa3c55', '<circle cx="12.700" cy="21" r="2.600" fill="#fff"/><circle cx="20.700" cy="19" r="2.600" fill="#fff"/><path d="M14.400 21V11.500l8-2V19" fill="none" stroke="#fff" stroke-width="1.800" stroke-linejoin="round"/>'],
    terminal: ['#1d1d1f', '<path d="M9 12l4 4-4 4M15.500 20.500h7" fill="none" stroke="#fff" stroke-width="1.800" stroke-linecap="round" stroke-linejoin="round"/>'],
    photos: ['#fff', '<g opacity=".85"><circle cx="16" cy="10.500" r="3.600" fill="#ff9f0a"/><circle cx="20.800" cy="13.300" r="3.600" fill="#ffd60a"/><circle cx="20.800" cy="18.700" r="3.600" fill="#30d158"/><circle cx="16" cy="21.500" r="3.600" fill="#40c8e0"/><circle cx="11.200" cy="18.700" r="3.600" fill="#5e5ce6"/><circle cx="11.200" cy="13.300" r="3.600" fill="#ff375f"/></g>'],
    messages: ['#34c759', '<path fill="#fff" d="M16 9c-4.700 0-8.500 3-8.500 6.800 0 2.200 1.300 4.100 3.300 5.400-.2 1-.8 2-1.600 2.800 1.800 0 3.300-.6 4.400-1.600.8.100 1.600.2 2.400.2 4.700 0 8.500-3 8.500-6.800S20.700 9 16 9z"/>'],
    calculator: ['#5a5a5e', '<rect x="9.500" y="8" width="13" height="4.500" rx="1" fill="#e5e5e5"/><g fill="#fff"><circle cx="11.500" cy="16" r="1.500"/><circle cx="16" cy="16" r="1.500"/><circle cx="11.500" cy="20" r="1.500"/><circle cx="16" cy="20" r="1.500"/><circle cx="11.500" cy="24" r="1.500"/><circle cx="16" cy="24" r="1.500"/></g><g fill="#ff9f0a"><circle cx="20.500" cy="16" r="1.500"/><circle cx="20.500" cy="20" r="1.500"/><circle cx="20.500" cy="24" r="1.500"/></g>'],
    maps: ['#57c26b', '<path d="M2.500 20l27-9v5l-27 9z" fill="#f4f1e6"/><path fill="#f2473f" d="M16 8a5 5 0 0 0-5 5c0 3.600 5 9.500 5 9.500s5-5.900 5-9.500a5 5 0 0 0-5-5z"/><circle cx="16" cy="13" r="1.900" fill="#fff"/>'],
    books: ['#ff8a1f', '<path fill="#fff" d="M8 11c2.800-1 5.400-.800 7.400.600v10.900c-2-1.400-4.600-1.600-7.400-.600zM24 11c-2.800-1-5.400-.800-7.400.600v10.900c2-1.400 4.600-1.600 7.400-.600z"/>'],
    rebar: ['#0a84d8', '<rect x="4" y="10.800" width="24" height="10.400" rx="2.600" fill="#fff" opacity=".35"/><rect x="5.500" y="12" width="6" height="6" rx="1.500" fill="#fff"/><rect x="13" y="12" width="6" height="6" rx="1.500" fill="#fff"/><rect x="20.500" y="12" width="6" height="6" rx="1.500" fill="#fff"/><rect x="14" y="19" width="4" height="1.200" rx=".6" fill="#fff"/>'],
    doc: ['#fff', '<path d="M10 7h8l4 4v14H10z" fill="#f4f4f4" stroke="#bdbdbd" stroke-width=".8"/><path d="M12.500 15h7M12.500 18h7M12.500 21h4.500" stroke="#9a9a9a" stroke-width="1"/>'],
  };
  function iconSVG(id) {
    const [fill, art] = ART[id] || ART.doc;
    const edge = fill === '#fff' ? ' stroke="rgba(0,0,0,.14)" stroke-width=".5"' : '';
    return `<svg viewBox="0 0 32 32" aria-hidden="true"><rect x="2.500" y="2.500" width="27" height="27" rx="6.500" fill="${fill}"${edge}/>${art}</svg>`;
  }
  const icon = (id) => h('span', { class: 'ico', html: iconSVG(id) });
  const SYM = {
    prev: '<svg viewBox="0 0 16 16"><path d="M3 3h1.500v10H3zM13 3v10L5.500 8z"/></svg>',
    next: '<svg viewBox="0 0 16 16"><path d="M11.500 3H13v10h-1.500zM3 3l7.500 5L3 13z"/></svg>',
    play: '<svg viewBox="0 0 16 16"><path d="M4 2.500l9.500 5.500L4 13.500z"/></svg>',
    pause: '<svg viewBox="0 0 16 16"><path d="M3.500 3h3v10h-3zM9.500 3h3v10h-3z"/></svg>',
    close: '<svg viewBox="0 0 16 16" width="10" height="10"><path d="M3 3l10 10M13 3L3 13" stroke="currentColor" stroke-width="1.500" fill="none"/></svg>',
    left: '<svg viewBox="0 0 16 16"><path d="M10 3L5 8l5 5" stroke="currentColor" stroke-width="1.600" fill="none"/></svg>',
    right: '<svg viewBox="0 0 16 16"><path d="M6 3l5 5-5 5" stroke="currentColor" stroke-width="1.600" fill="none"/></svg>',
    person: '<svg viewBox="0 0 18 18"><circle cx="9" cy="6.500" r="3"/><path d="M3 15.500c.800-3 3.200-4.500 6-4.500s5.200 1.500 6 4.500"/></svg>',
    power: '<svg viewBox="0 0 18 18"><path d="M9 2.500v6M5.200 4.800a6 6 0 1 0 7.600 0" stroke-linecap="round"/></svg>',
    note: '<svg viewBox="0 0 32 32"><circle cx="11" cy="23" r="4"/><circle cx="24" cy="20" r="4"/><path d="M13 23V8l13-3v15h-2V9.500l-9 2V23z"/></svg>',
  };

  // ---------- Apps and state ----------

  const APPS = {
    files: { name: 'Files', cat: 'Productivity' },
    browser: { name: 'Browser', cat: 'Information & reading' },
    mail: { name: 'Mail', cat: 'Productivity' },
    notes: { name: 'Notes', cat: 'Productivity' },
    calendar: { name: 'Calendar', cat: 'Productivity' },
    music: { name: 'Music', cat: 'Entertainment' },
    terminal: { name: 'Terminal', cat: 'Utilities & tools' },
    photos: { name: 'Photos', cat: 'Creativity' },
    messages: { name: 'Messages', cat: 'Other' },
    calculator: { name: 'Calculator', cat: 'Utilities & tools' },
    maps: { name: 'Maps', cat: 'Information & reading' },
    books: { name: 'Books', cat: 'Information & reading' },
    rebar: { name: 'Rebar', cat: 'Utilities & tools' },
  };
  const CATS = ['Productivity', 'Creativity', 'Entertainment', 'Information & reading', 'Utilities & tools', 'Other'];
  const TRACKS = [
    ['Northern Lights on the Open Water', 'The Sample Players'],
    ['Paper Boats', 'Mira Lindqvist'],
    ['Slow Train to the Coast', 'Halden Trio'],
    ['Blue Hour', 'The Sample Players'],
  ];

  const S = {
    pinned: ['files', 'browser', 'mail', 'notes', 'calendar', 'music'],
    order: ['files', 'browser', 'mail', 'notes', 'calendar', 'music'],   // app icons, left to right
    running: new Set(),
    wins: [],             // every window
    z: [],                // window ids, back to front
    deskFocus: false,     // true after a click on the desktop: no window is active
    launching: {}, badges: {}, attention: {},
    startPins: ['browser', 'mail', 'notes', 'calendar', 'music', 'terminal'],
    view: 'Category', openCat: null,
    widgets: ['media', 'clock'],
    quitOnLast: true,
    switcherEnabled: true,
    scale: 1, iconPx: 32, iconGap: 4, iconLift: 2,
    appearance: 'system',
    playing: false, track: 0, progress: 0,
    tour: new Set(),
  };
  try { S.appearance = localStorage.getItem('rebar-appearance') || 'system'; } catch (e) { /* private mode */ }

  const barH = () => Math.round(48 * S.scale);
  const STRIP = 32;
  const appWins = (app) => S.wins.filter((w) => w.app === app);
  const winById = (id) => S.wins.find((w) => w.id === id);
  function activeWin() {
    if (S.deskFocus) return null;
    for (let i = S.z.length - 1; i >= 0; i--) { const w = winById(S.z[i]); if (w && !w.min) return w; }
    return null;
  }

  // ---------- Appearance ----------

  const dark = matchMedia('(prefers-color-scheme: dark)');
  function applyTheme() {
    const isDark = S.appearance === 'dark' || (S.appearance === 'system' && dark.matches);
    root.dataset.theme = isDark ? 'dark' : 'light';
    $('#theme').setAttribute('aria-checked', String(isDark));
    const pick = $('#set-appearance'); if (pick) pick.value = S.appearance;
  }
  function setAppearance(value) {
    S.appearance = value;
    try { localStorage.setItem('rebar-appearance', value); } catch (e) { /* private mode */ }
    applyTheme();
    mark('theme');
  }
  dark.addEventListener('change', applyTheme);
  $('#theme').addEventListener('click', () => setAppearance(root.dataset.theme === 'dark' ? 'light' : 'dark'));

  // ---------- Windows ----------

  let nextId = 1;
  const doc = (id) => { const el = document.getElementById('doc-' + id).cloneNode(true); el.removeAttribute('id'); return el; };

  /** What an app shows in a new window. */
  function contentFor(app) {
    const demo = (text) => h('div', { class: 'pad' }, h('p', {}, text), h('p', { class: 'fine' }, 'This is a demo. On your Mac, Rebar shows your real apps and windows.'));
    switch (app) {
      case 'browser': return { title: 'Features', w: 460, h: 420, body: doc('features') };
      case 'terminal': return { title: 'Install', w: 540, h: 300, body: doc('install') };
      case 'notes': return { title: 'New note', w: 300, h: 240, body: h('div', { class: 'pad note', contenteditable: 'true', 'aria-label': 'Note' }, 'Type here.') };
      case 'files': return { title: 'rebar', w: 380, h: 300, body: h('ul', { class: 'rows' },
        ['Sources', 'Tests', 'docs', 'tools'].map((n) => h('li', {}, icon('files'), n, h('span', { class: 'sub' }, 'Folder'))),
        ['README.md', 'LICENSE', 'build.sh'].map((n) => h('li', {}, icon('doc'), n, h('span', { class: 'sub' }, 'Document')))) };
      case 'mail': return { title: 'Inbox', w: 400, h: 260, body: h('div', { class: 'pad' },
        h('p', {}, h('b', {}, 'Thanks for trying Rebar')), h('p', { class: 'fine' }, 'From the taskbar, just now'),
        h('p', {}, 'When a badge appears on an app in the background, its app icon flashes. That is how this message got your attention.')) };
      case 'calendar': { const body = h('div', { class: 'pad' }); body.append(calendarView()); return { title: 'Calendar', w: 330, h: 440, body }; }
      case 'music': return { title: 'Music', w: 360, h: 260, body: musicList() };
      case 'calculator': return { title: 'Calculator', w: 220, h: 130, body: h('div', { class: 'pad calc' }, '0') };
      default: return { title: APPS[app].name, w: 340, h: 200, body: demo(`${APPS[app].name} is open.`) };
    }
  }

  function openWin(app, spec = {}) {
    const c = { ...contentFor(app), ...spec };
    const win = { id: nextId++, app, title: c.title, w: c.w, h: c.h, min: false, max: null };
    // New windows step down and right from the last one, like on a Mac.
    const n = S.wins.length;
    win.x = c.x ?? Math.max(16, Math.min(innerWidth - c.w - 16, innerWidth / 2 - c.w / 2 + (n % 5) * 28 - 56));
    win.y = c.y ?? STRIP + 32 + (n % 5) * 28;
    const light = (cls, label, fn) => h('button', { class: cls, 'aria-label': label, title: label, onclick: (e) => { e.stopPropagation(); fn(); } });
    const bar = h('div', { class: 'win-bar' },
      h('div', { class: 'lights' },
        light('l-close', 'Close', () => closeWin(win)),
        light('l-min', 'Minimize', () => minimize(win)),
        light('l-zoom', 'Zoom', () => zoom(win))),
      h('div', { class: 'win-title' }, c.title));
    win.el = h('section', { class: 'win', role: 'group', 'aria-label': `${APPS[app].name}: ${c.title}` }, bar, h('div', { class: 'win-body' }, c.body));
    win.el.addEventListener('pointerdown', () => focus(win), true);
    bar.addEventListener('pointerdown', (e) => dragWindow(win, e));
    bar.addEventListener('dblclick', () => zoom(win));
    desk.append(win.el);
    S.wins.push(win);
    S.running.add(app);
    if (!S.order.includes(app)) S.order.push(app);
    if (c.min) { win.min = true; win.el.classList.add('min'); S.z.unshift(win.id); }
    else { S.z.push(win.id); S.deskFocus = false; }
    place(win); nudge(win, false);
    render();
    return win;
  }

  function place(win) {
    Object.assign(win.el.style, { left: win.x + 'px', top: win.y + 'px', width: win.w + 'px', height: win.h + 'px' });
  }

  /** Windows that would sit behind the taskbar are moved up (Nudge in RebarKit). */
  function nudge(win, animate = true) {
    if (compact()) return;
    const floor = innerHeight - barH();
    const before = [win.x, win.y, win.h].join();
    if (win.h > floor - STRIP) win.h = floor - STRIP;                 // cannot fit: shrink
    if (win.y + win.h > floor) win.y = floor - win.h;                 // move up
    if (win.y < STRIP) win.y = STRIP;                                 // but not above the top strip
    win.x = Math.max(80 - win.w, Math.min(innerWidth - 80, win.x));   // keep a part on screen
    if ([win.x, win.y, win.h].join() === before) return;
    if (animate) { win.el.classList.add('nudge'); setTimeout(() => win.el.classList.remove('nudge'), 220); }
    place(win);
  }

  function focus(win) {
    if (win.min) { win.min = false; win.el.classList.remove('min'); flyTo(win, true); }
    S.z = S.z.filter((id) => id !== win.id).concat(win.id);
    S.deskFocus = false;
    if (win.app === 'mail') { delete S.badges.mail; delete S.attention.mail; }
    if (compact()) win.el.scrollIntoView({ behavior: 'smooth', block: 'start' });
    render();
  }

  function minimize(win) {
    if (win.min) return;
    const done = () => { win.min = true; win.el.classList.add('min'); render(); };
    // A timer, not the animation's end: a tab in the background never finishes an animation.
    if (flyTo(win, false)) setTimeout(done, 170); else done();
  }

  /** Shrinks a window into its app icon, or grows it back out. */
  function flyTo(win, out) {
    const cell = cellOf(win.app);
    if (!cell || compact() || !win.el.animate) return null;
    const a = cell.getBoundingClientRect(), b = win.el.getBoundingClientRect();
    const small = { transform: `translate(${a.left + a.width / 2 - (b.left + b.width / 2)}px, ${a.top - (b.top + b.height / 2)}px) scale(.1)`, opacity: 0 };
    const full = { transform: 'none', opacity: 1 };
    return win.el.animate(out ? [small, full] : [full, small], { duration: 180, easing: 'ease-out' });
  }

  function zoom(win) {
    if (compact()) return;
    if (win.max) { Object.assign(win, win.max); win.max = null; }
    else { win.max = { x: win.x, y: win.y, w: win.w, h: win.h }; Object.assign(win, { x: 0, y: STRIP, w: innerWidth, h: innerHeight - STRIP - barH() }); }
    win.el.classList.add('nudge'); setTimeout(() => win.el.classList.remove('nudge'), 220);
    place(win);
  }

  function closeWin(win) {
    win.el.remove();
    S.wins = S.wins.filter((w) => w !== win);
    S.z = S.z.filter((id) => id !== win.id);
    if (win === tourWin) tourWin = null;
    // An app quits when its last window closes, unless that is turned off.
    if (!appWins(win.app).length && S.quitOnLast) quit(win.app); else render();
  }

  function quit(app) {
    for (const w of appWins(app)) { w.el.remove(); if (w === tourWin) tourWin = null; }
    S.wins = S.wins.filter((w) => w.app !== app);
    S.z = S.z.filter((id) => winById(id));
    S.running.delete(app);
    delete S.badges[app]; delete S.attention[app];
    if (!S.pinned.includes(app)) S.order = S.order.filter((a) => a !== app);
    if (app === 'music') { S.playing = false; }
    render();
  }

  function launch(app, spec) {
    if (S.launching[app]) return;
    if (!S.order.includes(app)) S.order.push(app);
    S.launching[app] = true; render();
    setTimeout(() => { delete S.launching[app]; openWin(app, spec); }, 450);
  }

  /** Opens an app, or brings its front window forward. */
  function show(app) {
    const wins = appWins(app);
    if (!wins.length) return launch(app);
    focus(S.z.map(winById).filter((w) => w && w.app === app).pop());
  }

  function dragWindow(win, e) {
    if (e.button !== 0 || compact() || e.target.closest('.lights')) return;
    const dx = e.clientX - win.x, dy = e.clientY - win.y;
    const move = (ev) => {
      if (win.max) win.max = null;
      win.x = ev.clientX - dx; win.y = Math.max(STRIP, ev.clientY - dy); place(win);
    };
    const up = () => { removeEventListener('pointermove', move); removeEventListener('pointerup', up); nudge(win); };
    addEventListener('pointermove', move); addEventListener('pointerup', up);
  }

  desk.addEventListener('pointerdown', (e) => {
    if (e.target === desk || e.target.closest('#hero')) { S.deskFocus = true; render(); }
  });

  // ---------- The taskbar ----------

  const iconsEl = h('div', { id: 'icons', role: 'toolbar', 'aria-label': 'App icons' });
  const startBtn = h('button', { class: 'cell', id: 'start-button', 'aria-label': 'Start', title: 'Start', 'aria-expanded': 'false', onclick: () => toggleStart() }, icon('rebar'));
  const widgetsEl = h('div', { id: 'widgets' });
  const bar = h('div', { id: 'taskbar', role: 'region', 'aria-label': 'Taskbar' }, h('div', { id: 'center' }, startBtn, iconsEl), widgetsEl);
  document.body.append(bar);
  const cells = {};
  const cellOf = (app) => cells[app];

  bar.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    if (e.target.closest('.cell, .widget')) return;
    showMenu(e.clientX, e.clientY, [
      { label: 'Widgets…', run: () => openDrawer() },
      { label: 'Taskbar settings', run: () => openSettings() },
      null,
      { label: 'Quit Rebar', run: quitRebar },
    ]);
  });

  function makeCell(app) {
    const el = h('button', { class: 'cell', 'data-app': app }, icon(app), h('span', { class: 'badge', hidden: true }), h('span', { class: 'pill' }));
    el.addEventListener('click', (e) => { if (el.noClick) { el.noClick = false; return; } clickIcon(app, e); });
    el.addEventListener('auxclick', (e) => { if (e.button === 1) { e.preventDefault(); openWin(app); } });
    el.addEventListener('contextmenu', (e) => { e.preventDefault(); e.stopPropagation(); jumpMenu(app); });
    el.addEventListener('pointerenter', (e) => { if (e.pointerType === 'mouse') hoverIcon(app); });
    el.addEventListener('pointerleave', (e) => { if (e.pointerType === 'mouse') leaveIcon(); });
    el.addEventListener('pointerdown', (e) => dragIcon(app, el, e));
    return el;
  }

  function renderBar() {
    const active = activeWin();
    for (const app of Object.keys(cells)) if (!S.order.includes(app)) { cells[app].remove(); delete cells[app]; }
    S.order.forEach((app, i) => {
      const el = cells[app] || (cells[app] = makeCell(app));
      if (iconsEl.children[i] !== el) iconsEl.insertBefore(el, iconsEl.children[i] || null);
      const running = S.running.has(app), count = appWins(app).length;
      el.classList.toggle('running', running);
      el.classList.toggle('active', !!active && active.app === app);
      el.classList.toggle('launching', !!S.launching[app]);
      el.classList.toggle('attention', !!S.attention[app]);
      const state = S.launching[app] ? 'opening' : !running ? 'not running' : `${count} ${count === 1 ? 'window' : 'windows'}`;
      el.setAttribute('aria-label', `${APPS[app].name}, ${state}`);
      const badge = el.querySelector('.badge');
      badge.hidden = !S.badges[app]; badge.textContent = S.badges[app] || '';
    });
  }

  /** What a click on an app icon does (the same rules as the app). */
  function clickIcon(app, e) {
    const wins = appWins(app);
    if (e.shiftKey) return void openWin(app);                          // Shift-click: a new window
    if (!wins.length) return launch(app);                              // not running: open
    if (e.metaKey || e.ctrlKey) {                                      // Command-click: the next window
      return focus(S.z.map(winById).find((w) => w && w.app === app));
    }
    if (wins.length > 1) return showFlyout(app, true);                 // several windows: the picker stays
    const win = wins[0];
    if (win.min) focus(win);                                           // minimized: restore
    else if (activeWin() === win) { minimize(win); mark('minimize'); } // active: minimize
    else focus(win);                                                   // in the back: focus
  }

  function jumpMenu(app) {
    hideFlyout();
    const r = cellOf(app).getBoundingClientRect();
    const pinned = S.pinned.includes(app), wins = appWins(app);
    showMenu(r.left + r.width / 2, r.top - 8, [
      { label: APPS[app].name, icon: app, run: () => show(app) },
      null,
      { label: pinned ? 'Unpin from taskbar' : 'Pin to taskbar', run: () => togglePin(app) },
      { label: 'New window', run: () => openWin(app) },
      wins.length ? { label: 'Close all windows', run: () => { for (const w of appWins(app)) closeWin(w); } } : undefined,
      S.running.has(app) ? { label: `Quit ${APPS[app].name}`, run: () => quit(app) } : undefined,
    ], true);
    mark('jump');
  }

  function togglePin(app) {
    if (S.pinned.includes(app)) {
      S.pinned = S.pinned.filter((a) => a !== app);
      if (!S.running.has(app)) S.order = S.order.filter((a) => a !== app);
    } else {
      S.pinned.push(app);
      if (!S.order.includes(app)) S.order.push(app);
    }
    render();
  }

  /** Drag an app icon to reorder. On touch, a long press opens the jump menu. */
  function dragIcon(app, el, e) {
    if (e.button !== 0) return;
    const startX = e.clientX;
    let dragging = false, moved = false;
    const press = e.pointerType === 'mouse' ? 0 : setTimeout(() => { el.noClick = true; jumpMenu(app); end(); }, LONG_PRESS);
    const move = (ev) => {
      if (!dragging && Math.abs(ev.clientX - startX) < DRAG_START) return;
      if (!dragging) { dragging = true; clearTimeout(press); hideFlyout(); el.classList.add('drag'); }
      el.style.transform = '';
      const all = [...iconsEl.children];
      const first = all[0].getBoundingClientRect();
      const pitch = all.length > 1 ? all[1].getBoundingClientRect().left - first.left : first.width;
      const to = Math.max(0, Math.min(all.length - 1, Math.floor((ev.clientX - first.left) / pitch)));
      const from = S.order.indexOf(app);
      if (to !== from) { S.order.splice(from, 1); S.order.splice(to, 0, app); renderBar(); moved = true; }
      const r = el.getBoundingClientRect();
      el.style.transform = `translateX(${ev.clientX - (r.left + r.width / 2)}px) scale(1.12)`;
    };
    const end = () => {
      clearTimeout(press);
      removeEventListener('pointermove', move); removeEventListener('pointerup', end); removeEventListener('pointercancel', end);
      if (!dragging) return;
      el.style.transform = ''; el.classList.remove('drag'); el.noClick = true;
      setTimeout(() => { el.noClick = false; }, 0);
      if (moved) mark('reorder');
    };
    addEventListener('pointermove', move); addEventListener('pointerup', end); addEventListener('pointercancel', end);
  }

  function quitRebar() {
    closePopup(); hideFlyout();
    bar.classList.add('quit');
    const again = h('button', { id: 'reopen', onclick: () => { again.remove(); bar.classList.remove('quit'); } }, 'Open Rebar');
    document.body.append(again);
  }

  // ---------- Thumbnail picker and Peek ----------

  const fly = { el: null, app: null, sticky: false, timer: 0, peekTimer: 0 };

  function hoverIcon(app) {
    clearTimeout(fly.timer);
    if (menuEl || popup) return;
    if (fly.sticky && fly.app !== app) return;
    if (!appWins(app).length) { if (!fly.sticky) fly.timer = setTimeout(hideFlyout, LEAVE); return; }
    if (fly.app === app) return;
    fly.timer = setTimeout(() => showFlyout(app, false), fly.el ? WARM : HOVER);
  }
  function leaveIcon() {
    clearTimeout(fly.timer);
    if (!fly.sticky) fly.timer = setTimeout(hideFlyout, LEAVE);
  }

  function showFlyout(app, sticky) {
    hideFlyout();
    closePopup(); closeMenu();
    const wins = appWins(app);
    if (!wins.length) return;
    fly.app = app; fly.sticky = sticky;
    fly.el = h('div', { id: 'flyout', role: 'group', 'aria-label': `Thumbnail picker: ${APPS[app].name}` }, wins.map((win) => thumbCard(win)));
    fly.el.addEventListener('pointerenter', () => clearTimeout(fly.timer));
    fly.el.addEventListener('pointerleave', () => { endPeek(); leaveIcon(); });
    document.body.append(fly.el);
    const cell = cellOf(app).getBoundingClientRect(), w = fly.el.offsetWidth;
    fly.el.style.left = Math.max(8, Math.min(innerWidth - w - 8, cell.left + cell.width / 2 - w / 2)) + 'px';
    fly.el.style.bottom = barH() + 12 + 'px';
    mark('thumbs');
  }

  function thumbCard(win) {
    // The thumbnail is a small live copy of the window itself.
    const w = win.el.offsetWidth || win.w, hgt = win.el.offsetHeight || win.h;
    const k = Math.min(192 / w, 116 / hgt);
    const copy = win.el.cloneNode(true);
    copy.className = 'win active';
    copy.style.cssText = `--w:${w}px;--h:${hgt}px;transform:scale(${k})`;
    copy.setAttribute('aria-hidden', 'true'); copy.inert = true;
    const frame = h('div', { class: 'thumb-frame', style: `width:${Math.round(w * k)}px;height:${Math.round(hgt * k)}px` }, copy);
    const card = h('div', { class: 'thumb-card', role: 'button', tabindex: '0', 'aria-label': win.title },
      h('div', { class: 'thumb-head' }, icon(win.app), h('span', { class: 'title' }, win.title),
        h('button', { class: 'close', 'aria-label': 'Close', html: SYM.close, onclick: (e) => {
          e.stopPropagation(); endPeek(); closeWin(win);
          const app = win.app, sticky = fly.sticky;
          if (appWins(app).length) showFlyout(app, sticky); else hideFlyout();
        } })),
      h('div', { class: 'thumb-pic' }, frame));
    const choose = () => { endPeek(); hideFlyout(); focus(win); };
    card.addEventListener('click', choose);
    card.addEventListener('keydown', (e) => { if (e.key === 'Enter' || e.key === ' ') choose(); });
    card.addEventListener('pointerenter', (e) => {
      if (e.pointerType !== 'mouse' || compact()) return;
      clearTimeout(fly.peekTimer);
      fly.peekTimer = setTimeout(() => peek(win), desk.classList.contains('peeking') ? 0 : PEEK);
    });
    card.addEventListener('pointerleave', () => clearTimeout(fly.peekTimer));
    return card;
  }

  function peek(win) {
    for (const w of S.wins) w.el.classList.toggle('peek', w === win);
    desk.classList.add('peeking');
    mark('peek');
  }
  function endPeek() {
    clearTimeout(fly.peekTimer);
    desk.classList.remove('peeking');
    for (const w of S.wins) w.el.classList.remove('peek');
  }
  function hideFlyout() {
    clearTimeout(fly.timer); endPeek();
    if (fly.el) fly.el.remove();
    fly.el = null; fly.app = null; fly.sticky = false;
  }

  // ---------- Menus ----------

  let menuEl = null;
  function showMenu(x, y, items, above = false) {
    closeMenu();
    menuEl = h('div', { id: 'menu', role: 'menu' }, items.filter((i) => i !== undefined).map((item) => item === null ? h('hr') :
      h('button', { role: item.checked == null ? 'menuitem' : 'menuitemradio', 'aria-checked': item.checked == null ? null : String(item.checked),
        onclick: () => { closeMenu(); item.run(); } }, item.icon && icon(item.icon), item.label)));
    document.body.append(menuEl);
    const w = menuEl.offsetWidth, hgt = menuEl.offsetHeight;
    const left = above ? x - w / 2 : x;
    const top = above || y + hgt > innerHeight - 8 ? y - hgt : y;
    menuEl.style.left = Math.max(8, Math.min(innerWidth - w - 8, left)) + 'px';
    menuEl.style.top = Math.max(8, top) + 'px';
  }
  function closeMenu() { if (menuEl) menuEl.remove(); menuEl = null; }

  // ---------- Popups: one at a time ----------

  let popup = null;   // { el, anchor, kind }
  function openPopup(kind, el, anchor) {
    closePopup(); hideFlyout(); closeMenu();
    popup = { kind, el, anchor };
    el.classList.add('popup');
    document.body.append(el);
    if (anchor) { anchor.classList.add('open'); anchor.setAttribute('aria-expanded', 'true'); }
  }
  function closePopup() {
    if (!popup) return;
    popup.el.remove();
    if (popup.anchor) { popup.anchor.classList.remove('open'); popup.anchor.setAttribute('aria-expanded', 'false'); }
    popup = null;
  }
  const togglePopup = (kind, open) => (popup && popup.kind === kind ? closePopup() : open());

  document.addEventListener('pointerdown', (e) => {
    const t = e.target;
    if (sw.el && !sw.el.contains(t)) cancelSwitcher();
    if (menuEl && !menuEl.contains(t)) closeMenu();
    if (popup && !popup.el.contains(t) && !(popup.anchor && popup.anchor.contains(t)) && !t.closest('#menu')) closePopup();
    if (fly.el && fly.sticky && !fly.el.contains(t) && !t.closest('.cell')) hideFlyout();
  }, true);
  document.addEventListener('keydown', (e) => {
    if (S.switcherEnabled && e.altKey && e.key === 'Tab') {
      e.preventDefault();
      triggerSwitcher(e.shiftKey, false);
      return;
    }
    if (sw.active) {
      if (e.key === 'Escape') { e.preventDefault(); cancelSwitcher(); return; }
      if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); commitSwitcher(); return; }
      if (e.key === 'ArrowRight' || e.key === 'ArrowDown') { e.preventDefault(); stepSwitcher(1); return; }
      if (e.key === 'ArrowLeft' || e.key === 'ArrowUp') { e.preventDefault(); stepSwitcher(-1); return; }
    }
    if (e.key !== 'Escape') return;
    if (menuEl) closeMenu(); else if (popup) closePopup(); else hideFlyout();
  });
  document.addEventListener('keyup', (e) => {
    if (sw.active && !sw.sticky && e.key === 'Alt') commitSwitcher();
  });

  // ---------- Window switcher (Option-Tab / Alt-Tab) ----------

  const sw = { active: false, sticky: false, list: [], sel: 0, el: null, timer: null };

  function switcherWindows() {
    const ordered = [...S.z].reverse().map(winById).filter(Boolean);
    return [...ordered.filter((w) => !w.min), ...ordered.filter((w) => w.min)];
  }

  function triggerSwitcher(reverse, sticky) {
    if (!sw.active) {
      const list = switcherWindows();
      if (!list.length) return;
      closeMenu(); closePopup(); hideFlyout();
      sw.active = true; sw.sticky = sticky; sw.list = list;
      const hasActive = !!activeWin();
      sw.sel = list.length === 1 ? 0 : (reverse ? list.length - 1 : (hasActive ? 1 : 0));
      clearTimeout(sw.timer);
      if (sticky) { showSwitcher(); }
      else { sw.timer = setTimeout(showSwitcher, 120); }
      return;
    }
    stepSwitcher(reverse ? -1 : 1);
  }

  function stepSwitcher(delta) {
    if (!sw.active || !sw.list.length) return;
    sw.sel = (sw.sel + delta + sw.list.length) % sw.list.length;
    if (sw.el) renderSwitcher();
  }

  function showSwitcher() {
    if (!sw.active) return;
    if (!sw.el) {
      sw.el = h('div', { id: 'switcher', role: 'dialog', 'aria-label': 'Window switcher' });
      document.body.append(sw.el);
    }
    renderSwitcher();
    mark('switcher');
  }

  function renderSwitcher() {
    if (!sw.el) return;
    const grid = h('div', { class: 'sw-grid' }, sw.list.map((win, i) => {
      const w = win.el.offsetWidth || win.w, hgt = win.el.offsetHeight || win.h;
      const k = Math.min(220 / w, 136 / hgt);
      const copy = win.el.cloneNode(true);
      copy.className = 'win active';
      copy.style.cssText = `--w:${w}px;--h:${hgt}px;transform:scale(${k})`;
      copy.setAttribute('aria-hidden', 'true'); copy.inert = true;
      const frame = h('div', { class: 'thumb-frame', style: `width:${Math.round(w * k)}px;height:${Math.round(hgt * k)}px` }, copy);
      return h('button', {
        class: `sw-card${i === sw.sel ? ' sel' : ''}${win.min ? ' min' : ''}`,
        title: win.title,
        onclick: () => { sw.sel = i; commitSwitcher(); },
      },
        h('div', { class: 'sw-head' }, icon(win.app), h('span', { class: 'title' }, win.title),
          win.min && h('span', { class: 'min-badge' }, '−')),
        h('div', { class: 'sw-pic' }, frame));
    }));
    sw.el.replaceChildren(grid);
  }

  function commitSwitcher() {
    if (!sw.active) return;
    const target = sw.list[sw.sel];
    cancelSwitcher();
    if (target) { focus(target); mark('switcher'); }
  }

  function cancelSwitcher() {
    clearTimeout(sw.timer);
    if (sw.el) sw.el.remove();
    sw.active = false; sw.sticky = false; sw.list = []; sw.sel = 0; sw.el = null;
  }

  // ---------- Start ----------

  function toggleStart() { togglePopup('start', () => { S.openCat = null; openPopup('start', h('div', { id: 'start', role: 'dialog', 'aria-label': 'Start' }), startBtn); renderStart(); mark('start'); }); }

  function startApp(app) { closePopup(); show(app); }

  function appMenu(app, e) {
    e.preventDefault();
    const inStart = S.startPins.includes(app), onBar = S.pinned.includes(app);
    showMenu(e.clientX, e.clientY, [
      { label: inStart ? 'Unpin from Start' : 'Pin to Start', run: () => { S.startPins = inStart ? S.startPins.filter((a) => a !== app) : [...S.startPins, app]; renderStart(); } },
      { label: onBar ? 'Unpin from taskbar' : 'Pin to taskbar', run: () => togglePin(app) },
    ]);
  }
  const tile = (app) => h('button', { class: 'tile', onclick: () => startApp(app), oncontextmenu: (e) => appMenu(app, e) }, icon(app), h('span', {}, APPS[app].name));
  const row = (app, cls = '') => h('button', { class: 'srow ' + cls, onclick: () => startApp(app), oncontextmenu: (e) => appMenu(app, e) }, icon(app), h('span', {}, APPS[app].name));

  function renderStart() {
    if (!popup || popup.kind !== 'start') return;
    const names = Object.keys(APPS).sort((a, b) => APPS[a].name.localeCompare(APPS[b].name));
    const rec = (ic, name, sub, run) => h('button', { class: 'srow', onclick: () => { closePopup(); run(); } }, icon(ic), h('span', {}, name, h('span', { class: 'sub' }, sub)));
    const file = (name, sub) => rec('doc', name, sub, () => openWin('files', { title: name, w: 340, h: 200,
      body: h('div', { class: 'pad' }, h('p', {}, h('b', {}, name)), h('p', { class: 'fine' }, 'Recommended shows the files you opened last. On your Mac this opens the real file.')) }));

    let all;
    if (S.view === 'Grid') all = h('div', { class: 'tiles' }, names.map(tile));
    else if (S.view === 'List') {
      let last = '';
      all = h('div', {}, names.flatMap((app) => {
        const letter = APPS[app].name[0];
        const head = letter !== last ? [h('div', { class: 'letter' }, letter)] : [];
        last = letter;
        return [...head, row(app, 'list')];
      }));
    } else if (S.openCat) {
      all = h('div', {},
        h('button', { class: 'small-button', onclick: () => { S.openCat = null; renderStart(); }, html: SYM.left.replace('<svg', '<svg width="10" height="10"') + ' ' + S.openCat }),
        h('div', { class: 'tiles', style: 'margin-top:12px' }, names.filter((a) => APPS[a].cat === S.openCat).map(tile)));
    } else {
      all = h('div', { class: 'cats' }, CATS.map((cat) => {
        const apps = names.filter((a) => APPS[a].cat === cat);
        return apps.length && h('button', { class: 'cat', onclick: () => { S.openCat = cat; renderStart(); } },
          h('span', { class: 'box' }, apps.slice(0, 4).map(icon)), h('span', { class: 'name' }, cat));
      }));
    }

    const viewBtn = h('button', { class: 'small-button', 'aria-label': 'View', html: S.view + ' ' + SYM.right.replace('<svg', '<svg width="9" height="9" style="transform:rotate(90deg)"') });
    viewBtn.addEventListener('click', () => {
      const r = viewBtn.getBoundingClientRect();
      showMenu(r.right - 220, r.bottom + 8, ['Category', 'Grid', 'List'].map((v) => ({ label: v, checked: S.view === v, run: () => { S.view = v; S.openCat = null; renderStart(); } })));
    });
    const footMenu = (btn, items) => () => { const r = btn.getBoundingClientRect(); showMenu(r.left + r.width / 2, r.top - 8, items.map((label) => ({ label, run: () => curtain(label) })), true); };
    const account = h('button', { class: 'foot-button', title: 'Lock, sign out, or change account settings' }, h('span', { class: 'avatar', html: SYM.person }), 'Alex Morgan');
    account.addEventListener('click', footMenu(account, ['Lock', 'Sign out']));
    const power = h('button', { class: 'foot-button', 'aria-label': 'Power', title: 'Power', html: SYM.power });
    power.addEventListener('click', footMenu(power, ['Sleep', 'Shut down', 'Restart']));

    const body = h('div', { class: 'start-body' },
      h('div', { class: 'start-head' }, h('h2', {}, 'Pinned')),
      h('div', { class: 'tiles' }, S.startPins.map(tile)),
      h('div', { class: 'start-head' }, h('h2', {}, 'Recommended')),
      h('div', { class: 'recs' },
        rec('calculator', 'Calculator', 'Recently added', () => show('calculator')),
        rec('photos', 'Photos', 'Recently added', () => show('photos')),
        file('Quarterly plan.pages', '24m ago'), file('Screenshot 2026-12-07.png', '2h ago'),
        file('Invoice 1042.pdf', '5h ago'), file('Budget 2027.numbers', 'Yesterday at 15:00')),
      h('div', { class: 'start-head' }, h('h2', {}, 'All'), viewBtn),
      all);
    const scroll = $('.start-body', popup.el)?.scrollTop || 0;
    popup.el.replaceChildren(body, h('div', { class: 'start-foot' }, account, power));
    body.scrollTop = scroll;
  }

  function curtain(what) {
    closePopup();
    const text = { Lock: 'Locked', 'Sign out': 'Signed out', Sleep: 'Sleeping', 'Shut down': 'Shut down', Restart: 'Restarting' }[what];
    const el = h('div', { id: 'curtain', role: 'dialog', 'aria-label': text, tabindex: '0', onclick: () => el.remove(), onkeydown: () => el.remove() },
      h('div', {}, h('b', {}, text), 'On your Mac, Rebar would do this for real. Click to go back.'));
    document.body.append(el); el.focus();
  }

  // ---------- Widgets: Clock and Media ----------

  const pad2 = (n) => String(n).padStart(2, '0');
  let clockEl = null, mediaEl = null;

  function renderWidgets() {
    widgetsEl.replaceChildren();
    clockEl = mediaEl = null;
    for (const id of S.widgets) {
      const el = id === 'clock' ? makeClock() : makeMedia();
      el.addEventListener('contextmenu', (e) => {
        e.preventDefault(); e.stopPropagation();
        showMenu(e.clientX, e.clientY, [{ label: 'Remove from taskbar', run: () => { S.widgets = S.widgets.filter((w) => w !== id); closePopup(); renderWidgets(); } }]);
      });
      widgetsEl.append(el);
    }
    tick(); renderMedia();
  }

  function makeClock() {
    clockEl = h('button', { class: 'widget w-clock', 'aria-expanded': 'false', onclick: () => togglePopup('calendar', openCalendar) }, h('span', {}), h('span', {}));
    return clockEl;
  }
  function tick() {
    if (!clockEl) return;
    const now = new Date();
    clockEl.children[0].textContent = `${pad2(now.getHours())}:${pad2(now.getMinutes())}`;
    clockEl.children[1].textContent = now.toLocaleDateString(undefined, { day: '2-digit', month: '2-digit', year: 'numeric' });
    clockEl.setAttribute('aria-label', 'Clock: ' + now.toLocaleString(undefined, { dateStyle: 'full', timeStyle: 'short' }));
  }
  setInterval(tick, 5000);

  // Sample events, so every visitor sees the same kind of day.
  const sameDay = (a, b) => a.toDateString() === b.toDateString();
  function eventsOn(day) {
    const today = new Date();
    if (sameDay(day, today)) return [['Try the Rebar demo', '09:00', '#0a84ff'], ['Design review', '11:00', '#30b050'], ['Lunch with Sam', '12:30', '#ff9f0a']];
    if (day.getDay() === 0 || day.getDay() === 6) return [];
    return [[['Team standup', '09:30', '#30b050']], [['Dentist', '14:00', '#f2473f'], ['Gym', '18:00', '#ff9f0a']], [], [['Release notes', '10:00', '#0a84ff']]][day.getDate() % 4];
  }

  // Sample events last an hour; one is ended once that hour is over.
  function ended(day, time) {
    const [hh, mm] = time.split(':').map(Number);
    const end = new Date(day); end.setHours(hh + 1, mm, 0, 0);
    return end <= new Date();
  }

  function calendarView() {
    const wrap = h('div', {});
    let month = new Date(); month.setDate(1);
    let sel = new Date();
    const draw = () => {
      const today = new Date();
      const first = new Date(month.getFullYear(), month.getMonth(), 1);
      const start = new Date(first); start.setDate(1 - ((first.getDay() + 6) % 7));   // weeks start on Monday
      const days = [];
      for (let i = 0; i < 42; i++) {
        const d = new Date(start); d.setDate(start.getDate() + i);
        const cls = ['day', d.getMonth() !== month.getMonth() && 'other', sameDay(d, today) && 'today', sameDay(d, sel) && 'sel', eventsOn(d).length && 'has'].filter(Boolean).join(' ');
        days.push(h('button', { class: cls, 'aria-label': d.toLocaleDateString(undefined, { dateStyle: 'full' }), 'aria-pressed': String(sameDay(d, sel)),
          onclick: () => { sel = d; if (d.getMonth() !== month.getMonth()) month = new Date(d.getFullYear(), d.getMonth(), 1); draw(); } }, h('i', {}, d.getDate())));
      }
      const step = (n) => () => { month = new Date(month.getFullYear(), month.getMonth() + n, 1); draw(); };
      const events = eventsOn(sel);
      wrap.replaceChildren(
        h('div', { class: 'cal-date' }, sel.toLocaleDateString(undefined, { weekday: 'long', day: 'numeric', month: 'long' })),
        h('div', { class: 'cal-month' },
          h('span', {}, month.toLocaleDateString(undefined, { month: 'long', year: 'numeric' })),
          h('button', { class: 'small-button', onclick: () => { sel = new Date(); month = new Date(sel.getFullYear(), sel.getMonth(), 1); draw(); } }, 'Today'),
          h('button', { class: 'sym', 'aria-label': 'Previous month', html: SYM.left, onclick: step(-1) }),
          h('button', { class: 'sym', 'aria-label': 'Next month', html: SYM.right, onclick: step(1) })),
        h('div', { class: 'cal-grid' }, ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'].map((d) => h('span', { class: 'dow' }, d)), days),
        h('div', { class: 'events' }, events.length
          ? events.slice(0, 4).map(([name, time, color]) => h('div', { class: ended(sel, time) ? 'ev ended' : 'ev', style: `--c:${color}` }, name, h('time', {}, time)))
          : h('div', { class: 'none' }, 'No Events')));
    };
    draw();
    return wrap;
  }
  function openCalendar() {
    openPopup('calendar', h('div', { id: 'calendar', class: 'right', role: 'dialog', 'aria-label': 'Calendar' }, calendarView()), clockEl);
    mark('calendar');
  }

  function makeMedia() {
    const btn = (name, label, fn) => h('button', { class: 'sym', 'data-sym': name, 'aria-label': label, html: SYM[name], onclick: (e) => { e.stopPropagation(); fn(); } });
    mediaEl = h('div', { class: 'widget w-media' },
      h('button', { class: 'w-text', 'aria-label': 'Media', onclick: () => togglePopup('media', openMedia) }, icon('music'),
        h('span', { class: 'lines' }, h('span', { class: 't' }), h('span', { class: 'a' }))),
      btn('prev', 'Previous', () => skip(-1)), btn('play', 'Play', playPause), btn('next', 'Next', () => skip(1)));
    return mediaEl;
  }
  const idle = () => !S.playing && !S.running.has('music');
  function renderMedia() {
    const [title, artist] = TRACKS[S.track];
    for (const el of [mediaEl, popup && popup.kind === 'media' && popup.el]) {
      if (!el) continue;
      $('.t', el).textContent = idle() ? 'Not Playing' : title;
      $('.a', el).textContent = idle() ? '' : artist;
      const play = $('[data-sym="play"], [data-sym="pause"]', el);
      play.innerHTML = S.playing ? SYM.pause : SYM.play;
      play.setAttribute('aria-label', S.playing ? 'Pause' : 'Play');
      const fill = $('.progress i', el); if (fill) fill.style.width = S.progress + '%';
    }
    if (mediaEl) mediaEl.classList.toggle('idle', idle());
    for (const li of document.querySelectorAll('.tracks li')) li.classList.toggle('on', !idle() && +li.dataset.i === S.track);
  }
  function playPause() { S.playing = !S.playing; if (S.playing) mark('media'); renderMedia(); }
  function skip(n) { S.track = (S.track + n + TRACKS.length) % TRACKS.length; S.progress = 0; renderMedia(); }
  setInterval(() => { if (!S.playing) return; S.progress += 1; if (S.progress > 100) skip(1); else renderMedia(); }, 1000);

  function openMedia() {
    const btn = (name, label, fn) => h('button', { class: 'sym', 'data-sym': name, 'aria-label': label, html: SYM[name], onclick: fn });
    openPopup('media', h('div', { id: 'media', class: 'right', role: 'dialog', 'aria-label': 'Media' },
      h('div', { class: 'art', html: SYM.note }),
      h('div', { class: 'media-main' }, h('div', { class: 't' }), h('div', { class: 'a' }),
        h('div', { class: 'progress', role: 'progressbar', 'aria-label': 'Progress' }, h('i', {})),
        h('div', { class: 'media-buttons' }, btn('prev', 'Previous', () => skip(-1)), btn('play', 'Play', playPause), btn('next', 'Next', () => skip(1))))),
      mediaEl);
    renderMedia();
  }
  function musicList() {
    return h('ul', { class: 'rows tracks' }, TRACKS.map(([title, artist], i) =>
      h('li', { 'data-i': i }, h('button', { onclick: () => { S.track = i; S.progress = 0; S.playing = true; mark('media'); renderMedia(); } }, title), h('span', { class: 'sub' }, artist))));
  }

  function openDrawer() {
    const card = (id, name, preview) => {
      const on = S.widgets.includes(id);
      const flip = () => { S.widgets = on ? S.widgets.filter((w) => w !== id) : (id === 'clock' ? [...S.widgets, id] : [id, ...S.widgets]); renderWidgets(); openDrawer(); };
      return h('div', { class: 'drawer-card', ondblclick: () => { if (!on) flip(); } },
        h('div', { class: 'preview' }, preview), h('b', {}, name),
        on ? h('span', { class: 'state' }, 'On taskbar') : null,
        h('button', { class: 'small-button', onclick: flip }, on ? 'Remove from taskbar' : 'Add to taskbar'));
    };
    const now = new Date();
    openPopup('drawer', h('div', { id: 'drawer', class: 'right', role: 'dialog', 'aria-label': 'Widget drawer' },
      h('h2', {}, 'Widgets'),
      h('div', { class: 'drawer-cards' },
        card('clock', 'Clock', `${pad2(now.getHours())}:${pad2(now.getMinutes())}`),
        card('media', 'Media', 'Not Playing')),
      h('div', { style: 'text-align:right' }, h('button', { class: 'small-button', onclick: closePopup }, 'Done'))), null);
  }

  // ---------- Taskbar Settings ----------

  let settingsWin = null;
  function openSettings() {
    if (settingsWin && S.wins.includes(settingsWin)) return focus(settingsWin);
    const range = (id, min, max, step, value, fn) => h('input', { type: 'range', id, min, max, step, value, oninput: (e) => fn(+e.target.value) });
    const sizeOut = h('span', { class: 'fine' }, '100%');
    const appearance = h('select', { id: 'set-appearance', onchange: (e) => setAppearance(e.target.value) },
      ['System', 'Light', 'Dark'].map((v) => h('option', { value: v.toLowerCase() }, v)));
    appearance.value = S.appearance;
    const body = h('div', { class: 'pad form' },
      h('label', { for: 'set-size' }, 'Size'),
      h('div', {}, range('set-size', 80, 130, 5, S.scale * 100, (v) => {
        S.scale = v / 100; root.style.setProperty('--s', S.scale); sizeOut.textContent = v + '%';
        for (const w of S.wins) nudge(w);
      }), sizeOut),
      h('label', { for: 'set-icon' }, 'Icon size'),
      range('set-icon', 24, 38, 2, S.iconPx, (v) => { S.iconPx = v; root.style.setProperty('--icon', v + 'px'); }),
      h('label', { for: 'set-gap' }, 'Icon spacing'),
      range('set-gap', 4, 16, 1, S.iconGap, (v) => { S.iconGap = v; root.style.setProperty('--icon-gap', v + 'px'); }),
      h('label', { for: 'set-lift' }, 'Icon lift'),
      range('set-lift', 0, 6, 1, S.iconLift, (v) => { S.iconLift = v; root.style.setProperty('--icon-lift', v + 'px'); }),
      h('label', { for: 'set-appearance' }, 'Appearance'), h('div', {}, appearance),
      h('label', { class: 'wide', style: 'text-align:left' },
        h('input', { type: 'checkbox', checked: S.quitOnLast, onchange: (e) => { S.quitOnLast = e.target.checked; } }),
        ' Quit an app when its last window closes'),
      h('label', { class: 'wide', style: 'text-align:left' },
        h('input', { type: 'checkbox', checked: S.switcherEnabled, onchange: (e) => { S.switcherEnabled = e.target.checked; if (!S.switcherEnabled) cancelSwitcher(); } }),
        ' Switch windows with Option-Tab'));
    settingsWin = openWin('rebar', { title: 'Taskbar Settings', w: 400, h: 360, body });
  }

  // ---------- The tour ----------

  const noMedia = matchMedia('(max-width: 1020px)').matches;   // the Media widget is hidden there
  const STEPS = [
    canHover
      ? { id: 'thumbs', what: 'See thumbnails', how: 'Hover an app icon that has a window, like Browser.', at: '[data-app="browser"]' }
      : { id: 'thumbs', what: 'See thumbnails', how: 'Tap Browser: it has two windows, so the thumbnail picker opens.', at: '[data-app="browser"]' },
    canHover && !compact() && { id: 'peek', what: 'Peek at a window', how: 'Keep the pointer on a thumbnail for a moment.', at: '[data-app="browser"]' },
    { id: 'switcher', what: 'Switch windows with Option-Tab', how: 'Hold Option and press Tab, or click here to open the window switcher.', run: () => triggerSwitcher(false, true) },
    { id: 'minimize', what: 'Minimize and restore', how: 'Click the app icon of the active window. Click again to bring it back.', at: '[data-app="notes"]' },
    { id: 'start', what: 'Open Start', how: 'Click the Start button, the first icon on the taskbar.', at: '#start-button' },
    { id: 'jump', what: 'Open a jump menu', how: canHover ? 'Right-click an app icon.' : 'Press and hold an app icon.', at: '[data-app="terminal"]' },
    { id: 'reorder', what: 'Reorder the app icons', how: 'Drag an app icon left or right.', at: '#icons' },
    !compact() && { id: 'calendar', what: 'Open the calendar', how: 'Click the Clock at the right end of the taskbar.', at: '.w-clock' },
    noMedia
      ? { id: 'media', what: 'Play something', how: 'Open Music and choose a song.', at: '[data-app="music"]' }
      : { id: 'media', what: 'Play something', how: 'Press play in the Media widget.', at: '.w-media' },
    { id: 'theme', what: 'Switch light and dark', how: 'Use the switch at the top right.', at: '#theme' },
  ].filter(Boolean);

  let tourWin = null;
  const tourBody = h('div', { class: 'pad tour' });
  function renderTour() {
    const done = STEPS.filter((s) => S.tour.has(s.id)).length;
    tourBody.replaceChildren(
      h('h2', {}, 'Try Rebar'),
      h('p', { class: 'count' }, done === STEPS.length ? 'All done' : `${done} of ${STEPS.length} done`),
      h('ol', {}, STEPS.map((s) => h('li', { class: S.tour.has(s.id) ? 'done' : '' },
        h('button', { onclick: () => (s.run ? s.run() : hint(s.at)), 'aria-label': `${s.what}. ${s.how}${S.tour.has(s.id) ? ' Done.' : ''}` },
          h('span', { class: 'tick' }, '✓'), h('span', {}, h('span', { class: 'what' }, s.what), h('span', { class: 'how' }, s.how)))))),
      done === STEPS.length && h('p', { class: 'end' }, 'That is the tour. Want this on your Mac? ', h('a', { href: REPO }, 'Get Rebar on GitHub')));
  }
  function mark(id) {
    if (S.tour.has(id) || !STEPS.some((s) => s.id === id)) return;
    S.tour.add(id); renderTour();
  }
  /** Points at the thing a step is about. */
  function hint(sel) {
    const el = $(sel);
    if (!el) return;
    el.classList.remove('hint'); void el.offsetWidth; el.classList.add('hint');
    setTimeout(() => el.classList.remove('hint'), 2000);
  }
  function showTour() {
    if (tourWin) return focus(tourWin);
    // Under the hero when there is room, otherwise beside it.
    const floor = innerHeight - barH(), top = Math.round($('#hero').getBoundingClientRect().bottom) + 24;
    const below = floor - top - 16 >= 280;
    const hgt = below ? Math.min(520, floor - top - 16) : Math.min(520, floor - STRIP - 40);
    tourWin = openWin('notes', { title: 'Tour', w: 320, h: hgt, x: below ? 48 : 560, y: below ? top : STRIP + 24, body: tourBody });
  }

  // ---------- Start-up ----------

  function render() {
    const active = activeWin();
    S.z.forEach((id, i) => { const w = winById(id); if (w) { w.el.style.zIndex = 10 + i; w.el.classList.toggle('active', w === active); } });
    renderBar();
    if (mediaEl) renderMedia();
  }

  const openers = { features: () => showDoc('browser', 'Features'), install: () => showDoc('terminal', 'Install'), tour: showTour };
  function showDoc(app, title) {
    const win = appWins(app).find((w) => w.title === title);
    if (win) focus(win); else openWin(app);
  }
  document.addEventListener('click', (e) => {
    const link = e.target.closest('[data-open]');
    if (link && openers[link.dataset.open]) { e.preventDefault(); openers[link.dataset.open](); }
  });

  function boot() {
    const vw = innerWidth, floor = innerHeight - barH();
    renderWidgets();
    // Back to front: the second Browser window starts minimized, to show restore.
    openWin('browser', { title: 'Bugs and wishes', w: 380, h: 300, body: doc('bugs'), min: true });
    openWin('mail', { min: true });
    showTour();
    // On a wide screen Features sits beside the hero. On a narrow one it goes below it.
    const wide = vw >= 1180, heroBottom = Math.round($('#hero').getBoundingClientRect().bottom);
    openWin('terminal', { x: wide ? vw - 540 - 120 : Math.max(16, vw - 540 - 24), y: floor - 300 - 24 });
    openWin('browser', { x: wide ? vw - 460 - 40 : Math.max(16, vw - 460 - 24), y: wide ? STRIP + 24 : heroBottom + 64 });
    renderTour();
    applyTheme();
    // A message arrives in the background: Mail gets a badge and asks for attention.
    setTimeout(() => {
      const mail = appWins('mail')[0];
      if (!mail || activeWin() === mail) return;
      S.badges.mail = 1; S.attention.mail = true; render();
    }, 7000);
  }
  addEventListener('resize', () => { closePopup(); hideFlyout(); for (const w of S.wins) nudge(w, false); });
  boot();
})();

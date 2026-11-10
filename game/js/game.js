/* Поле Чудесес — игра. Без сборщиков и модулей: работает прямо из file:// в Android WebView. */
(function () {
  'use strict';

  var D = window.PCH_DATA, SFX = window.PCH_SFX;
  var ALPHA = 'АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ'.split('');
  // примерная частотность букв — боты называют частые буквы охотнее
  var FREQ = { 'О': 11, 'Е': 8.5, 'А': 8, 'И': 7.4, 'Н': 6.7, 'Т': 6.3, 'С': 5.5, 'Р': 4.7, 'В': 4.5, 'Л': 4.4, 'К': 3.5, 'М': 3.2, 'Д': 3, 'П': 2.8, 'У': 2.6, 'Я': 2, 'Ы': 1.9, 'Ь': 1.7, 'Г': 1.7, 'З': 1.6, 'Б': 1.6, 'Ч': 1.4, 'Й': 1.2, 'Х': 1, 'Ж': 0.9, 'Ш': 0.7, 'Ю': 0.6, 'Ц': 0.5, 'Щ': 0.4, 'Э': 0.3, 'Ф': 0.3, 'Ъ': 0.04 };
  var SPEED = /[?&]fast=1/.test(location.search) ? 0.04 : 1; // ускорение для автотестов

  function $(s, r) { return (r || document).querySelector(s); }
  function $$(s, r) { return Array.prototype.slice.call((r || document).querySelectorAll(s)); }
  function pick(a) { return a[Math.floor(Math.random() * a.length)]; }
  function shuffle(a) { for (var i = a.length - 1; i > 0; i--) { var j = Math.floor(Math.random() * (i + 1)); var t = a[i]; a[i] = a[j]; a[j] = t; } return a; }
  function esc(s) { return String(s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function lowerFirst(s) { return s.charAt(0).toLowerCase() + s.slice(1); }
  function plural(n, one, few, many) { var a = n % 10, b = n % 100; if (a === 1 && b !== 11) return one; if (a >= 2 && a <= 4 && (b < 12 || b > 14)) return few; return many; }
  function fmt(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ' '); }

  /* ---------- сохранение ---------- */
  var SAVE_KEY = 'pole_chudeses_save_v1';
  var save = { name: '', sound: true, points: 0, games: 0, wins: 0, supers: 0, best: 0, prizes: {}, seen: [] };
  (function loadSave() {
    try {
      var raw = window.localStorage.getItem(SAVE_KEY);
      if (raw) { var o = JSON.parse(raw); for (var k in o) if (Object.prototype.hasOwnProperty.call(save, k)) save[k] = o[k]; }
    } catch (e) { /* хранилище недоступно — играем без сохранений */ }
    if (!save.prizes || typeof save.prizes !== 'object') save.prizes = {};
    if (!Array.isArray(save.seen)) save.seen = [];
  })();
  function persist() { try { window.localStorage.setItem(SAVE_KEY, JSON.stringify(save)); } catch (e) { /* ignore */ } }
  function rankOf(p) { var r = D.RANKS[0]; for (var i = 0; i < D.RANKS.length; i++) if (p >= D.RANKS[i].p) r = D.RANKS[i]; return r; }

  /* ---------- прерывание «выпуска» при выходе в меню ---------- */
  var runId = 0;
  function Abort() { this.abort = true; }
  function sleep(ms) {
    var my = runId;
    return new Promise(function (res, rej) { setTimeout(function () { if (my === runId) res(); else rej(new Abort()); }, ms * SPEED); });
  }
  var skipFn = null, typing = false, skipTyping = false;
  function pause(ms) { // пауза, которую можно пропустить нажатием на ведущего
    var my = runId;
    return new Promise(function (res, rej) {
      var done = false;
      function fin() { if (done) return; done = true; clearTimeout(t); if (skipFn === fin) skipFn = null; el.tapHint.classList.remove('on'); if (my === runId) res(); else rej(new Abort()); }
      var t = setTimeout(fin, ms * SPEED);
      skipFn = fin;
      if (ms > 500) el.tapHint.classList.add('on');
    });
  }

  /* ---------- элементы ---------- */
  var el = {};
  ['app', 'scrBoot', 'scrTitle', 'scrGame', 'scrMuseum', 'scrRules', 'btnPower', 'btnPlay', 'btnMuseum', 'btnRules', 'btnSound', 'btnSound2', 'btnMenu',
    'inpName', 'osdTime', 'peekText', 'rankLine', 'roundTitle', 'hostBox', 'hostText', 'tapHint', 'topic', 'qtext', 'board', 'players', 'stage',
    'wheelLayer', 'wheelBox', 'wheel', 'hub', 'pointer', 'actions', 'btnSpin', 'btnWord', 'keysLayer', 'banner', 'timer', 'timerBar', 'keyboard',
    'entryRow', 'btnBack', 'btnCancel', 'btnOk', 'overlay', 'dlg', 'adBreak', 'confetti', 'snow', 'stats', 'prizeGrid'
  ].forEach(function (id) { el[id] = document.getElementById(id); });

  /* ---------- размеры ---------- */
  var appW = 360, wheelSize = 0;
  function layout() {
    var W = window.innerWidth, H = window.innerHeight;
    if (!W || !H) { setTimeout(layout, 60); return; } // WebView ещё не измерен
    appW = Math.min(W, Math.round(H * 0.62));
    el.app.style.width = appW + 'px';
    document.documentElement.style.fontSize = (appW / 22.5) + 'px';
    sizeWheel();
  }
  function sizeWheel() {
    if (!el.scrGame.classList.contains('show')) return;
    var rem = appW / 22.5;
    var avail = el.stage.clientHeight - rem * 6.2;
    var d = Math.max(rem * 8, Math.min(avail, appW * 0.84, rem * 22));
    d = Math.round(d);
    if (Math.abs(d - wheelSize) < 2) return;
    wheelSize = d;
    el.wheelBox.style.width = el.wheelBox.style.height = d + 'px';
    drawWheel();
  }
  window.addEventListener('resize', layout);

  /* ---------- барабан ---------- */
  var wheelDeg = 0;
  function drawWheel() {
    var S = D.SECTORS, n = S.length, seg = Math.PI * 2 / n, d = wheelSize;
    if (!d) return;
    var dpr = Math.min(window.devicePixelRatio || 1, 3);
    var cv = el.wheel; cv.width = cv.height = Math.round(d * dpr);
    var c = cv.getContext('2d'); c.setTransform(dpr, 0, 0, dpr, 0, 0);
    var r = d / 2, i;
    for (i = 0; i < n; i++) {
      var a0 = -Math.PI / 2 + i * seg, s = S[i];
      c.beginPath(); c.moveTo(r, r); c.arc(r, r, r, a0, a0 + seg); c.closePath();
      var g = c.createRadialGradient(r, r, r * 0.2, r, r, r);
      g.addColorStop(0, shade(s.c, -30)); g.addColorStop(0.55, s.c); g.addColorStop(1, shade(s.c, 18));
      c.fillStyle = g; c.fill();
      c.strokeStyle = '#3a2200'; c.lineWidth = Math.max(1, d * 0.006); c.stroke();
      c.save(); c.translate(r, r); c.rotate(a0 + seg / 2 + Math.PI / 2);
      var fs = s.l.length <= 2 ? d * 0.105 : (s.l.length === 3 ? d * 0.072 : d * 0.06);
      c.font = fs + 'px Russo, sans-serif'; c.textAlign = 'center'; c.textBaseline = 'middle';
      c.fillStyle = 'rgba(0,0,0,.35)'; c.fillText(s.l, d * 0.004, -r * 0.8 + d * 0.006);
      c.fillStyle = s.fc || '#10143a'; c.fillText(s.l, 0, -r * 0.8);
      c.restore();
    }
    for (i = 0; i < n; i++) { // «гвоздики» на границах секторов
      var a = -Math.PI / 2 + i * seg;
      c.beginPath(); c.arc(r + Math.cos(a) * r * 0.955, r + Math.sin(a) * r * 0.955, d * 0.013, 0, Math.PI * 2);
      c.fillStyle = '#fff3a6'; c.fill(); c.strokeStyle = '#7a4300'; c.lineWidth = 1; c.stroke();
    }
    c.beginPath(); c.arc(r, r, r * 0.3, 0, Math.PI * 2); c.fillStyle = '#7a1a00'; c.fill();
    c.beginPath(); c.arc(r, r, r * 0.27, 0, Math.PI * 2); c.fillStyle = '#b3200c'; c.fill();
    cv.style.transform = 'rotate(' + wheelDeg + 'deg)';
  }
  function shade(hex, amt) {
    var n = parseInt(hex.slice(1), 16), r = (n >> 16) + amt, g = ((n >> 8) & 255) + amt, b = (n & 255) + amt;
    function cl(v) { return Math.max(0, Math.min(255, v)); }
    return 'rgb(' + cl(r) + ',' + cl(g) + ',' + cl(b) + ')';
  }
  function spinWheel(fast) {
    var my = runId;
    return new Promise(function (res, rej) {
      var n = D.SECTORS.length, seg = 360 / n;
      var idx = Math.floor(Math.random() * n);
      if (window.PCH_FORCE_SECTOR != null) idx = window.PCH_FORCE_SECTOR; // для тестов
      var off = (0.14 + Math.random() * 0.72) * seg;
      var cur = wheelDeg, target = -(idx * seg + off);
      var delta = (((target - cur) % 360) + 360) % 360 + 360 * (fast ? 3 : 4 + Math.floor(Math.random() * 2));
      var dur = ((fast ? 2500 : 3500) + Math.random() * 600) * Math.max(SPEED, 0.04);
      var t0 = null, lastK = -1, lastTick = 0;
      function frame(now) {
        if (my !== runId) { rej(new Abort()); return; }
        if (t0 === null) t0 = now;
        var t = Math.min(1, (now - t0) / dur), e = 1 - Math.pow(1 - t, 3.2);
        wheelDeg = cur + delta * e;
        el.wheel.style.transform = 'rotate(' + wheelDeg + 'deg)';
        var k = Math.floor(((((-wheelDeg) % 360) + 360) % 360) / seg);
        if (k !== lastK) {
          if (lastK !== -1 && now - lastTick > 45) {
            lastTick = now; SFX.tick();
            el.pointer.classList.remove('tick'); void el.pointer.offsetWidth; el.pointer.classList.add('tick');
          }
          lastK = k;
        }
        if (t < 1) requestAnimationFrame(frame);
        else { wheelDeg = wheelDeg % 360; res(D.SECTORS[idx]); }
      }
      requestAnimationFrame(frame);
    });
  }

  /* ---------- экраны ---------- */
  var screen = 'boot';
  var SCR = { boot: 'scrBoot', title: 'scrTitle', game: 'scrGame', museum: 'scrMuseum', rules: 'scrRules' };
  function show(name, noSnow) {
    screen = name;
    for (var k in SCR) el[SCR[k]].classList.toggle('show', k === name);
    if (!noSnow) snow(260);
    if (name === 'title') refreshTitle();
    if (name === 'game') { wheelSize = 0; sizeWheel(); }
  }
  function snow(ms) {
    el.snow.classList.add('on'); SFX.staticNoise(ms / 1000);
    setTimeout(function () { el.snow.classList.remove('on'); }, ms);
  }
  (function makeSnow() {
    try {
      var c = document.createElement('canvas'); c.width = c.height = 96;
      var x = c.getContext('2d'), im = x.createImageData(96, 96);
      for (var i = 0; i < im.data.length; i += 4) { var v = Math.random() * 255; im.data[i] = im.data[i + 1] = im.data[i + 2] = v; im.data[i + 3] = 235; }
      x.putImageData(im, 0, 0);
      el.snow.style.backgroundImage = 'url(' + c.toDataURL() + ')';
    } catch (e) { /* без «снега» */ }
  })();

  /* ---------- звук ---------- */
  var ICON_ON = '<svg viewBox="0 0 24 24"><path d="M3 9v6h4l5 5V4L7 9H3z" fill="currentColor"/><path d="M16 8.5a4.5 4.5 0 0 1 0 7M18.5 6a8 8 0 0 1 0 12" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round"/></svg>';
  var ICON_OFF = '<svg viewBox="0 0 24 24"><path d="M3 9v6h4l5 5V4L7 9H3z" fill="currentColor"/><path d="M16 9l6 6M22 9l-6 6" stroke="currentColor" stroke-width="2.2" fill="none" stroke-linecap="round"/></svg>';
  function applySound() {
    SFX.setEnabled(save.sound);
    el.btnSound.innerHTML = el.btnSound2.innerHTML = save.sound ? ICON_ON : ICON_OFF;
  }
  function toggleSound() { save.sound = !save.sound; persist(); applySound(); if (save.sound) SFX.click(); }
  el.btnSound.addEventListener('click', toggleSound);
  el.btnSound2.addEventListener('click', toggleSound);
  document.addEventListener('visibilitychange', function () { if (document.hidden) SFX.setEnabled(false); else SFX.setEnabled(save.sound); });

  /* ---------- заставка ---------- */
  var osdSec = 0;
  setInterval(function () {
    osdSec++;
    var h = Math.floor(osdSec / 3600), m = Math.floor(osdSec / 60) % 60, s = osdSec % 60;
    el.osdTime.textContent = 'SP ' + h + ':' + (m < 10 ? '0' : '') + m + ':' + (s < 10 ? '0' : '') + s;
    if (screen === 'title' && osdSec % 6 === 0) el.peekText.textContent = pick(D.PH.idle.concat(['Добрый вечер-чер!', 'В эфире капитал-шоу!', 'Подарки в музей принимаю!']));
  }, 1000);
  function refreshTitle() {
    var r = rankOf(save.points);
    el.rankLine.innerHTML = 'Звание: <b>' + esc(r.name) + '</b> · очки: <b>' + fmt(save.points) + '</b>';
    el.inpName.value = save.name || '';
  }
  function playerName() { var n = (el.inpName.value || '').replace(/\s+/g, ' ').trim().slice(0, 12); return n || 'Игрок'; }

  el.btnPower.addEventListener('click', function () {
    SFX.unlock(); applySound();
    show('title');
    setTimeout(function () { SFX.jingle(); }, 300);
  });
  el.btnPlay.addEventListener('click', function () {
    SFX.click(); el.inpName.blur();
    save.name = playerName() === 'Игрок' ? '' : playerName(); persist();
    startEpisode();
  });
  el.btnMuseum.addEventListener('click', function () { SFX.click(); renderMuseum(); show('museum'); });
  el.btnRules.addEventListener('click', function () { SFX.click(); show('rules'); });
  $$('[data-nav]').forEach(function (b) { b.addEventListener('click', function () { SFX.click(); show(b.getAttribute('data-nav')); }); });
  el.inpName.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.keyCode === 13) el.inpName.blur(); });

  /* ---------- музей ---------- */
  function renderMuseum() {
    var r = rankOf(save.points), next = null;
    for (var i = 0; i < D.RANKS.length; i++) if (D.RANKS[i].p > save.points) { next = D.RANKS[i]; break; }
    el.stats.innerHTML =
      '<div class="row"><span>Звание</span><b>' + esc(r.name) + '</b></div>' +
      '<div class="row"><span>Всего очков</span><b>' + fmt(save.points) + '</b></div>' +
      (next ? '<div class="row"><span>До звания «' + esc(next.name) + '»</span><b>' + fmt(next.p - save.points) + '</b></div>' : '') +
      '<div class="row"><span>Выпусков сыграно</span><b>' + save.games + '</b></div>' +
      '<div class="row"><span>Побед в финале</span><b>' + save.wins + '</b></div>' +
      '<div class="row"><span>Побед в суперигре</span><b>' + save.supers + '</b></div>' +
      '<div class="row"><span>Рекорд за выпуск</span><b>' + fmt(save.best) + '</b></div>';
    var all = D.PRIZES.concat([D.CONSOLATION, D.SUPER_PRIZE]);
    el.prizeGrid.innerHTML = all.map(function (p) {
      var n = save.prizes[p.id] || 0;
      return '<div class="pz' + (n ? '' : ' lock') + (n && p.cool ? ' cool' : '') + '"><div class="em">' + p.e + '</div><div class="pn">' + (n ? esc(p.name) : '???') + '</div>' + (n > 1 ? '<div class="cnt">×' + n + '</div>' : '') + '</div>';
    }).join('');
  }

  /* ---------- диалоги ---------- */
  function dialog(o) {
    var my = runId;
    return new Promise(function (res) {
      var h = '';
      if (o.title) h += '<h3>' + o.title + '</h3>';
      h += o.html || '';
      h += '<div class="btns">' + (o.buttons || []).map(function (b) { return '<button class="btn ' + (b.cls || '') + '" data-id="' + b.id + '">' + b.label + '</button>'; }).join('') + '</div>';
      el.dlg.innerHTML = h;
      el.dlg.style.animation = 'none'; void el.dlg.offsetWidth; el.dlg.style.animation = '';
      el.overlay.classList.add('show');
      function done(v) { if (my !== runId) return; el.overlay.classList.remove('show'); res(v); }
      $$('[data-id]', el.dlg).forEach(function (b) { b.addEventListener('click', function () { SFX.click(); done(b.getAttribute('data-id')); }); });
      if (o.onRender) o.onRender(el.dlg, done);
    });
  }
  function closeDialogs() { el.overlay.classList.remove('show'); el.adBreak.classList.remove('show'); el.adBreak.innerHTML = ''; }

  var quitEl = null;
  function askQuit() {
    if (quitEl) return;
    quitEl = document.createElement('div');
    quitEl.className = 'overlay show'; quitEl.style.zIndex = 30;
    quitEl.innerHTML = '<div class="dlg"><h3>УЙТИ ИЗ СТУДИИ?</h3><div class="tx">Очки этого выпуска сгорят-рят, а Усатыч расстроится.</div><div class="btns"><button class="btn" data-q="1">УЙТИ</button><button class="btn btn-big" data-q="0">ОСТАТЬСЯ</button></div></div>';
    el.app.appendChild(quitEl);
    $$('[data-q]', quitEl).forEach(function (b) {
      b.addEventListener('click', function () {
        SFX.click(); var yes = b.getAttribute('data-q') === '1';
        el.app.removeChild(quitEl); quitEl = null;
        if (yes) toMenu();
      });
    });
  }
  function toMenu() {
    runId++; skipFn = null; typing = false; pendingAction = null; kbHandler = null; cellHandler = null;
    closeDialogs(); el.confetti.innerHTML = ''; stopTimer();
    show('title');
  }
  el.btnMenu.addEventListener('click', function () { SFX.click(); askQuit(); });

  // кнопка «назад» на Android: возвращает 'exit', если приложение можно закрывать
  window.PCH_onBack = function () {
    if (quitEl) { el.app.removeChild(quitEl); quitEl = null; return 'handled'; }
    if (screen === 'game') { askQuit(); return 'handled'; }
    if (screen === 'museum' || screen === 'rules') { show('title'); return 'handled'; }
    return 'exit';
  };

  /* ---------- ведущий ---------- */
  el.hostBox.addEventListener('click', function () { if (typing) skipTyping = true; else if (skipFn) skipFn(); });
  async function say(text, hold) {
    typing = true; skipTyping = false;
    el.hostBox.classList.add('talk');
    try {
      for (var i = 1; i <= text.length; i++) {
        if (skipTyping) break;
        el.hostText.textContent = text.slice(0, i);
        if (i % 3 === 0) SFX.blip();
        await sleep(15);
      }
    } finally { typing = false; el.hostBox.classList.remove('talk'); }
    el.hostText.textContent = text;
    var h = hold == null ? Math.min(1900, 500 + text.length * 22) : hold;
    if (h > 0) await pause(h);
  }

  /* ---------- игроки ---------- */
  var HUMAN_SVG = '<svg viewBox="0 0 64 64"><rect width="64" height="64" fill="#19a05b"/><circle cx="32" cy="36" r="19" fill="#ffd23f" stroke="#7a4300" stroke-width="2"/><circle cx="25" cy="34" r="3" fill="#10143a"/><circle cx="39" cy="34" r="3" fill="#10143a"/><path d="M22 42 Q32 52 42 42" fill="none" stroke="#10143a" stroke-width="3" stroke-linecap="round"/><path d="M12 26 Q32 2 52 26 Z" fill="#d9261c" stroke="#7a0a05" stroke-width="2"/><rect x="40" y="22" width="20" height="5" rx="2" fill="#d9261c" stroke="#7a0a05" stroke-width="2"/></svg>';
  var R = null; // состояние текущего тура
  function renderPlayers() {
    el.players.innerHTML = R.players.map(function (p, i) {
      return '<div class="pl" data-i="' + i + '"><div class="nm">' + esc(p.short || p.name) + '</div><div class="rw"><div class="av">' + (p.human ? HUMAN_SVG : '<img src="' + p.img + '" alt="">') + '</div><div class="sc">0</div></div><div class="say"></div></div>';
    }).join('');
    el.players.style.justifyContent = R.players.length < 3 ? 'center' : 'space-between';
    R.players.forEach(function (p, i) { updateScore(i); });
  }
  function card(i) { return el.players.children[i]; }
  function setActive(i) { $$('.pl', el.players).forEach(function (c, k) { c.classList.toggle('active', k === i); }); }
  function updateScore(i) { $('.sc', card(i)).textContent = fmt(R.players[i].score); card(i).classList.toggle('out', !!R.players[i].out); }
  function fly(i, text, neg) {
    var f = document.createElement('div'); f.className = 'fly' + (neg ? ' neg' : ''); f.textContent = text;
    card(i).appendChild(f); setTimeout(function () { if (f.parentNode) f.parentNode.removeChild(f); }, 1200);
  }
  var sayTimers = {};
  function plSay(i, text, ms) {
    $$('.say.on', el.players).forEach(function (o) { o.classList.remove('on'); }); // говорит кто-то один
    var b = $('.say', card(i)); b.textContent = text; b.classList.add('on');
    clearTimeout(sayTimers[i]);
    sayTimers[i] = setTimeout(function () { b.classList.remove('on'); }, (ms || 1700) * Math.max(SPEED, 0.3));
  }

  /* ---------- табло ---------- */
  function buildBoard(word) {
    var n = word.length, w = Math.min(2.25, (21.6 - 0.2 * n) / n);
    el.board.innerHTML = word.split('').map(function (ch, i) {
      return '<div class="tile" data-i="' + i + '" style="width:' + w + 'rem;height:' + (w * 1.27) + 'rem"><div class="f" style="font-size:' + (w * 0.68) + 'rem"></div><div class="b" style="font-size:' + (w * 0.68) + 'rem">' + ch + '</div></div>';
    }).join('');
  }
  function tile(i) { return el.board.children[i]; }
  async function reveal(idxs, quick) {
    for (var k = 0; k < idxs.length; k++) {
      var i = idxs[k];
      if (R.open[i]) continue;
      R.open[i] = true;
      var t = tile(i); t.classList.remove('typed', 'pick', 'cursor'); $('.f', t).textContent = ''; t.classList.add('open');
      SFX.flip();
      await sleep(quick ? 90 : 300);
    }
  }
  function positions(L) { var r = []; for (var i = 0; i < R.word.length; i++) if (R.word[i] === L) r.push(i); return r; }
  function complete() { return R.open.every(function (v) { return v; }); }
  function hiddenIdx() { var r = []; R.open.forEach(function (v, i) { if (!v) r.push(i); }); return r; }
  function hiddenLetters() { var s = {}; hiddenIdx().forEach(function (i) { s[R.word[i]] = 1; }); return Object.keys(s); }

  /* ---------- клавиатура ---------- */
  var kbHandler = null, cellHandler = null, pendingAction = null;
  el.keyboard.innerHTML = ALPHA.map(function (l) { return '<button class="key" data-l="' + l + '">' + l + '</button>'; }).join('');
  el.keyboard.addEventListener('click', function (e) {
    var b = e.target; if (!b || !b.getAttribute || !b.getAttribute('data-l')) return;
    if (kbHandler) kbHandler(b.getAttribute('data-l'), b);
  });
  el.board.addEventListener('click', function (e) {
    var t = e.target; while (t && t !== el.board && !(t.classList && t.classList.contains('tile'))) t = t.parentNode;
    if (t && t !== el.board && cellHandler) cellHandler(+t.getAttribute('data-i'));
  });
  function key(l) { return $('.key[data-l="' + l + '"]', el.keyboard); }
  function resetKeys() { $$('.key', el.keyboard).forEach(function (k) { k.className = 'key'; }); }
  function setStage(mode, banner) {
    el.stage.classList.toggle('keys', mode !== 'wheel');
    el.keyboard.classList.toggle('free', mode === 'entry');
    el.entryRow.classList.toggle('on', mode === 'entry');
    el.banner.textContent = banner || '';
  }
  el.btnSpin.addEventListener('click', function () { if (pendingAction) pendingAction('spin'); });
  el.hub.addEventListener('click', function () { if (pendingAction) pendingAction('spin'); });
  el.btnWord.addEventListener('click', function () { if (pendingAction) pendingAction('word'); });
  function humanAction() {
    return new Promise(function (res) {
      el.actions.classList.remove('off');
      pendingAction = function (a) { pendingAction = null; el.actions.classList.add('off'); SFX.click(); res(a); };
    });
  }
  function humanLetter(banner) {
    return new Promise(function (res) {
      setStage('letter', banner);
      kbHandler = function (l, b) {
        if (R.used[l]) return;
        kbHandler = null; SFX.click(); b.classList.add('sel');
        setTimeout(function () { setStage('wheel'); }, 150);
        res(l);
      };
    });
  }
  function humanCell() { // сектор «плюс»: выбрать закрытую клетку
    return new Promise(function (res) {
      hiddenIdx().forEach(function (i) { tile(i).classList.add('pick'); });
      cellHandler = function (i) {
        if (R.open[i]) return;
        cellHandler = null; SFX.click();
        $$('.tile', el.board).forEach(function (t) { t.classList.remove('pick'); });
        res(i);
      };
    });
  }
  var timerTO = null, timerIv = null;
  function stopTimer() { clearTimeout(timerTO); clearInterval(timerIv); timerTO = timerIv = null; el.timer.classList.remove('on'); }
  // ввод слова целиком. Возвращает строку, null (отмена) или '' (время вышло)
  function enterWord(o) {
    o = o || {};
    return new Promise(function (res) {
      var slots = hiddenIdx(), typed = [];
      setStage('entry', o.banner || 'Введите слово целиком');
      el.btnCancel.style.display = o.cancel ? '' : 'none';
      function paint() {
        slots.forEach(function (i, k) {
          var t = tile(i), f = $('.f', t);
          if (k < typed.length) { f.textContent = typed[k]; t.classList.add('typed'); } else { f.textContent = ''; t.classList.remove('typed'); }
          t.classList.toggle('cursor', k === typed.length);
        });
        el.btnOk.disabled = typed.length !== slots.length;
      }
      function finish(v) {
        kbHandler = null; el.btnBack.onclick = el.btnCancel.onclick = el.btnOk.onclick = null; stopTimer();
        slots.forEach(function (i) { var t = tile(i); t.classList.remove('typed', 'cursor'); $('.f', t).textContent = ''; });
        setStage('wheel'); res(v);
      }
      kbHandler = function (l) { if (typed.length < slots.length) { typed.push(l); SFX.click(); paint(); } };
      el.btnBack.onclick = function () { if (typed.length) { typed.pop(); SFX.click(); paint(); } };
      el.btnCancel.onclick = function () { SFX.click(); finish(null); };
      el.btnOk.onclick = function () {
        if (typed.length !== slots.length) return;
        SFX.click();
        var w = R.word.split(''); slots.forEach(function (i, k) { w[i] = typed[k]; });
        finish(w.join(''));
      };
      paint();
      if (o.time) {
        el.timer.classList.add('on');
        var bar = el.timerBar; bar.style.transition = 'none'; bar.style.transform = 'scaleX(1)'; void bar.offsetWidth;
        bar.style.transition = 'transform ' + (o.time * SPEED) + 'ms linear'; bar.style.transform = 'scaleX(0)';
        var left = Math.round(o.time / 1000);
        timerIv = setInterval(function () { left--; if (left <= 10 && left > 0) SFX.tick(); }, 1000 * SPEED);
        timerTO = setTimeout(function () { finish(''); }, o.time * SPEED);
      }
    });
  }
  function pickLetters(n, banner) { // суперигра: выбрать n букв
    return new Promise(function (res) {
      var sel = [];
      setStage('letter', banner + ' (0/' + n + ')');
      kbHandler = function (l, b) {
        if (sel.indexOf(l) >= 0) return;
        sel.push(l); b.classList.add('sel'); SFX.click();
        el.banner.textContent = banner + ' (' + sel.length + '/' + n + ')';
        if (sel.length === n) { kbHandler = null; setTimeout(function () { setStage('wheel'); res(sel); }, 250); }
      };
    });
  }

  /* ---------- конфетти ---------- */
  function confetti() {
    var cols = ['#ffd23f', '#e3342f', '#19a05b', '#2f6fe0', '#ff7a1a', '#fff', '#ff2fa0'], h = '';
    for (var i = 0; i < 46; i++) h += '<i style="left:' + (Math.random() * 100) + '%;background:' + pick(cols) + ';animation-duration:' + (1.6 + Math.random() * 1.8) + 's;animation-delay:' + (Math.random() * 0.7) + 's;transform:rotate(' + (Math.random() * 360) + 'deg)"></i>';
    el.confetti.innerHTML = h;
    setTimeout(function () { el.confetti.innerHTML = ''; }, 4300);
  }

  /* ---------- выбор слов и призов ---------- */
  function pickWord(pool) {
    var fresh = pool.filter(function (w) { return save.seen.indexOf(w.a) < 0; });
    if (!fresh.length) { // всё уже видели — начинаем круг заново
      save.seen = save.seen.filter(function (a) { return !pool.some(function (w) { return w.a === a; }); });
      fresh = pool.slice();
    }
    var w = pick(fresh);
    save.seen.push(w.a); persist();
    return w;
  }
  function randomPrize() {
    var total = 0, i; for (i = 0; i < D.PRIZES.length; i++) total += D.PRIZES[i].w;
    var x = Math.random() * total;
    for (i = 0; i < D.PRIZES.length; i++) { x -= D.PRIZES[i].w; if (x <= 0) return D.PRIZES[i]; }
    return D.PRIZES[0];
  }

  /* ---------- логика ботов ---------- */
  function weighted(list) {
    var t = 0, i; for (i = 0; i < list.length; i++) t += (FREQ[list[i]] || 0.3);
    var x = Math.random() * t;
    for (i = 0; i < list.length; i++) { x -= (FREQ[list[i]] || 0.3); if (x <= 0) return list[i]; }
    return list[list.length - 1];
  }
  function botLetter(p) {
    var unused = ALPHA.filter(function (l) { return !R.used[l]; });
    var good = unused.filter(function (l) { return R.word.indexOf(l) >= 0; });
    var bad = unused.filter(function (l) { return R.word.indexOf(l) < 0; });
    if (good.length && (Math.random() < p.skill || !bad.length)) return weighted(good);
    return weighted(bad.length ? bad : good);
  }
  function botWantsWord() {
    var hu = hiddenLetters().length;
    if (hu <= 1) return Math.random() < 0.85;
    if (hu === 2) return Math.random() < 0.38;
    if (hu === 3) return Math.random() < 0.08;
    return false;
  }

  /* ---------- ход ---------- */
  async function chooseLetter(p, idx, banner) {
    if (p.human) return await humanLetter(banner);
    await pause(650);
    var l = botLetter(p);
    plSay(idx, 'Буква «' + l + '»!');
    await pause(900);
    return l;
  }

  async function applyLetter(p, idx, L, mod) {
    R.used[L] = true;
    var pos = positions(L).filter(function (i) { return !R.open[i]; });
    if (!pos.length) {
      key(L).className = 'key miss';
      SFX.wrong();
      if (!p.human) plSay(idx, pick(p.no));
      await say(pick(D.PH.no) + ' Переход хода.');
      return 'pass';
    }
    key(L).className = 'key hit';
    await say(pick(D.PH.yes), 150);
    await reveal(pos);
    SFX.ding();
    var before = p.score;
    if (mod.pts) p.score += mod.pts * pos.length;
    if (mod.x2) p.score = p.score > 0 ? p.score * 2 : 1000; // с нуля удваивать нечего — даём 1000
    updateScore(idx);
    if (p.score !== before) fly(idx, '+' + fmt(p.score - before));
    if (!p.human) plSay(idx, pick(p.yes));
    if (complete()) return 'win';
    if (pos.length > 1) await say(pos.length + ' ' + plural(pos.length, 'буква', 'буквы', 'букв') + '! ' + (mod.pts ? 'Это ' + fmt(mod.pts * pos.length) + ' очков.' : ''), 500);
    R.streak++;
    if (R.streak >= 3) { R.streak = 0; await caskets(p, idx); }
    return 'again';
  }

  async function caskets(p, idx) {
    SFX.prize();
    var lucky = Math.random() < 0.5 ? 0 : 1, BONUS = 2000;
    if (!p.human) {
      await say('Три буквы подряд! Две шкатулки в студию! ' + p.name + ' выбирает…');
      var ok = Math.random() < 0.5;
      if (ok) { p.score += BONUS; updateScore(idx); fly(idx, '+' + fmt(BONUS)); SFX.coin(); plSay(idx, pick(p.yes)); await say('…и там деньги! Плюс ' + fmt(BONUS) + ' очков.'); }
      else { SFX.sad(); plSay(idx, pick(p.no)); await say('…а шкатулка пустая-тая!'); }
      return;
    }
    await say('Три буквы подряд! Две шкатулки в студию!', 300);
    var choice = await dialog({
      title: 'ДВЕ ШКАТУЛКИ',
      html: '<div class="tx">В одной — <b>' + fmt(BONUS) + ' очков</b>, в другой — пусто. Выбирайте!</div><div class="boxes"><button class="casket" data-id="0">?</button><button class="casket" data-id="1">?</button></div>'
    });
    var win = (+choice === lucky);
    if (win) { p.score += BONUS; updateScore(idx); fly(idx, '+' + fmt(BONUS)); SFX.coin(); await say('Деньги ваши! Плюс ' + fmt(BONUS) + ' очков.'); }
    else { SFX.sad(); await say('Увы, эта шкатулка пустая-тая. Деньги были в соседней!'); }
  }

  async function prizeSector(p, idx) {
    SFX.prize();
    await say('Сектор «ПРИЗ» на барабане! Чёрный ящик в студию!', 400);
    var PLAY_PTS = 2000;
    if (!p.human) {
      if (Math.random() < 0.3) {
        var bp = randomPrize();
        plSay(idx, 'Приз!', 2200);
        await say(p.name + ' выбирает приз… В ящике — ' + bp.e + ' ' + lowerFirst(bp.name) + '! ' + bp.joke);
        await say(p.name + ' покидает игру с призом-зом.');
        return 'left';
      }
      plSay(idx, 'Играем!');
      await say(p.name + ' отказывается от приза. ' + fmt(PLAY_PTS) + ' очков на кону!', 500);
      return await applyLetter(p, idx, await chooseLetter(p, idx), { pts: PLAY_PTS });
    }
    var c = await dialog({
      title: 'СЕКТОР «ПРИЗ»',
      html: '<div class="blackbox">?</div><div class="tx">Приз или играем? Возьмёте приз — покинете игру. Откажетесь — буква пойдёт за <b>' + fmt(PLAY_PTS) + '</b> очков.</div>',
      buttons: [{ id: 'prize', label: 'ПРИЗ!', cls: 'btn-big' }, { id: 'play', label: 'ИГРАЕМ' }]
    });
    if (c === 'play') {
      await say('Смело! ' + fmt(PLAY_PTS) + ' очков на барабане-не. Буква?', 0);
      return await applyLetter(p, idx, await chooseLetter(p, idx, fmt(PLAY_PTS) + ' очков · назовите букву'), { pts: PLAY_PTS });
    }
    var offer = pick([1500, 2000, 2500, 3000]);
    await say('А давайте так: я вам ' + fmt(offer) + ' очков, а ящик уношу?', 0);
    var c2 = await dialog({
      title: 'УСАТЫЧ ТОРГУЕТСЯ',
      html: '<div class="pts">' + fmt(offer) + '</div><div class="tx">Деньги — и игра продолжается.<br>Приз — и вы уходите с ящиком.</div>',
      buttons: [{ id: 'money', label: 'ДЕНЬГИ' }, { id: 'prize', label: 'ПРИЗ!', cls: 'btn-big' }]
    });
    if (c2 === 'money') {
      p.score += offer; updateScore(idx); fly(idx, '+' + fmt(offer)); SFX.coin();
      await say('Деньги — так деньги! А в ящике, между прочим, было… не скажу. Играем дальше!');
      return 'again';
    }
    SFX.drum();
    await say('Приз! Приз! Приз! Открываем чёрный ящик…', 900);
    var pr = randomPrize();
    R.prize = pr;
    if (pr.cool) { SFX.fanfare(); confetti(); } else SFX.sad();
    await dialog({
      title: pr.cool ? 'ВОТ ЭТО ДА!' : 'В ЧЁРНОМ ЯЩИКЕ…',
      html: '<div class="big-em">' + pr.e + '</div><div class="tx"><b>' + esc(pr.name) + '</b><br>' + esc(pr.joke) + '</div>',
      buttons: [{ id: 'ok', label: 'ЗАБРАТЬ', cls: 'btn-big' }]
    });
    return 'left';
  }

  async function resolveSector(p, idx, s) {
    if (s.k === 'pts') {
      await say(s.v + ' очков на барабане! ' + pick(D.PH.letter), p.human ? 0 : 300);
      return await applyLetter(p, idx, await chooseLetter(p, idx, s.v + ' очков · назовите букву'), { pts: s.v });
    }
    if (s.k === 'x2') {
      await say('Сектор «удвоение»! Угадаете букву — очки удвоятся (а если их нет — дам тысячу). ' + pick(D.PH.letter), p.human ? 0 : 300);
      return await applyLetter(p, idx, await chooseLetter(p, idx, 'Очки ×2 · назовите букву'), { x2: true });
    }
    if (s.k === 'bank') {
      SFX.bankrupt();
      if (p.score > 0) fly(idx, '−' + fmt(p.score), true);
      p.score = 0; updateScore(idx);
      if (!p.human) plSay(idx, pick(p.no));
      await say(pick(D.PH.bank) + ' Переход хода.');
      return 'pass';
    }
    if (s.k === 'zero') {
      SFX.sad();
      if (!p.human) plSay(idx, pick(p.no));
      await say(pick(D.PH.zero));
      return 'pass';
    }
    if (s.k === 'plus') {
      SFX.coin();
      var i;
      if (p.human) { await say('Сектор «плюс»! Нажмите на любую закрытую клетку табло.', 0); i = await humanCell(); }
      else { await say('Сектор «плюс»! ' + p.name + ' открывает любую букву.', 500); i = pick(hiddenIdx()); }
      var L = R.word[i];
      R.used[L] = true; key(L).className = 'key hit';
      await reveal(positions(L).filter(function (k) { return !R.open[k]; }));
      SFX.ding();
      if (complete()) return 'win';
      await say('Открываем букву «' + L + '». Продолжайте!', 500);
      return 'again';
    }
    return await prizeSector(p, idx);
  }

  async function wordAttempt(p, idx, guess) {
    if (guess === R.word) {
      var hid = hiddenIdx().length, bonus = hid * 300;
      await reveal(hiddenIdx(), true);
      if (bonus) { p.score += bonus; updateScore(idx); fly(idx, '+' + fmt(bonus)); }
      return 'win';
    }
    SFX.wrong();
    await say('«' + guess + '»?.. Увы, неверно! ' + (p.human ? 'Вы покидаете' : p.name + ' покидает') + ' игру.');
    return 'out';
  }

  async function takeTurn(p, idx) {
    setActive(idx);
    if (p.human) {
      await say(pick(D.PH.spin), 0);
      for (;;) {
        var a = await humanAction();
        if (a === 'spin') break;
        await say('Слушаем вас внимательно! Какое слово?', 0);
        var g = await enterWord({ cancel: true });
        if (g !== null) return await wordAttempt(p, idx, g);
        await say('Передумали? Тогда вращайте барабан!', 0);
      }
      return await resolveSector(p, idx, await spinWheel(false));
    }
    await say(p.name + ', ' + lowerFirst(pick(D.PH.spin)), 350);
    if (botWantsWord()) {
      plSay(idx, 'Назову слово!', 2000);
      await say(p.name + ' хочет назвать слово! Слушаем.', 700);
      var guess = R.word;
      if (hiddenLetters().length >= 2 && Math.random() < 0.2) { // бот ошибается
        var same = D.WORDS.filter(function (w) { return w.a.length === R.word.length && w.a !== R.word; });
        guess = same.length ? pick(same).a : R.word.split('').reverse().join('');
      }
      plSay(idx, guess + '!', 2200);
      await pause(1100);
      return await wordAttempt(p, idx, guess);
    }
    return await resolveSector(p, idx, await spinWheel(true));
  }

  /* ---------- тур ---------- */
  async function playRound(cfg) {
    var e = cfg.entry;
    R = { word: e.a, open: [], used: {}, streak: 0, cur: 0, prize: null, players: [{ human: true, name: cfg.name, score: 0 }] };
    for (var i = 0; i < e.a.length; i++) R.open.push(false);
    cfg.bots.forEach(function (b) { var o = {}; for (var k in b) o[k] = b[k]; o.score = 0; R.players.push(o); });
    el.roundTitle.textContent = cfg.title;
    el.topic.textContent = ''; el.qtext.textContent = ''; el.hostText.textContent = '';
    buildBoard(e.a); renderPlayers(); resetKeys(); setStage('wheel'); el.actions.classList.add('off'); setActive(-1);
    sizeWheel();

    await say(cfg.hello);
    if (cfg.introduce) {
      for (var b = 1; b < R.players.length; b++) {
        var bp = R.players[b];
        setActive(b);
        await say(bp.name + ' ' + bp.from + ' — ' + bp.gift + '.', 600);
        plSay(b, bp.hi, 2600);
        await pause(1700);
      }
      setActive(0);
      await say('И наш главный игрок — ' + cfg.name + '! Аплодисменты!', 700);
      SFX.applause();
    }
    await say('Внимание на табло! Тема: «' + e.t + '». Слово из ' + e.a.length + ' ' + plural(e.a.length, 'буквы', 'букв', 'букв') + '.', 500);
    el.topic.textContent = e.t; el.qtext.textContent = e.q;
    SFX.coin();
    await pause(1600);

    for (;;) {
      var p = R.players[R.cur];
      if (p.out) { R.cur = (R.cur + 1) % R.players.length; continue; }
      var res = await takeTurn(p, R.cur);
      if (res === 'again') continue;
      if (res === 'win') {
        await reveal(hiddenIdx(), true);
        if (p.human) {
          SFX.fanfare(); setTimeout(function () { SFX.applause(); }, 500 * SPEED); confetti();
          await say(pick(D.PH.win) + ' Это слово — «' + R.word + '»!', 1500);
          return { result: 'win', score: p.score };
        }
        SFX.applause();
        plSay(R.cur, pick(p.yes), 2500);
        await say('Слово «' + R.word + '» открыто! В этом туре ' + (p.f ? 'победила' : 'победил') + ' ' + p.name + '.', 1600);
        return { result: 'lost', score: 0, winner: p.name };
      }
      if (res === 'out' || res === 'left') {
        p.out = true; updateScore(R.cur);
        if (p.human) return { result: res === 'left' ? 'prize' : 'out', score: 0, prize: R.prize };
      }
      R.streak = 0;
      R.cur = (R.cur + 1) % R.players.length;
    }
  }

  /* ---------- рекламная пауза ---------- */
  function adBreak() {
    var my = runId;
    return new Promise(function (res, rej) {
      var ad = pick(D.ADS), DUR = 6000;
      el.adBreak.innerHTML = '<div class="ad-in"><div class="ad-tag">РЕКЛАМНАЯ ПАУЗА-ЗА</div><div class="ad-em">' + ad.e + '</div><div class="ad-brand">' + esc(ad.brand) + '</div><div class="ad-text">' + esc(ad.text) + '</div><div class="ad-small">' + esc(ad.small) + '</div><div class="ad-skip blink">НАЖМИ, ЧТОБЫ ПЕРЕМОТАТЬ &gt;&gt;</div><div class="ad-bar"></div></div>';
      el.adBreak.classList.add('show'); snow(260); SFX.jingle();
      var bar = $('.ad-bar', el.adBreak); bar.style.transform = 'scaleX(1)'; void bar.offsetWidth;
      bar.style.transition = 'transform ' + (DUR * SPEED) + 'ms linear'; bar.style.transform = 'scaleX(0)';
      var done = false;
      function fin() {
        if (done) return; done = true; clearTimeout(t);
        el.adBreak.classList.remove('show'); el.adBreak.innerHTML = ''; el.adBreak.onclick = null;
        if (my === runId) { snow(260); res(); } else rej(new Abort());
      }
      var t = setTimeout(fin, DUR * SPEED);
      setTimeout(function () { el.adBreak.onclick = fin; }, 500 * SPEED);
    });
  }

  /* ---------- суперигра ---------- */
  async function superGame(name) {
    var e = pickWord(D.SUPER);
    R = { word: e.a, open: [], used: {}, streak: 0, cur: 0, prize: null, players: [{ human: true, name: name, score: 0 }] };
    for (var i = 0; i < e.a.length; i++) R.open.push(false);
    el.roundTitle.textContent = 'СУПЕРИГРА';
    el.topic.textContent = ''; el.qtext.textContent = '';
    buildBoard(e.a); renderPlayers(); resetKeys(); setStage('wheel'); el.actions.classList.add('off'); setActive(0);
    $('.sc', card(0)).textContent = 'АВТО?';
    await say('Суперигра-ра! На кону — АВТОМОБИЛЬ. Слово из ' + e.a.length + ' букв.', 600);
    el.topic.textContent = e.t; el.qtext.textContent = e.q; SFX.coin();
    var n = e.a.length > 10 ? 5 : 4;
    await say('Назовите ' + n + ' ' + plural(n, 'букву', 'буквы', 'букв') + '. Если они есть в слове — я их открою.', 0);
    var letters = await pickLetters(n, 'Выберите ' + n + ' ' + plural(n, 'букву', 'буквы', 'букв'));
    var any = false;
    for (var k = 0; k < letters.length; k++) {
      var L = letters[k], pos = positions(L);
      R.used[L] = true;
      if (pos.length) { any = true; key(L).className = 'key hit'; await reveal(pos); SFX.ding(); } else key(L).className = 'key miss';
    }
    if (!any) { SFX.sad(); await say('Ни одной буквы не угадали… Но шанс ещё есть-есть!'); }
    var ok;
    if (complete()) ok = true;
    else {
      await say('У вас 45 секунд, чтобы назвать слово. Время пошло!', 500);
      var g = await enterWord({ cancel: false, time: 45000, banner: 'Слово целиком! Время идёт…' });
      ok = (g === R.word);
      if (!ok) { SFX.wrong(); await say(g ? '«' + g + '»?.. Нет!' : 'Время вышло-шло!', 600); }
    }
    await reveal(hiddenIdx(), true);
    if (ok) {
      SFX.fanfare(); setTimeout(function () { SFX.applause(); }, 500 * SPEED); confetti();
      await say('А-А-АВТОМОБИЛЬ!!! Слово «' + R.word + '» — и это победа в суперигре!', 1800);
    } else {
      SFX.sad();
      await say('Это было слово «' + R.word + '». Эх… Автомобиль уезжает обратно в гараж.', 1800);
    }
    return ok;
  }

  /* ---------- выпуск целиком ---------- */
  function startEpisode() {
    runId++;
    playEpisode(runId).catch(function (err) {
      if (err && err.abort) return;
      if (window.console) console.error(err);
      toMenu();
    });
  }

  function prizeList(list) {
    if (!list.length) return '';
    return '<ul class="won">' + list.map(function (p) { return '<li><span>' + p.e + '</span>' + esc(p.name) + '</li>'; }).join('') + '</ul>';
  }

  async function finishEpisode(ep) {
    save.games++;
    save.points += ep.points;
    if (ep.points > save.best) save.best = ep.points;
    if (ep.wonFinal) save.wins++;
    if (ep.superWin) save.supers++;
    ep.prizes.forEach(function (p) { save.prizes[p.id] = (save.prizes[p.id] || 0) + 1; });
    var before = rankOf(save.points - ep.points), after = rankOf(save.points);
    persist();
    var html = '<div class="tx">' + ep.text + '</div>' + (ep.points > 0 ? '<div class="pts">+' + fmt(ep.points) + '</div>' : '') +
      (ep.prizes.length ? '<div class="tx">В музей отправляется:</div>' + prizeList(ep.prizes) : '') +
      (after !== before ? '<div class="tx">Новое звание: <b>' + esc(after.name) + '</b>!</div>' : '');
    var c = await dialog({ title: ep.title, html: html, buttons: [{ id: 'again', label: 'ЕЩЁ ВЫПУСК', cls: 'btn-big' }, { id: 'menu', label: 'В МЕНЮ' }] });
    if (c === 'again') startEpisode(); else toMenu();
  }

  async function playEpisode() {
    var name = playerName();
    var ep = { points: 0, prizes: [], wonFinal: false, superWin: false, title: '', text: '' };
    var bots = shuffle(D.BOTS.slice());
    closeDialogs();
    show('game');
    el.hostText.textContent = ''; el.topic.textContent = ''; el.qtext.textContent = ''; el.board.innerHTML = ''; el.players.innerHTML = '';
    el.actions.classList.add('off'); setStage('wheel');
    await sleep(350);

    function lose(r, gen, prep) { // gen: «из финала», prep: «в финале»
      if (r.result === 'prize') {
        ep.prizes.push(r.prize);
        ep.title = 'ПРИЗ В СТУДИЮ!'; ep.text = 'Вы ушли из ' + gen + ' с чёрным ящиком. Очки тура сгорели, зато приз — ваш!';
      } else if (r.result === 'out') {
        ep.prizes.push(D.CONSOLATION);
        ep.title = 'НЕВЕРНОЕ СЛОВО'; ep.text = 'Вы назвали слово неправильно и покинули игру. Усатыч сочувственно шевелит усами.';
      } else {
        ep.prizes.push(D.CONSOLATION);
        ep.title = 'УВЫ-ВЫ…'; ep.text = 'В ' + prep + ' победу одержал другой игрок: ' + esc(r.winner) + '. Но без подарка мы вас не отпустим!';
      }
    }

    // ---- первый тур ----
    var r1 = await playRound({
      title: 'ПЕРВЫЙ ТУР', name: name, bots: [bots[0], bots[1]], entry: pickWord(D.WORDS), introduce: true,
      hello: 'Добрый вечер! В эфире капитал-шоу «Поле Чудесес»! Встречайте первую тройку игроков!'
    });
    if (r1.result !== 'win') { lose(r1, 'первого тура', 'первом туре'); return finishEpisode(ep); }
    ep.points += r1.score;
    await dialog({
      title: 'ТУР ВЫИГРАН!',
      html: '<div class="tx">Вы выходите в <b>финал</b>! Заработано в туре:</div><div class="pts">' + fmt(r1.score) + '</div><div class="tx">А пока — реклама-ма.</div>',
      buttons: [{ id: 'ok', label: 'ДАЛЬШЕ', cls: 'btn-big' }]
    });
    await adBreak();

    // ---- финал ----
    var r2 = await playRound({
      title: 'ФИНАЛ', name: name, bots: [bots[2], bots[3]], entry: pickWord(D.WORDS), introduce: true,
      hello: 'Финал! У барабана — победители своих троек. Игра пойдёт серьёзная-ная.'
    });
    if (r2.result !== 'win') {
      lose(r2, 'финала', 'финале');
      ep.text += ' Очки первого тура остаются за вами.';
      return finishEpisode(ep);
    }
    ep.points += r2.score; ep.wonFinal = true;

    // ---- суперигра ----
    var c = await dialog({
      title: 'ВЫ — ПОБЕДИТЕЛЬ!',
      html: '<div class="tx">Очки за выпуск:</div><div class="pts">' + fmt(ep.points) + '</div><div class="tx">Рискнёте в <b>СУПЕРИГРЕ</b>?<br>Победа — <b>АВТОМОБИЛЬ</b> и очки ×2.<br>Поражение — половина очков сгорит.</div>',
      buttons: [{ id: 'yes', label: 'СУПЕРИГРА!', cls: 'btn-big' }, { id: 'no', label: 'ЗАБРАТЬ ОЧКИ' }]
    });
    if (c === 'yes') {
      await adBreak();
      var ok = await superGame(name);
      if (ok) {
        ep.superWin = true; ep.points *= 2; ep.prizes.push(D.SUPER_PRIZE);
        ep.title = 'АВТОМОБИЛЬ!'; ep.text = 'Вы выиграли суперигру! Вся страна завидует, сосед уже просит прокатиться. Очки удвоены:';
      } else {
        ep.points = Math.floor(ep.points / 2 / 50) * 50;
        ep.title = 'ПОЧТИ-ЧТИ…'; ep.text = 'Суперигра не покорилась. Половина очков сгорела, но вы всё равно победитель выпуска!';
      }
    } else {
      ep.title = 'ПОБЕДА!'; ep.text = 'Вы забрали выигрыш и ушли красиво. Усатыч жмёт вам руку и щекочет усами.';
      SFX.applause();
    }
    return finishEpisode(ep);
  }

  /* ---------- запуск ---------- */
  function start() {
    layout(); applySound(); refreshTitle();
    if (document.fonts && document.fonts.load) {
      Promise.all([document.fonts.load('16px Russo'), document.fonts.load('16px Ruslan'), document.fonts.load('16px Pixel')]).then(function () { if (wheelSize) drawWheel(); }, function () { });
    }
  }
  start();
  // для отладки и автотестов
  window.PCH = {
    save: save, state: function () { return R; }, screen: function () { return screen; },
    test: {
      ad: function () { runId++; return adBreak().catch(function () { }); },
      superGame: function () { runId++; closeDialogs(); show('game', true); return superGame(playerName()).catch(function () { }); }
    }
  };
})();

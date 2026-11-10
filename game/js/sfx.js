/* Поле Чудесес — звук. Всё синтезируется на лету через WebAudio, файлов нет. */
(function () {
  'use strict';
  var ctx = null, master = null, enabled = true, noiseBuf = null;

  function ensure() {
    if (!enabled) return null;
    try {
      if (!ctx) {
        var AC = window.AudioContext || window.webkitAudioContext;
        if (!AC) return null;
        ctx = new AC();
        master = ctx.createGain();
        master.gain.value = 0.55;
        master.connect(ctx.destination);
      }
      if (ctx.state === 'suspended') ctx.resume();
      return ctx;
    } catch (e) { return null; }
  }

  function tone(freq, dur, opt) {
    var c = ensure(); if (!c) return;
    opt = opt || {};
    var t0 = c.currentTime + (opt.at || 0);
    var o = c.createOscillator(), g = c.createGain();
    o.type = opt.type || 'square';
    o.frequency.setValueAtTime(freq, t0);
    if (opt.to) o.frequency.exponentialRampToValueAtTime(opt.to, t0 + dur);
    var v = opt.vol == null ? 0.2 : opt.vol;
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.exponentialRampToValueAtTime(v, t0 + 0.012);
    g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
    o.connect(g); g.connect(master);
    o.start(t0); o.stop(t0 + dur + 0.03);
  }

  function noise(dur, opt) {
    var c = ensure(); if (!c) return;
    opt = opt || {};
    if (!noiseBuf) {
      noiseBuf = c.createBuffer(1, c.sampleRate, c.sampleRate);
      var d = noiseBuf.getChannelData(0);
      for (var i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    }
    var t0 = c.currentTime + (opt.at || 0);
    var s = c.createBufferSource(); s.buffer = noiseBuf; s.loop = true;
    var f = c.createBiquadFilter(); f.type = opt.ftype || 'bandpass'; f.frequency.value = opt.freq || 1800; f.Q.value = opt.q || 0.8;
    var g = c.createGain(); var v = opt.vol == null ? 0.15 : opt.vol;
    g.gain.setValueAtTime(0.0001, t0);
    g.gain.exponentialRampToValueAtTime(v, t0 + (opt.attack || 0.01));
    g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
    s.connect(f); f.connect(g); g.connect(master);
    s.start(t0, Math.random() * 0.5); s.stop(t0 + dur + 0.03);
  }

  function seq(notes, step, opt) {
    opt = opt || {};
    for (var i = 0; i < notes.length; i++) {
      if (!notes[i]) continue;
      tone(notes[i], (opt.len || step) * 0.95, { at: (opt.at || 0) + i * step, type: opt.type || 'square', vol: opt.vol || 0.14 });
    }
  }

  var N = { C4: 261.6, D4: 293.7, E4: 329.6, F4: 349.2, G4: 392, A4: 440, B4: 493.9, C5: 523.3, D5: 587.3, E5: 659.3, F5: 698.5, G5: 784, A5: 880, B5: 987.8, C6: 1046.5, G3: 196, C3: 130.8, F3: 174.6, E3: 164.8, A3: 220 };

  var SFX = {
    unlock: function () { ensure(); },
    setEnabled: function (v) { enabled = !!v; if (!ctx) return; if (!enabled && ctx.state === 'running') ctx.suspend(); if (enabled) ensure(); },
    isEnabled: function () { return enabled; },
    click: function () { tone(660, 0.05, { vol: 0.12 }); },
    blip: function () { tone(420 + Math.random() * 80, 0.025, { vol: 0.035, type: 'triangle' }); },
    tick: function () { tone(1400, 0.03, { vol: 0.16, type: 'square' }); noise(0.03, { freq: 3000, vol: 0.08 }); },
    flip: function () { noise(0.12, { freq: 900, vol: 0.12, q: 2 }); tone(880, 0.09, { vol: 0.08, type: 'triangle', to: 1320 }); },
    ding: function () { tone(N.E5, 0.18, { type: 'triangle', vol: 0.28 }); tone(N.C6, 0.5, { type: 'triangle', vol: 0.28, at: 0.12 }); tone(N.G5, 0.5, { type: 'sine', vol: 0.12, at: 0.12 }); },
    wrong: function () { tone(140, 0.55, { type: 'sawtooth', vol: 0.22, to: 90 }); tone(147, 0.55, { type: 'square', vol: 0.1, to: 95 }); },
    bankrupt: function () { seq([N.G4, N.E4, N.C4, N.G3], 0.2, { type: 'sawtooth', vol: 0.18, len: 0.26 }); tone(110, 0.7, { type: 'sawtooth', vol: 0.2, at: 0.8, to: 60 }); },
    coin: function () { tone(N.B5, 0.08, { vol: 0.14 }); tone(1318.5, 0.35, { vol: 0.14, at: 0.08 }); },
    prize: function () { seq([N.C5, N.E5, N.G5, N.C6, N.G5, N.C6], 0.11, { vol: 0.15 }); },
    drum: function () { for (var i = 0; i < 16; i++) noise(0.06, { at: i * 0.06, freq: 300 + i * 20, vol: 0.12 + i * 0.008, q: 1.5 }); },
    fanfare: function () {
      seq([N.C5, N.C5, N.C5, N.E5, 0, N.G5, N.E5, N.G5, N.C6], 0.13, { vol: 0.17 });
      seq([N.C4, 0, N.E4, 0, N.G4, 0, N.G4, 0, N.C5], 0.13, { vol: 0.12, type: 'triangle' });
      tone(N.C6, 0.8, { at: 1.17, vol: 0.18 }); tone(N.E5, 0.8, { at: 1.17, vol: 0.12, type: 'triangle' });
    },
    applause: function () {
      for (var i = 0; i < 70; i++) noise(0.05, { at: Math.random() * 1.8, freq: 1500 + Math.random() * 2500, vol: 0.05 + Math.random() * 0.06, q: 1 });
      noise(2.0, { freq: 2500, vol: 0.05, q: 0.4, attack: 0.3 });
    },
    sad: function () { seq([N.E4, N.D4 * 1.0595, N.D4, N.C4 * 1.0595], 0.32, { type: 'triangle', vol: 0.22, len: 0.36 }); },
    staticNoise: function (dur) { noise(dur || 0.5, { ftype: 'highpass', freq: 1200, vol: 0.08, q: 0.3 }); },
    // заставка: бодрая мелодия «капитал-шоу»
    jingle: function () {
      var m = [N.G4, N.C5, N.E5, N.G5, N.E5, N.C5, N.A4, N.C5, N.F5, N.A5, N.F5, N.C5, N.B4, N.D5, N.G5, N.B5, N.G5, N.D5, N.C5, N.E5, N.G5, N.C6, 0, N.C6];
      seq(m, 0.14, { vol: 0.13 });
      var b = [N.C3, 0, N.C3, 0, N.C3, 0, N.F3, 0, N.F3, 0, N.F3, 0, N.G3, 0, N.G3, 0, N.G3, 0, N.C3, 0, N.E3, 0, N.G3, N.C4];
      seq(b, 0.14, { vol: 0.16, type: 'triangle' });
      for (var i = 0; i < 24; i += 2) noise(0.04, { at: i * 0.14, freq: 5000, vol: 0.05, q: 0.5 });
    }
  };
  window.PCH_SFX = SFX;
})();

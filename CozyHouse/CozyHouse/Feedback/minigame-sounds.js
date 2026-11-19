// Sound and vibration for the Activities mini-games (Minigames/minigames.html). The app runs this once the page has
// loaded (WebSounds.install in MiniGameView.swift).
//
// The page is a copy of the HTML version's games, made again by a script whenever they change, so it isn't edited.
// This listens from outside instead:
//   - mgApi.progress / hint / finish: what every game reports (a leaf caught, a book shelved, "Almost! Watch again"),
//   - the touches on the game window (the mop, the sponge, the quilt, picking up a book),
//   - what appears in each game's drawing (a leaf landing on the floor, a dish on the rack, a soap bubble, sparkles),
//   - the page's own little beeps (the fairy lights' notes), played by the app instead.
// The sounds are made in Feedback/SynthActivities.swift; each one is asked for by name.
(function () {
  if (typeof mgApi === 'undefined' || window.__mgSounds) return;
  window.__mgSounds = true;

  const post = m => { try { webkit.messageHandlers.sound.postMessage(m); } catch (e) {} };
  const sfx = (s, v, h) => post(h ? { s, v: v == null ? 1 : v, h } : { s, v: v == null ? 1 : v });
  const loop = (s, v) => post({ loop: s, v });
  let timers = [];
  const later = (f, ms) => timers.push(setTimeout(f, ms));
  const last = {};
  const every = (key, ms) => { const now = performance.now(); if (last[key] && now - last[key] < ms) return false; last[key] = now; return true; };

  let game = null, prog = 0, hint = '', starting = false, observers = [];
  let down = false, lx = 0, ly = 0, lt = 0, dist = 0, progAtDown = 0, grabbed = null;
  let changed = 0, perk = 0, pouring = null;
  const stage = document.querySelector('#mgModal .mg-stage');

  // ---------- what the games report ----------

  const api = { progress: mgApi.progress, hint: mgApi.hint, finish: mgApi.finish };
  mgApi.progress = function (p) {
    const was = prog; prog = p;
    api.progress.apply(this, arguments);
    if (starting) return;
    if (p !== was) changed = performance.now();
    if (p > was + 1e-6) gained(p - was, p);
  };
  mgApi.hint = function (t) {
    const was = hint; hint = t;
    api.hint.apply(this, arguments);
    if (!starting && t !== was) hinted(t);
  };
  mgApi.finish = function () {
    const first = !mgFin;
    api.finish.apply(this, arguments);
    if (first) finished();
  };

  const start0 = window.startGame;
  window.startGame = function () {
    end();
    starting = true; prog = 0; hint = ''; perk = 0;
    try { start0.apply(this, arguments); } finally { starting = false; }
    game = mgCur ? mgCur.id : null;
    watch();
  };
  // the page's own stop() (the ✕, the done card): the game is over
  const stop0 = window.stop;
  window.stop = function () { end(); return stop0.apply(this, arguments); };

  function end() {
    timers.forEach(clearTimeout); timers = [];
    observers.forEach(o => o.disconnect()); observers = [];
    if (pouring) { loop(pouring, 0); pouring = null; }
    game = null; down = false; grabbed = null;
  }

  // Something counted: a leaf, a fold, a book, a bunny...
  function gained(d, p) {
    switch (game) {
      case 'leaves': sfx(d > 1.5 / 12 ? 'mg_leaf_gold' : 'mg_leaf_basket', 1, 'light'); break;   // gold leaves count 2
      case 'bunnies': sfx('mg_poof', 1, 'light'); break;
      case 'books': sfx('mg_book_in', 1, 'light'); break;
      case 'laundry':
        if (Math.round(p * 9) % 3 === 0) { sfx('mg_fold_half', 1, 'light'); later(() => sfx('mg_stack', 0.9), 330); }
        else sfx('mg_fold', 1, 'selection');
        break;
      case 'plant': { const q = Math.floor(p * 4); if (q > perk && q < 4) { perk = q; sfx('mg_perk' + q, 0.9, 'light'); } break; }
      case 'bed': if (/^Tap the pillow/.test(hint)) sfx('mg_pillow', 1, 'light'); break;   // a fluff (the quilt counts as it moves)
    }
  }

  function hinted(t) {
    if (/^Almost! Watch again/.test(t)) later(() => sfx('mg_lights_wrong', 0.9, 'warning'), 120);
    else if (/^Nice! One more light/.test(t)) sfx('mg_lights_round', 0.8);
    else if (/^Not yet/.test(t)) sfx('mg_nope', 0.9, 'warning');
    else if (/^That gap is for a different book/.test(t)) sfx('mg_nope', 0.7);
    else if (/^Tap the pillow/.test(t)) sfx('mg_quilt', 1, 'light');
    else if (/^Ring the bell/.test(t)) sfx('mg_card', 0.7);
  }

  function finished() {
    if (pouring) { loop(pouring, 0); pouring = null; }
    if (game === 'lights') sfx('mg_lights_on', 1, 'success');
    else {
      if (game === 'bed') sfx('mg_plush', 1);
      later(() => sfx('mg_clear', 1, 'success'), game === 'bed' ? 160 : game === 'order' ? 350 : 0);
    }
    later(() => sfx('mg_card', 0.8), 720);           // the done card pops up (the page waits 700 ms)
  }

  // ---------- the page's beeps ----------
  // The games make little sine beeps with the Web Audio API (the fairy lights' notes, the serving bell). The page
  // gets a stand-in that passes the note on to the app instead, which plays it as a music-box note (or the bell).

  function tone(f) {
    if (!game) return;
    const m = Math.max(48, Math.min(96, Math.round(69 + 12 * Math.log2(f / 440))));
    if (game === 'order') { sfx('mg_bell', 1, 'medium'); later(() => sfx('mg_stamp', 0.8, 'light'), 180); return; }
    if (game === 'lights' && mgFin) return;          // the win: mg_lights_on plays one warm chord instead
    sfx('mg_fairy_' + m, 0.9);
  }
  function Ctx() { this.currentTime = 0; this.destination = {}; this.state = 'running'; }
  Ctx.prototype.createOscillator = function () {
    const o = { type: 'sine', frequency: { value: 440 }, connect: x => x, start() { tone(o.frequency.value); }, stop() {} };
    return o;
  };
  Ctx.prototype.createGain = function () {
    const n = () => {};
    return { gain: { value: 1, setValueAtTime: n, linearRampToValueAtTime: n, exponentialRampToValueAtTime: n }, connect: x => x };
  };
  Ctx.prototype.resume = function () { return Promise.resolve(); };
  window.AudioContext = window.webkitAudioContext = Ctx;

  // ---------- touches ----------
  // On the game window, after the game's own handlers (they're on its drawing, inside), so what changed is known.

  stage.addEventListener('pointerdown', e => {
    if (!game || mgFin) return;
    down = true; lx = e.clientX; ly = e.clientY; lt = e.timeStamp; dist = 0; progAtDown = prog; grabbed = null;
    const t = e.target.closest ? e.target : e.target.parentElement;
    switch (game) {
      case 'mop': sfx('mg_mop_down', 0.8, 'light'); break;
      case 'plant': sfx('mg_can', 0.55); break;
      case 'books': { const b = t && t.closest('.book'); if (b && b.style.cursor !== 'default') { grabbed = b; sfx('mg_book_lift', 0.9, 'selection'); } break; }
      case 'bed': {                                 // the game picks the bunny up anywhere near it, so this does too
        const b = stage.querySelector('.bun'), r = b && b.getBoundingClientRect();
        if (r && /bunny/.test(hint) && e.clientX > r.left - 20 && e.clientX < r.right + 20 && e.clientY > r.top - 20 && e.clientY < r.bottom + 20) {
          grabbed = 'bunny'; sfx('mg_pick', 0.9, 'selection');
        }
        break;
      }
    }
  });

  // Rubbing (the mop, the sponge, the quilt): a stroke sound every so far you move (but not more often than a real
  // hand would make them), louder the faster you go.
  stage.addEventListener('pointermove', e => {
    if (!down || !game || mgFin) return;
    const d = Math.hypot(e.clientX - lx, e.clientY - ly), dt = Math.max(8, e.timeStamp - lt);
    lx = e.clientX; ly = e.clientY; lt = e.timeStamp; dist += d;
    const v = Math.min(1, 0.35 + (d / dt) * 0.5), now = performance.now(), busy = now - changed < 250;
    const stroke = (far, gap) => { if (dist < far || !every('stroke', gap)) return false; dist = 0; return true; };
    if (game === 'mop') { if (stroke(34, 120)) sfx('mg_mop', busy ? v : v * 0.55); }               // quieter over clean boards
    else if (game === 'dishes') { if (stroke(26, 90) && busy) sfx('mg_scrub', v); }                // only while it cleans
    else if (game === 'bed') { if (stroke(30, 130) && busy && /quilt/i.test(hint)) sfx('mg_cloth', v * 0.8); }
  });

  const lift = () => {
    if (!down) return;
    down = false;
    if (game === 'books' && grabbed && prog === progAtDown) sfx('mg_book_back', 0.8);        // not its gap: back it goes
    if (game === 'bed' && grabbed === 'bunny' && !mgFin) sfx('mg_book_back', 0.6);
    grabbed = null;
  };
  stage.addEventListener('pointerup', lift);
  stage.addEventListener('pointercancel', lift);

  // ---------- what appears in the drawing ----------

  function watch() {
    const see = (sel, fn, opts) => {
      const el = stage.querySelector(sel);
      if (!el) return;
      const o = new MutationObserver(fn);
      o.observe(el, opts || { childList: true });
      observers.push(o);
    };
    const added = (ms, test) => ms.some(m => [...m.addedNodes].some(n => n.nodeType === 1 && (!test || test(n))));

    // sparkles, in every game (a book shelved, a bunny gone, a dish clean...)
    stage.querySelectorAll('svg').forEach(svg => {
      const o = new MutationObserver(ms => {
        for (const m of ms) for (const n of m.addedNodes) {
          if (n.nodeType !== 1 || !n.querySelector('.spk')) continue;
          const k = n.querySelectorAll('.spk').length;
          if (game === 'dishes' && !mgFin && k === 6) sfx('mg_squeaky', 1, 'light');      // a dish is clean
          else if (every('spk', 120)) sfx('mg_twinkle', Math.min(1, 0.3 + k * 0.06));
        }
      });
      o.observe(svg, { childList: true });
      observers.push(o);
    });

    switch (game) {
      case 'leaves':
        see('.fallen', ms => { if (added(ms) && every('floor', 160)) sfx('mg_leaf_floor', 0.45); });
        see('.lv', ms => { if (added(ms) && every('rustle', 700)) sfx('mg_leaf_rustle', 0.3); });
        break;
      case 'dishes':
        later(() => sfx('mg_slosh', 0.7), 120);    // the first dish comes up
        see('.bubs', ms => { if (added(ms) && every('bubble', 110)) sfx('mg_bubble', 0.3 + Math.random() * 0.25); });
        see('.racked', ms => { if (added(ms) && every('rack', 300)) sfx('mg_rack', 1, 'light'); });
        see('.sink', ms => { if (added(ms)) sfx('mg_slosh', 0.8); });
        break;
      case 'laundry':
        later(() => sfx('mg_cloth_in', 0.8), 60);
        see('.items', ms => { if (added(ms, n => n.classList.contains('shirt'))) sfx('mg_cloth_in', 0.8); });
        see('.arrow', ms => {                       // a swipe the wrong way wiggles the arrow
          if (ms.some(m => m.target.classList && m.target.classList.contains('shake')) && every('shake', 250)) sfx('mg_nope', 0.6);
        }, { subtree: true, attributes: true, attributeFilter: ['class'] });
        break;
      case 'plant': {
        // the water: on (and where it lands) from the stream's own drawing, every frame
        const sg = stage.querySelector('.streamg'), spl = stage.querySelector('.spl');
        see('.streamg', () => {
          let want = null;
          if (sg.getAttribute('opacity') === '1') {
            const y = parseFloat(((spl.getAttribute('transform') || '').match(/translate\([^ ]+ ([\d.]+)/) || [])[1]);
            want = y < 280 ? 'mg_pour_soil' : 'mg_pour_splash';
          }
          if (want === pouring) return;
          if (pouring) loop(pouring, 0);
          if (want) loop(want, 0.9);
          pouring = want;
        }, { attributes: true, attributeFilter: ['opacity'] });
        break;
      }
      case 'bunnies': {
        const up = new WeakSet();
        stage.querySelectorAll('svg').forEach(svg => {
          const o = new MutationObserver(ms => ms.forEach(m => {
            const b = m.target;
            if (!b.classList || !b.classList.contains('dbun')) return;
            if (b.style.transform === 'translateY(0px)') { if (!up.has(b)) { up.add(b); sfx('mg_peek', 0.45); } }
            else up.delete(b);
          }));
          o.observe(svg, { subtree: true, attributes: true, attributeFilter: ['style'] });
          observers.push(o);
        });
        break;
      }
      case 'order': {
        // each ingredient shows as it goes in: the pour (espresso or milk), the honey, the cinnamon
        const svg = stage.querySelector('svg');
        const o = new MutationObserver(ms => ms.forEach(m => {
          const el = m.target;
          if (!el.getAttribute || el.getAttribute('opacity') !== '1' || m.oldValue === '1') return;
          if (el.classList.contains('pour')) sfx(el.getAttribute('stroke') === '#6B3F26' ? 'mg_espresso' : 'mg_milk', 1, 'light');
          else if (el.classList.contains('honey')) sfx('mg_honey', 1, 'light');
          else if (el.classList.contains('cin')) sfx('mg_sprinkle', 1, 'light');
        }));
        o.observe(svg, { subtree: true, attributes: true, attributeFilter: ['opacity'], attributeOldValue: true });
        observers.push(o);
        break;
      }
    }
  }
})();

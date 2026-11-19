// Sound and vibration for the café sim (Cafe/cafe.html). The app runs this once the page has loaded, before its own
// setup (WebSounds.install in CafeSimView.swift).
//
// The page is a copy of Shannon's café design page, copied again when it changes, so it isn't edited. Its functions
// (walkTo, dkToggle, addStem, openGift...) are the page's own globals, so this wraps them: each still does exactly
// what it did, and asks the app for a sound as it goes. A function the page no longer has is simply skipped. A few
// buttons that have no function of their own (the straw or bow, Keep) are heard through their clicks.
// The sounds are made in Feedback/SynthActivities.swift; each one is asked for by name.
(function () {
  if (!window.CAFE || window.__cafeSounds) return;
  window.__cafeSounds = true;

  const post = m => { try { webkit.messageHandlers.sound.postMessage(m); } catch (e) {} };
  const sfx = (s, v, h) => post(h ? { s, v: v == null ? 1 : v, h } : { s, v: v == null ? 1 : v });
  const later = (f, ms) => setTimeout(f, ms);
  const last = {};
  const every = (key, ms) => { const now = performance.now(); if (last[key] && now - last[key] < ms) return false; last[key] = now; return true; };
  const $ = s => document.querySelector(s);

  // wrap(name, before, after): before(...args) runs first and may return a note for after(note, ...args)
  function wrap(name, before, after) {
    const f = window[name];
    if (typeof f !== 'function') return;
    window[name] = function () {
      let note;
      try { if (before) note = before.apply(this, arguments); } catch (e) {}
      const r = f.apply(this, arguments);
      try { if (after) after.apply(this, [note].concat([].slice.call(arguments))); } catch (e) {}
      return r;
    };
  }

  // ---------- getting around ----------

  // soft steps for as long as the walk takes (walkTo's own timing)
  let steps = [];
  wrap('walkTo', (x, y) => {
    const c = $('#me');
    steps.forEach(clearTimeout); steps = [];
    if (!c) return;
    const d = Math.hypot(x - parseFloat(c.style.left), y - parseFloat(c.style.top));
    if (!(d > 4)) return;
    const ms = Math.round(Math.min(950, Math.max(260, d * 3.2)));
    for (let t = 30; t < ms - 60; t += 190) steps.push(setTimeout(() => sfx('cf_step', 0.45), t));
  });
  wrap('hutZoom', (s, into) => {
    sfx(into ? 'cf_zoom_in' : 'cf_zoom_out', 0.8);
    if (into && s === 'kitchen') later(() => sfx('shop_open', 0.5), 380);     // the drinks hut's little bell
    if (into && s === 'flowers') later(() => sfx('cf_rustle', 0.7), 380);
  });
  wrap('nookZoom', into => sfx(into ? 'cf_zoom_in' : 'cf_zoom_out', 0.8));
  wrap('rollBlind', delay => later(() => sfx('cf_blind_up', 0.9, 'light'), delay || 0));
  wrap('dropBlind', () => later(() => sfx('cf_blind_down', 0.9), 100));
  // other moves (the ones that don't zoom) fade across
  wrap('go', s => {
    const from = S.screen;
    const zoom = (from === 'deck' && HUTPT[s]) || (HUTPT[from] && s === 'deck') || (from === 'room' && s === 'tray') || (from === 'tray' && s === 'room');
    if (!zoom && s !== from) sfx('ui_swipe', 0.5);
  });
  CAFE.go = window.go;                             // the app's back arrow goes through CAFE.go
  wrap('react', t => { if (/^zzz/.test(t)) sfx('cf_hammock', 0.9); });

  // ---------- gifts, sips and bites ----------

  wrap('openGift', id => { if (S.trays[ME].some(x => x.id === id)) sfx('cf_gift_open', 1, 'medium'); });
  // timed to the page's own animation: three sips (or bites), a heart after each, then "Ahh ♡"
  wrap('sipMoment', it => {
    const dk = it.look && it.look.dk, bite = it.kind !== 'drink';
    const at = dk ? [1500, 2400, 3300] : [1300, 2100, 2900], heart = dk ? 420 : 400, ahh = dk ? 4500 : 4100;
    at.forEach(t => { later(() => sfx(bite ? 'cf_bite' : 'cf_sip', 0.9, 'light'), t); later(() => sfx('cf_heart', 0.6), t + heart); });
    later(() => sfx('cf_ahh', 0.9), ahh);
  });
  wrap('savour', () => later(() => sfx('cf_heart', 0.7), 500));
  wrap('takeTo', () => sfx('cf_give', 0.9, 'light'));
  wrap('placeGift', () => later(() => sfx('cf_place', 1, 'medium'), 360));
  wrap('openLeft', () => sfx('cf_paper', 0.7));

  // ---------- the drinks hut ----------

  // picking a drink off the sampler, putting it back, or a glass gliding from the shelf
  wrap('dkFlip', () => { if (S.dk) sfx('cf_glass', S.dk.step === 'cup' ? 1 : 0.8, 'selection'); });
  wrap('dkGo', () => sfx('ui_swipe', 0.45));
  wrap('dkMain', () => ({ step: S.dk && S.dk.step, i: S.dk && S.dk.i, coins: S.coins }), was => {
    if (was.step === 'pick' && was.i != null) sfx('ui_confirm', 0.7, 'light');      // "Make this!"
    else if (was.step === 'cup' && S.coins < was.coins) sfx('cf_coin', 1, 'light'); // a new glass, bought
  });
  wrap('dkToggle', k => {
    const d = S.dk;
    if (!d || d.step !== 'mix') return;
    if (d.adds.includes(k)) sfx('cf_ing_out', 0.8, 'selection');
    else sfx(ingredient(k, d.type), 1, 'light');
  });
  // how each ingredient goes in, from what the page says about it (DKI: where it sits, a syrup, milk...)
  function ingredient(k, type) {
    const I = DKI[k] || {}, at = (I[type] && I[type].at) || I.at || '';
    if (k === 'ice') return 'cf_ice';
    if (k === 'pearls') return 'cf_pearls';
    if (k === 'popstraw' || k === 'popmango') return 'cf_pops';
    if (k === 'sparkling' || at === 'fill') return 'cf_fizz';
    if (k === 'honey') return type === 'tea' ? 'cf_dipper' : 'cf_syrup';
    if (I.pour || k === 'brownsugar') return 'cf_syrup';
    if (I.lt) return 'cf_milk';
    if (type === 'boba' && (I.bbase || I.base)) return 'cf_pour';
    if (I.base) return 'cf_tealeaf';
    if (['lychee', 'rainbow', 'mochi', 'pudding'].includes(k)) return 'cf_jelly';
    if (at === 'lean') return 'cf_stick';
    if (at === 'side') return 'cf_leafy';
    if (at === 'rim') return 'cf_rim';
    if (k === 'orange' && at === 'wall') return 'cf_squeeze';
    if (at === 'float' || at === 'top') return 'cf_float';
    if (at === 'wall' || at === 'mid') return 'cf_plop_light';
    return 'cf_plop';
  }
  // paying: the coins hop out of the button into the glass, one every 60 ms, each landing 0.6 s later
  wrap('payCoins', n => {
    const k = Math.min(8, Math.max(3, n));
    sfx('ui_tab', 0.7, 'light');
    for (let i = 0; i < k; i++) later(() => sfx('cf_coin', 0.75), 560 + i * 60);
  });
  // the serving tray slides in, the drink settles on it; a new secret recipe gets a fanfare
  wrap('dkReveal', (it, first) => {
    sfx('cf_tray', 0.9);
    later(() => sfx('cf_set', 0.9, 'light'), 1100);
    if (first) later(() => sfx('jg_win', 1, 'success'), 700);
    else later(() => sfx('cf_ready', 1), 1150);
  });
  wrap('svGive', () => { const c = $('#svCard'); if (c && !c.classList.contains('flip')) sfx('cf_card_flip', 0.9, 'selection'); });
  // the older drinks (not in the hut's new flow any more, but still in the page)
  wrap('addIng', () => sfx('cf_plop', 0.9, 'light'));
  wrap('finish', () => sfx('cf_ready', 1));

  // ---------- the flower table ----------

  wrap('addStem', () => S.fl.arr.length, n => { if (S.fl.arr.length > n) sfx('cf_stem', 1, 'light'); });
  wrap('bqDown', () => { if (every('bq', 150)) sfx('cf_rustle', 0.5); });
  wrap('toFront', () => sfx('cf_rustle', 0.6, 'selection'));
  wrap('finishBouquet', () => S.bag.length, n => { if (S.bag.length > n) sfx('cf_wrap', 1, 'light'); });
  wrap('showBouquet', () => later(() => sfx('cf_bouquet', 1, 'success'), 450));

  // ---------- vases, notes, the bag, sheets, messages ----------

  wrap('buyVase', () => S.coins, c => { if (S.coins < c) sfx('jg_buy', 1, 'success'); });
  wrap('putInVase', () => sfx('cf_vase', 1, 'light'));
  wrap('noteModal', () => sfx('cf_paper', 0.9));
  wrap('askNote', () => sfx('cf_paper', 0.9));
  wrap('openBag', () => sfx('cf_basket_open', 0.9, 'light'));
  wrap('sheet', () => { if (!$('#sheet.on')) sfx('ui_sheet_up', 0.8); });
  wrap('closeSheet', () => { if ($('#sheet.on')) sfx('ui_sheet_down', 0.7); });
  wrap('showNews', () => sfx('ui_coach', 0.8));
  wrap('sparkAt', (x, y, delay) => later(() => sfx('cf_twinkle', 0.5), delay || 0));
  // a message: a soft note, or a gentle "not yet" when it says you can't (too few coins, something missing)
  wrap('toast', m => {
    if (/and you have|needs |first\.|Tap an ingredient|full bouquet|is full/.test(m)) sfx('ui_warn', 0.6, 'warning');
    else sfx('cf_toast', 0.6);
  });

  // writing a note: a little pencil scratch as you type
  document.addEventListener('input', e => {
    if (e.target.closest && e.target.closest('#modal') && every('pencil', 70)) sfx('cf_pencil', 0.55);
  }, true);

  // buttons with no function of their own
  document.addEventListener('click', e => {
    const t = e.target.closest ? e.target : e.target.parentElement;
    if (!t || !t.closest) return;
    let b;
    if ((b = t.closest('[data-touch]'))) {
      const kind = S.dk && DKT[S.dk.type] && DKT[S.dk.type].touch;
      sfx(b.dataset.touch === 'none' ? 'ui_tab' : kind === 'straw' ? 'cf_straw' : 'cf_ribbon', 0.9, 'selection');
    }
    else if (t.closest('#rvKeep')) later(() => sfx('cf_basket', 0.9, 'light'), 520);   // it drops into your basket
    else if (t.closest('[data-paper]')) sfx('cf_paper', 0.7, 'selection');
    else if (t.closest('[data-rib]')) sfx('cf_ribbon', 0.8, 'selection');
    else if (t.closest('[data-svf], .bcell')) sfx('ui_pop', 0.7, 'selection');
  }, true);
})();

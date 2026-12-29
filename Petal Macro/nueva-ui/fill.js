// Tells if a blue hive underfills or overfills. Used by phone.html and stats.html.
// Numbers: "Blue Hive Guide" by PineCheese, zephyr, chomik and more (BSGH), sections 2.9.1 and 2.9.2,
// and "Reading Hourly Reports" by ayu (.ayuma). They are for Pine Tree without field boost, tad sync, glitter extend or honeyday.
//
// fillCheck({
//   gathers: [{ t, dur, full, field, boosted, bag: [{ t: seconds from the start, v: % }] }],  seconds; full = it left because of the bag limit
//   hours, convertShare (0-100), converts: [seconds of each],
//   gatherBuffs: { focus, blueboost, bombcombo: average while gathering },  now: { clock, blessing, bloat, tideblessing },  nectar: { comforting: 0-100, ... }
// })
(function (root) {
  const NAMES = { '-3': 'Extreme underfill', '-2': 'Underfill', '-1': 'Slight underfill', 0: 'Normal', 1: 'Slight overfill', 2: 'Overfill', 3: 'Extreme overfill' };
  const num = (v) => typeof v === 'number' && isFinite(v), avg = (a) => a.reduce((t, x) => t + x, 0) / a.length;
  const median = (a) => { const s = a.slice().sort((x, y) => x - y), h = s.length >> 1; return s.length % 2 ? s[h] : (s[h - 1] + s[h]) / 2; };
  const clock = (s) => Math.floor(Math.round(s) / 60) + 'm ' + String(Math.round(s) % 60).padStart(2, '0') + 's';

  const FIELDS = ['Mountain Top', 'Blue Flower', 'Pine Tree', 'Bamboo', 'Cactus', 'Clover', 'Coconut', 'Dandelion', 'Mushroom', 'Pepper', 'Pineapple', 'Pumpkin', 'Rose', 'Spider', 'Strawberry', 'Stump', 'Sunflower'], BOOST = 900;

  // the gathers of a day or a session. rows: [{ t, bag: % or null }], events: [{ t, k: state, x: text }], both in order of time
  function fillGathers(rows, events) {
    const out = [], boost = {}; let g = null, held = false, any = -BOOST;
    const close = (t, full) => { if (g && t > g.t) out.push({ ...g, dur: t - g.t, full, bag: rows.filter((r) => r.t >= g.t && r.t < t && num(r.bag)).map((r) => ({ t: r.t - g.t, v: r.bag })) }); g = null; };
    for (const e of events) {
      if (e.k === 'Boosted') { const f = FIELDS.find((n) => e.x.includes(n)); if (f) boost[f] = e.t; }
      else if (e.x.startsWith('Field was Boosted')) { any = e.t; if (g) g.boosted = true; } // dice, glitter or booster. It comes with any state
      else if (e.k === 'Gathering' && e.x.startsWith('Ended')) { close(e.t, / Bag Limit/.test(e.x)); held = false; }
      else if (e.k === 'Gathering' && e.x.includes(' - Limit')) { // a second start without an end: the first one was not a complete gather
        const h = e.x.split(' - Limit')[0], field = FIELDS.find((n) => h.includes(n)) || 'Other';
        g = held ? null : { t: e.t, field, boosted: /Boost/.test(h) || e.t - any < BOOST || e.t - (boost[field] ?? -BOOST) < BOOST };
      }
      else if (e.k === 'Paused') { held = held || !!g; g = null; } // it writes the start again after the pause: that is not a new gather
      else if (/^(Converting|Resetting)$/.test(e.k)) { close(e.t, false); held = false; }
      else if (/^(Begin|End|Traveling)$/.test(e.k)) { g = null; held = false; }
    }
    return out;
  }
  // the seconds of each trip to the hive. The backpack and the balloon are one trip. rows: [{ t, d: seconds, k: state, cut: nothing was saved after it }]
  function fillConverts(rows) {
    const out = []; let c = 0, end = 0; const close = () => { if (c >= 20) out.push(c); c = 0; };
    for (const r of rows) {
      if (r.k === 'Converting') { c += r.d; end = r.t + r.d; } else if (c && (r.k === 'Gathering' || r.t - end > 60)) close();
      if (r.cut) close();
    }
    close(); return out;
  }

  // one gather: how fast the bag got full, or how full it was after 10 minutes. null: it does not count
  function one(g) {
    const n = g.bag.length, s = g.bag.map((x, i) => num(x) ? { t: i * g.dur / n, v: x } : x).filter((x) => num(x.v)), v = s.map((x) => x.v), before = (i) => i >= 3 && v[i - 3] >= 60; // it was getting full, it did not jump
    if (s.length < 5 || g.dur < 60 || Math.max(...v) === 0 || median(v.slice(0, 3)) >= 50) return null; // too short, the bag was not read, or it did not start empty
    if (s.some((x, i) => (i + 1 < s.length ? s[i + 1].t : g.dur) - x.t > 45) || s[0].t > 45) return null; // there are readings missing
    let full = 0, est = false;
    // the bag jumps to 100% when the balloon is converted, so a jump or the last readings are not a full bag. A bag that empties in the field was full: the Micro-Converter
    for (let i = 3; i < v.length - 2 && !full; i++) if (before(i) && ((v[i] >= 95 && v[i + 1] >= 95 && v[i + 2] >= 95) || (v[i] >= 85 && v[i + 1] <= v[i] - 40))) full = s[i].t * 100 / v[i];
    if (full && g.full && g.dur - full < 45) full = g.dur; // the same moment that the macro saw
    if (!full && g.full) { const top = Math.max(...v.slice(-3)); if (top < 30) return null; est = top < 85; full = est ? g.dur * 100 / top : g.dur; } // it left because of the limit of the user, which can be under 100%
    const more = est ? ' (estimated)' : '';
    if (full && full < 600) { const m = full / 60; return { ...g, level: m < 2 ? 3 : m < 4.5 ? 2 : m < 6 ? 1 : 0, text: 'full in ' + clock(full) + more, full }; }
    if (!full && g.dur < 300) return null; // it was interrupted
    const some = s.slice(0, -2), at = some.filter((x) => x.t >= 570 && x.t <= 630), use = at.length ? at : some.slice(-5), at10 = Math.min(100, full ? 60000 / full : median(use.map((x) => x.v)) * 600 / Math.max(1, avg(use.map((x) => x.t))));
    return { ...g, level: at10 >= 60 ? 0 : at10 >= 50 ? -1 : at10 >= 10 ? -2 : -3, text: Math.round(at10) + '% in 10 min' + (g.dur < 600 ? ' (estimated)' : ''), at10, full: 0 };
  }

  function fillCheck(d) {
    const usable = d.gathers.filter((g) => g.field === 'Pine Tree' && !g.boosted), list = usable.map(one).filter(Boolean), skipped = d.gathers.length - list.length;
    const checks = [], add = (name, value, ok, want) => checks.push({ name, value, ok, want }), b = d.gatherBuffs || {}, n = d.now || {}, nec = Object.entries(d.nectar || {}).filter((x) => num(x[1]));
    if (num(d.convertShare)) add('Time converting', Math.round(d.convertShare) + '%', d.convertShare < 25, 'under 25% of the hour');
    if (d.converts && d.converts.length) { const c = median(d.converts); add('Each convert', clock(c), c <= 240, 'up to 4 min'); }
    if (d.converts && d.hours >= .5) { const c = d.converts.length / d.hours; add('Trips to the hive', c.toFixed(1) + ' per hour', c >= 4 && c <= 6.5, '4 to 6 per hour'); }
    if (num(b.blueboost)) add('Blue boost', 'x' + b.blueboost.toFixed(1), b.blueboost >= 9, 'x10 while gathering');
    if (num(b.focus)) add('Focus', 'x' + b.focus.toFixed(1), b.focus >= 9, 'x10 while gathering');
    if (num(b.bombcombo)) add('Bomb combo', 'x' + b.bombcombo.toFixed(1), b.bombcombo >= 7, 'x7 or more');
    if (num(n.bloat)) add('Bubble bloat', 'x' + n.bloat, n.bloat >= 5.9, 'x6');
    if (num(n.tideblessing)) add('Tide blessing', 'x' + n.tideblessing, n.tideblessing >= 1.19, 'x1.20');
    if (num(n.blessing)) add('Balloon blessing', 'x' + n.blessing, n.blessing >= 60, 'x60 or more');
    if (num(n.clock)) add('Wealth Clock', 'x' + n.clock, n.clock >= 5, 'x5');
    if (nec.length) { const low = nec.slice().sort((x, y) => x[1] - y[1])[0]; add('Lowest nectar', low[0][0].toUpperCase() + low[0].slice(1) + ' ' + Math.round(low[1]) + '%', low[1] >= 75, 'all 5 as high as you can'); }

    if (list.length < 3) return { ready: false, level: null, name: 'Not enough data', why: `It needs 3 complete gathers in Pine Tree without field boost. There ${list.length === 1 ? 'is 1' : 'are ' + list.length}.${usable.some((g) => g.bag.length >= 5 && g.bag.every((x) => (num(x) ? x : x.v) === 0)) ? ' In some gathers the backpack could not be read.' : ''}`, gathers: list, skipped, checks, tips: [] };
    const level = Math.trunc(median(list.map((g) => g.level))), bad = (x) => checks.some((c) => c.name === x && !c.ok), same = list.filter((g) => Math.sign(g.level) === Math.sign(level)), pool = same.length ? same : list, full = pool.filter((g) => g.full), slow = pool.filter((g) => !g.full), levels = list.map((g) => g.level); // it explains the result with the gathers that gave it
    let why = full.length > slow.length ? `The bag gets full in about ${clock(median(full.map((g) => g.full)))}. The ideal is 6 to 8 minutes.` : `The bag gets to about ${Math.round(median(slow.map((g) => g.at10)))}% in 10 minutes. The ideal is 60% or more.`;
    if (Math.max(...levels) - Math.min(...levels) >= 2) why += ' It changes a lot from one gather to the next.';
    const tips = [], boosts = ['Blue boost', 'Focus', 'Bomb combo'].filter(bad), low = ['Lowest nectar', 'Bubble bloat', 'Tide blessing'].filter(bad);
    if (level < 0) {
      if (boosts.length) tips.push('Low while gathering: ' + boosts.join(', ').toLowerCase() + '. Fix this first.');
      if (low.length) tips.push('Also low: ' + low.join(', ').toLowerCase() + '.');
      tips.push('Use a good macro server, and check that you are not lagging.', 'Check your amulets (the cog amulet changes the fill a lot) and your beequips.');
      if (level === -1) tips.push('A slight underfill is usually fine. More fill does not always give more honey.');
      else tips.push('If all of that is good, adjust the hive a little.');
    } else if (level > 0) {
      if (bad('Balloon blessing')) tips.push('Your balloon blessing is under x60. That is a common cause.');
      tips.push('Check that the character does not drift away from your balloons.', 'Get more capacity: beequips and a double passive SSA.', 'Overfill is easy to fix, and it is usually a good position to be in.');
    } else { tips.push('Your fill is good. Do not change the hive for this.'); if (boosts.length || low.length) tips.push('What you can still improve: ' + boosts.concat(low).join(', ').toLowerCase() + '.'); }
    if (bad('Time converting') || bad('Each convert')) tips.push('Converting takes too long: check that bubble bloat is at x6.');
    return { ready: true, level, name: NAMES[level], why, gathers: list, skipped, checks, tips };
  }
  // The honey is read from the screen, so another window over the game gives wrong numbers, sometimes many in a row.
  // It gives one entry for each value: [{ t, z: first and last time, h: honey, f: field }]. The readings in pause or stopped do not count, only the first 90 seconds: the last honey is read late.
  // It keeps the longest line of readings that fit together. A big change (honey that you spend) needs 4 readings that agree with it.
  function honeyReadings(rows) {
    const hs = []; let on = -Infinity; for (const r of rows) if (r.k !== 'Paused') on = r.t, add(r); else if (r.t - on <= 90) add(r);
    function add(r) { if (r.honey) { const p = hs[hs.length - 1]; if (p && p.h === r.honey) p.z = r.t; else hs.push({ t: r.t, z: r.t, h: r.honey, f: r.f }); } }
    const cost = (a, b) => b < a * .98 || b > a * 2 ? 3 : b > a * 1.05 ? .5 : 0, best = [], prev = []; let top = -1;
    hs.forEach((x, j) => {
      best[j] = 1; prev[j] = -1;
      for (let i = Math.max(0, j - 60); i < j; i++) { const v = best[i] + 1 - cost(hs[i].h, x.h); if (v >= best[j]) { best[j] = v; prev[j] = i; } }
      if (top < 0 || best[j] >= best[top]) top = j;
    });
    const ok = []; for (let j = top; j >= 0; j = prev[j]) ok.unshift(hs[j]);
    if (ok.length > 1 && ok[ok.length - 1].h > ok[ok.length - 2].h * 1.05) ok.pop(); // the first and the last one have only one side to compare with
    if (ok.length > 1 && ok[0].h < ok[1].h * .8) ok.shift();
    return ok;
  }
  root.honeyReadings = honeyReadings; root.fillCheck = fillCheck; root.fillGathers = fillGathers; root.fillConverts = fillConverts; root.FILL_NAMES = NAMES; root.fillAvg = avg;
})(typeof window === 'undefined' ? globalThis : window);

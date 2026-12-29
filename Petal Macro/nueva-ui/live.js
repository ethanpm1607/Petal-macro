// Turns the data of submacros\web_page.ahk into what phone.html draws. It uses big, two and hms from phone.html.
(function (root) {
  const FIELDS = ['Mountain Top', 'Blue Flower', 'Pine Tree', 'Bamboo', 'Cactus', 'Clover', 'Coconut', 'Dandelion', 'Mushroom', 'Pepper', 'Pineapple', 'Pumpkin', 'Rose', 'Spider', 'Strawberry', 'Stump', 'Sunflower'];
  const TOTALS = ['Total Boss Kills', 'Total Vic Kills', 'Total Bug Kills', 'Total Planters', 'Quests Done', 'Disconnects'];
  const NECTAR = [['comforting', '#7e9eb3'], ['motivating', '#937db3'], ['satisfying', '#b398a7'], ['refreshing', '#78b375'], ['invigorating', '#b35951']];
  const KINDS = [['Gathering', '#338ced'], ['Converting', '#e76624'], ['Traveling', '#00a888'], ['Resetting', '#d28e05'], ['Other tasks', '#8a94a6']];
  // the same names and times as the !timers command of Status.ahk: [name in the settings, name, seconds]
  const TIMERS = {
    Collect: [['Clock', 'Wealth Clock', 3600], ['HoneyDis', 'Honey Dispenser', 3600], ['TreatDis', 'Treat Dispenser', 3600], ['AntPass', 'Ant Pass', 7200], ['BlueberryDis', 'Blueberry Dispenser', 14400], ['StrawberryDis', 'Strawberry Dispenser', 14400], ['Honeystorm', 'Honeystorm', 14400], ['CoconutDis', 'Coconut Dispenser', 14400], ['GlueDis', 'Glue Dispenser', 79200], ['RoyalJellyDis', 'Royal Jelly Dispenser', 79200], ['RoboPass', 'Robo Pass', 79200], ['StickerPrinter', 'Sticker Printer', 3600], ['NormalMemoryMatch', 'Normal Memory Match', 7200], ['MegaMemoryMatch', 'Mega Memory Match', 14400], ['NightMemoryMatch', 'Night Memory Match', 28800], ['ExtremeMemoryMatch', 'Extreme Memory Match', 28800]],
    Kill: [['BugrunLadybugs', 'Ladybugs', 330], ['BugrunRhinoBeetles', 'Rhino Beetles', 330], ['BugrunMantis', 'Mantis', 1230], ['BugrunScorpions', 'Scorpions', 1230], ['BugrunSpider', 'Spider', 1830], ['BugrunWerewolf', 'Werewolf', 1830], ['KingBeetle', 'King Beetle', 86400], ['TunnelBear', 'Tunnel Bear', 172800], ['Commando', 'Commando', 1800], ['CocoCrab', 'Coco Crab', 129600], ['StumpSnail', 'Stump Snail', 345600]],
    Beesmas: [['Wreath', 'Honey Wreath', 1800], ['Stockings', 'Stockings', 3600], ['Feast', 'Beesmas Feast', 5400], ['Gingerbread', 'Gingerbread House', 7200], ['SnowMachine', 'Snow Machine', 7200], ['Candles', 'Candles', 14400], ['Samovar', 'Samovar', 21600], ['LidArt', 'Lid Art', 28800], ['GummyBeacon', 'Gummy Beacon', 28800], ['WinterMemoryMatch', 'Winter Memory Match', 14400]]
  };
  const sum = (a, f = (x) => x) => a.reduce((t, x) => t + f(x), 0), split = (s) => s.replace(/([a-z])([A-Z])/g, '$1 $2'), STEP = 6, GAP = 90;
  let rows = [], evs = [];

  // keeps the last 12 hours and adds the new lines. The server repeats everything from raw.since on
  function take(raw) {
    const off = raw.t - Date.parse(raw.local.replace(' ', 'T') + 'Z') / 1000, unix = (s) => Date.parse(s.slice(0, 10) + 'T' + s.slice(11, 19) + 'Z') / 1000 + off, old = raw.t - 43200;
    rows = rows.filter((r) => r.time < raw.since && r.t >= old); evs = evs.filter((e) => e.time < raw.since && e.t >= old);
    const H = raw.head.split(',');
    for (const l of raw.csv.split('\n')) {
      const c = l.trim().split(','); if (c.length !== H.length || !/^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d$/.test(c[0])) continue;
      const v = {}; H.forEach((n, i) => { if (i > 3) v[n] = +c[i] || 0; }); rows.push({ time: c[0], t: unix(c[0]), st: { Gather: 1, Convert: 2 }[c[1]] || 0, honey: +c[2] || 0, bag: c[3] === '' ? null : +c[3], b: v });
    }
    for (const l of raw.events.split('\n')) { const m = l.match(/^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\t([^:]+): ?(.*)$/); if (m) evs.push({ time: m[1], t: unix(m[1]), k: m[2], x: m[3].trim() }); }
    return rows.length ? rows[rows.length - 1].time.replace(' ', 'T') : '';
  }

  function build(raw) {
    const now = raw.t, C = raw.cfg, last = rows[rows.length - 1], fresh = last && now - last.t < 120, end = !last || fresh ? now : last.t;
    rows.forEach((r, i) => { const n = rows[i + 1]; r.cut = !n || n.t - r.t > GAP; r.d = r.cut ? STEP : n.t - r.t; });
    // what the macro was doing at each reading, and in which field
    let i = 0, cur = '', field = '', doing = null; const events = evs.concat({ t: Infinity });
    const see = (e) => {
      const over = e.k === 'Gathering' && e.x.startsWith('Ended'); if (e.k === 'Begin') field = '';
      if (e.k === 'Traveling' && FIELDS.includes(e.x)) field = e.x;
      if (e.k === 'Gathering' && !over && e.x.includes(' - Limit')) { const h = e.x.split(' - Limit')[0]; field = FIELDS.find((f) => h.includes(f)) || 'Other'; }
      if (/^(Collected|Boosted|Missing)$/.test(e.k)) return;
      if (e.k !== 'Paused') doing = { k: over ? 'Leaving the field' : e.k, x: over ? field : e.x.split(' - ')[0], t: e.t };
      cur = over ? 'Traveling' : e.k === 'Converting' && /Refreshed|Emptied/.test(e.x) ? 'Other tasks' : { Gathering: 'Gathering', Converting: 'Converting', Traveling: 'Traveling', Resetting: 'Resetting', Paused: 'Paused', End: 'Paused' }[e.k] || 'Other tasks';
    };
    for (const r of rows) { while (events[i].t <= r.t) see(events[i++]); r.k = cur || ['Other tasks', 'Gathering', 'Converting'][r.st]; r.f = field; if (r.k === 'Paused') r.d = 0; }
    while (events[i].t < Infinity) see(events[i++]);
    const lastEv = evs[evs.length - 1], run = raw.open && raw.running ? (cur === 'Paused' ? 2 : 1) : 0;

    // honey: one entry for each value, without the misreads
    const ok = root.honeyReadings(rows);
    const from = (a, z, f) => { for (const r of rows) { if (r.t > z) break; if (r.t > a - STEP && r.k === 'Converting' && r.f) f = r.f; } return f; };
    const gain = []; for (let j = 1; j < ok.length; j++) { const a = ok[j - 1], b = ok[j]; if (b.h > a.h && b.h <= a.h * 2) { const s = Math.max(a.z, b.t - 300); gain.push({ a: s, t: b.t, z: a.z, h: b.h - a.h, f: from(s, b.t, b.f) }); } }
    const earned = (a, z) => sum(gain, (g) => g.t > a && g.a < z ? g.h * (Math.min(z, g.t) - Math.max(a, g.a)) / Math.max(1, g.t - g.a) : 0);
    const honeyAt = (t) => { let v = ok.length ? ok[0].h : 0; for (const x of ok) { if (x.t > t) break; v = x.h; } return v; };

    // this session, from the last time that Start was pressed. Stop puts it back to 0, a pause does not
    let begin = rows.length ? rows[0].t : now, over = !raw.open; for (const e of evs) if (e.x === 'Macro') { if (e.k === 'Begin') { begin = e.t; over = !raw.open; } else if (e.k === 'End') over = true; }
    const ses = rows.filter((r) => r.t >= begin), time = sum(ses, (r) => r.d), got = over ? 0 : sum(gain, (g) => g.z >= begin ? g.h : 0), avg = time > 60 ? got * 3600 / time : 0;
    const hour = rows.filter((r) => r.t > end - 3600), hourRun = sum(hour, (r) => r.d), hourGot = earned(end - 3600, end);

    // the last hour, one value every 6 seconds. -1: the macro was not saving
    const st = Array(600).fill(-1), bag = Array(600).fill(0), names = raw.head.split(',').slice(4).filter((n) => !TOTALS.includes(n)), B = {}; for (const r of root.ROWS_OF_PAGE()) B[r] = Array(600).fill(0);
    let b0 = 0; for (const r of hour) {
      const a = Math.max(0, Math.min(599, Math.floor((r.t - end + 3600) / 6))), z = Math.min(600, a + Math.max(1, Math.ceil((r.cut ? STEP : r.d || STEP) / 6))); if (r.bag !== null) b0 = r.bag;
      for (let j = a; j < z; j++) { st[j] = r.st; bag[j] = b0; for (const n of names) if (B[n]) B[n][j] = r.b[n]; }
    }
    const stop = ok.length ? ok[ok.length - 1].z : 0, hps = Array.from({ length: 61 }, (_, m) => { const t = Math.min(end - 3600 + m * 60, Math.max(end - 3600, stop - 30)); return earned(t - 30, t + 30) / 60; });
    const val = (n) => last ? last.b[n] || 0 : 0, planters = [1, 2, 3].map((n) => { const p = C['PlanterName' + n]; return !p || p === 'None' ? [''] : [split(p.replace(/Planter$/, '')), C['PlanterField' + n] || '', C['PlanterNectar' + n] || 'None', +C['PlanterHarvestTime' + n] || 0, 0]; });
    const more = (k) => Math.round(sum([1, 2, 3], (n) => (C['PlanterNectar' + n] || '').toLowerCase() === k && C['PlanterName' + n] !== 'None' ? +C['PlanterEstPercent' + n] || 0 : 0));
    const before = ses.filter((r) => r.t <= end - 3600).pop();
    const REPORT = { any: !!last, end, fresh, st, bag, hs: hps, B, earned: hourGot, avg, change: avg && hourRun > 60 ? Math.round((hourGot * 3600 / hourRun / avg - 1) * 100) : 0, now: ok.length ? ok[ok.length - 1].h : 0, session: got, time, sessionSt: [1, 2, 0].map((s) => sum(ses, (r) => r.st === s ? r.d : 0)),
      h12: Array.from({ length: 49 }, (_, n) => honeyAt(end - 43200 + n * 900)), buffs: ['clock', 'blessing', 'bloat', 'tideblessing', 'mondo'].map((n) => [n, val(n)]), nectar: NECTAR.map(([n, c]) => [n, Math.round(val(n)), more(n), c]), totals: TOTALS.map((n) => [n, val(n), Math.max(0, val(n) - (before ? before.b[n] || 0 : 0))]) };

    // underfill or overfill: the gathers of this session, 3 hours at most
    const A = Math.max(begin, end - 10800), part = rows.filter((r) => r.t >= A), gathers = root.fillGathers(rows, evs).filter((g) => g.t >= A), converts = root.fillConverts(part);
    const G = part.filter((r) => r.k === 'Gathering' && r.f === 'Pine Tree'), gs = sum(G, (r) => r.d), mean = (n) => gs ? sum(G, (r) => r.b[n] * r.d) / gs : null, ran = sum(part, (r) => r.d), pick = (f, l) => last ? Object.fromEntries(l.map((n) => [n, f(n)])) : {};
    const fill = { gathers, converts, hours: ran / 3600, convertShare: ran ? sum(converts) * 100 / ran : null, gatherBuffs: pick(mean, ['focus', 'blueboost', 'bombcombo']), now: pick(val, ['clock', 'blessing', 'bloat', 'tideblessing']), nectar: pick(val, NECTAR.map((x) => x[0])) };

    // totals of the last 12 hours
    const all = sum(rows, (r) => r.d), h0 = new Date(end * 1000); h0.setMinutes(0, 0, 0); const top = h0.getTime() / 1000, part12 = (f) => all ? Math.round(sum(rows, f) * 100 / all) : 0;
    const byField = [...new Set(gain.map((x) => x.f).filter(Boolean))].map((f) => { const s = sum(rows, (r) => r.f === f ? r.d : 0); return [f, s > 300 ? sum(gain, (x) => x.f === f ? x.h : 0) * 3600 / s : 0]; }).filter((x) => x[1]).sort((a, b) => b[1] - a[1]);
    const stats = { hours: Array.from({ length: 6 }, (_, n) => { const t = top - (5 - n) * 3600; return [two(new Date(t * 1000).getHours()), earned(t, t + 3600)]; }), split: KINDS.map(([n, col]) => [n, part12((r) => r.k === n ? r.d : 0), col]).filter((x) => x[1]), fields: byField,
      boosts: [['Haste', 'haste'], ['Focus', 'focus'], ['Blue boost', 'blueboost'], ['Bomb combo', 'bombcombo'], ['Melody', 'melody'], ['Baby love', 'babylove']].map(([n, k]) => [n, part12((r) => r.b[k] > 0 ? r.d : 0)]) };

    const mob = 1 - (+C.MonsterRespawnTime || 0) * .01, timers = {}; for (const k in TIMERS) timers[k] = TIMERS[k].map(([v, n, s]) => { const all = s * (k === 'Kill' ? mob : 1); return [n, (+C['Last' + v] || 0) + all, all, C[v + 'Check'] === '1' ? 1 : 0, v]; });
    const quests = [['Polar Bear', 'Polar'], ['Black Bear', 'Black'], ['Bucko Bee', 'Bucko'], ['Riley Bee', 'Riley'], ['Brown Bear', 'Brown'], ['Honey Bee', 'Honey']].map(([who, k]) => {
      const p = (C[k + 'QuestProgress'] || '').split('|').map((x) => x.trim()).filter(Boolean), seen = p.length > 1;
      return { who, id: k, on: C[k + 'QuestCheck'] === '1' ? 1 : 0, name: seen ? p[0] : '', steps: seen ? p.slice(1).map((x) => { const m = x.match(/^(.*): *(\w+)$/); return m ? [m[1], m[2] === 'Complete' ? 1 : m[2] === 'Unknown' ? -1 : 0] : [x, -1]; }) : [] };
    });
    const on = (n) => fresh ? val(n) : 0, S = { run, doing: doing ? doing.k : 'Starting', where: doing ? doing.x : '', since: doing ? doing.t : now, honey: REPORT.now ? big(REPORT.now) : '?', hour: big(avg), session: big(got), time: time >= 3600 ? Math.floor(time / 3600) + 'h ' + two(time % 3600 / 60) + 'm' : Math.floor(time / 60) + 'm',
      boosts: [['Haste', 'haste'], ['Focus', 'focus'], ['Blue boost', 'blueboost'], ['Bomb combo', 'bombcombo'], ['Bear morph', 'bear', 1], ['Baby love', 'babylove', 1], ['Melody', 'melody', 1]].map(([n, k, one]) => [n, on(k) ? (one ? 'on' : 'x' + on(k)) : 0]),
      log: evs.slice(-8).reverse().map((e) => [e.time.slice(11, 16), e.k + ': ' + e.x.split(' - ')[0]]), fields: [1, 2, 3].map((n) => [C['FieldName' + n] || 'None', C['FieldPattern' + n] || '', C['FieldPatternSize' + n] || '', C['FieldUntilMins' + n] || '', C['FieldUntilPack' + n] || '']), planters, timers, quests, stats, patterns: raw.patterns };
    const hhmm = (t) => { const d = new Date(t * 1000); return two(d.getHours()) + ':' + two(d.getMinutes()); };
    const note = !raw.open ? 'Petal is closed on the PC.' : run && !raw.stats ? 'The stats are not being saved. Stop the macro and start it again.' : run && !fresh ? 'Waiting for the first stats.' : !run && last ? 'The macro is stopped. Last stats: ' + hhmm(last.t) + '.' : '';
    return { S, REPORT, fill, note };
  }
  root.liveTake = take; root.liveBuild = build;
})(typeof window === 'undefined' ? globalThis : window);

// Glow — Today v3, moment-led
// Alt's structure in Glow's look:
//   1. header: the current moment written large (as in the onboarding morph)
//   2. one Glow hero card, ~60% of the old height, keeping the "why" chips
//   3. two compact cards side by side, the next best options
//   4. "Waiting on a moment": everything else, each with a one-line reason
//   5. no points; weekly pace ("35 of 90 min") instead
//   + planner bar above the tab bar (opens the planner sheet), a play button
//     on every goal, and a Goals tab (Today · Goals · Stats · Me; Log → Stats)
// Every goal is one absolutely-positioned card that slides between slots
// (hero / compact / waiting row) when the moment changes, so the re-ranking
// reads the same way it did in onboarding. Demo: tap the moment header to step
// through five moments of the day.

const TodayMoment = (() => {
  const { THEME, ACCENT, INK, INK_SOFT, INK_DIM, PAPER, PAPER_2, FONT, Glyph, StatusBar } = window.GLOW_KIT;
  const STROKE = 'rgba(28,28,30,0.08)';
  const th = (c) => THEME[c] || THEME.focus;

  const GOALS = {
    run:      { name: 'Morning run', cat: 'move', target: 90, done: 35, mins: 30 },
    guitar:   { name: 'Guitar practice', cat: 'create', target: 60, done: 20, mins: 20 },
    kitchen:  { name: 'Kitchen, ten minutes', cat: 'chores', target: 50, done: 30, mins: 10 },
    meditate: { name: 'Meditate', cat: 'meditate', target: 70, done: 40, mins: 10 },
    spanish:  { name: 'Spanish', cat: 'learn', target: 60, done: 30, mins: 10 },
    read:     { name: 'Read one chapter', cat: 'side', target: 105, done: 45, mins: 15 },
  };

  // order = [hero, compact, compact, waiting…]; reasons per goal for this moment
  const MOMENTS = [
    { when: '06:40', wx: ['☀', 'Clear'], type: 'TIME OF DAY', moment: 'First thing, before work', place: 'Kitchen', weather: 'Dry, 9°',
      chips: ['Before 09:00', 'Dry, 9°', 'Nothing booked'], why: ['Dry & light', 'Nothing booked'],
      order: ['run', 'meditate', 'spanish', 'kitchen', 'guitar', 'read'],
      reason: { run: '3.2 km before the day starts', meditate: 'Before the house wakes', spanish: 'On the 8:19 later', kitchen: 'An evening job', guitar: 'House still asleep', read: 'After 21:00' },
      bg: 'linear-gradient(175deg,#ffd9a8 0%,#f6b48f 55%,#F4F4F7 100%)', ink: '#3a2340' },
    { when: '12:35', wx: ['☀', 'Dry'], type: 'FOCUS MODE', moment: 'Personal Focus, lunch break', place: 'Office', weather: 'Dry outside',
      chips: ['Personal Focus', '35 min gap', 'Rings: 4/30 min'], why: ['35 min gap', 'Rings not closed'],
      order: ['run', 'spanish', 'meditate', 'guitar', 'kitchen', 'read'],
      reason: { run: 'Short loop · 18 min', spanish: 'Fits the gap', meditate: 'Ten minutes, then back', guitar: 'Guitar is at home', kitchen: 'Needs you in the house', read: 'After 21:00' },
      bg: 'linear-gradient(175deg,#cfe9ef 0%,#a9d3df 55%,#F4F4F7 100%)', ink: '#123642' },
    { when: '17:05', wx: ['☁', 'Cloudy'], type: 'LOCATION', moment: 'You just got home', place: 'Home', weather: 'Nobody else in',
      chips: ['Just arrived', 'Alone in the house', '20 min free'], why: ['Home alone', '20 min free'],
      order: ['guitar', 'meditate', 'spanish', 'kitchen', 'run', 'read'],
      reason: { guitar: '3 segments · 20 min', meditate: 'Quiet house', spanish: 'Ten minutes fits', kitchen: 'Better after 18:00', run: 'Ring already closed', read: 'After 21:00' },
      bg: 'linear-gradient(175deg,#dfe8ee 0%,#c4d3dc 55%,#F4F4F7 100%)', ink: '#22333d' },
    { when: '18:41', wx: ['☂', 'Rain'], type: 'WEATHER', moment: 'Rain has set in', place: 'Home', weather: 'Raining, 12°',
      chips: ['Raining', 'After 18:00', 'Indoors only'], why: ['Raining', 'After 18:00'],
      order: ['kitchen', 'guitar', 'meditate', 'run', 'spanish', 'read'],
      reason: { kitchen: '1 of 4 upkeep goals · 10 min', guitar: 'Once the kitchen is done', meditate: 'Ten minutes, indoors', run: 'Rained off until Thursday', spanish: 'Done today', read: 'After 21:00' },
      bg: 'linear-gradient(175deg,#7e95a6 0%,#a9bcc8 55%,#F4F4F7 100%)', ink: '#1c2a33' },
    { when: '21:30', wx: ['☾', 'Clear'], type: 'WIND DOWN', moment: 'Winding down', place: 'Sofa', weather: 'Clear night',
      chips: ['After 21:00', 'Focus: Sleep soon', 'Nothing left booked'], why: ['Wind-down Focus', '15 min'],
      order: ['read', 'meditate', 'spanish', 'run', 'kitchen', 'guitar'],
      reason: { read: 'One chapter before bed', meditate: 'Two minutes before sleep', spanish: 'One more lesson', run: 'Tomorrow 07:15', kitchen: 'Done today', guitar: 'Tomorrow evening' },
      bg: 'linear-gradient(175deg,#3a4a66 0%,#8d9ab0 55%,#F4F4F7 100%)', ink: '#1a2233' },
  ];

  // The day's calendar, times only (titles are an opt-in setting).
  const CAL = [[9 * 60, 9 * 60 + 15], [10 * 60, 11 * 60 + 30], [13 * 60 + 10, 14 * 60], [15 * 60, 16 * 60 + 30], [17 * 60 + 30, 17 * 60 + 50]];
  const WX = [[7 * 60, '☀'], [12 * 60, '☀'], [15 * 60, '☁'], [18 * 60 + 30, '☂'], [21 * 60, '☾']];
  const DAY0 = 6 * 60, DAY1 = 22 * 60;
  // Screen Time pairings: apps that unlock only while a goal of that theme runs.
  const PAIRED = { chores: ['Podcasts', 'Audible'], move: ['Spotify'] };
  const toMin = (hhmm) => { const [h, mm] = hhmm.split(':').map(Number); return h * 60 + mm; };
  const hm = (mins) => `${String(Math.floor(mins / 60)).padStart(2, '0')}:${String(mins % 60).padStart(2, '0')}`;
  const fmt = (m) => (m >= 60 ? `${Math.floor(m / 60)}h ${String(m % 60).padStart(2, '0')}m` : `${m}m`);
  const Kicker = ({ children, color = INK_SOFT }) => <div style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1.4, color, textTransform: 'uppercase' }}>{children}</div>;

  // Slot geometry inside the scroll area (y is relative to the goals block).
  const X = 16, W = 358, HERO_H = 204, COMPACT_H = 118, ROW_H = 58, GAP = 10, CW = (W - GAP) / 2;
  const WAIT_TOP = HERO_H + GAP + COMPACT_H + 46;
  const slotRect = (idx) => {
    if (idx === 0) return { x: X, y: 0, w: W, h: HERO_H, kind: 'hero' };
    if (idx <= 2) return { x: X + (idx - 1) * (CW + GAP), y: HERO_H + GAP, w: CW, h: COMPACT_H, kind: 'compact' };
    return { x: X, y: WAIT_TOP + (idx - 3) * (ROW_H + 8), w: W, h: ROW_H, kind: 'row' };
  };
  const BLOCK_H = WAIT_TOP + 3 * (ROW_H + 8);

  const Pace = ({ g, ink, light }) => {
    const pct = Math.min(1, g.done / g.target);
    return (
      <div>
        <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 11, fontWeight: 800, color: ink, opacity: 0.85 }}>
          <span>{g.done} of {g.target} min this week</span><span>{Math.round(pct * 100)}%</span>
        </div>
        <div style={{ height: 6, borderRadius: 3, background: light ? 'rgba(255,255,255,0.5)' : PAPER_2, marginTop: 5, overflow: 'hidden' }}>
          <div style={{ width: `${pct * 100}%`, height: '100%', borderRadius: 3, background: ink }}/>
        </div>
      </div>
    );
  };

  // Play buttons on white (waiting rows, Goals tab) take the goal's theme colour:
  // its gradient with the theme's dark ink for the glyph.
  // solid: the darker Glow button (theme ink + white glyph) used on the top three,
  // which already sit on their theme gradient.
  // Slim strip of the rest of the day: meetings as grey blocks (times only),
  // free gaps tinted with the goal that fits, weather where it changes, a now
  // marker. Tap a gap to see what fits it.
  function DayStrip({ m, dark }) {
    const now = toMin(m.when);
    const W = 358, x = (t) => ((Math.max(DAY0, Math.min(DAY1, t)) - DAY0) / (DAY1 - DAY0)) * W;
    const gaps = [];
    let cur = now;
    CAL.filter((e) => e[1] > now).forEach((e) => { if (e[0] > cur) gaps.push([cur, e[0]]); cur = Math.max(cur, e[1]); });
    if (cur < DAY1) gaps.push([cur, DAY1]);
    const fits = gaps.map((g, i) => (i < 3 ? m.order[i] : null));
    const [sel, setSel] = React.useState(0);
    React.useEffect(() => setSel(0), [m.when]);
    const g = gaps[sel], gid = fits[sel], next = CAL.find((e) => e[0] >= now);
    const fg = dark ? '#fff' : INK, sub = dark ? 'rgba(255,255,255,0.75)' : INK_SOFT;
    return (
      <div style={{ marginTop: 14 }}>
        <div style={{ position: 'relative', height: 16 }}>
          {WX.filter((w) => w[0] >= DAY0).map(([t, sym]) => <span key={t} aria-hidden="true" style={{ position: 'absolute', left: x(t) - 6, top: 0, fontSize: 12, color: fg, opacity: t < now ? 0.4 : 1 }}>{sym}</span>)}
        </div>
        <div style={{ position: 'relative', height: 26, borderRadius: 9, background: dark ? 'rgba(255,255,255,0.18)' : 'rgba(255,255,255,0.55)', overflow: 'hidden' }}>
          {gaps.map((gp, i) => fits[i] && (
            <button type="button" key={i} onClick={(e) => { e.stopPropagation(); setSel(i); }} aria-label={`Free ${hm(gp[0])} to ${hm(gp[1])}, ${GOALS[fits[i]].name} fits`} style={{ all: 'unset', cursor: 'pointer', position: 'absolute', top: 3, bottom: 3, left: x(gp[0]) + 1, width: Math.max(4, x(gp[1]) - x(gp[0]) - 2), borderRadius: 6, background: th(GOALS[fits[i]].cat).grad, boxShadow: sel === i ? `0 0 0 2px ${fg}` : 'none', opacity: sel === i ? 1 : 0.8 }}/>
          ))}
          {CAL.map(([a, b]) => <span key={a} style={{ position: 'absolute', top: 3, bottom: 3, left: x(a), width: Math.max(3, x(b) - x(a)), borderRadius: 4, background: dark ? 'rgba(255,255,255,0.45)' : 'rgba(28,28,30,0.28)', opacity: b < now ? 0.45 : 1 }}/>)}
          <span aria-hidden="true" style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: x(now), background: dark ? 'rgba(0,0,0,0.25)' : 'rgba(255,255,255,0.45)' }}/>
          <span aria-hidden="true" style={{ position: 'absolute', left: x(now) - 1, top: 0, bottom: 0, width: 2, background: fg }}/>
        </div>
        <div style={{ position: 'relative', height: 14, marginTop: 3 }}>
          {[6, 9, 12, 15, 18, 21].map((h) => <span key={h} style={{ position: 'absolute', left: x(h * 60) - 6, fontSize: 9.5, fontWeight: 800, color: sub }}>{String(h).padStart(2, '0')}</span>)}
        </div>
        {g && gid && (
          <div style={{ fontSize: 12.5, fontWeight: 700, color: fg, marginTop: 4 }}>
            <b>{sel === 0 ? 'Now' : hm(g[0])} → {hm(g[1])}</b> · {g[1] - g[0]} min free · {GOALS[gid].name} fits
            {sel === 0 && next ? <span style={{ color: sub }}> · next busy {hm(next[0])}</span> : null}
          </div>
        )}
      </div>
    );
  }

  const Play = ({ size = 54, cat, onClick, label, solid = false }) => {
    const t = th(cat);
    if (solid) return (
      <button type="button" onClick={(e) => { e.stopPropagation(); onClick && onClick(); }} aria-label={label} style={{ width: size, height: size, borderRadius: 99, border: 'none', cursor: 'pointer', flexShrink: 0, padding: 0, background: t.ink, display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 6px 16px rgba(30,20,15,0.22)' }}>
        <svg width={size * 0.34} height={size * 0.34} viewBox="0 0 18 18" aria-hidden="true" style={{ marginLeft: size * 0.04 }}><path d="M5 3 L15 9 L5 15 Z" fill="#fff"/></svg>
      </button>
    );
    return (
      <button type="button" onClick={(e) => { e.stopPropagation(); onClick && onClick(); }} aria-label={label} style={{
        width: size, height: size, borderRadius: 99, cursor: 'pointer', flexShrink: 0, padding: 0,
        background: t.grad, border: `${size >= 50 ? 3 : 2}px solid rgba(255,255,255,0.85)`,
        boxShadow: `0 ${size >= 50 ? 8 : 4}px ${size >= 50 ? 18 : 10}px rgba(30,20,15,0.2)`,
        display: 'flex', alignItems: 'center', justifyContent: 'center',
      }}>
        <svg width={size * 0.34} height={size * 0.34} viewBox="0 0 18 18" aria-hidden="true" style={{ marginLeft: size * 0.04 }}><path d="M5 3 L15 9 L5 15 Z" fill={t.ink}/></svg>
      </button>
    );
  };

  const Rank = ({ n, ink, size = 24 }) => (
    <span aria-label={`Ranked ${n}`} style={{ width: size, height: size, borderRadius: 99, flexShrink: 0, background: 'rgba(255,255,255,0.6)', color: ink, fontSize: size * 0.5, fontWeight: 800, display: 'flex', alignItems: 'center', justifyContent: 'center', fontVariantNumeric: 'tabular-nums' }}>{n}</span>
  );

  const KeyGlyph = ({ size = 11, color = 'currentColor' }) => (
    <svg width={size} height={size} viewBox="0 0 16 16" fill="none" stroke={color} strokeWidth="2" strokeLinecap="round" aria-hidden="true"><rect x="3" y="7" width="10" height="7" rx="2"/><path d="M5.5 7 V5 a2.5 2.5 0 0 1 4.6-1.4"/></svg>
  );
  // Screen Time: which apps this goal unlocks while it runs.
  const Unlocks = ({ g, ink, small }) => PAIRED[g.cat] ? (
    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4, fontSize: small ? 10 : 10.5, fontWeight: 800, color: ink, background: 'rgba(255,255,255,0.55)', borderRadius: 99, padding: small ? '2px 7px' : '4px 9px', whiteSpace: 'nowrap' }}>
      <KeyGlyph size={small ? 10 : 11} color={ink}/>{small ? PAIRED[g.cat][0] : `Unlocks ${PAIRED[g.cat].join(' & ')}`}
    </span>
  ) : null;

  // TR's "catch up first": a goal well behind its weekly pace gets a quiet marker.
  const isBehind = (g) => g.done / g.target < 0.35;
  const CatchUp = ({ small }) => (
    <span style={{ fontSize: small ? 9 : 10, fontWeight: 800, letterSpacing: 0.6, color: '#8a2f24', background: '#fff', borderRadius: 6, padding: small ? '2px 5px' : '4px 8px', whiteSpace: 'nowrap', boxShadow: '0 0 0 1px rgba(138,47,36,0.15)' }}>CATCH UP</span>
  );

  function GoalCard({ id, rect, rank, m, onStart, onOpen }) {
    const g = GOALS[id], t = th(g.cat), kind = rect.kind, behind = isBehind(g);
    const vis = (k) => ({ position: 'absolute', inset: 0, opacity: kind === k ? 1 : 0, transition: 'opacity .35s ease', pointerEvents: kind === k ? 'auto' : 'none' });
    return (
      <div onClick={onOpen ? () => onOpen(id) : undefined} style={{ cursor: onOpen ? 'pointer' : 'default',
        position: 'absolute', left: rect.x, top: rect.y, width: rect.w, height: rect.h,
        borderRadius: kind === 'hero' ? 24 : kind === 'compact' ? 18 : 14, overflow: 'hidden',
        background: kind === 'row' ? '#fff' : t.grad,
        boxShadow: kind === 'hero' ? '0 14px 30px rgba(60,40,30,0.18)' : kind === 'compact' ? '0 6px 16px rgba(60,40,30,0.12)' : '0 1px 3px rgba(60,40,30,0.1)',
        transition: 'left .6s cubic-bezier(.3,.9,.3,1), top .6s cubic-bezier(.3,.9,.3,1), width .6s cubic-bezier(.3,.9,.3,1), height .6s cubic-bezier(.3,.9,.3,1), border-radius .5s, box-shadow .5s, background .4s',
      }}>
        {/* hero */}
        <div style={{ ...vis('hero'), padding: 18, display: 'flex', flexDirection: 'column', color: t.ink }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <Rank n={1} ink={t.ink}/>
            <Glyph cat={g.cat} size={20} color={t.ink}/>
            <span style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3 }}>BEST RIGHT NOW</span>
          </div>
          <div style={{ fontSize: 26, fontWeight: 800, letterSpacing: -0.7, marginTop: 6 }}>{g.name}</div>
          <div style={{ display: 'flex', gap: 6, marginTop: 8, flexWrap: 'wrap' }}>
            {behind && <CatchUp/>}
            {m.why.map((w) => <span key={w} style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 0.4, textTransform: 'uppercase', background: 'rgba(255,255,255,0.55)', borderRadius: 99, padding: '4px 9px' }}>{w}</span>)}
          </div>
          <div style={{ flex: 1 }}/>
          <div style={{ display: 'flex', alignItems: 'flex-end', gap: 14 }}>
            <div style={{ flex: 1 }}>
              {PAIRED[g.cat] && <div style={{ marginBottom: 8 }}><Unlocks g={g} ink={t.ink}/></div>}
              <Pace g={g} ink={t.ink} light/>
            </div>
            <Play solid cat={g.cat} onClick={() => onStart(id)} label={`Start ${g.name}, ${g.mins} minutes`}/>
          </div>
        </div>
        {/* compact */}
        <div style={{ ...vis('compact'), padding: 13, display: 'flex', flexDirection: 'column', color: t.ink }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 7 }}>
            <Rank n={rank + 1} ink={t.ink} size={22}/>
            <Glyph cat={g.cat} size={18} color={t.ink}/>
            {behind && <span style={{ marginLeft: 'auto' }}><CatchUp small/></span>}
          </div>
          <div style={{ fontSize: 15, fontWeight: 800, marginTop: 6, lineHeight: 1.15 }}>{g.name}</div>
          <div style={{ fontSize: 11.5, fontWeight: 700, opacity: 0.8, marginTop: 3, lineHeight: 1.3 }}>{m.reason[id]}</div>
          <div style={{ flex: 1 }}/>
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
            <span style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 12, fontWeight: 800 }}>{g.mins}m{PAIRED[g.cat] && <Unlocks g={g} ink={t.ink} small/>}</span>
            <Play solid size={36} cat={g.cat} onClick={() => onStart(id)} label={`Start ${g.name}, ${g.mins} minutes`}/>
          </div>
        </div>
        {/* waiting row */}
        <div style={{ ...vis('row'), padding: '0 14px', display: 'flex', alignItems: 'center', gap: 12 }}>
          <div style={{ width: 32, height: 32, borderRadius: 10, background: t.tint, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Glyph cat={g.cat} size={17} color={t.ink}/></div>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontSize: 14.5, fontWeight: 800, color: INK, display: 'flex', alignItems: 'center', gap: 6 }}>{g.name}{behind && <CatchUp small/>}</div>
            <div style={{ fontSize: 12, fontWeight: 600, color: INK_SOFT, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', display: 'flex', alignItems: 'center', gap: 5 }}>{PAIRED[g.cat] && <KeyGlyph size={11} color={INK_SOFT}/>}{m.reason[id]}{PAIRED[g.cat] ? ` · unlocks ${PAIRED[g.cat][0]}` : ''}</div>
          </div>
          <span style={{ fontSize: 11, fontWeight: 800, color: INK_SOFT, fontVariantNumeric: 'tabular-nums' }}>{g.done}/{g.target}m</span>
          <Play size={32} cat={g.cat} onClick={() => onStart(id)} label={`Start ${g.name} anyway, ${g.mins} minutes`}/>
        </div>
      </div>
    );
  }

  const TABS = [
    ['today', 'TODAY', <svg width="21" height="21" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><circle cx="11" cy="11" r="8"/><circle cx="11" cy="11" r="3" fill="currentColor"/></svg>],
    ['goals', 'GOALS', <svg width="21" height="21" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><rect x="3" y="3" width="7" height="7" rx="2"/><rect x="12" y="3" width="7" height="7" rx="2"/><rect x="3" y="12" width="7" height="7" rx="2"/><rect x="12" y="12" width="7" height="7" rx="2"/></svg>],
    ['stats', 'STATS', <svg width="21" height="21" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="M4 18 L4 12 M11 18 L11 6 M18 18 L18 9"/></svg>],
    ['me', 'ME', <svg width="21" height="21" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><circle cx="11" cy="8" r="3.5"/><path d="M4 19 Q11 13 18 19"/></svg>],
  ];
  const glass = {
    background: 'linear-gradient(180deg, rgba(255,255,255,0.62) 0%, rgba(255,255,255,0.4) 100%)',
    backdropFilter: 'blur(24px) saturate(1.7)', WebkitBackdropFilter: 'blur(24px) saturate(1.7)',
    boxShadow: 'inset 0 1px 1px rgba(255,255,255,0.9), inset 0 -1px 1px rgba(28,20,15,0.06), 0 14px 32px rgba(30,20,15,0.16), 0 3px 10px rgba(30,20,15,0.08)',
    border: '0.5px solid rgba(255,255,255,0.7)',
  };
  // Today · Goals · Stats · Me + new goal (Log moves into Stats)
  const TabBar4 = ({ active, onTab }) => {
    const idx = TABS.findIndex((t) => t[0] === active);
    return (
      <div style={{ position: 'absolute', left: 14, right: 14, bottom: 22, zIndex: 20, borderRadius: 28, padding: '4px 6px', display: 'flex', alignItems: 'center', gap: 2, ...glass }}>
        <div style={{ position: 'absolute', top: 4, bottom: 4, left: 6, width: 'calc((100% - 68px) / 4)', transform: `translateX(${idx * 100}%)`, transition: 'transform .28s cubic-bezier(.32,.9,.4,1)', borderRadius: 22, background: 'rgba(255,255,255,0.72)', boxShadow: 'inset 0 1px 1px rgba(255,255,255,0.95), 0 2px 6px rgba(30,20,15,0.1)' }}/>
        {TABS.map(([k, label, icon]) => (
          <button type="button" key={k} onClick={() => onTab(k)} aria-current={active === k ? 'page' : undefined} style={{ position: 'relative', zIndex: 1, flex: 1, border: 'none', background: 'transparent', cursor: 'pointer', display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 3, color: active === k ? INK : 'rgba(28,28,30,0.5)', padding: '9px 0 8px', fontFamily: FONT }}>
            {icon}<span style={{ fontSize: 9.5, fontWeight: 800, letterSpacing: 0.5 }}>{label}</span>
          </button>
        ))}
        <button type="button" aria-label="New goal" style={{ position: 'relative', zIndex: 1, width: 46, height: 46, borderRadius: 20, border: 'none', cursor: 'pointer', background: ACCENT, color: '#fff', flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', marginLeft: 4, boxShadow: 'inset 0 1px 1px rgba(255,255,255,0.5), 0 6px 16px rgba(237,122,156,0.5)' }}>
          <svg width="20" height="20" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="2.8" strokeLinecap="round"><path d="M11 4 L11 18 M4 11 L18 11"/></svg>
        </button>
      </div>
    );
  };
  // Planner bar above the tab bar — same as current Today; any chip opens the planner sheet.
  const PlannerBar = ({ m, onOpen }) => {
    const Chip = ({ children }) => (
      <button type="button" onClick={onOpen} style={{ flex: '0 0 auto', border: 'none', cursor: 'pointer', borderRadius: 14, padding: '7px 11px', whiteSpace: 'nowrap', background: 'rgba(255,255,255,0.7)', color: INK, fontFamily: FONT, fontSize: 11, fontWeight: 800, letterSpacing: 0.4, textTransform: 'uppercase', display: 'flex', alignItems: 'center', gap: 5 }}>{children}</button>
    );
    return (
      <div style={{ position: 'absolute', left: 14, right: 14, bottom: 92, zIndex: 18, height: 50, borderRadius: 25, display: 'flex', alignItems: 'center', padding: '0 6px 0 10px', ...glass }}>
        <div style={{ flex: 1, display: 'flex', gap: 6, overflowX: 'auto', scrollbarWidth: 'none', minWidth: 0 }}>
          <Chip><svg width="11" height="11" viewBox="0 0 12 12" fill="none" stroke="currentColor" strokeWidth="1.6" aria-hidden="true"><circle cx="6" cy="6" r="5"/><path d="M6 3 L6 6 L8.5 7.5" strokeLinecap="round"/></svg>Any</Chip>
          <Chip><span aria-hidden="true" style={{ fontSize: 12 }}>{m.wx[0]}</span>{m.wx[1]}</Chip>
          <Chip><svg width="11" height="11" viewBox="0 0 12 12" fill="currentColor" aria-hidden="true"><rect x="0" y="0" width="5" height="5" rx="1"/><rect x="7" y="0" width="5" height="5" rx="1"/><rect x="0" y="7" width="5" height="5" rx="1"/><rect x="7" y="7" width="5" height="5" rx="1"/></svg>All themes</Chip>
        </div>
        <button type="button" onClick={onOpen} aria-label="Open planner" style={{ flex: '0 0 auto', width: 38, height: 38, borderRadius: 19, border: 'none', cursor: 'pointer', marginLeft: 4, background: INK, color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          <svg width="15" height="15" viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" aria-hidden="true"><path d="M2 4 L14 4 M4 8 L12 8 M6 12 L10 12"/></svg>
        </button>
      </div>
    );
  };
  // Goals tab: every goal, weekly pace, a play button on each.
  const GoalsTab = ({ onStart }) => {
    const ids = Object.keys(GOALS);
    const total = ids.reduce((a, k) => a + GOALS[k].done, 0), target = ids.reduce((a, k) => a + GOALS[k].target, 0);
    return (
      <div onWheel={(e) => e.stopPropagation()} style={{ position: 'absolute', inset: 0, overflowY: 'auto', paddingBottom: 110, background: PAPER }}>
        <StatusBar time="17:05"/>
        <div style={{ padding: '4px 20px 0' }}>
          <Kicker>Your goals</Kicker>
          <div style={{ fontSize: 30, fontWeight: 800, letterSpacing: -0.8, marginTop: 4 }}>Goals</div>
          <div style={{ display: 'flex', gap: 10, marginTop: 14 }}>
            {[[fmt(total), 'this week'], [`${Math.round(total / target * 100)}%`, 'of weekly targets'], [ids.length, 'active']].map(([v, l]) => (
              <div key={l} style={{ flex: 1, background: '#fff', borderRadius: 14, padding: '10px 12px', boxShadow: '0 1px 3px rgba(60,40,30,0.1)' }}>
                <div style={{ fontSize: 18, fontWeight: 800, fontVariantNumeric: 'tabular-nums' }}>{v}</div>
                <div style={{ fontSize: 11, fontWeight: 700, color: INK_SOFT }}>{l}</div>
              </div>
            ))}
          </div>
        </div>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 10, padding: '16px 16px 0' }}>
          {ids.map((id) => {
            const g = GOALS[id], t = th(g.cat), pct = Math.min(1, g.done / g.target);
            const behind = pct < 0.4;
            return (
              <div key={id} style={{ background: '#fff', borderRadius: 18, padding: 14, boxShadow: '0 1px 3px rgba(60,40,30,0.12)', display: 'flex', alignItems: 'center', gap: 12 }}>
                <div style={{ width: 42, height: 42, borderRadius: 13, background: t.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Glyph cat={g.cat} size={22} color={t.ink}/></div>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                    <span style={{ fontSize: 15, fontWeight: 800 }}>{g.name}</span>
                    <span style={{ fontSize: 9.5, fontWeight: 800, letterSpacing: 0.6, borderRadius: 6, padding: '2px 6px', background: behind ? '#FFE4D2' : THEME.move.tint, color: behind ? '#8a2f24' : THEME.move.ink }}>{behind ? 'BEHIND' : 'ON PACE'}</span>
                  </div>
                  <div style={{ fontSize: 11.5, fontWeight: 700, color: INK_SOFT, marginTop: 2 }}>{g.done} of {g.target} min · {g.mins}m sessions</div>
                  <div style={{ height: 5, borderRadius: 3, background: PAPER_2, marginTop: 6, overflow: 'hidden' }}><div style={{ width: `${pct * 100}%`, height: '100%', background: t.ink, borderRadius: 3 }}/></div>
                </div>
                <Play size={40} cat={g.cat} onClick={() => onStart(id)} label={`Start ${g.name}, ${g.mins} minutes`}/>
              </div>
            );
          })}
        </div>
      </div>
    );
  };
  const Placeholder = ({ name }) => (
    <div style={{ position: 'absolute', inset: 0, background: PAPER }}>
      <StatusBar time="17:05"/>
      <div style={{ padding: '4px 20px' }}>
        <div style={{ fontSize: 30, fontWeight: 800, letterSpacing: -0.8 }}>{name}</div>
        <div style={{ fontSize: 14, fontWeight: 600, color: INK_SOFT, marginTop: 8, lineHeight: 1.45 }}>Unchanged from the current design. {name === 'Stats' ? 'The Log moves in here as a section, to make room for Goals in the tab bar.' : ''}</div>
      </div>
    </div>
  );

  // embedded: used inside the main prototype shell, which owns the tab bar,
  // sessions and goal detail; Today only draws its own screen + planner bar.
  // hidePlannerBar: a host (e.g. the completion-toast island) draws the bar itself.
  function TodayMomentApp({ embedded = false, onStart: onStartProp, onOpenGoal, hidePlannerBar = false } = {}) {
    const [mi, setMi] = React.useState(2);
    const [toast, setToast] = React.useState(null);
    const [tab, setTab] = React.useState('today');
    const [planner, setPlanner] = React.useState(false);
    const Planner = window.PlannerSheetScreen;
    const m = MOMENTS[mi];
    const start = onStartProp || ((id) => { setToast(`Starting ${GOALS[id].name} · ${GOALS[id].mins} min`); setTimeout(() => setToast(null), 1800); });
    return (
      <div style={{ width: '100%', height: '100%', position: 'relative', overflow: 'hidden', background: PAPER, color: INK, fontFamily: FONT, WebkitFontSmoothing: 'antialiased' }}>
        <style>{`@keyframes tmIn { from { opacity: 0; transform: translateY(8px) } to { opacity: 1; transform: none } }`}</style>
        {MOMENTS.map((mm, n) => (
          <div key={n} aria-hidden="true" style={{ position: 'absolute', left: 0, right: 0, top: 0, height: 360, background: mm.bg, opacity: n === mi ? 1 : 0, transition: 'opacity .9s ease' }}/>
        ))}
        <div onWheel={(e) => e.stopPropagation()} style={{ position: 'absolute', inset: 0, overflowY: 'auto', paddingBottom: 170 }}>
          <div style={{ position: 'relative' }}><StatusBar time={m.when} color={mi >= 3 ? '#fff' : INK}/></div>

          {/* 1 · the moment, large */}
          {/* demo only: tap the moment to step through the day (no visible control) */}
          <button type="button" onClick={() => setMi((mi + 1) % MOMENTS.length)} aria-label={`${m.when}, ${m.moment}. Tap to preview the next moment`} key={'h' + mi} style={{ all: 'unset', display: 'block', cursor: 'pointer', position: 'relative', padding: '8px 20px 0', color: mi >= 3 ? '#fff' : m.ink, animation: 'tmIn .45s ease both', fontFamily: FONT }}>
            <span style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3, color: mi >= 3 ? INK : '#fff', background: mi >= 3 ? '#fff' : m.ink, borderRadius: 7, padding: '4px 9px' }}>{m.type}</span>
            <div style={{ display: 'flex', alignItems: 'baseline', gap: 10, marginTop: 10 }}>
              <span style={{ fontSize: 46, fontWeight: 800, letterSpacing: -2, lineHeight: 0.95, fontVariantNumeric: 'tabular-nums' }}>{m.when}</span>
              <span style={{ fontSize: 13, fontWeight: 800, opacity: 0.85 }}>{m.place} · {m.weather}</span>
            </div>
            <div style={{ fontSize: 22, fontWeight: 800, letterSpacing: -0.4, marginTop: 4 }}>{m.moment}</div>
            <div style={{ display: 'flex', gap: 5, marginTop: 9, flexWrap: 'wrap' }}>
              {m.chips.map((c) => <span key={c} style={{ fontSize: 11, fontWeight: 700, color: INK, background: 'rgba(255,255,255,0.75)', borderRadius: 99, padding: '4px 9px' }}>{c}</span>)}
            </div>
          </button>
          <div style={{ padding: '0 16px' }}><DayStrip m={m} dark={mi >= 3}/></div>

          {/* 2–4 · goals slide between hero, compact and waiting */}
          <div style={{ position: 'relative', height: BLOCK_H, marginTop: 18 }}>
            <div style={{ position: 'absolute', left: X, top: WAIT_TOP - 30 }}><Kicker>Waiting on a moment</Kicker></div>
            {Object.keys(GOALS).map((id) => (
              <GoalCard key={id} id={id} rank={m.order.indexOf(id)} rect={slotRect(m.order.indexOf(id))} m={m} onStart={start} onOpen={onOpenGoal}/>
            ))}
          </div>
          <div style={{ padding: '6px 20px 0', fontSize: 12, fontWeight: 600, color: INK_SOFT, lineHeight: 1.45 }}>Nothing else fits right now. Momentum stays quiet until a moment does.</div>
        </div>

        {toast && (
          <div role="status" style={{ position: 'absolute', left: 20, right: 20, bottom: 156, zIndex: 30, background: INK, color: '#fff', borderRadius: 14, padding: '12px 14px', fontSize: 13.5, fontWeight: 800, animation: 'tmIn .25s ease both' }}>{toast}</div>
        )}
        {tab === 'today' && !hidePlannerBar && <PlannerBar m={m} onOpen={() => setPlanner(true)}/>}
        {!embedded && tab === 'goals' && <GoalsTab onStart={start}/>}
        {!embedded && tab === 'stats' && <Placeholder name="Stats"/>}
        {!embedded && tab === 'me' && <Placeholder name="Me"/>}
        {!embedded && <TabBar4 active={tab} onTab={setTab}/>}
        {Planner && (
          <div style={{ position: 'absolute', inset: 0, zIndex: 40, transform: planner ? 'none' : 'translateY(100%)', transition: 'transform .4s cubic-bezier(.2,.8,.2,1)', pointerEvents: planner ? 'auto' : 'none' }}>
            <Planner time={m.when} onBack={() => setPlanner(false)}/>
          </div>
        )}
      </div>
    );
  }

  return { App: TodayMomentApp, GOALS, MOMENTS, TabBar4, Play, PlannerBar, PAIRED };
})();

window.TodayMomentApp = TodayMoment.App;
window.TODAY_V3 = TodayMoment;

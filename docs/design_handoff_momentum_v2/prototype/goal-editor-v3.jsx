// Glow — Goal editor v3 (Momentum v2 model)
//
// Keeps the sentence builder, and fixes what the scenarios broke:
//   1 · RHYTHM token — the period becomes the kind of target:
//       a week · every day · most days · times a day · at a set time · whenever it fits
//       (+ ranges "3–5 times", spacing "about every 2 h", critical fixed times)
//   2 · BEHAVIOUR line — says, in one sentence, how Momentum treats a miss for
//       THIS goal (catch-up, extras, end-of-day, never missed, escalation).
//   3 · WHEN IT SHOWS UP — moments the goal is in (directly or via its theme)
//       + hard "Only…" limits. No per-goal trigger rules (triggers live on moments).
//   4 · THE SESSION — timer · intervals (timeline, work/rest, repeat groups,
//       timed or rep steps, templates) · tick (no timer).
//   5 · EXTRAS — theme, linked goal (absorbs misses), paired apps, screen-free,
//       nudges, Apple Health.
//
// Exposes window.GoalEditorV3App({ scenario, startInCreate }) and window.GOAL_EDITOR_V3.

const GoalEditorV3 = (() => {
  const { THEME, INK, INK_SOFT, INK_DIM, PAPER, PAPER_2, FONT, Glyph, StatusBar } = window.GLOW_KIT;
  const STROKE = 'rgba(28,28,30,0.08)';
  const SUNSET = 'linear-gradient(135deg, #FF9D8E 0%, #ED7A9C 50%, #C580DD 100%)';
  const GOOD = '#2E8B57', BAD = '#C0392B';
  const THEMES = [
    ['focus', 'Focus'], ['learn', 'Learning'], ['move', 'Movement'], ['create', 'Creative'],
    ['meditate', 'Mindfulness'], ['chores', 'Chores'], ['side', 'Side project'],
  ];
  const themeName = (k) => (THEMES.find((t) => t[0] === k) || [k, k])[1];

  // ─── Intervals model ──────────────────────────────────────────────────
  // items: step { name, s | reps, kind: 'work' | 'rest' } or group { group: true, times, items: [steps] }
  const INTERVAL_TEMPLATES = [
    { name: 'Run / walk', items: [
      { name: 'Warm-up walk', s: 300, kind: 'rest' },
      { group: true, times: 6, items: [{ name: 'Run', s: 240, kind: 'work' }, { name: 'Walk', s: 60, kind: 'rest' }] },
      { name: 'Cool-down', s: 300, kind: 'rest' }] },
    { name: 'HIIT 40/20', items: [
      { name: 'Warm-up', s: 180, kind: 'rest' },
      { group: true, times: 8, items: [{ name: 'Work', s: 40, kind: 'work' }, { name: 'Rest', s: 20, kind: 'rest' }] },
      { name: 'Cool-down', s: 180, kind: 'rest' }] },
    { name: 'Pomodoro', items: [
      { group: true, times: 4, items: [{ name: 'Focus', s: 1500, kind: 'work' }, { name: 'Break', s: 300, kind: 'rest' }] }] },
    { name: 'Stretch 6 × 30s', items: ['Hamstring', 'Hip flexor', 'Shoulders', 'Calves', 'Quads', 'Back'].map((name) => ({ name, s: 30, kind: 'work' })) },
    { name: 'Foot rehab', items: [
      { name: 'Toe curls', reps: '10', kind: 'work' },
      { group: true, times: 2, items: [{ name: 'Heel stretch', s: 30, kind: 'work' }, { name: 'Rest', s: 10, kind: 'rest' }] }] },
    { name: 'Sets & reps', items: [{ name: 'Squats', reps: '3 × 12', kind: 'work' }, { name: 'Rest', s: 60, kind: 'rest' }, { name: 'Push-ups', reps: '3 × 10', kind: 'work' }] },
  ];
  const expand = (items) => items.flatMap((it) => it.group ? Array.from({ length: it.times }, () => expand(it.items)).flat() : [it]);
  const totalSec = (items) => expand(items).reduce((a, x) => a + (x.s || 0), 0);
  const repLabel = (r) => (/^\d+$/.test(String(r)) ? `${r} reps` : r);
  const fmtSec = (sec) => sec >= 60 ? (sec % 60 ? `${Math.floor(sec / 60)}:${String(sec % 60).padStart(2, '0')}` : `${sec / 60}m`) : `${sec}s`;
  const clone = (x) => JSON.parse(JSON.stringify(x));
  const getAt = (items, path) => path.length === 1 ? items[path[0]] : items[path[0]].items[path[1]];
  const updateAt = (items, path, fn) => items.map((it, i) => {
    if (i !== path[0]) return it;
    if (path.length === 1) return fn(it);
    return { ...it, items: it.items.map((c, j) => (j === path[1] ? fn(c) : c)) };
  });
  const removeAt = (items, path) => path.length === 1
    ? items.filter((_, i) => i !== path[0])
    : items.map((it, i) => (i === path[0] ? { ...it, items: it.items.filter((_, j) => j !== path[1]) } : it)).filter((it) => !it.group || it.items.length);
  function intervalSummary(g) {
    const steps = expand(g.items || []);
    const groups = (g.items || []).filter((x) => x.group);
    const counted = steps.filter((x) => x.reps).length;
    if (counted === steps.length) return `${counted} exercises`;
    if (counted) {
      // Mixed: read it as a sequence — "10 Toe curls → 2 × Heel stretch 30s"
      const val = (x) => (x.reps ? `${x.reps} ${x.name}` : `${x.name} ${fmtSec(x.s)}`);
      const parts = (g.items || []).map((it) => it.group
        ? `${it.times} × ${it.items.filter((x) => x.kind === 'work').map(val).join(' / ')}`
        : (it.kind === 'work' ? val(it) : null)).filter(Boolean);
      return parts.length > 2 ? `${parts.slice(0, 2).join(' → ')} → …` : parts.join(' → ');
    }
    const core = groups.length ? `${groups[0].times} × ${groups[0].items.map((x) => `${x.name} ${fmtSec(x.s)}`).join(' / ')}` : `${steps.length} steps`;
    return `${core} · ${fmtMin(Math.round(totalSec(g.items) / 60) || 1)}`;
  }

  // ─── Scenarios (README §16) ───────────────────────────────────────────
  const SCENARIOS = {
    s1: { n: 1, title: 'Dermadry treatment', cat: 'side', rhythm: 'week', measure: 'sessions', count: 5, stretch: 5, minutes: 20,
          session: 'timer', limits: ['Only at home'], moments: [['Evening at home', 'via Side project']], nudges: true },
    s2: { n: 2, title: 'Meditate', cat: 'meditate', rhythm: 'day', minutes: 10, session: 'timer', limits: [],
          moments: [['Before the house wakes', null], ['Wind down', 'via Mindfulness']], nudges: true },
    s3: { n: 3, title: 'Nurosym session', cat: 'side', rhythm: 'week', measure: 'sessions', count: 3, stretch: 5, minutes: 30,
          session: 'timer', limits: [], moments: [['Quiet evening', null]], nudges: true },
    s4: { n: 4, title: 'Weekend big clean', cat: 'chores', rhythm: 'week', measure: 'sessions', count: 1, stretch: 1, minutes: 60,
          session: 'timer', limits: ['Weekends only'], moments: [['Saturday morning', 'via Chores']], nudges: true,
          link: 'Covers one missed day of Daily 10-min clean', paired: 'Podcasts & Audible' },
    s5: { n: 5, title: 'Walk', cat: 'move', rhythm: 'whenever', minutes: 30, session: 'timer', limits: [],
          moments: [['Dry evening', null], ['Sunny lunch break', 'via Movement']], nudges: false },
    s6: { n: 6, title: 'Stretching routine', cat: 'move', rhythm: 'day', minutes: 3, session: 'intervals',
          items: ['Hamstring', 'Hip flexor', 'Shoulders', 'Calves', 'Quads', 'Back'].map((name) => ({ name, s: 30, kind: 'work' })),
          limits: [], moments: [['Before work', 'via Movement']], nudges: true },
    s7: { n: 7, title: 'Drink water', cat: 'chores', rhythm: 'count', perDay: 8, spacing: 120, session: 'tick',
          limits: ['Only 08:00–20:00'], moments: [], nudges: false },
    s8: { n: 8, title: 'Physio exercises', cat: 'move', rhythm: 'week', measure: 'sessions', count: 3, stretch: 3, minutes: 15,
          session: 'intervals', items: [{ name: 'Clamshells', reps: '3 × 12', kind: 'work' }, { name: 'Bridges', reps: '3 × 10', kind: 'work' }, { name: 'Band rows', reps: '3 × 15', kind: 'work' }],
          limits: [], moments: [['After the gym', null]], nudges: true },
    s9: { n: 9, title: 'Take medication', cat: 'side', rhythm: 'fixed', time: '21:00', critical: true, session: 'tick',
          limits: [], moments: [], nudges: true },
    s10: { n: 10, title: 'Read before bed', cat: 'side', rhythm: 'mostDays', perWeek: 5, minutes: 15, session: 'timer',
           limits: ['Only after 19:00'], moments: [['Wind down', 'via Side project']], nudges: false, screenFree: true },
    s11: { n: 11, title: 'Meditate on WFH days', cat: 'meditate', rhythm: 'day', minutes: 10, short: 2, session: 'timer',
           limits: [], moments: [['Between meetings · WFH days', null]], nudges: true, lock: true },
    run: { n: 0, title: 'Morning run', cat: 'move', rhythm: 'week', measure: 'sessions', count: 3, stretch: 3, minutes: 40,
           session: 'intervals', items: INTERVAL_TEMPLATES[0].items, limits: [], moments: [['Before the house wakes', 'via Movement'], ['Dry evening', null]], nudges: true, health: true },
    foot: { n: 0, title: 'Foot rehab', cat: 'move', rhythm: 'day', minutes: 3, session: 'intervals',
            items: INTERVAL_TEMPLATES.find((t) => t.name === 'Foot rehab').items, limits: [], moments: [['Before work', 'via Movement']], nudges: true },
    guitar: { n: 0, title: 'Guitar practice', cat: 'create', rhythm: 'week', measure: 'minutes', weekly: 60, minutes: 20,
              session: 'timer', limits: [], moments: [['You just got home', 'via Creative']], nudges: true },
  };

  const RHYTHMS = [
    ['week', 'A week', 'Sessions or minutes across the week. Best for most goals.'],
    ['day', 'Every day', 'Once a day, whenever a moment fits.'],
    ['mostDays', 'Most days', 'A forgiving number of days — missing one is fine.'],
    ['count', 'Times a day', 'Little and often, spaced through the day.'],
    ['fixed', 'At a set time', 'Same time every day. Can be marked important.'],
    ['whenever', 'Whenever it fits', 'No target. Shows up when its moment does.'],
  ];

  const fmtMin = (m) => (m >= 60 ? `${Math.floor(m / 60)}h${m % 60 ? ` ${m % 60}m` : ''}` : `${m} min`);

  // What Momentum does with a miss — the behaviour line.
  function behaviour(g) {
    switch (g.rhythm) {
      case 'week':
        if (g.measure === 'sessions' && g.stretch > g.count)
          return { icon: '↗', text: <>Momentum pushes for <b>{g.count}</b>. Sessions {g.count + 1}–{g.stretch} are offered as gentle extras — never catch-up.</> };
        if (g.measure === 'sessions')
          return { icon: '⟳', text: <>Missed days don't stack — the weekly count is the truth. It moves up late in the week if you're behind.</> };
        return { icon: '⟳', text: <>Minutes count wherever they land. Behind pace shows <b>Catch up</b>; no streaks.</> };
      case 'day':
        return { icon: '◐', text: <>Skip a moment and it waits for the next one. Only counts as missed at the end of the day{g.short ? <> — with a <b>{g.short}-min</b> version at night</> : null}.</> };
      case 'mostDays':
        return { icon: '☾', text: <>Missing a night is fine. Only behind when <b>{g.perWeek}</b> is out of reach this week.</> };
      case 'count':
        return { icon: '◔', text: <>One reminder at a time, about <b>{fmtMin(g.spacing)}</b> after the last. Never all at once.</> };
      case 'fixed':
        return g.critical
          ? { icon: '!', text: <>Top of Today from 30 min before, an alert at <b>{g.time}</b> and one follow-up. Doesn't use your nudge budget.</>, strong: true }
          : { icon: '◷', text: <>Moves to the top of Today around <b>{g.time}</b>. One quiet nudge if you allow it.</> };
      default:
        return { icon: '∞', text: <>Never missed, never in catch-up. It appears when its moment does and vanishes without guilt.</> };
    }
  }

  function weekly(g) {
    switch (g.rhythm) {
      case 'week': return g.measure === 'minutes' ? `${fmtMin(g.weekly)} a week` : `≈ ${fmtMin(g.count * g.minutes)}${g.stretch > g.count ? `–${fmtMin(g.stretch * g.minutes)}` : ''} a week`;
      case 'day': return `≈ ${fmtMin(7 * g.minutes)} a week`;
      case 'mostDays': return `≈ ${fmtMin(g.perWeek * g.minutes)} a week`;
      case 'count': return `${g.perDay * 7} a week`;
      case 'fixed': return '7 a week';
      default: return 'no target';
    }
  }

  // New goals start at zero; existing goals show their real progress (sample data here).
  // Capacity (README §18): what this goal asks of the week, by state.
  const OTHER_LOAD = 330, FREE = 370; // demo: other goals ask 5h 30m · ~6h 10m free last week
  function weeklyAsk(g, state = g.focusState) {
    if (g.critical || state === 'resting') return 0;
    const full = { week: g.measure === 'minutes' ? g.weekly : (g.count || 0) * (g.minutes || 0), day: 7 * (g.minutes || 0),
      mostDays: (g.perWeek || 0) * (g.minutes || 0), count: 0, fixed: 0, whenever: 0 }[g.rhythm] || 0;
    if (state === 'ticking') return 0; // uses spare moments, commits no time
    return full;
  }

  function todayProgress(g, isNew) {
    if (isNew) {
      switch (g.rhythm) {
        case 'week': return g.measure === 'minutes' ? `0 of ${g.weekly} min this week` : `0 of ${g.count}${g.stretch > g.count ? `–${g.stretch}` : ''} this week`;
        case 'day': return '0 of 7 this week';
        case 'mostDays': return `0 of ${g.perWeek} nights this week`;
        case 'count': return `0 of ${g.perDay} today`;
        case 'fixed': return `Daily at ${g.time}`;
        default: return 'No target';
      }
    }
    switch (g.rhythm) {
      case 'week': return g.measure === 'minutes' ? `20 of ${g.weekly} min` : (g.stretch > g.count ? `2 of ${g.count} · stretch ${g.stretch}` : `2 of ${g.count}`);
      case 'day': return '4 of 7 this week';
      case 'mostDays': return `3 of ${g.perWeek} nights`;
      case 'count': return `3 of ${g.perDay}`;
      case 'fixed': return `Due ${g.time}`;
      default: return 'When it fits';
    }
  }

  // When it will appear — phrased as a future condition, not a live status.
  const MOMENT_PHRASE = {
    'You just got home': 'you get home', 'Before the house wakes': 'before the house wakes', 'Wind down': 'you wind down',
    'Between meetings · WFH days': 'between meetings on WFH days', 'After the gym': 'after the gym', 'Dry evening': "it's a dry evening",
    'Evening at home': "you're home in the evening", 'Quiet evening': "it's a quiet evening", 'Saturday morning': "it's Saturday morning",
    'Before work': 'before work', 'Rainy evening at home': "it's a rainy evening at home", 'Sunny lunch break': "it's a sunny lunch break",
  };
  function showsUp(g) {
    if (g.moments.length) {
      const [name] = g.moments[0];
      const phrase = MOMENT_PHRASE[name] || `“${name}” lands`;
      return `Shows up when ${phrase}${g.moments.length > 1 ? ` +${g.moments.length - 1}` : ''}`;
    }
    if (g.rhythm === 'fixed') {
      const [h, m] = g.time.split(':').map(Number);
      const early = ((h * 60 + m - 30) + 1440) % 1440;
      return g.critical ? `Top of Today from ${String(Math.floor(early / 60)).padStart(2, '0')}:${String(early % 60).padStart(2, '0')}` : `Shows up around ${g.time}`;
    }
    if (g.rhythm === 'count') return 'Spaced through the day';
    return 'Shows up when it fits';
  }

  // ─── atoms ────────────────────────────────────────────────────────────
  const Tok = ({ children, th, onClick, dashed, big = true, accent }) => (
    <button type="button" onClick={onClick} style={{
      display: 'inline-flex', alignItems: 'center', gap: 4, border: dashed ? `1.5px dashed ${th.ink}` : 'none',
      background: accent ? th.ink : th.tint, color: accent ? '#fff' : th.ink, cursor: 'pointer',
      fontFamily: FONT, fontWeight: 800, fontSize: big ? 22 : 14, letterSpacing: -0.4,
      padding: big ? '3px 10px' : '4px 9px', borderRadius: big ? 11 : 9, margin: '3px 2px', lineHeight: 1.15,
    }}>{children}</button>
  );
  const Word = ({ children, big = true }) => (
    <span style={{ fontSize: big ? 22 : 14, fontWeight: big ? 800 : 600, color: big ? INK : INK_SOFT, letterSpacing: -0.4, margin: '0 2px' }}>{children}</span>
  );
  const Label = ({ n, children, right }) => (
    <div style={{ display: 'flex', alignItems: 'center', gap: 8, margin: '20px 4px 8px' }}>
      <span style={{ width: 20, height: 20, borderRadius: 10, background: INK, color: '#fff', fontSize: 11, fontWeight: 800, display: 'inline-flex', alignItems: 'center', justifyContent: 'center' }}>{n}</span>
      <span style={{ fontSize: 14, fontWeight: 800, color: INK, flex: 1 }}>{children}</span>
      {right}
    </div>
  );
  const Card = ({ children, style }) => (
    <div style={{ background: '#fff', borderRadius: 18, padding: 16, boxShadow: '0 1px 3px rgba(60,40,30,0.12)', ...style }}>{children}</div>
  );
  const Chip = ({ children, onX, th, dashed, onClick }) => (
    <span onClick={onClick} style={{
      display: 'inline-flex', alignItems: 'center', gap: 6, padding: '6px 10px', borderRadius: 999, margin: '0 6px 6px 0',
      background: dashed ? 'transparent' : (th ? th.tint : PAPER), border: dashed ? `1.5px dashed ${INK_DIM}` : 'none',
      color: th ? th.ink : INK, fontSize: 12.5, fontWeight: 700, cursor: onClick ? 'pointer' : 'default',
    }}>{children}{onX && <span onClick={(e) => { e.stopPropagation(); onX(); }} style={{ opacity: 0.5, cursor: 'pointer' }}>✕</span>}</span>
  );
  const Toggle = ({ on, onChange, th }) => (
    <button type="button" onClick={() => onChange(!on)} style={{
      width: 46, height: 28, borderRadius: 14, border: 'none', padding: 2, cursor: 'pointer',
      background: on ? th.ink : PAPER_2, transition: 'background .2s', flexShrink: 0,
    }}><span style={{ display: 'block', width: 24, height: 24, borderRadius: 12, background: '#fff', transform: `translateX(${on ? 18 : 0}px)`, transition: 'transform .2s', boxShadow: '0 1px 2px rgba(0,0,0,0.2)' }}/></button>
  );
  const Row = ({ icon, title, sub, right, th, onClick }) => (
    <div onClick={onClick} style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '11px 0', borderTop: `1px solid ${STROKE}`, cursor: onClick ? 'pointer' : 'default' }}>
      <span style={{ width: 32, height: 32, borderRadius: 10, background: th.tint, color: th.ink, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', fontSize: 14, fontWeight: 800, flexShrink: 0 }}>{icon}</span>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: 14, fontWeight: 700, color: INK }}>{title}</div>
        {sub && <div style={{ fontSize: 12, color: INK_SOFT, marginTop: 1 }}>{sub}</div>}
      </div>
      {right}
    </div>
  );

  // ─── bottom sheet ─────────────────────────────────────────────────────
  // The live preview rides on top of whatever sits at the bottom: the Save
  // tray, or an open picker sheet — so you watch the change land as you tap.
  const PreviewCtx = React.createContext(null);
  const Sheet = ({ title, onClose, children }) => {
    const preview = React.useContext(PreviewCtx);
    return (
    <div style={{ position: 'absolute', inset: 0, zIndex: 50 }}>
      <div onClick={onClose} style={{ position: 'absolute', inset: 0, background: 'rgba(20,16,12,0.32)' }}/>
      <div style={{ position: 'absolute', left: 0, right: 0, bottom: 0 }}>
      {preview && <div style={{ padding: '0 16px 10px' }}>{preview}</div>}
      <div style={{ background: PAPER, borderRadius: '26px 26px 0 0', padding: '10px 18px 34px', boxShadow: '0 -8px 30px rgba(0,0,0,0.15)' }}>
        <div style={{ width: 38, height: 5, borderRadius: 3, background: INK_DIM, margin: '0 auto 12px' }}/>
        <div style={{ display: 'flex', alignItems: 'center', marginBottom: 12 }}>
          <div style={{ fontSize: 17, fontWeight: 800, flex: 1 }}>{title}</div>
          <button type="button" onClick={onClose} style={{ border: 'none', background: INK, color: '#fff', borderRadius: 999, padding: '7px 14px', fontFamily: FONT, fontWeight: 800, fontSize: 13, cursor: 'pointer' }}>Done</button>
        </div>
        {children}
      </div>
      </div>
    </div>
    );
  };
  const Stepper = ({ value, onChange, min = 1, max = 99, step = 1, fmt = (v) => v, th }) => (
    <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', background: '#fff', borderRadius: 16, padding: 8 }}>
      <button type="button" onClick={() => onChange(Math.max(min, value - step))} style={stepBtn(th)}>−</button>
      <span style={{ fontSize: 28, fontWeight: 800, letterSpacing: -0.6 }}>{fmt(value)}</span>
      <button type="button" onClick={() => onChange(Math.min(max, value + step))} style={stepBtn(th)}>+</button>
    </div>
  );
  const stepBtn = (th) => ({ width: 48, height: 48, borderRadius: 14, border: 'none', background: th.tint, color: th.ink, fontSize: 24, fontWeight: 800, cursor: 'pointer', fontFamily: FONT });
  const Presets = ({ items, value, onPick, th, fmt = (v) => v }) => (
    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 10 }}>
      {items.map((v) => (
        <button key={String(v)} type="button" onClick={() => onPick(v)} style={{
          border: 'none', borderRadius: 999, padding: '8px 13px', cursor: 'pointer', fontFamily: FONT, fontWeight: 800, fontSize: 13,
          background: v === value ? th.ink : '#fff', color: v === value ? '#fff' : INK,
        }}>{fmt(v)}</button>
      ))}
    </div>
  );

  // Type it ("35", "1h 15", "1:30", "90s") or nudge with − / +. Presets below stay as suggestions.
  function parseDuration(text, unit) {
    const t = String(text).toLowerCase().trim();
    let m;
    if ((m = t.match(/^(\d+)\s*h(?:ours?|rs?)?\s*(\d+)?\s*(?:m(?:in)?s?)?$/))) return unit === 'sec' ? (+m[1] * 3600 + (+m[2] || 0) * 60) : (+m[1] * 60 + (+m[2] || 0));
    if ((m = t.match(/^(\d+):(\d{1,2})$/))) return unit === 'sec' ? (+m[1] * 60 + +m[2]) : (+m[1] * 60 + +m[2]);
    if ((m = t.match(/^(\d+)\s*s(?:ec(?:onds?)?)?$/))) return unit === 'sec' ? +m[1] : Math.max(1, Math.round(+m[1] / 60));
    if ((m = t.match(/^(\d+)\s*(?:m|min|mins|minutes?)?$/))) return unit === 'sec' ? +m[1] * 60 : +m[1];
    return null;
  }
  function DurationField({ value, onChange, unit = 'min', th, step, min = 1, max }) {
    const show = (v) => (unit === 'sec' ? fmtSec(v) : fmtMin(v));
    const [text, setText] = React.useState(show(value));
    const [focused, setFocused] = React.useState(false);
    React.useEffect(() => { if (!focused) setText(show(value)); }, [value, focused]);
    const parsed = parseDuration(text, unit);
    const st = step || (unit === 'sec' ? (value < 60 ? 10 : 30) : (value < 10 ? 1 : 5));
    const clamp = (v) => Math.max(min, max ? Math.min(max, v) : v);
    return (
      <div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, background: '#fff', borderRadius: 16, padding: 8, outline: focused ? `2px solid ${th.ink}` : 'none' }}>
          <button type="button" onClick={() => onChange(clamp(value - st))} style={stepBtn(th)}>−</button>
          <input value={text} inputMode="text"
            onFocus={(e) => { setFocused(true); e.target.select(); }}
            onBlur={() => { setFocused(false); if (parsed != null) onChange(clamp(parsed)); }}
            onChange={(e) => { setText(e.target.value); const v = parseDuration(e.target.value, unit); if (v != null && v >= min) onChange(clamp(v)); }}
            onKeyDown={(e) => { if (e.key === 'Enter') e.target.blur(); }}
            style={{ flex: 1, minWidth: 0, textAlign: 'center', border: 'none', outline: 'none', background: 'transparent', fontFamily: FONT, fontSize: 28, fontWeight: 800, letterSpacing: -0.6, color: INK }}/>
          <button type="button" onClick={() => onChange(clamp(value + st))} style={stepBtn(th)}>+</button>
        </div>
        <div style={{ fontSize: 11.5, color: focused && parsed == null ? BAD : INK_SOFT, textAlign: 'center', marginTop: 6 }}>
          {focused ? (parsed == null ? 'Try “35”, “1h 15” or “1:30”' : `= ${show(clamp(parsed))}`) : 'Tap to type, or pick a suggestion'}
        </div>
      </div>
    );
  }

  // ─── the sentence ─────────────────────────────────────────────────────
  function Sentence({ g, th, open }) {
    const rhythmTok = (label) => <Tok th={th} onClick={() => open('rhythm')}>{label}</Tok>;
    let line;
    switch (g.rhythm) {
      case 'week':
        line = g.measure === 'minutes'
          ? <><Tok th={th} onClick={() => open('weekly')}>{fmtMin(g.weekly)}</Tok><Word>a</Word>{rhythmTok('week')}<Word>.</Word></>
          : <><Tok th={th} onClick={() => open('count')}>{g.stretch > g.count ? `${g.count}–${g.stretch}` : g.count}</Tok>
              <Tok th={th} onClick={() => open('measure')}>{g.count === 1 && g.stretch === 1 ? 'time' : 'times'}</Tok><Word>a</Word>{rhythmTok('week')}<Word>.</Word></>;
        break;
      case 'day':
        line = <><Tok th={th} onClick={() => open('minutes')}>{fmtMin(g.minutes)}</Tok>{rhythmTok('every day')}<Word>.</Word></>;
        break;
      case 'mostDays':
        line = <><Tok th={th} onClick={() => open('minutes')}>{fmtMin(g.minutes)}</Tok><Word>on</Word>{rhythmTok('most days')}
          <Tok th={th} onClick={() => open('perWeek')} big={false}>{g.perWeek} of 7</Tok><Word>.</Word></>;
        break;
      case 'count':
        line = <><Tok th={th} onClick={() => open('perDay')}>{g.perDay}</Tok><Word>times</Word>{rhythmTok('a day')}<Word>,</Word>
          <Word>about every</Word><Tok th={th} onClick={() => open('spacing')}>{fmtMin(g.spacing).replace(' min', 'm')}</Tok><Word>.</Word></>;
        break;
      case 'fixed':
        line = <>{rhythmTok('at')}<Tok th={th} onClick={() => open('time')}>{g.time}</Tok><Word>every day</Word>
          {g.critical && <Tok th={th} accent onClick={() => open('time')}>important</Tok>}<Word>.</Word></>;
        break;
      default:
        line = <>{rhythmTok('whenever it fits')}<Word>.</Word></>;
    }
    return (
      <div style={{ lineHeight: 1.6 }}>
        <span style={{ fontSize: 26, fontWeight: 800, letterSpacing: -0.6, color: INK, marginRight: 4 }}>{g.title}</span>
        <Word>—</Word>{line}
      </div>
    );
  }

  function SessionLine({ g, th, open }) {
    if (g.session === 'tick') {
      return <div style={{ marginTop: 6 }}><Word big={false}>logged with</Word><Tok th={th} big={false} onClick={() => open('session')}>a tick</Tok><Word big={false}>— no timer</Word></div>;
    }
    if (g.session === 'intervals') {
      return <div style={{ marginTop: 6 }}><Word big={false}>each session,</Word><Tok th={th} big={false} onClick={() => open('intervals')}>{intervalSummary(g)}</Tok></div>;
    }
    if (g.rhythm === 'whenever' || g.rhythm === 'week') {
      return <div style={{ marginTop: 6 }}><Word big={false}>each session</Word><Tok th={th} big={false} onClick={() => open('minutes')}>{fmtMin(g.minutes)}</Tok></div>;
    }
    return null;
  }

  // ─── preview card (how it lands on Today) ─────────────────────────────
  function Preview({ g, th, compact, isNew }) {
    return (
      <div style={{ display: 'flex', alignItems: 'center', gap: compact ? 10 : 12, padding: compact ? '8px 10px' : 12, borderRadius: compact ? 14 : 16, background: th.grad, color: th.ink,
        boxShadow: compact ? '0 8px 20px rgba(60,40,30,0.18)' : 'none' }}>
        <span style={{ width: compact ? 30 : 36, height: compact ? 30 : 36, borderRadius: compact ? 9 : 11, background: 'rgba(255,255,255,0.55)', display: 'inline-flex', alignItems: 'center', justifyContent: 'center' }}>
          <Glyph cat={g.cat} size={20} color={th.ink}/>
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
            <span style={{ fontSize: 15, fontWeight: 800, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{g.title}</span>
            {g.critical && <span style={{ fontSize: 9, fontWeight: 800, letterSpacing: 1, background: '#fff', color: BAD, borderRadius: 6, padding: '2px 5px' }}>IMPORTANT</span>}
          </div>
          <div style={{ fontSize: 12, fontWeight: 600, opacity: 0.8, lineHeight: 1.3 }}>{todayProgress(g, isNew)} · {showsUp(g)}</div>
        </div>
        <span style={{ width: compact ? 32 : 38, height: compact ? 32 : 38, borderRadius: 19, background: th.ink, color: '#fff', display: 'inline-flex', alignItems: 'center', justifyContent: 'center', fontSize: compact ? 11 : 13 }}>{g.session === 'tick' ? '✓' : '▶'}</span>
      </div>
    );
  }

  // ─── intervals editor ─────────────────────────────────────────────────
  function IntervalsEditor({ g, th, set, openStep }) {
    const items = g.items || [];
    const flat = expand(items);
    const total = totalSec(items);
    const weight = (x) => x.s || 45;
    const setItems = (next) => set({ items: next });
    const add = (kind) => setItems([...items, kind === 'repeat'
      ? { group: true, times: 3, items: [{ name: 'Effort', s: 60, kind: 'work' }, { name: 'Recover', s: 60, kind: 'rest' }] }
      : kind === 'reps' ? { name: 'Exercise', reps: '10', kind: 'work' }
      : { name: kind === 'rest' ? 'Rest' : 'Step', s: kind === 'rest' ? 60 : 120, kind }]);

    const StepRow = ({ st, path, inGroup }) => (
      <div onClick={() => openStep && openStep(path)} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '8px 0', borderTop: inGroup ? 'none' : `1px solid ${STROKE}`, cursor: openStep ? 'pointer' : 'default' }}>
        <span style={{ width: 10, height: 10, borderRadius: 5, flexShrink: 0, background: st.kind === 'work' ? th.ink : 'transparent', border: `2px solid ${st.kind === 'work' ? th.ink : INK_DIM}` }}/>
        <span style={{ flex: 1, fontSize: 14, fontWeight: st.kind === 'work' ? 800 : 600, color: st.kind === 'work' ? INK : INK_SOFT }}>{st.name}</span>
        <span style={{ fontSize: 12.5, fontWeight: 800, background: st.kind === 'work' ? th.tint : PAPER, color: st.kind === 'work' ? th.ink : INK, borderRadius: 8, padding: '4px 9px', display: 'inline-flex', alignItems: 'center', gap: 4 }}>
          <span style={{ fontSize: 10, opacity: 0.7 }}>{st.reps ? '#' : '◷'}</span>{st.reps ? repLabel(st.reps) : fmtSec(st.s)}
        </span>
        {openStep && <span style={{ color: INK_DIM }}>›</span>}
      </div>
    );

    return (
      <div style={{ marginTop: 12 }}>
        <div style={{ display: 'flex', gap: 6, overflowX: 'auto', paddingBottom: 4, margin: '0 -2px' }}>
          {INTERVAL_TEMPLATES.map((t) => (
            <button key={t.name} type="button" onClick={() => set({ items: clone(t.items) })} style={{ flexShrink: 0, border: `1.5px dashed ${INK_DIM}`, background: 'transparent', borderRadius: 999, padding: '6px 11px', fontFamily: FONT, fontWeight: 800, fontSize: 12, color: INK, cursor: 'pointer' }}>{t.name}</button>
          ))}
        </div>

        <div style={{ display: 'flex', gap: 2, height: 24, margin: '10px 0 6px', borderRadius: 7, overflow: 'hidden' }}>
          {flat.map((x, i) => (
            <div key={i} title={x.name} style={{ flex: weight(x), minWidth: 3,
              background: x.reps ? `repeating-linear-gradient(135deg, ${th.ink} 0 3px, ${th.tint} 3px 7px)` : (x.kind === 'work' ? th.grad : PAPER_2) }}/>
          ))}
        </div>
        <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 12, color: INK_SOFT, marginBottom: 6 }}>
          <span><b style={{ color: INK }}>{flat.length}</b> steps{total ? <> · <b style={{ color: INK }}>{fmtMin(Math.round(total / 60) || 1)}</b></> : null}</span>
          <span>◷ advances on its own · # waits for “Done”</span>
        </div>

        {items.map((it, i) => it.group ? (
          <div key={i} style={{ borderTop: `1px solid ${STROKE}`, padding: '8px 0' }}>
            <div style={{ borderLeft: `3px solid ${th.ink}`, borderRadius: 3, paddingLeft: 10 }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 2 }}>
                <span style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.2, color: th.ink, flex: 1 }}>REPEAT</span>
                <button type="button" onClick={() => setItems(updateAt(items, [i], (x) => ({ ...x, times: Math.max(2, x.times - 1) })))} style={miniBtn(th)}>−</button>
                <span style={{ fontSize: 15, fontWeight: 800, minWidth: 30, textAlign: 'center' }}>× {it.times}</span>
                <button type="button" onClick={() => setItems(updateAt(items, [i], (x) => ({ ...x, times: Math.min(20, x.times + 1) })))} style={miniBtn(th)}>+</button>
              </div>
              {it.items.map((st, j) => <StepRow key={j} st={st} path={[i, j]} inGroup/>)}
              <div style={{ display: 'flex', gap: 14, paddingTop: 4 }}>
                <span onClick={() => setItems(updateAt(items, [i], (x) => ({ ...x, items: [...x.items, { name: 'Step', s: 30, kind: 'work' }] })))} style={{ fontSize: 12, fontWeight: 800, color: th.ink, cursor: 'pointer' }}>+ Timed</span>
                <span onClick={() => setItems(updateAt(items, [i], (x) => ({ ...x, items: [...x.items, { name: 'Exercise', reps: '10', kind: 'work' }] })))} style={{ fontSize: 12, fontWeight: 800, color: th.ink, cursor: 'pointer' }}>+ Reps</span>
                <span onClick={() => setItems(updateAt(items, [i], (x) => ({ ...x, items: [...x.items, { name: 'Rest', s: 15, kind: 'rest' }] })))} style={{ fontSize: 12, fontWeight: 800, color: INK_SOFT, cursor: 'pointer' }}>+ Rest</span>
              </div>
            </div>
          </div>
        ) : <StepRow key={i} st={it} path={[i]}/>)}

        <div style={{ display: 'flex', gap: 6, paddingTop: 10, borderTop: `1px solid ${STROKE}` }}>
          {[['work', '◷ Timed'], ['reps', '# Reps'], ['rest', 'Rest'], ['repeat', '↻ Repeat']].map(([k, l]) => (
            <button key={k} type="button" onClick={() => add(k)} style={{ flex: 1, border: 'none', background: k === 'repeat' ? th.tint : PAPER, color: k === 'repeat' ? th.ink : INK, borderRadius: 11, padding: '9px 0', fontFamily: FONT, fontWeight: 800, fontSize: 12, cursor: 'pointer', whiteSpace: 'nowrap' }}>+ {l}</button>
          ))}
        </div>
        <div style={{ fontSize: 11.5, color: INK_SOFT, marginTop: 8 }}>In Now playing the ring shrinks into the header and this list becomes the setlist.</div>
      </div>
    );
  }
  const miniBtn = (th) => ({ width: 28, height: 28, borderRadius: 8, border: 'none', background: th.tint, color: th.ink, fontSize: 16, fontWeight: 800, cursor: 'pointer', fontFamily: FONT });

  // ─── editor ───────────────────────────────────────────────────────────
  function Editor({ initial, onBack, prefilled, scrollTo }) {
    const scrollerRef = React.useRef(null);
    React.useEffect(() => {
      if (!scrollTo || !scrollerRef.current) return;
      const el = [...scrollerRef.current.querySelectorAll('span')].find((x) => x.textContent === scrollTo);
      if (el) scrollerRef.current.scrollTop = el.getBoundingClientRect().top - scrollerRef.current.getBoundingClientRect().top - 12;
    }, []);
    const [g, setG] = React.useState(() => {
      const x = { ...initial };
      if (!x.focusState) {
        const full = weeklyAsk({ ...x, focusState: 'focus' }, 'focus');
        x.focusState = x.critical ? 'focus' : (prefilled && OTHER_LOAD + full > FREE ? 'ticking' : 'focus');
      }
      return x;
    });
    const [sheet, setSheet] = React.useState(null);
    const [scrolled, setScrolled] = React.useState(false);
    const [builder, setBuilder] = React.useState(false);
    const th = THEME[g.cat];
    const set = (patch) => setG((x) => ({ ...x, ...patch }));
    const b = behaviour(g);

    const setRhythm = (r) => {
      const d = { week: { measure: 'sessions', count: g.count || 3, stretch: g.stretch || g.count || 3, minutes: g.minutes || 20 },
        day: { minutes: g.minutes || 10 }, mostDays: { perWeek: g.perWeek || 5, minutes: g.minutes || 15 },
        count: { perDay: g.perDay || 8, spacing: g.spacing || 120, session: 'tick' },
        fixed: { time: g.time || '21:00', session: g.session === 'intervals' ? 'intervals' : 'tick' }, whenever: { minutes: g.minutes || 30 } }[r];
      set({ rhythm: r, ...d });
    };

    return (
      <div style={{ position: 'absolute', inset: 0, background: PAPER, fontFamily: FONT, color: INK, display: 'flex', flexDirection: 'column' }}>
        <StatusBar/>
        <div style={{ display: 'flex', alignItems: 'center', padding: '6px 16px 6px' }}>
          <button type="button" onClick={onBack} style={{ width: 38, height: 38, borderRadius: 19, border: 'none', background: '#fff', fontSize: 16, cursor: 'pointer' }}>✕</button>
          <div style={{ flex: 1, textAlign: 'center' }}>
            <div style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1.4, color: INK_SOFT }}>{prefilled ? 'NEW GOAL' : 'EDIT GOAL'}</div>
            <div style={{ fontSize: 15, fontWeight: 800 }}>{g.title}</div>
          </div>
          <div style={{ width: 38 }}/>
        </div>


        <div ref={scrollerRef} onScroll={(e) => setScrolled(e.currentTarget.scrollTop > 4)} style={{ flex: 1, overflowY: 'auto', padding: '4px 16px 200px', position: 'relative' }}>
          {prefilled && (
            <div style={{ display: 'flex', gap: 8, alignItems: 'center', fontSize: 12.5, color: INK_SOFT, margin: '4px 4px 8px' }}>
              <span style={{ width: 18, height: 18, borderRadius: 9, background: SUNSET, color: '#fff', fontSize: 10, display: 'inline-flex', alignItems: 'center', justifyContent: 'center' }}>✦</span>
              From “{prefilled}” — tap anything to change it.
            </div>
          )}

          <Label n="1">Goal &amp; rhythm</Label>
          <Card>
            <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 10 }}>
              <button type="button" onClick={() => setSheet('theme')} style={{ display: 'inline-flex', alignItems: 'center', gap: 8, border: 'none', background: th.tint, color: th.ink, borderRadius: 12, padding: '6px 10px 6px 6px', cursor: 'pointer', fontFamily: FONT, fontWeight: 800, fontSize: 12.5 }}>
                <span style={{ width: 26, height: 26, borderRadius: 8, background: th.grad, display: 'inline-flex', alignItems: 'center', justifyContent: 'center' }}><Glyph cat={g.cat} size={15} color={th.ink}/></span>
                {themeName(g.cat)} ▾
              </button>
              <span style={{ fontSize: 11.5, color: INK_SOFT }}>theme · picked for you</span>
            </div>
            <Sentence g={g} th={th} open={setSheet}/>
            <SessionLine g={g} th={th} open={setSheet}/>

            <div style={{ marginTop: 14, display: 'flex', gap: 10, alignItems: 'flex-start', padding: 12, borderRadius: 14, background: b.strong ? '#FDECEA' : PAPER }}>
              <span style={{ width: 24, height: 24, borderRadius: 12, background: b.strong ? BAD : INK, color: '#fff', fontSize: 12, fontWeight: 800, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>{b.icon}</span>
              <div style={{ fontSize: 13, lineHeight: 1.45, color: INK }}>
                <div style={{ fontSize: 9.5, fontWeight: 800, letterSpacing: 1.3, color: INK_SOFT, marginBottom: 2 }}>IF YOU MISS ONE</div>
                {b.text}
              </div>
            </div>
            <div style={{ marginTop: 10, fontSize: 12, color: INK_SOFT, display: 'flex', justifyContent: 'space-between' }}>
              <span>{weekly(g)}</span><span>No streaks — weekly view</span>
            </div>
          </Card>


          <Label n="2" right={<span style={{ fontSize: 11.5, color: INK_SOFT }}>moments decide when</span>}>When it shows up</Label>
          <Card>
            <div style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1.3, color: INK_SOFT, marginBottom: 8 }}>IN THESE MOMENTS</div>
            {g.moments.length === 0 && g.rhythm !== 'fixed' && g.rhythm !== 'count' && (
              <div style={{ fontSize: 12.5, color: INK_SOFT, marginBottom: 8 }}>None yet — offered whenever it fits your day.</div>
            )}
            {(g.rhythm === 'fixed' || g.rhythm === 'count') && g.moments.length === 0 && (
              <div style={{ fontSize: 12.5, color: INK_SOFT, marginBottom: 8 }}>{g.rhythm === 'fixed' ? `Its time is the moment — ${g.time}.` : 'Spacing decides — no moment needed.'}</div>
            )}
            <div>
              {g.moments.map(([name, via], i) => (
                <Chip key={name} th={th} onX={() => set({ moments: g.moments.filter((_, j) => j !== i) })}>
                  {name}{via && <span style={{ fontWeight: 600, opacity: 0.6 }}>{via}</span>}
                </Chip>
              ))}
              <Chip dashed onClick={() => setSheet('moments')}>+ Add to a moment</Chip>
              {window.MomentBuilderApp && <Chip dashed onClick={() => setBuilder(true)}>✦ New moment</Chip>}
            </div>

            <div style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1.3, color: INK_SOFT, margin: '12px 0 8px' }}>ONLY…</div>
            <div>
              {g.limits.map((l, i) => <Chip key={l} onX={() => set({ limits: g.limits.filter((_, j) => j !== i) })}>{l}</Chip>)}
              <Chip dashed onClick={() => setSheet('limits')}>+ Only when…</Chip>
            </div>
            <div style={{ fontSize: 11.5, color: INK_SOFT, marginTop: 4 }}>“Only” rules are hard limits — the goal never shows outside them.</div>
          </Card>

          <Label n="3">The session</Label>
          <Card>
            <div style={{ display: 'flex', background: PAPER, borderRadius: 12, padding: 3 }}>
              {[['timer', 'Timer'], ['intervals', 'Intervals'], ['tick', 'Just a tick']].map(([k, l]) => (
                <button key={k} type="button" onClick={() => set({ session: k, items: g.items || clone(INTERVAL_TEMPLATES[0].items) })} style={{
                  flex: 1, border: 'none', borderRadius: 10, padding: '8px 0', cursor: 'pointer', fontFamily: FONT, fontWeight: 800, fontSize: 12.5,
                  background: g.session === k ? '#fff' : 'transparent', color: g.session === k ? INK : INK_SOFT,
                  boxShadow: g.session === k ? '0 1px 2px rgba(0,0,0,0.1)' : 'none',
                }}>{l}</button>
              ))}
            </div>
            {g.session === 'timer' && (
              <div style={{ fontSize: 12.5, color: INK_SOFT, marginTop: 10 }}>
                One block of <b style={{ color: INK }}>{fmtMin(g.minutes || 20)}</b> in Now playing{g.short ? <> · short version <b style={{ color: INK }}>{g.short} min</b> when you're drained or it's late</> : null}.
              </div>
            )}
            {g.session === 'tick' && (
              <div style={{ fontSize: 12.5, color: INK_SOFT, marginTop: 10 }}>Tap ✓ on Today or the widget. {g.rhythm === 'count' ? 'Each tick counts one.' : 'Add a duration later if you like.'}</div>
            )}
            {g.session === 'intervals' && <IntervalsEditor g={g} th={th} set={set} openStep={(path) => setSheet({ step: path })}/>}
          </Card>

          <Label n="4" right={<span style={{ fontSize: 11.5, color: INK_SOFT }}>focus, not a limit</span>}>This week</Label>
          <Card>
            {g.critical ? (
              <div style={{ fontSize: 13, color: INK_SOFT, lineHeight: 1.45 }}><b style={{ color: INK }}>Always on.</b> Important goals sit outside focus and don't count toward your weekly load.</div>
            ) : (() => {
              const mine = weeklyAsk(g);
              const load = OTHER_LOAD + mine;
              const over = load > FREE;
              const max = Math.max(load, FREE, OTHER_LOAD + weeklyAsk(g, 'focus')) * 1.08;
              return (
                <>
                  <div style={{ display: 'flex', background: PAPER, borderRadius: 12, padding: 3 }}>
                    {[['focus', 'Focus'], ['ticking', 'Ticking over'], ['resting', 'Resting']].map(([k, l]) => (
                      <button key={k} type="button" onClick={() => set({ focusState: k })} style={{
                        flex: 1, border: 'none', borderRadius: 10, padding: '8px 0', cursor: 'pointer', fontFamily: FONT, fontWeight: 800, fontSize: 12.5,
                        background: g.focusState === k ? (k === 'focus' ? INK : '#fff') : 'transparent', color: g.focusState === k ? (k === 'focus' ? '#fff' : INK) : INK_SOFT,
                        boxShadow: g.focusState === k ? '0 1px 2px rgba(0,0,0,0.1)' : 'none',
                      }}>{l}</button>
                    ))}
                  </div>
                  <div style={{ fontSize: 12.5, color: INK_SOFT, marginTop: 8 }}>
                    {g.focusState === 'focus' ? 'Catch-up, nudges and first place on Today.' : g.focusState === 'ticking' ? 'Shows up when a spare moment fits — about one session a week, no catch-up or nudges.' : 'Hidden from Today. History kept; bring it back any time.'}
                  </div>
                  <div style={{ position: 'relative', height: 10, borderRadius: 5, background: PAPER_2, marginTop: 14 }}>
                    <div style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: `${(OTHER_LOAD / max) * 100}%`, background: '#A9B4AE', borderRadius: '5px 0 0 5px' }}/>
                    <div style={{ position: 'absolute', top: 0, bottom: 0, left: `${(OTHER_LOAD / max) * 100}%`, width: `${(mine / max) * 100}%`, background: over ? BAD : th.ink, borderRadius: '0 5px 5px 0', transition: 'width .3s' }}/>
                    <div style={{ position: 'absolute', top: -4, bottom: -4, left: `${(FREE / max) * 100}%`, width: 2.5, background: INK, borderRadius: 2 }}/>
                  </div>
                  <div style={{ fontSize: 12.5, lineHeight: 1.45, marginTop: 8 }}>
                    {g.focusState === 'ticking'
                      ? <>Commits no time — it uses spare moments. Your focus asks <b>{fmtMin(OTHER_LOAD)}</b> of ~{fmtMin(FREE)} free.</>
                      : g.focusState === 'resting' ? <>Paused — nothing asked of this week.</>
                      : mine === 0 ? <>Adds no fixed time — your focus asks <b>{fmtMin(OTHER_LOAD)}</b> of ~{fmtMin(FREE)} free.</>
                      : <>{prefilled ? 'This adds' : 'This asks'} <b style={{ color: over ? BAD : INK }}>{fmtMin(mine)}</b> a week · focus totals <b>{fmtMin(load)}</b> of ~{fmtMin(FREE)} free.</>}
                  </div>
                  {over && g.focusState === 'focus' && (
                    <div style={{ marginTop: 10, padding: 12, borderRadius: 12, background: '#FDF3E3', fontSize: 12.5, lineHeight: 1.45 }}>
                      That's <b>{fmtMin(load - FREE)}</b> more than last week had.{' '}
                      <span onClick={() => set({ focusState: 'ticking' })} style={{ fontWeight: 800, textDecoration: 'underline', cursor: 'pointer' }}>Start it ticking over</span>
                      {' '}or swap something out of focus in Goals.
                    </div>
                  )}
                </>
              );
            })()}
          </Card>

          <Label n="5">Extras</Label>
          <Card style={{ paddingTop: 4, paddingBottom: 4 }}>
            <Row th={th} icon="⛓" title="Linked goal" sub={g.link || 'A bigger session can cover a missed smaller one'} right={<span style={{ color: INK_DIM }}>›</span>}/>
            <Row th={th} icon="🔑" title="Unlocks apps" sub={g.paired ? `${g.paired} open during ${themeName(g.cat)} sessions` : `Set per theme · ${themeName(g.cat)}`} right={<span style={{ color: INK_DIM }}>›</span>}/>
            <Row th={th} icon="☾" title="Screen-free" sub="Ranks first during wind-down, runs face-down" right={<Toggle th={th} on={!!g.screenFree} onChange={(v) => set({ screenFree: v })}/>}/>
            <Row th={th} icon="🔔" title={g.critical ? 'Important alerts' : 'Nudges'}
              sub={g.critical ? 'Time-sensitive at the set time + one follow-up' : (g.lock ? 'Max 2 a day · lock distractions while one waits' : 'One quiet nudge per moment, within your budget')}
              right={<Toggle th={th} on={!!g.nudges} onChange={(v) => set({ nudges: v })}/>}/>
            {g.rhythm === 'fixed' && (
              <Row th={th} icon="!" title="Mark as important" sub="For things that really can't slip — like medication" right={<Toggle th={th} on={!!g.critical} onChange={(v) => set({ critical: v })}/>}/>
            )}
            <Row th={th} icon="♥" title="Auto-track from Apple Health" sub={g.cat === 'move' ? 'Workouts count toward this goal' : 'Mindful minutes, workouts…'} right={<Toggle th={th} on={!!g.health} onChange={(v) => set({ health: v })}/>}/>
          </Card>
        </div>

        <div style={{ position: 'absolute', left: 0, right: 0, bottom: 0, padding: '8px 16px 22px', background: PAPER,
          boxShadow: `0 -18px 18px -4px ${PAPER}` }}>
          <div style={{ fontSize: 9.5, fontWeight: 800, letterSpacing: 1.3, color: INK_SOFT, margin: '0 4px 6px' }}>ON TODAY</div>
          <Preview g={g} th={th} isNew={!!prefilled}/>
          <button type="button" style={{ width: '100%', height: 56, marginTop: 10, borderRadius: 18, border: 'none', background: INK, color: '#fff', fontFamily: FONT, fontWeight: 800, fontSize: 15, letterSpacing: 1.2, cursor: 'pointer' }}>SAVE GOAL</button>
        </div>

        {sheet && (
          <PreviewCtx.Provider value={<Preview g={g} th={th} isNew={!!prefilled}/>}>
            <Sheets which={sheet} g={g} th={th} set={set} setRhythm={setRhythm} close={() => setSheet(null)} openBuilder={() => setBuilder(true)}/>
          </PreviewCtx.Provider>
        )}
        {builder && window.MomentBuilderApp && (
          <div style={{ position: 'absolute', inset: 0, zIndex: 80, animation: 'ge-slide .35s cubic-bezier(.2,.9,.3,1) both' }}>
            <style>{'@keyframes ge-slide { from { transform: translateY(100%) } to { transform: none } }'}</style>
            {React.createElement(window.MomentBuilderApp, { goalName: g.title, cat: g.cat, onClose: () => setBuilder(false), onSave: (name, opts) => { setG((x) => ({ ...x, moments: [...x.moments, [name, null]] })); if (!(opts && opts.keepOpen)) setBuilder(false); } })}
          </div>
        )}
      </div>
    );
  }

  function Sheets({ which, g, th, set, setRhythm, close, openBuilder }) {
    if (which === 'intervals') return (
      <Sheet title="Intervals" onClose={close}>
        <div style={{ maxHeight: 520, overflowY: 'auto' }}><IntervalsEditor g={g} th={th} set={set} openStep={null}/></div>
      </Sheet>
    );
    if (which && which.step) {
      const path = which.step;
      const st = getAt(g.items, path);
      if (!st) return null;
      const upd = (patch) => set({ items: updateAt(g.items, path, (x) => ({ ...x, ...patch })) });
      const isReps = !!st.reps;
      return (
        <Sheet title={st.name || 'Step'} onClose={close}>
          <input value={st.name} onChange={(e) => upd({ name: e.target.value })} style={{ width: '100%', boxSizing: 'border-box', border: 'none', borderRadius: 14, padding: '12px 14px', fontFamily: FONT, fontSize: 17, fontWeight: 800, outline: 'none' }}/>
          <div style={{ display: 'flex', gap: 6, marginTop: 10 }}>
            {[['work', 'Effort'], ['rest', 'Rest / easy']].map(([k, l]) => (
              <button key={k} type="button" onClick={() => upd({ kind: k })} style={{ flex: 1, border: 'none', borderRadius: 12, padding: '10px 0', fontFamily: FONT, fontWeight: 800, fontSize: 13, cursor: 'pointer', background: st.kind === k ? th.ink : '#fff', color: st.kind === k ? '#fff' : INK }}>{l}</button>
            ))}
          </div>
          <div style={{ display: 'flex', background: '#fff', borderRadius: 12, padding: 3, marginTop: 10 }}>
            {[[false, '◷ Timer'], [true, '# Counter']].map(([r, l]) => (
              <button key={l} type="button" onClick={() => upd(r ? { s: undefined, reps: st.reps || '10' } : { reps: undefined, s: st.s || 30 })} style={{ flex: 1, border: 'none', borderRadius: 10, padding: '8px 0', fontFamily: FONT, fontWeight: 800, fontSize: 13, cursor: 'pointer', background: isReps === r ? PAPER : 'transparent', color: isReps === r ? INK : INK_SOFT }}>{l}</button>
            ))}
          </div>
          <div style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3, color: INK_SOFT, margin: '14px 2px 0' }}>{isReps ? 'HOW MANY — WAITS FOR “DONE”' : 'HOW LONG — ADVANCES ON ITS OWN'}</div>
          {isReps
            ? <Presets th={th} items={['5', '8', '10', '12', '15', '20', '3 × 10', '3 × 12']} value={st.reps} onPick={(v) => upd({ reps: v })} fmt={repLabel}/>
            : <div style={{ marginTop: 8 }}><DurationField th={th} unit="sec" value={st.s} min={5} max={7200} onChange={(v) => upd({ s: v })}/>
                <Presets th={th} items={[20, 30, 40, 60, 90, 120, 180, 240, 300, 600, 1500]} value={st.s} onPick={(v) => upd({ s: v })} fmt={fmtSec}/></div>}
          <div style={{ display: 'flex', gap: 8, marginTop: 14 }}>
            <button type="button" onClick={() => { set({ items: removeAt(g.items, path) }); close(); }} style={{ flex: 1, border: 'none', background: '#FDECEA', color: BAD, borderRadius: 12, padding: '11px 0', fontFamily: FONT, fontWeight: 800, fontSize: 13, cursor: 'pointer' }}>Delete step</button>
          </div>
        </Sheet>
      );
    }
    if (which === 'rhythm') return (
      <Sheet title="How often?" onClose={close}>
        {RHYTHMS.map(([k, l, d]) => (
          <button key={k} type="button" onClick={() => { setRhythm(k); close(); }} style={{
            display: 'flex', width: '100%', textAlign: 'left', gap: 12, alignItems: 'center', border: 'none', cursor: 'pointer',
            background: g.rhythm === k ? th.tint : '#fff', borderRadius: 14, padding: '11px 12px', marginBottom: 6, fontFamily: FONT,
          }}>
            <div style={{ flex: 1 }}>
              <div style={{ fontSize: 15, fontWeight: 800, color: INK }}>{l}</div>
              <div style={{ fontSize: 12, color: INK_SOFT }}>{d}</div>
            </div>
            {g.rhythm === k && <span style={{ color: th.ink, fontWeight: 800 }}>✓</span>}
          </button>
        ))}
      </Sheet>
    );
    if (which === 'count') return (
      <Sheet title="How many times a week?" onClose={close}>
        <Stepper th={th} value={g.count} min={1} max={14} onChange={(v) => set({ count: v, stretch: Math.max(v, g.stretch) })} fmt={(v) => `${v}×`}/>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginTop: 14, background: '#fff', borderRadius: 14, padding: 12 }}>
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 14, fontWeight: 800 }}>Add a stretch</div>
            <div style={{ fontSize: 12, color: INK_SOFT }}>Aim for {g.count}, happy with up to {Math.max(g.stretch, g.count + 1)}. Extras never become catch-up.</div>
          </div>
          <Toggle th={th} on={g.stretch > g.count} onChange={(v) => set({ stretch: v ? g.count + 2 : g.count })}/>
        </div>
        {g.stretch > g.count && <div style={{ marginTop: 10 }}><Stepper th={th} value={g.stretch} min={g.count + 1} max={14} onChange={(v) => set({ stretch: v })} fmt={(v) => `up to ${v}×`}/></div>}
      </Sheet>
    );
    if (which === 'measure') return (
      <Sheet title="Count it in…" onClose={close}>
        {[['sessions', 'Sessions', 'e.g. 3 times a week'], ['minutes', 'Minutes', 'e.g. 60 min a week, any split']].map(([k, l, d]) => (
          <button key={k} type="button" onClick={() => { set({ measure: k, weekly: g.weekly || g.count * g.minutes }); close(); }} style={{ display: 'block', width: '100%', textAlign: 'left', border: 'none', background: g.measure === k ? th.tint : '#fff', borderRadius: 14, padding: 12, marginBottom: 6, fontFamily: FONT, cursor: 'pointer' }}>
            <div style={{ fontSize: 15, fontWeight: 800 }}>{l}</div><div style={{ fontSize: 12, color: INK_SOFT }}>{d}</div>
          </button>
        ))}
      </Sheet>
    );
    if (which === 'weekly') return (
      <Sheet title="Minutes a week" onClose={close}>
        <DurationField th={th} value={g.weekly} min={10} max={1200} step={10} onChange={(v) => set({ weekly: v })}/>
        <Presets th={th} items={[30, 60, 90, 120, 180]} value={g.weekly} onPick={(v) => set({ weekly: v })} fmt={fmtMin}/>
      </Sheet>
    );
    if (which === 'minutes') return (
      <Sheet title="Session length" onClose={close}>
        <DurationField th={th} value={g.minutes} min={1} max={240} onChange={(v) => set({ minutes: v })}/>
        <Presets th={th} items={[5, 10, 15, 20, 30, 45, 60]} value={g.minutes} onPick={(v) => set({ minutes: v })} fmt={fmtMin}/>
      </Sheet>
    );
    if (which === 'perWeek') return (
      <Sheet title="Most days means…" onClose={close}>
        <Stepper th={th} value={g.perWeek} min={2} max={6} onChange={(v) => set({ perWeek: v })} fmt={(v) => `${v} of 7`}/>
      </Sheet>
    );
    if (which === 'perDay') return (
      <Sheet title="Times a day" onClose={close}>
        <Stepper th={th} value={g.perDay} min={2} max={16} onChange={(v) => set({ perDay: v })} fmt={(v) => `${v}×`}/>
      </Sheet>
    );
    if (which === 'spacing') return (
      <Sheet title="About every…" onClose={close}>
        <DurationField th={th} value={g.spacing} min={15} max={480} step={15} onChange={(v) => set({ spacing: v })}/>
        <Presets th={th} items={[30, 60, 90, 120, 180]} value={g.spacing} onPick={(v) => set({ spacing: v })} fmt={fmtMin}/>
      </Sheet>
    );
    if (which === 'time') return (
      <Sheet title="At what time?" onClose={close}>
        <Presets th={th} items={['07:00', '08:00', '12:30', '18:00', '21:00', '22:00']} value={g.time} onPick={(v) => set({ time: v })}/>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginTop: 14, background: '#fff', borderRadius: 14, padding: 12 }}>
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 14, fontWeight: 800 }}>Important</div>
            <div style={{ fontSize: 12, color: INK_SOFT }}>Alert at the time + one follow-up. Skips your nudge budget.</div>
          </div>
          <Toggle th={th} on={!!g.critical} onChange={(v) => set({ critical: v })}/>
        </div>
      </Sheet>
    );
    if (which === 'session') return (
      <Sheet title="Each time is…" onClose={close}>
        {[['timer', 'A timed session'], ['intervals', 'Intervals — steps, rests, repeats'], ['tick', 'Just a tick — no timer']].map(([k, l]) => (
          <button key={k} type="button" onClick={() => { set({ session: k, items: g.items || clone(INTERVAL_TEMPLATES[0].items) }); close(); }} style={{ display: 'block', width: '100%', textAlign: 'left', border: 'none', background: g.session === k ? th.tint : '#fff', borderRadius: 14, padding: 12, marginBottom: 6, fontFamily: FONT, fontSize: 15, fontWeight: 800, cursor: 'pointer' }}>{l}</button>
        ))}
      </Sheet>
    );
    if (which === 'theme') return (
      <Sheet title="Theme" onClose={close}>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(2, 1fr)', gap: 8 }}>
          {THEMES.map(([k, l]) => (
            <button key={k} type="button" onClick={() => set({ cat: k })} style={{ display: 'flex', alignItems: 'center', gap: 8, border: g.cat === k ? `2px solid ${THEME[k].ink}` : '2px solid transparent', background: THEME[k].grad, color: THEME[k].ink, borderRadius: 14, padding: 10, fontFamily: FONT, fontWeight: 800, fontSize: 13.5, cursor: 'pointer' }}>
              <Glyph cat={k} size={18} color={THEME[k].ink}/>{l}
            </button>
          ))}
        </div>
        <div style={{ fontSize: 12, color: INK_SOFT, marginTop: 10 }}>Themes set colour, analytics and paired apps — and let moments include every goal of a kind.</div>
      </Sheet>
    );
    if (which === 'moments') return (
      <Sheet title="Add to a moment" onClose={close}>
        {['Before work', 'You just got home', 'Rainy evening at home', 'Dry evening', 'After the gym', 'Between meetings · WFH days', 'Wind down'].map((m) => {
          const on = g.moments.some((x) => x[0] === m);
          return (
            <button key={m} type="button" onClick={() => set({ moments: on ? g.moments.filter((x) => x[0] !== m) : [...g.moments, [m, null]] })} style={{ display: 'flex', width: '100%', alignItems: 'center', border: 'none', background: on ? th.tint : '#fff', borderRadius: 14, padding: '11px 12px', marginBottom: 6, fontFamily: FONT, fontSize: 14.5, fontWeight: 800, cursor: 'pointer' }}>
              <span style={{ flex: 1, textAlign: 'left' }}>{m}</span>{on && <span style={{ color: th.ink }}>✓</span>}
            </button>
          );
        })}
        <div onClick={() => { close(); openBuilder && openBuilder(); }} style={{ fontSize: 13, fontWeight: 800, color: th.ink, marginTop: 6, cursor: 'pointer' }}>+ New moment for {g.title} ✦</div>
      </Sheet>
    );
    if (which === 'limits') return (
      <Sheet title="Only when…" onClose={close}>
        {['Only at home', 'Only before 09:00', 'Only after 19:00', 'Weekdays only', 'Weekends only', 'Not during Work Focus'].map((l) => {
          const on = g.limits.includes(l);
          return (
            <button key={l} type="button" onClick={() => set({ limits: on ? g.limits.filter((x) => x !== l) : [...g.limits, l] })} style={{ display: 'flex', width: '100%', alignItems: 'center', border: 'none', background: on ? th.tint : '#fff', borderRadius: 14, padding: '11px 12px', marginBottom: 6, fontFamily: FONT, fontSize: 14.5, fontWeight: 800, cursor: 'pointer' }}>
              <span style={{ flex: 1, textAlign: 'left' }}>{l}</span>{on && <span style={{ color: th.ink }}>✓</span>}
            </button>
          );
        })}
      </Sheet>
    );
    return null;
  }

  // ─── creation: describe it → pre-filled editor ────────────────────────
  const EXAMPLES = [
    ['Drink water 8 times a day', 's7'], ['Take my medication at 9pm', 's9'], ['Walk when the weather is good', 's5'],
    ['Nurosym 3 to 5 times a week', 's3'], ['Read most nights before bed', 's10'], ['Stretch every day — 6 stretches', 's6'],
    ['Physio after the gym', 's8'], ['Run with walk intervals', 'run'], ['Meditate between meetings', 's11'],
  ];
  function parse(text) {
    const t = text.toLowerCase();
    if (/water|drink|\d+ times a day/.test(t)) return 's7';
    if (/medic|pill|at \d|pm\b|am\b/.test(t)) return 's9';
    if (/weather|sunny|when it/.test(t)) return 's5';
    if (/\d\s*(to|-|–)\s*\d/.test(t)) return 's3';
    if (/most (nights|days)|before bed/.test(t)) return 's10';
    if (/interval|run|hiit|pomodoro/.test(t)) return 'run';
    if (/stretch|routine/.test(t)) return 's6';
    if (/after (the )?gym|physio/.test(t)) return 's8';
    if (/meeting|wfh/.test(t)) return 's11';
    if (/clean|tidy/.test(t)) return 's4';
    return 'guitar';
  }

  function Create({ onPick }) {
    const [text, setText] = React.useState('');
    return (
      <div style={{ position: 'absolute', inset: 0, background: PAPER, fontFamily: FONT, color: INK, display: 'flex', flexDirection: 'column' }}>
        <StatusBar/>
        <div style={{ padding: '14px 20px 0' }}>
          <div style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.4, color: INK_SOFT }}>NEW GOAL</div>
          <div style={{ fontSize: 30, fontWeight: 800, letterSpacing: -0.8, marginTop: 4 }}>What do you want to do more of?</div>
          <div style={{ fontSize: 14, color: INK_SOFT, marginTop: 6 }}>Say it however you'd say it. Momentum sets the rhythm — you check it.</div>
          <div style={{ marginTop: 18, background: '#fff', borderRadius: 18, padding: '14px 14px', boxShadow: '0 1px 3px rgba(60,40,30,0.12)', display: 'flex', gap: 8, alignItems: 'center' }}>
            <input value={text} onChange={(e) => setText(e.target.value)} onKeyDown={(e) => { if (e.key === 'Enter' && text.trim()) onPick(parse(text), text); }}
              placeholder="e.g. Read most nights before bed" style={{ flex: 1, border: 'none', outline: 'none', fontFamily: FONT, fontSize: 17, fontWeight: 700, color: INK, background: 'transparent' }}/>
            <button type="button" disabled={!text.trim()} onClick={() => onPick(parse(text), text)} style={{ border: 'none', borderRadius: 12, padding: '9px 13px', background: text.trim() ? SUNSET : PAPER_2, color: '#fff', fontFamily: FONT, fontWeight: 800, fontSize: 13, cursor: 'pointer', whiteSpace: 'nowrap', flexShrink: 0 }}>Set up</button>
          </div>
          <div style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.4, color: INK_SOFT, margin: '22px 0 10px' }}>OR TRY ONE OF THESE</div>
          <div>
            {EXAMPLES.map(([e, k]) => {
              const th = THEME[SCENARIOS[k].cat];
              return (
                <button key={e} type="button" onClick={() => onPick(k, e)} style={{ display: 'inline-flex', alignItems: 'center', gap: 7, border: 'none', background: th.tint, color: th.ink, borderRadius: 999, padding: '8px 12px', margin: '0 6px 8px 0', fontFamily: FONT, fontWeight: 700, fontSize: 13, cursor: 'pointer' }}>
                  <Glyph cat={SCENARIOS[k].cat} size={14} color={th.ink}/>{e}
                </button>
              );
            })}
          </div>
        </div>
      </div>
    );
  }

  function App({ scenario = 'guitar', startInCreate = false, said: saidProp = null, override = null, scrollTo = null }) {
    const [stage, setStage] = React.useState(startInCreate ? 'create' : 'edit');
    const [key, setKey] = React.useState(scenario);
    const [said, setSaid] = React.useState(saidProp);
    if (stage === 'create') return <Create onPick={(k, text) => { setKey(k); setSaid(text); setStage('edit'); }}/>;
    return <Editor key={key + said} initial={{ ...SCENARIOS[key], ...(override || {}) }} prefilled={said} scrollTo={scrollTo} onBack={() => startInCreate && setStage('create')}/>;
  }

  return { App, SCENARIOS, behaviour };
})();

window.GoalEditorV3App = GoalEditorV3.App;
window.GOAL_EDITOR_V3 = GoalEditorV3;

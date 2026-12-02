// Glow — Focus & capacity (managing many goals)
//
// Three goal states:
//   FOCUS        — a handful (≈3–5). Catch-up, nudges, ranking priority, "behind".
//   TICKING OVER — active, offered when a moment fits. Expectation ≈ 1 session a week,
//                  neutral progress, no catch-up, no nudges.
//   RESTING      — paused, hidden from Today, history kept, one tap back.
// Capacity, not a cap: what your goals ask for vs the free time you actually had.
//
// Exposes window.FOCUS_CAPACITY = { TriageApp, GoalsTabApp, ReviewFocusApp, TodayCompare, CapacityMeter, DATA }.

const FocusCapacity = (() => {
  const { THEME, INK, INK_SOFT, INK_DIM, PAPER, PAPER_2, FONT, Glyph, StatusBar } = window.GLOW_KIT;
  const SUNSET = 'linear-gradient(135deg, #FF9D8E 0%, #ED7A9C 50%, #C580DD 100%)';
  const GOOD = '#2E8B57', BAD = '#C0392B', AMBER = '#B7791F';
  const STROKE = 'rgba(28,28,30,0.08)';
  const FREE_MIN = 370; // ~6h 10m free in moments last week (calendar + moments)

  // 20 goals — weekly target (min), done this week, sessions/week, days since last session
  const DATA = [
    { id: 'run', t: 'Morning run', cat: 'move', target: 90, done: 30, per: 3, last: 2, imp: true },
    { id: 'guitar', t: 'Guitar practice', cat: 'create', target: 60, done: 0, per: 3, last: 9 },
    { id: 'med', t: 'Take medication', cat: 'side', target: 0, done: 0, per: 7, last: 0, critical: true },
    { id: 'meditate', t: 'Meditate', cat: 'meditate', target: 70, done: 40, per: 7, last: 0, imp: true },
    { id: 'spanish', t: 'Spanish', cat: 'learn', target: 60, done: 0, per: 6, last: 23 },
    { id: 'read', t: 'Read before bed', cat: 'side', target: 105, done: 45, per: 5, last: 1 },
    { id: 'kitchen', t: 'Kitchen ten minutes', cat: 'chores', target: 50, done: 20, per: 5, last: 1 },
    { id: 'stretch', t: 'Stretching routine', cat: 'move', target: 21, done: 6, per: 7, last: 3 },
    { id: 'physio', t: 'Physio exercises', cat: 'move', target: 45, done: 0, per: 3, last: 6, imp: true },
    { id: 'piano', t: 'Piano', cat: 'create', target: 60, done: 0, per: 3, last: 31 },
    { id: 'journal', t: 'Journal', cat: 'meditate', target: 35, done: 5, per: 7, last: 4 },
    { id: 'clean', t: 'Weekend big clean', cat: 'chores', target: 60, done: 0, per: 1, last: 8 },
    { id: 'side', t: 'Side project', cat: 'side', target: 180, done: 30, per: 3, last: 5 },
    { id: 'dutch', t: 'Dutch flashcards', cat: 'learn', target: 35, done: 0, per: 7, last: 17 },
    { id: 'walk', t: 'Walk when it’s dry', cat: 'move', target: 0, done: 30, per: 0, last: 1, opportunistic: true },
    { id: 'draw', t: 'Sketching', cat: 'create', target: 40, done: 0, per: 2, last: 26 },
    { id: 'nurosym', t: 'Nurosym session', cat: 'side', target: 90, done: 30, per: 3, last: 2 },
    { id: 'pushups', t: 'Push-ups', cat: 'move', target: 30, done: 10, per: 5, last: 2 },
    { id: 'admin', t: 'Life admin', cat: 'focus', target: 60, done: 0, per: 2, last: 12 },
    { id: 'garden', t: 'Balcony plants', cat: 'chores', target: 20, done: 0, per: 2, last: 15 },
  ];

  const fmt = (m) => (m >= 60 ? `${Math.floor(m / 60)}h${m % 60 ? ` ${String(m % 60).padStart(2, '0')}m` : ''}` : `${m}m`);
  const sessionLen = (g) => (g.per ? Math.round(g.target / g.per) : 20);
  // Committed time a goal asks of the week. Only focus commits time; ticking over
  // uses spare moments (≈1 session a week when one fits), resting and critical ask nothing.
  const ask = (g, state) => (g.critical ? 0 : state === 'focus' ? g.target : 0);
  const behind = (g) => g.target > 0 && g.done < g.target * 0.6 * 0.4; // ~Thursday pace rule

  // Suggested split: important + least-recently-done-but-alive → focus; long-untouched → resting.
  function suggest(goals) {
    const s = {};
    goals.forEach((g) => { s[g.id] = 'ticking'; });
    goals.filter((g) => g.critical).forEach((g) => { s[g.id] = 'always'; });
    goals.filter((g) => !g.critical && g.last >= 21).forEach((g) => { s[g.id] = 'resting'; });
    const candidates = goals.filter((g) => !g.critical && !g.opportunistic && s[g.id] === 'ticking')
      .map((g) => ({ g, score: (g.imp ? 5 : 0) + (behind(g) ? 1.5 : 0) + Math.min(g.last, 14) / 14 }))
      .sort((a, b) => b.score - a.score);
    let load = 0;
    for (const { g } of candidates) {
      if (Object.values(s).filter((v) => v === 'focus').length >= 4) break;
      if (load + g.target > FREE_MIN * 0.8) continue;
      s[g.id] = 'focus';
      load += g.target;
    }
    return s;
  }
  const reasonFor = (g, st) => {
    if (g.critical) return 'Important — always on, never counted';
    if (st === 'resting') return g.last >= 21 ? `No session in ${g.last} days` : 'Paused by you';
    if (st === 'focus') return g.imp ? 'You marked it important' : behind(g) ? 'Furthest behind' : `No turn for ${g.last} days`;
    if (g.opportunistic) return 'Whenever it fits — no target';
    return 'About 1 session a week, no pressure';
  };

  const totalAsk = (goals, states) => goals.reduce((a, g) => a + ask(g, states[g.id]), 0);

  // ─── atoms ────────────────────────────────────────────────────────────
  function CapacityMeter({ load, free = FREE_MIN, compact, everything }) {
    const max = Math.max(load, free) * 1.1;
    const over = load > free;
    return (
      <div>
        <div style={{ display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', marginBottom: 8 }}>
          <div style={{ fontSize: compact ? 13 : 15, fontWeight: 800 }}>
            {everything ? 'Your goals ask for' : 'Your focus asks for'} <span style={{ color: over ? BAD : GOOD }}>{fmt(load)}</span> a week
          </div>
        </div>
        <div style={{ position: 'relative', height: 12, borderRadius: 6, background: PAPER_2, overflow: 'visible' }}>
          <div style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: `${Math.min(load / max, 1) * 100}%`, borderRadius: 6,
            background: over ? `linear-gradient(90deg, #8FD3A8 0%, #8FD3A8 ${(free / load) * 100}%, #F0A08F ${(free / load) * 100}%, #E0574A 100%)` : 'linear-gradient(90deg,#A8EFC9,#5FBF8A)',
            transition: 'width .35s ease' }}/>
          <div style={{ position: 'absolute', top: -5, bottom: -5, left: `${(free / max) * 100}%`, width: 2.5, background: INK, borderRadius: 2 }}/>
        </div>
        <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 11.5, color: INK_SOFT, marginTop: 7 }}>
          <span>{over ? `${fmt(load - free)} more than you had` : `${fmt(free - load)} spare for ticking over`}</span>
          <span>▏~{fmt(free)} free last week</span>
        </div>
      </div>
    );
  }

  const Tile = ({ cat, size = 34 }) => (
    <span style={{ width: size, height: size, borderRadius: size * 0.3, background: THEME[cat].tint, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
      <Glyph cat={cat} size={size * 0.55} color={THEME[cat].ink}/>
    </span>
  );

  const STATE_META = {
    focus: { label: 'Focus', color: INK, desc: 'Catch-up, nudges, first on Today' },
    ticking: { label: 'Ticking over', color: INK_SOFT, desc: 'Uses spare moments · no catch-up or nudges' },
    resting: { label: 'Resting', color: INK_DIM, desc: 'Hidden from Today · history kept' },
    always: { label: 'Always on', color: BAD, desc: 'Important goals sit outside focus' },
  };

  const Pill = ({ state, onClick }) => (
    <button type="button" onClick={onClick} style={{
      border: state === 'focus' ? 'none' : `1.5px solid ${state === 'resting' ? INK_DIM : 'rgba(28,28,30,0.18)'}`,
      background: state === 'focus' ? INK : 'transparent', color: state === 'focus' ? '#fff' : state === 'always' ? BAD : INK,
      borderRadius: 999, padding: '5px 10px', fontFamily: FONT, fontWeight: 800, fontSize: 11.5, cursor: onClick ? 'pointer' : 'default', whiteSpace: 'nowrap',
    }}>{STATE_META[state].label}{onClick ? ' ▾' : ''}</button>
  );

  function GoalRow({ g, state, onCycle, showProgress = true }) {
    const th = THEME[g.cat];
    const isBehind = state === 'focus' && behind(g);
    let progress;
    if (g.critical) progress = 'Daily at 21:00';
    else if (g.opportunistic) progress = `${g.done} min this week · when it fits`;
    else if (state === 'focus') progress = `${g.done} of ${g.target} min`;
    else if (state === 'ticking') progress = g.done ? `${g.done} min this week` : `Last: ${g.last === 0 ? 'today' : `${g.last}d ago`}`;
    else progress = `Paused · last ${g.last}d ago`;
    return (
      <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '11px 0', borderTop: `1px solid ${STROKE}`, opacity: state === 'resting' ? 0.55 : 1 }}>
        <Tile cat={g.cat}/>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <span style={{ fontSize: 14.5, fontWeight: 800, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{g.t}</span>
            {isBehind && <span style={{ fontSize: 8.5, fontWeight: 800, letterSpacing: 0.8, background: BAD, color: '#fff', borderRadius: 5, padding: '2px 5px' }}>CATCH UP</span>}
          </div>
          {showProgress && <div style={{ fontSize: 12, color: INK_SOFT, marginTop: 1 }}>{progress}</div>}
          {state === 'focus' && g.target > 0 && (
            <div style={{ height: 4, borderRadius: 2, background: PAPER_2, marginTop: 6 }}>
              <div style={{ height: 4, borderRadius: 2, width: `${Math.min(g.done / g.target, 1) * 100}%`, background: th.ink }}/>
            </div>
          )}
        </div>
        {onCycle ? <Pill state={state} onClick={onCycle}/> : null}
      </div>
    );
  }

  const Shell = ({ children, title, eyebrow, back }) => (
    <div style={{ position: 'absolute', inset: 0, background: PAPER, fontFamily: FONT, color: INK, display: 'flex', flexDirection: 'column' }}>
      <StatusBar/>
      {(title || eyebrow) && (
        <div style={{ padding: '6px 20px 4px' }}>
          {back && <div style={{ fontSize: 15, fontWeight: 700, color: INK_SOFT, marginBottom: 6 }}>‹ {back}</div>}
          {eyebrow && <div style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.4, color: INK_SOFT }}>{eyebrow}</div>}
          {title && <div style={{ fontSize: 30, fontWeight: 800, letterSpacing: -0.8, lineHeight: 1.1, marginTop: 4 }}>{title}</div>}
        </div>
      )}
      {children}
    </div>
  );
  const Card = ({ children, style }) => <div style={{ background: '#fff', borderRadius: 18, padding: 16, boxShadow: '0 1px 3px rgba(60,40,30,0.12)', ...style }}>{children}</div>;
  const Cta = ({ children, onClick, sunset }) => (
    <button type="button" onClick={onClick} style={{ width: '100%', height: 56, borderRadius: 18, border: 'none', background: sunset ? SUNSET : INK, color: '#fff', fontFamily: FONT, fontWeight: 800, fontSize: 15, letterSpacing: 0.4, cursor: 'pointer' }}>{children}</button>
  );
  const nextState = (s) => (s === 'focus' ? 'ticking' : s === 'ticking' ? 'resting' : s === 'resting' ? 'focus' : s);

  // ─── 1 · Triage (first time, or whenever load ≫ free) ─────────────────
  function TriageApp() {
    const [step, setStep] = React.useState(0);
    const [states, setStates] = React.useState(() => Object.fromEntries(DATA.map((g) => [g.id, g.critical ? 'always' : 'focus'])));
    const load = totalAsk(DATA, states);
    const cycle = (id) => setStates((s) => ({ ...s, [id]: nextState(s[id]) }));
    const count = (st) => DATA.filter((g) => states[g.id] === st).length;

    if (step === 0) {
      const allFocus = Object.fromEntries(DATA.map((g) => [g.id, g.critical ? 'always' : 'focus']));
      const behindN = DATA.filter((g) => behind(g)).length;
      return (
        <Shell eyebrow="YOUR GOALS" title={`20 goals. ${behindN} are behind.`}>
          <div style={{ flex: 1, overflowY: 'auto', padding: '10px 20px 20px' }}>
            <div style={{ fontSize: 15, color: INK_SOFT, lineHeight: 1.5, marginBottom: 16 }}>
              That's not a willpower problem. Together they ask for more time than your week had.
            </div>
            <Card><CapacityMeter everything load={totalAsk(DATA, allFocus)}/></Card>
            <div style={{ fontSize: 14, lineHeight: 1.5, margin: '18px 4px 10px' }}>
              Pick a few to <b>focus</b> on this week. The rest <b>tick over</b> — they still show up when a moment fits, just without catch-up or nudges. Anything stale can <b>rest</b>.
            </div>
            {['focus', 'ticking', 'resting'].map((st) => (
              <div key={st} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '10px 4px', borderTop: `1px solid ${STROKE}` }}>
                <Pill state={st}/>
                <span style={{ fontSize: 13, color: INK_SOFT }}>{STATE_META[st].desc}</span>
              </div>
            ))}
          </div>
          <div style={{ padding: '0 20px 26px' }}>
            <Cta sunset onClick={() => { setStates(suggest(DATA)); setStep(1); }}>Suggest a focus</Cta>
            <div style={{ textAlign: 'center', fontSize: 13, fontWeight: 700, color: INK_SOFT, marginTop: 12 }}>Not now</div>
          </div>
        </Shell>
      );
    }

    if (step === 1) {
      const groups = ['always', 'focus', 'ticking', 'resting'];
      return (
        <Shell eyebrow="SUGGESTED · TAP A LABEL TO MOVE IT" title="This week's focus">
          <div style={{ padding: '10px 20px 0' }}>
            <Card style={{ padding: 14 }}><CapacityMeter load={load} compact/></Card>
          </div>
          <div style={{ flex: 1, overflowY: 'auto', padding: '6px 20px 20px' }}>
            {groups.map((st) => {
              const list = DATA.filter((g) => states[g.id] === st);
              if (!list.length) return null;
              return (
                <div key={st} style={{ marginTop: 14 }}>
                  <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, margin: '0 2px 2px' }}>
                    <span style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3, color: STATE_META[st].color }}>{STATE_META[st].label.toUpperCase()} · {list.length}</span>
                    {st === 'focus' && list.length > 5 && <span style={{ fontSize: 11.5, color: AMBER, fontWeight: 700 }}>more than 5 rarely sticks</span>}
                  </div>
                  {list.map((g) => (
                    <div key={g.id}>
                      <GoalRow g={g} state={st} onCycle={g.critical ? null : () => cycle(g.id)} showProgress={false}/>
                      <div style={{ fontSize: 11.5, color: INK_SOFT, margin: '-6px 0 6px 46px' }}>{reasonFor(g, st)}</div>
                    </div>
                  ))}
                </div>
              );
            })}
          </div>
          <div style={{ padding: '10px 20px 26px', borderTop: `1px solid ${STROKE}`, background: PAPER }}>
            <Cta onClick={() => setStep(2)}>Use this focus · {count('focus')} goals</Cta>
          </div>
        </Shell>
      );
    }

    return (
      <Shell>
        <div style={{ flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'center', padding: '0 26px' }}>
          <div style={{ width: 64, height: 64, borderRadius: 32, background: SUNSET, color: '#fff', fontSize: 28, display: 'flex', alignItems: 'center', justifyContent: 'center', marginBottom: 20 }}>✓</div>
          <div style={{ fontSize: 30, fontWeight: 800, letterSpacing: -0.8, lineHeight: 1.1 }}>A week that fits.</div>
          <div style={{ fontSize: 15, color: INK_SOFT, lineHeight: 1.5, marginTop: 10 }}>
            <b style={{ color: INK }}>{count('focus')} focus</b> goals lead Today. <b style={{ color: INK }}>{count('ticking')}</b> tick over when a moment fits. <b style={{ color: INK }}>{count('resting')}</b> are resting — nothing lost.
          </div>
          <Card style={{ marginTop: 20 }}><CapacityMeter load={load} compact/></Card>
          <div style={{ fontSize: 13, color: INK_SOFT, marginTop: 16 }}>Focus rotates in the Sunday review, so everything gets its turn over a month.</div>
        </div>
        <div style={{ padding: '0 20px 26px' }}><Cta onClick={() => setStep(0)}>Go to Today</Cta></div>
      </Shell>
    );
  }

  // ─── 2 · Goals tab grouped by state ───────────────────────────────────
  function GoalsTabApp() {
    const [states, setStates] = React.useState(() => suggest(DATA));
    const [menu, setMenu] = React.useState(null);
    const [restOpen, setRestOpen] = React.useState(false);
    const load = totalAsk(DATA, states);
    const section = (st, collapsible) => {
      const list = DATA.filter((g) => states[g.id] === st);
      if (!list.length) return null;
      const open = !collapsible || restOpen;
      return (
        <Card style={{ marginTop: 12, paddingTop: 12, paddingBottom: open ? 6 : 12 }}>
          <div onClick={collapsible ? () => setRestOpen(!restOpen) : undefined} style={{ display: 'flex', alignItems: 'center', cursor: collapsible ? 'pointer' : 'default', marginBottom: open ? 4 : 0 }}>
            <div style={{ flex: 1 }}>
              <div style={{ fontSize: 15, fontWeight: 800 }}>{STATE_META[st].label} <span style={{ color: INK_SOFT, fontWeight: 600 }}>· {list.length}</span></div>
              <div style={{ fontSize: 12, color: INK_SOFT }}>{STATE_META[st].desc}</div>
            </div>
            {st === 'focus' && <span style={{ fontSize: 12, fontWeight: 800, color: INK_SOFT }}>{fmt(list.reduce((a, g) => a + g.target, 0))}/wk</span>}
            {collapsible && <span style={{ fontSize: 13, color: INK_SOFT, marginLeft: 8 }}>{open ? '▴' : '▾'}</span>}
          </div>
          {open && list.map((g) => <GoalRow key={g.id} g={g} state={st} onCycle={g.critical ? null : () => setMenu(g)}/>)}
        </Card>
      );
    };
    return (
      <Shell>
        <div style={{ flex: 1, overflowY: 'auto', padding: '6px 18px 100px' }}>
          <div style={{ display: 'flex', alignItems: 'center', margin: '4px 2px 10px' }}>
            <div style={{ fontSize: 32, fontWeight: 800, letterSpacing: -0.8, flex: 1 }}>Goals</div>
            <span style={{ width: 42, height: 42, borderRadius: 21, background: SUNSET, color: '#fff', fontSize: 22, fontWeight: 800, display: 'inline-flex', alignItems: 'center', justifyContent: 'center' }}>+</span>
          </div>
          <div style={{ display: 'flex', background: PAPER_2, borderRadius: 10, padding: 2, marginBottom: 12 }}>
            {['Goals', 'Moments'].map((l, i) => <div key={l} style={{ flex: 1, textAlign: 'center', padding: '7px 0', borderRadius: 8, fontSize: 13, fontWeight: 700, background: i === 0 ? '#fff' : 'transparent' }}>{l}</div>)}
          </div>
          <Card style={{ padding: 14 }}><CapacityMeter load={load} compact/></Card>
          {section('always')}
          {section('focus')}
          {section('ticking')}
          {section('resting', true)}
        </div>
        {menu && (
          <div style={{ position: 'absolute', inset: 0, zIndex: 40 }}>
            <div onClick={() => setMenu(null)} style={{ position: 'absolute', inset: 0, background: 'rgba(20,16,12,0.32)' }}/>
            <div style={{ position: 'absolute', left: 0, right: 0, bottom: 0, background: PAPER, borderRadius: '26px 26px 0 0', padding: '12px 18px 34px' }}>
              <div style={{ width: 38, height: 5, borderRadius: 3, background: INK_DIM, margin: '0 auto 12px' }}/>
              <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 12 }}><Tile cat={menu.cat}/><div style={{ fontSize: 17, fontWeight: 800 }}>{menu.t}</div></div>
              {['focus', 'ticking', 'resting'].map((st) => {
                const preview = totalAsk(DATA, { ...states, [menu.id]: st });
                return (
                  <button key={st} type="button" onClick={() => { setStates((s) => ({ ...s, [menu.id]: st })); setMenu(null); }} style={{ display: 'flex', width: '100%', alignItems: 'center', gap: 10, textAlign: 'left', border: 'none', borderRadius: 14, padding: 12, marginBottom: 6, background: states[menu.id] === st ? THEME[menu.cat].tint : '#fff', fontFamily: FONT, cursor: 'pointer' }}>
                    <div style={{ flex: 1 }}>
                      <div style={{ fontSize: 15, fontWeight: 800 }}>{STATE_META[st].label}</div>
                      <div style={{ fontSize: 12, color: INK_SOFT }}>{STATE_META[st].desc}</div>
                    </div>
                    <span style={{ fontSize: 12, fontWeight: 800, color: preview > FREE_MIN ? BAD : GOOD }}>{fmt(preview)}/wk</span>
                  </button>
                );
              })}
            </div>
          </div>
        )}
      </Shell>
    );
  }

  // ─── 3 · Sunday review — pick next week's focus ───────────────────────
  function ReviewFocusApp() {
    const base = suggest(DATA);
    const [focus, setFocus] = React.useState(() => new Set(DATA.filter((g) => base[g.id] === 'focus').map((g) => g.id)));
    const [rested, setRested] = React.useState(new Set());
    const [dismissed, setDismissed] = React.useState(new Set());
    const states = Object.fromEntries(DATA.map((g) => [g.id, g.critical ? 'always' : rested.has(g.id) || (base[g.id] === 'resting') ? 'resting' : focus.has(g.id) ? 'focus' : 'ticking']));
    const load = totalAsk(DATA, states);
    const candidates = DATA.filter((g) => !g.critical && !g.opportunistic && base[g.id] !== 'resting' && !rested.has(g.id))
      .sort((a, b) => (focus.has(b.id) - focus.has(a.id)) || (b.last - a.last));
    const restSuggestions = DATA.filter((g) => !g.critical && g.last >= 14 && g.last < 21 && !rested.has(g.id) && !dismissed.has(g.id) && !focus.has(g.id));
    const toggle = (id) => setFocus((s) => { const n = new Set(s); n.has(id) ? n.delete(id) : n.add(id); return n; });

    return (
      <Shell>
        <div style={{ flex: 1, overflowY: 'auto', padding: '4px 18px 110px' }}>
          <div style={{ background: SUNSET, color: '#fff', borderRadius: 22, padding: 18, marginTop: 6 }}>
            <div style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.4, opacity: 0.9 }}>SUNDAY REVIEW · STEP 2 OF 3</div>
            <div style={{ fontSize: 26, fontWeight: 800, letterSpacing: -0.6, marginTop: 4 }}>Next week's focus</div>
            <div style={{ fontSize: 13.5, opacity: 0.95, marginTop: 4 }}>Pick 3–5. Everything else ticks over.</div>
          </div>

          <Card style={{ marginTop: 12, padding: 14 }}><CapacityMeter load={load} compact/></Card>

          {restSuggestions.map((g) => (
            <Card key={g.id} style={{ marginTop: 12 }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 8 }}>
                <span style={{ width: 22, height: 22, borderRadius: 11, background: SUNSET, color: '#fff', fontSize: 11, display: 'inline-flex', alignItems: 'center', justifyContent: 'center' }}>✦</span>
                <span style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3, color: '#C0577F' }}>MOMENTUM NOTICED</span>
              </div>
              <div style={{ fontSize: 16, fontWeight: 800, lineHeight: 1.35 }}>
                <span style={{ color: BAD }}>{g.t} hasn't had a session in {g.last} days.</span> Rest it for now?
              </div>
              <div style={{ fontSize: 12.5, color: INK_SOFT, marginTop: 4 }}>It leaves Today and your numbers. One tap brings it back, history intact.</div>
              <div style={{ display: 'flex', gap: 8, marginTop: 12 }}>
                <button type="button" onClick={() => setRested((s) => new Set(s).add(g.id))} style={{ border: 'none', background: INK, color: '#fff', borderRadius: 999, padding: '10px 16px', fontFamily: FONT, fontWeight: 800, fontSize: 13.5, cursor: 'pointer' }}>Rest it</button>
                <button type="button" onClick={() => setDismissed((s) => new Set(s).add(g.id))} style={{ border: 'none', background: 'transparent', color: INK_SOFT, padding: '10px 8px', fontFamily: FONT, fontWeight: 800, fontSize: 13.5, cursor: 'pointer' }}>Keep it ticking</button>
              </div>
            </Card>
          ))}

          <Card style={{ marginTop: 12, paddingTop: 8, paddingBottom: 8 }}>
            {candidates.map((g) => {
              const on = focus.has(g.id);
              const why = g.imp ? 'Marked important' : behind(g) ? `${g.done} of ${g.target} min — behind` : g.last >= 7 ? `No turn for ${g.last} days` : `${g.done} of ${g.target} min`;
              return (
                <div key={g.id} onClick={() => toggle(g.id)} style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '10px 0', borderTop: `1px solid ${STROKE}`, cursor: 'pointer' }}>
                  <span style={{ width: 24, height: 24, borderRadius: 8, border: on ? 'none' : `2px solid ${INK_DIM}`, background: on ? INK : 'transparent', color: '#fff', fontSize: 13, fontWeight: 800, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>{on ? '✓' : ''}</span>
                  <Tile cat={g.cat} size={30}/>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontSize: 14, fontWeight: 800 }}>{g.t}</div>
                    <div style={{ fontSize: 11.5, color: INK_SOFT }}>{why}</div>
                  </div>
                  <span style={{ fontSize: 12, fontWeight: 800, color: INK_SOFT }}>{fmt(g.target)}</span>
                </div>
              );
            })}
          </Card>
        </div>
        <div style={{ position: 'absolute', left: 0, right: 0, bottom: 0, padding: '10px 18px 24px', background: PAPER, boxShadow: `0 -16px 16px -4px ${PAPER}` }}>
          {focus.size > 5 && <div style={{ fontSize: 12, fontWeight: 700, color: AMBER, textAlign: 'center', marginBottom: 8 }}>{focus.size} focus goals — more than 5 rarely sticks</div>}
          <Cta>Next: targets · {focus.size} in focus</Cta>
        </div>
      </Shell>
    );
  }

  // ─── 4 · Today before / after ─────────────────────────────────────────
  function TodayList({ mode }) {
    const states = mode === 'after' ? suggest(DATA) : Object.fromEntries(DATA.map((g) => [g.id, g.critical ? 'always' : 'focus']));
    const order = DATA.filter((g) => states[g.id] !== 'resting')
      .sort((a, b) => ((states[b.id] === 'focus') - (states[a.id] === 'focus')) || (behind(b) - behind(a)));
    let catchUps = 0;
    return (
      <Shell>
        <div style={{ padding: '6px 20px 0' }}>
          <div style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.4, color: INK_SOFT }}>{mode === 'after' ? 'WITH A FOCUS' : 'EVERYTHING AT ONCE'}</div>
          <div style={{ fontSize: 40, fontWeight: 800, letterSpacing: -1 }}>17:05</div>
          <div style={{ fontSize: 13, color: INK_SOFT }}>Home · 45 min free</div>
        </div>
        <div style={{ flex: 1, overflow: 'hidden', padding: '10px 18px 0' }}>
          {order.slice(0, 9).map((g, i) => {
            const st = states[g.id];
            const th = THEME[g.cat];
            const showCU = behind(g) && (mode === 'before' || (st === 'focus' && catchUps < 2));
            if (showCU) catchUps++;
            const hero = i < 3;
            return (
              <div key={g.id} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: hero ? 12 : '9px 12px', marginBottom: 7, borderRadius: hero ? 16 : 14,
                background: hero ? th.grad : '#fff', color: hero ? th.ink : INK, boxShadow: '0 1px 3px rgba(60,40,30,0.1)' }}>
                {!hero && <Tile cat={g.cat} size={28}/>}
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
                    <span style={{ fontSize: hero ? 15.5 : 13.5, fontWeight: 800, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{g.t}</span>
                    {showCU && <span style={{ fontSize: 8, fontWeight: 800, letterSpacing: 0.8, background: hero ? '#fff' : BAD, color: hero ? BAD : '#fff', borderRadius: 5, padding: '2px 5px' }}>CATCH UP</span>}
                  </div>
                  <div style={{ fontSize: 11.5, opacity: 0.75 }}>
                    {g.critical ? 'Due 21:00' : st === 'focus' ? `${g.done} of ${g.target} min` : g.opportunistic ? 'When it fits' : 'Ticking over · fits now'}
                  </div>
                </div>
                <span style={{ width: hero ? 34 : 28, height: hero ? 34 : 28, borderRadius: 17, background: hero ? th.ink : th.grad, color: hero ? '#fff' : th.ink, fontSize: 11, display: 'inline-flex', alignItems: 'center', justifyContent: 'center' }}>{g.critical ? '✓' : '▶'}</span>
              </div>
            );
          })}
          <div style={{ fontSize: 12.5, color: INK_SOFT, textAlign: 'center', marginTop: 4 }}>
            {mode === 'after' ? `+ ${order.length - 9} more ticking over · ${DATA.length - order.length} resting` : `+ ${order.length - 9} more · ${DATA.filter((g) => behind(g)).length} behind`}
          </div>
        </div>
      </Shell>
    );
  }

  return { TriageApp, GoalsTabApp, ReviewFocusApp, TodayList, CapacityMeter, DATA, suggest, ask, FREE_MIN };
})();

window.FOCUS_CAPACITY = FocusCapacity;

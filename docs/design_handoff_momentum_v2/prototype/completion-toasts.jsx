// Glow — Completion toasts (README §20)
//
// Quiet, glanceable confirmations for when a goal is done for the day — and one
// warmer moment when the whole day is done. Like the Dynamic Island, they ARE the
// planner bar: it grows upward, its chips cross-fade into the toast, the ring
// fills and ticks, then it settles back into the bar. Day done grows it further
// into a warm sunset card.
//
// File: completion-toasts.jsx (toasts.jsx is the older ToastStudy).
// Exposes window.TOASTS = { Toast, DayDone, DemoApp, Gallery, KINDS }.

const Toasts = (() => {
  const { THEME, INK, INK_SOFT, INK_DIM, PAPER, PAPER_2, FONT, Glyph } = window.GLOW_KIT;
  const SUNSET = 'linear-gradient(135deg, #FF9D8E 0%, #ED7A9C 50%, #C580DD 100%)';
  const GOOD = '#2E8B57';
  const glass = { background: 'rgba(255,255,255,0.78)', backdropFilter: 'blur(22px) saturate(1.6)', WebkitBackdropFilter: 'blur(22px) saturate(1.6)', border: '0.5px solid rgba(255,255,255,0.9)' };

  // ─── kinds ─────────────────────────────────────────────────────────────
  const KINDS = {
    done: {
      label: 'Goal done for today', cat: 'create', title: 'Guitar practice', line: 'Done for today',
      sub: '20 min · 40 of 60 this week', ring: true, mood: true, ms: 6000,
      when: 'Timer reaches the day’s target while you’re on Today / mini player (not in Now playing).',
    },
    target: {
      label: 'Target reached, timer still running', cat: 'move', title: 'Morning run', line: 'Today’s 30 min — reached',
      sub: 'Keep going or stop here', ring: true, actions: ['Keep going', 'Stop'], ms: 8000,
      when: 'The running session crosses its target. Live Activity shows the same state.',
    },
    weekly: {
      label: 'Weekly target hit', cat: 'create', title: 'Guitar practice', line: '60 of 60 this week ✓',
      sub: 'Anything more is a bonus', ring: true, sparkle: true, ms: 5000,
      when: 'A session completes the weekly target. Replaces the “done for today” toast.',
    },
    extra: {
      label: 'Stretch extra (3–5×)', cat: 'side', title: 'Nurosym session', line: 'An extra — 4 of 3–5',
      sub: 'Extras never count against you', ring: true, ms: 4500,
      when: 'A session above the floor of a range target (scenario 3).',
    },
    count: {
      label: 'Counter tick (8× a day)', cat: 'chores', title: 'Drink water', line: '3 of 8 today',
      sub: 'Next around 14:10', dots: [8, 3], actions: ['Undo'], ms: 4000,
      when: 'A ✓ on a countPerDay goal (scenario 7). Light haptic, no ring.',
    },
    critical: {
      label: 'Important goal done', cat: 'side', title: 'Take medication', line: 'Taken at 21:04',
      sub: 'Follow-up alert cancelled', check: true, actions: ['Undo'], ms: 5000,
      when: 'A critical fixed-time goal is ticked (scenario 9).',
    },
    logged: {
      label: 'Quick log', cat: 'chores', title: 'Kitchen ten minutes', line: 'Logged 10 min',
      sub: 'Done for today', check: true, actions: ['Undo'], ms: 5000,
      when: 'Add entry / swipe-to-log / widget tick — shown on next open if it happened outside the app.',
    },
    health: {
      label: 'Apple Health sync', cat: 'move', title: 'Morning run', line: 'Apple Health added 32 min',
      sub: 'Done for today · 62 of 90 this week', ring: true, health: true, ms: 5000,
      when: 'HealthKit sync completes a goal. Several at once merge into one summary toast.',
    },
    relock: {
      label: 'Paired apps lock again', cat: 'chores', title: 'Podcasts & Audible', line: 'Locked again',
      sub: 'Back with your next Chores session', lock: true, ms: 3500,
      when: 'A paired-app session ends (§6.13). Never shown as a notification.',
    },
    summary: {
      label: 'Several at once', cat: 'move', title: '3 goals updated', line: 'Run, Stretching and Walk',
      sub: 'From Apple Health and your widget', stack: ['move', 'move', 'meditate'], ms: 5000,
      when: 'More than one completion arrives together (sync, widget ticks while away).',
    },
  };

  // ─── keyframes ─────────────────────────────────────────────────────────
  const Styles = () => (
    <style>{`
      @keyframes ts-rise { 0% { transform: translateY(26px) scale(.92); opacity: 0 } 60% { transform: translateY(-3px) scale(1.01); opacity: 1 } 100% { transform: none; opacity: 1 } }
      @keyframes ts-fall { to { transform: translateY(30px) scale(.94); opacity: 0 } }
      @keyframes ts-ring { from { stroke-dashoffset: var(--len) } to { stroke-dashoffset: 0 } }
      @keyframes ts-tick { 0% { transform: scale(0) rotate(-20deg) } 70% { transform: scale(1.25) rotate(4deg) } 100% { transform: scale(1) } }
      @keyframes ts-bar { from { transform: scaleX(1) } to { transform: scaleX(0) } }
      @keyframes ts-spark { 0% { transform: translate(0,0) scale(.4); opacity: 1 } 100% { transform: translate(var(--dx), var(--dy)) scale(1); opacity: 0 } }
      @keyframes ts-dot { 0% { transform: scale(.4) } 70% { transform: scale(1.4) } 100% { transform: scale(1) } }
      @keyframes ts-confetti { 0% { transform: translate(0,0) rotate(0); opacity: 1 } 100% { transform: translate(var(--dx), var(--dy)) rotate(var(--r)); opacity: 0 } }
      @keyframes ts-glow { 0%,100% { opacity: .55 } 50% { opacity: 1 } }
    `}</style>
  );

  // ─── pieces ────────────────────────────────────────────────────────────
  function RingTick({ th, ring, check, lock, health, size = 40, delay = 0 }) {
    const r = size / 2 - 3, len = 2 * Math.PI * r;
    return (
      <div style={{ position: 'relative', width: size, height: size, flexShrink: 0 }}>
        <div style={{ position: 'absolute', inset: 0, borderRadius: size / 2, background: th.grad }}/>
        {ring && (
          <svg width={size} height={size} style={{ position: 'absolute', inset: 0 }}>
            <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke="rgba(255,255,255,0.45)" strokeWidth="3"/>
            <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke={th.ink} strokeWidth="3" strokeLinecap="round"
              strokeDasharray={len} transform={`rotate(-90 ${size / 2} ${size / 2})`}
              style={{ '--len': len, strokeDashoffset: 0, animation: `ts-ring .7s cubic-bezier(.4,0,.2,1) ${delay}s both` }}/>
          </svg>
        )}
        <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', color: th.ink, fontSize: size * 0.42, fontWeight: 900,
          animation: `ts-tick .45s cubic-bezier(.3,1.6,.5,1) ${ring ? delay + 0.65 : delay + 0.1}s both` }}>
          {lock ? '🔒' : health ? '♥' : '✓'}
        </div>
      </div>
    );
  }

  const Sparkles = () => (
    <div style={{ position: 'absolute', left: 30, top: 20, pointerEvents: 'none' }}>
      {Array.from({ length: 8 }).map((_, i) => (
        <span key={i} style={{ position: 'absolute', width: 5, height: 5, borderRadius: 3, background: ['#FFD36E', '#ED7A9C', '#C580DD', '#8FDFD0'][i % 4],
          '--dx': `${Math.cos(i * 0.8) * 34}px`, '--dy': `${Math.sin(i * 0.8) * 26 - 8}px`, animation: `ts-spark .8s ease-out ${0.75 + i * 0.02}s both` }}/>
      ))}
    </div>
  );

  // ─── the toast ─────────────────────────────────────────────────────────
  function Toast({ kind = 'done', onAction, onClose, onTap, leaving, staticMode, bare }) {
    const k = KINDS[kind];
    const th = THEME[k.cat];
    const [mood, setMood] = React.useState(null);
    const [undone, setUndone] = React.useState(false);
    return (
      <div role="status" aria-live="polite" onClick={onTap} style={bare ? { position: 'relative', padding: 12, cursor: onTap ? 'pointer' : 'default' } : {
        position: 'relative', borderRadius: 22, padding: '12px 12px 12px 12px', ...glass,
        boxShadow: '0 14px 34px rgba(60,40,30,0.22), 0 2px 6px rgba(60,40,30,0.08)', overflow: 'hidden', cursor: onTap ? 'pointer' : 'default',
        animation: staticMode ? 'none' : leaving ? 'ts-fall .28s ease-in both' : 'ts-rise .5s cubic-bezier(.2,.9,.3,1.2) both',
      }}>
        {/* soft theme wash on the left */}
        {!bare && <div style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: 120, background: `linear-gradient(90deg, ${th.tint}, rgba(255,255,255,0))`, opacity: 0.9 }}/>}
        {k.sparkle && !staticMode && <Sparkles/>}
        <div style={{ position: 'relative', display: 'flex', alignItems: 'center', gap: 12 }}>
          {k.stack ? (
            <div style={{ position: 'relative', width: 52, height: 40, flexShrink: 0 }}>
              {k.stack.map((c, i) => (
                <div key={i} style={{ position: 'absolute', left: i * 7, top: 0 }}><RingTick th={THEME[c]} check size={40} delay={i * 0.12}/></div>
              ))}
            </div>
          ) : <RingTick th={th} ring={k.ring} check={k.check} lock={k.lock} health={k.health}/>}
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontSize: 11, fontWeight: 800, letterSpacing: 0.2, color: INK_SOFT, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{k.title}</div>
            <div style={{ fontSize: 15.5, fontWeight: 800, color: INK, letterSpacing: -0.2, lineHeight: 1.2 }}>{undone ? 'Undone' : mood ? 'Thanks — noted' : k.line}</div>
            {!mood && !undone && <div style={{ fontSize: 12, color: INK_SOFT, marginTop: 1 }}>{k.sub}</div>}
            {k.dots && !undone && (
              <div style={{ display: 'flex', gap: 4, marginTop: 6 }}>
                {Array.from({ length: k.dots[0] }).map((_, i) => (
                  <span key={i} style={{ width: 8, height: 8, borderRadius: 4, background: i < k.dots[1] ? th.ink : 'rgba(28,28,30,0.14)',
                    animation: i === k.dots[1] - 1 && !staticMode ? 'ts-dot .45s cubic-bezier(.3,1.6,.5,1) .15s both' : 'none' }}/>
                ))}
              </div>
            )}
          </div>
          {k.mood && !mood && (
            <div style={{ display: 'flex', gap: 4 }} onClick={(e) => e.stopPropagation()}>
              {[['drained', '😮‍💨'], ['good', '🙂'], ['flow', '🔥']].map(([m, e]) => (
                <button key={m} type="button" aria-label={`Felt ${m}`} onClick={() => setMood(m)} style={{ width: 34, height: 34, borderRadius: 17, border: 'none', background: 'rgba(255,255,255,0.9)', fontSize: 16, cursor: 'pointer', boxShadow: '0 1px 2px rgba(0,0,0,0.08)' }}>{e}</button>
              ))}
            </div>
          )}
          {k.actions && !undone && (
            <div style={{ display: 'flex', gap: 6 }} onClick={(e) => e.stopPropagation()}>
              {k.actions.map((a, i) => (
                <button key={a} type="button" onClick={() => { if (a === 'Undo') setUndone(true); onAction && onAction(a); }} style={{
                  border: 'none', borderRadius: 999, padding: '8px 12px', cursor: 'pointer', fontFamily: FONT, fontWeight: 800, fontSize: 12.5,
                  background: i === k.actions.length - 1 && a !== 'Undo' ? th.ink : 'rgba(255,255,255,0.95)', color: i === k.actions.length - 1 && a !== 'Undo' ? '#fff' : INK,
                  boxShadow: '0 1px 2px rgba(0,0,0,0.08)', whiteSpace: 'nowrap',
                }}>{a}</button>
              ))}
            </div>
          )}
        </div>
        {/* auto-dismiss timer */}
        {!staticMode && !bare && (
          <div style={{ position: 'absolute', left: 18, right: 18, bottom: 4, height: 2, borderRadius: 1, background: 'rgba(28,28,30,0.06)', overflow: 'hidden' }}>
            <div style={{ height: '100%', background: th.ink, opacity: 0.35, transformOrigin: 'left', animation: `ts-bar ${k.ms}ms linear .6s both` }}/>
          </div>
        )}
      </div>
    );
  }

  // ─── the day is done ───────────────────────────────────────────────────
  function DayDone({ onClose, leaving, staticMode, late, bare }) {
    const done = [['move', 'Morning run', '30 min'], ['meditate', 'Meditate', '10 min'], ['move', 'Physio', '15 min']];
    return (
      <div role="status" aria-live="polite" style={{ position: 'relative', animation: staticMode || bare ? 'none' : leaving ? 'ts-fall .3s ease-in both' : 'ts-rise .6s cubic-bezier(.2,.9,.3,1.15) both' }}>
        {!staticMode && (
          <div style={{ position: 'absolute', left: '50%', top: 30, pointerEvents: 'none' }}>
            {Array.from({ length: 26 }).map((_, i) => (
              <span key={i} style={{ position: 'absolute', width: i % 3 ? 7 : 10, height: i % 3 ? 7 : 4, borderRadius: 2,
                background: ['#FF9D8E', '#ED7A9C', '#C580DD', '#FFD36E', '#8FDFD0', '#9D9CF5'][i % 6],
                '--dx': `${Math.cos(i * 0.5) * (90 + (i % 5) * 18)}px`, '--dy': `${-60 - (i % 7) * 22}px`, '--r': `${i * 47}deg`,
                animation: `ts-confetti 1.3s cubic-bezier(.2,.8,.3,1) ${0.35 + (i % 6) * 0.03}s both` }}/>
            ))}
          </div>
        )}
        <div style={bare ? { padding: 18, color: '#fff', position: 'relative', overflow: 'hidden' } : { borderRadius: 26, padding: 18, background: SUNSET, color: '#fff', boxShadow: '0 18px 40px rgba(197,128,221,0.35)', overflow: 'hidden', position: 'relative' }}>
          <div style={{ position: 'absolute', right: -30, top: -30, width: 140, height: 140, borderRadius: 70, background: 'rgba(255,255,255,0.18)', animation: staticMode ? 'none' : 'ts-glow 3s ease-in-out infinite' }}/>
          <div style={{ position: 'relative' }}>
            <div style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.4, opacity: 0.9 }}>THURSDAY · {late ? '21:40' : '18:20'}</div>
            <div style={{ fontSize: 26, fontWeight: 800, letterSpacing: -0.6, marginTop: 4 }}>That’s today done.</div>
            <div style={{ fontSize: 13.5, opacity: 0.95, marginTop: 4, lineHeight: 1.4 }}>
              {late
                ? <>All 3 focus goals · 55 min. Wind-down starts at 22:00 — reading fits if you fancy it.</>
                : <>All 3 focus goals · 55 min. Everything else is ticking over — no pressure.</>}
            </div>
            <div style={{ display: 'flex', gap: 6, marginTop: 12 }}>
              {done.map(([c, n, m], i) => (
                <div key={n} style={{ display: 'flex', alignItems: 'center', gap: 6, background: 'rgba(255,255,255,0.92)', color: THEME[c].ink, borderRadius: 999, padding: '5px 10px 5px 5px',
                  animation: staticMode ? 'none' : `ts-rise .45s cubic-bezier(.2,.9,.3,1.2) ${0.5 + i * 0.12}s both` }}>
                  <span style={{ width: 20, height: 20, borderRadius: 10, background: THEME[c].grad, display: 'inline-flex', alignItems: 'center', justifyContent: 'center', fontSize: 11, fontWeight: 900 }}>✓</span>
                  <span style={{ fontSize: 12, fontWeight: 800, whiteSpace: 'nowrap' }}>{n}</span>
                </div>
              ))}
            </div>
            <div style={{ display: 'flex', gap: 8, marginTop: 14 }}>
              <button type="button" onClick={onClose} style={{ flex: 1, border: 'none', borderRadius: 14, padding: '11px 0', background: '#fff', color: INK, fontFamily: FONT, fontWeight: 800, fontSize: 13.5, cursor: 'pointer' }}>{late ? 'Start reading' : 'Peek at tomorrow'}</button>
              <button type="button" onClick={onClose} style={{ border: 'none', borderRadius: 14, padding: '11px 16px', background: 'rgba(255,255,255,0.22)', color: '#fff', fontFamily: FONT, fontWeight: 800, fontSize: 13.5, cursor: 'pointer' }}>Nice</button>
            </div>
          </div>
        </div>
      </div>
    );
  }

  // ─── the island: planner bar ⇄ toast ───────────────────────────────────
  // Collapsed it is the planner bar (50pt, chips + filter). On a completion it
  // springs upward to fit the toast; chips fade/drop out, toast content fades in
  // from the top. Day done grows taller and cross-fades to the sunset gradient.
  function IslandBar({ state, onCollapse, onOpenPlanner }) {
    const kind = state && state.kind;
    const isDay = kind && kind.startsWith('day');
    const expanded = !!kind;
    const contentRef = React.useRef(null);
    const [h, setH] = React.useState(50);
    React.useLayoutEffect(() => {
      if (!expanded) { setH(50); return; }
      const el = contentRef.current;
      if (el) setH(Math.max(64, el.scrollHeight));
    }, [kind, state && state.n]);
    const th = kind && !isDay ? THEME[KINDS[kind].cat] : null;
    const chip = { flex: '0 0 auto', border: 'none', borderRadius: 14, padding: '7px 11px', whiteSpace: 'nowrap', background: 'rgba(255,255,255,0.7)', color: INK, fontFamily: FONT, fontSize: 11, fontWeight: 800, letterSpacing: 0.4, textTransform: 'uppercase', display: 'flex', alignItems: 'center', gap: 5, cursor: 'pointer' };
    return (
      <div style={{
        position: 'absolute', left: expanded ? 10 : 14, right: expanded ? 10 : 14, bottom: 92, zIndex: 41, height: h,
        borderRadius: expanded ? (isDay ? 30 : 26) : 25, overflow: 'hidden', ...glass,
        boxShadow: expanded ? '0 18px 40px rgba(60,40,30,0.24), 0 2px 6px rgba(60,40,30,0.08)' : '0 4px 14px rgba(60,40,30,0.10)',
        transition: 'height .55s cubic-bezier(.3,1.35,.5,1), left .45s cubic-bezier(.3,1.35,.5,1), right .45s cubic-bezier(.3,1.35,.5,1), border-radius .4s, box-shadow .4s',
      }}>
        {/* theme wash / sunset fill */}
        <div style={{ position: 'absolute', inset: 0, background: th ? `linear-gradient(90deg, ${th.tint} 0%, rgba(255,255,255,0) 55%)` : 'transparent', opacity: th ? 1 : 0, transition: 'opacity .4s' }}/>
        <div style={{ position: 'absolute', inset: 0, background: SUNSET, opacity: isDay ? 1 : 0, transition: 'opacity .45s ease .05s' }}/>

        {/* collapsed: the planner bar */}
        <div style={{ position: 'absolute', left: 0, right: 0, bottom: 0, height: 50, display: 'flex', alignItems: 'center', padding: '0 6px 0 10px',
          opacity: expanded ? 0 : 1, transform: expanded ? 'translateY(10px) scale(.96)' : 'none', transition: 'opacity .2s, transform .35s', pointerEvents: expanded ? 'none' : 'auto' }}>
          <div style={{ flex: 1, display: 'flex', gap: 6, minWidth: 0, overflow: 'hidden' }}>
            <button type="button" onClick={onOpenPlanner} style={chip}>◷ Any</button>
            <button type="button" onClick={onOpenPlanner} style={chip}>⛅ 14° · dry</button>
            <button type="button" onClick={onOpenPlanner} style={chip}>▦ All themes</button>
          </div>
          <button type="button" onClick={onOpenPlanner} aria-label="Open planner" style={{ flex: '0 0 auto', width: 38, height: 38, borderRadius: 19, border: 'none', marginLeft: 4, background: INK, color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
            <svg width="15" height="15" viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round"><path d="M2 4 L14 4 M4 8 L12 8 M6 12 L10 12"/></svg>
          </button>
        </div>

        {/* expanded: the toast, measured to size the island */}
        {expanded && (
          <div ref={contentRef} key={state.n} style={{ position: 'absolute', left: 0, right: 0, top: 0, animation: 'ts-in .35s ease .12s both' }}>
            {isDay
              ? <DayDone bare late={kind === 'dayLate'} onClose={onCollapse}/>
              : <Toast bare kind={kind} onAction={(a) => a !== 'Undo' && onCollapse()}/>}
          </div>
        )}
        {/* timer line */}
        {expanded && !isDay && (
          <div style={{ position: 'absolute', left: 22, right: 22, bottom: 5, height: 2, borderRadius: 1, background: 'rgba(28,28,30,0.06)', overflow: 'hidden' }}>
            <div key={state.n} style={{ height: '100%', background: th.ink, opacity: 0.35, transformOrigin: 'left', animation: `ts-bar ${KINDS[kind].ms}ms linear .6s both` }}/>
          </div>
        )}
        {isDay && (
          <div style={{ position: 'absolute', left: '50%', top: 40, pointerEvents: 'none' }}>
            {Array.from({ length: 22 }).map((_, i) => (
              <span key={state.n + '-' + i} style={{ position: 'absolute', width: i % 3 ? 6 : 9, height: i % 3 ? 6 : 4, borderRadius: 2, background: ['#fff', '#FFD36E', '#FFE8F0', '#8FDFD0'][i % 4],
                '--dx': `${Math.cos(i * 0.55) * (70 + (i % 5) * 16)}px`, '--dy': `${-30 - (i % 7) * 12}px`, '--r': `${i * 47}deg`,
                animation: `ts-confetti 1.2s cubic-bezier(.2,.8,.3,1) ${0.45 + (i % 6) * 0.03}s both` }}/>
            ))}
          </div>
        )}
      </div>
    );
  }

  function IslandDemo({ start = 'done', controls = true, loop = false }) {
    const Today = window.TODAY_V3 && window.TODAY_V3.App;
    const [state, setState] = React.useState(null);
    const timer = React.useRef(null);
    const n = React.useRef(0);
    const show = (k) => { n.current += 1; setState({ kind: k, n: n.current }); };
    const collapse = () => setState(null);
    React.useEffect(() => { const t = setTimeout(() => show(start), 700); return () => clearTimeout(t); }, []);
    React.useEffect(() => {
      clearTimeout(timer.current);
      if (!state) { if (loop) timer.current = setTimeout(() => show(start), 1600); return; }
      const ms = state.kind.startsWith('day') ? 9000 : KINDS[state.kind].ms + 700;
      timer.current = setTimeout(collapse, ms);
      return () => clearTimeout(timer.current);
    }, [state]);
    return (
      <div style={{ position: 'absolute', inset: 0 }}>
        <Styles/>
        <style>{'@keyframes ts-in { from { opacity: 0; transform: translateY(-6px) } to { opacity: 1; transform: none } }'}</style>
        {Today ? <Today hidePlannerBar/> : <div style={{ position: 'absolute', inset: 0, background: PAPER }}/>}
        <div style={{ position: 'absolute', inset: 0, zIndex: 40, pointerEvents: state && state.kind.startsWith('day') ? 'auto' : 'none',
          background: 'linear-gradient(180deg, rgba(255,214,200,0) 30%, rgba(255,190,200,0.35))', opacity: state && state.kind.startsWith('day') ? 1 : 0, transition: 'opacity .5s' }} onClick={collapse}/>
        <IslandBar state={state} onCollapse={collapse} onOpenPlanner={() => {}}/>
        {controls && (
          <div style={{ position: 'absolute', left: 10, right: 10, top: 56, zIndex: 50, display: 'flex', flexWrap: 'wrap', gap: 5 }}>
            {SEQ.map((k) => (
              <button key={k} type="button" onClick={() => show(k)} style={{ border: 'none', borderRadius: 999, padding: '5px 9px', fontFamily: FONT, fontWeight: 800, fontSize: 10.5, cursor: 'pointer',
                background: state && state.kind === k ? INK : 'rgba(255,255,255,0.85)', color: state && state.kind === k ? '#fff' : INK, boxShadow: '0 1px 3px rgba(0,0,0,0.12)' }}>
                {LABEL[k] || KINDS[k].label}
              </button>
            ))}
          </div>
        )}
      </div>
    );
  }

  // ─── demo: Today with toasts ───────────────────────────────────────────
  const SEQ = ['done', 'count', 'target', 'weekly', 'extra', 'critical', 'logged', 'health', 'relock', 'summary', 'day', 'dayLate'];
  const LABEL = { day: 'Day done', dayLate: 'Day done (late, wind-down)' };

  function DemoApp({ start = 'done', controls = true }) {
    const Today = window.TODAY_V3 && window.TODAY_V3.App;
    const [current, setCurrent] = React.useState(start);
    const [leaving, setLeaving] = React.useState(false);
    const [n, setN] = React.useState(0);
    const timer = React.useRef(null);
    const show = (k) => { setLeaving(false); setCurrent(k); setN((x) => x + 1); };
    const close = () => { setLeaving(true); setTimeout(() => setCurrent(null), 280); };
    React.useEffect(() => {
      clearTimeout(timer.current);
      if (!current || current.startsWith('day')) return;
      timer.current = setTimeout(close, KINDS[current].ms + 600);
      return () => clearTimeout(timer.current);
    }, [current, n]);
    return (
      <div style={{ position: 'absolute', inset: 0 }}>
        <Styles/>
        {Today ? <Today/> : <div style={{ position: 'absolute', inset: 0, background: PAPER }}/>}
        {current && current.startsWith('day') && (
          <div onClick={close} style={{ position: 'absolute', inset: 0, zIndex: 40, background: 'rgba(255,214,200,0.25)', animation: 'ts-rise .3s ease both' }}/>
        )}
        <div style={{ position: 'absolute', left: 12, right: 12, bottom: 152, zIndex: 41 }}>
          {current && (current.startsWith('day')
            ? <DayDone key={n} late={current === 'dayLate'} leaving={leaving} onClose={close}/>
            : <Toast key={n} kind={current} leaving={leaving} onAction={(a) => a !== 'Undo' && close()}/>)}
        </div>
        {controls && (
          <div style={{ position: 'absolute', left: 10, right: 10, top: 56, zIndex: 50, display: 'flex', flexWrap: 'wrap', gap: 5 }}>
            {SEQ.map((k) => (
              <button key={k} type="button" onClick={() => show(k)} style={{ border: 'none', borderRadius: 999, padding: '5px 9px', fontFamily: FONT, fontWeight: 800, fontSize: 10.5, cursor: 'pointer',
                background: current === k ? INK : 'rgba(255,255,255,0.85)', color: current === k ? '#fff' : INK, boxShadow: '0 1px 3px rgba(0,0,0,0.12)' }}>
                {LABEL[k] || KINDS[k].label}
              </button>
            ))}
          </div>
        )}
      </div>
    );
  }

  // ─── gallery: every variant, static ────────────────────────────────────
  function Gallery() {
    return (
      <div style={{ width: 760, padding: 30, background: PAPER, borderRadius: 28, fontFamily: FONT, color: INK, boxSizing: 'border-box' }}>
        <div style={{ fontSize: 11, fontWeight: 800, letterSpacing: 1.4, color: INK_SOFT }}>ALL VARIANTS</div>
        <div style={{ fontSize: 26, fontWeight: 800, letterSpacing: -0.6, margin: '4px 0 18px' }}>One shape, eleven jobs.</div>
        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 18 }}>
          {Object.entries(KINDS).map(([key, k]) => (
            <div key={key}>
              <div style={{ fontSize: 12, fontWeight: 800, marginBottom: 4 }}>{k.label}</div>
              <div style={{ fontSize: 11.5, color: INK_SOFT, marginBottom: 8, lineHeight: 1.35, minHeight: 30 }}>{k.when}</div>
              <div style={{ background: 'linear-gradient(180deg,#E7EEF8,#F4F4F7)', borderRadius: 20, padding: 12 }}><Toast kind={key} staticMode/></div>
            </div>
          ))}
          <div style={{ gridColumn: '1 / span 2' }}>
            <div style={{ fontSize: 12, fontWeight: 800, marginBottom: 4 }}>That’s today done</div>
            <div style={{ fontSize: 11.5, color: INK_SOFT, marginBottom: 8 }}>Every focus goal that had something today is satisfied (plus important goals). Once a day. Ticking-over goals don’t count.</div>
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 18 }}>
              <DayDone staticMode/><DayDone staticMode late/>
            </div>
          </div>
        </div>
      </div>
    );
  }

  return { Toast, DayDone, DemoApp, IslandDemo, IslandBar, Gallery, KINDS, Styles };
})();

window.TOASTS = Toasts;

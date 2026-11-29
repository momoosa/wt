// Glow — Interactive widgets (iOS 17 App-Intent style)
// Real, clickable widgets: start a focus session from the tile, check off
// today's plan, tick a checklist, and run the Live Activity with working
// Pause / Resume / End and a live ticking timer. All state is live React,
// so every artboard on the canvas is fully interactive. window.GlowInteractive.

const GlowInteractive = (() => {
  const { THEME, ACCENT, INK, INK_SOFT, PAPER, PAPER_2, FONT, Glyph, Flame } = window.GLOW_KIT;
  const { GOALS, fmt, fmtSec } = window.GOALS_DATA;
  const W = window.GlowWidgets;
  const G = (id) => GOALS.find((g) => g.id === id);

  // Counts up once per second while running.
  const useStopwatch = () => {
    const [sec, setSec] = React.useState(0);
    const [running, setRunning] = React.useState(false);
    React.useEffect(() => {
      if (!running) return;
      const id = setInterval(() => setSec((s) => s + 1), 1000);
      return () => clearInterval(id);
    }, [running]);
    return { sec, running, setSec, setRunning,
      reset: () => { setRunning(false); setSec(0); } };
  };

  const HINT = { fontSize: 9.5, fontWeight: 800, letterSpacing: 0.8, textTransform: 'uppercase' };

  // ─── MEDIUM · Tap to start a focus session ─────────────────────────────
  const StartFocus = ({ id = 'g1' }) => {
    const g = G(id); const th = THEME[g.cat];
    const targetSec = g.target * 60;
    const sw = useStopwatch();
    const [done, setDone] = React.useState(false);
    const pct = Math.min(1, sw.sec / targetSec);
    const idle = sw.sec === 0 && !sw.running && !done;

    const start = () => { setDone(false); sw.setRunning(true); };
    const end = () => { sw.setRunning(false); setDone(true); setTimeout(() => { sw.reset(); setDone(false); }, 2600); };

    return (
      <W.Tile w={338} h={158} bg={th.grad} pad={17}>
        <div style={{ height: '100%', display: 'flex', alignItems: 'center', gap: 16, color: th.ink }}>
          <W.Ring pct={done ? 1 : pct} size={78} stroke={8} color={th.ink} track="rgba(255,255,255,0.4)">
            {done
              ? <svg width="30" height="30" viewBox="0 0 24 24" fill="none" stroke={th.ink} strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round"><path d="M4 12.5 L10 18 L20 6"/></svg>
              : idle
                ? <Glyph cat={g.cat} size={30} color={th.ink}/>
                : <span style={{ fontSize: 19, fontWeight: 800, fontVariantNumeric: 'tabular-nums', letterSpacing: -0.5 }}>{fmtSec(sw.sec)}</span>}
          </W.Ring>

          <div style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', height: '100%', justifyContent: 'center' }}>
            <div style={{ ...HINT, opacity: 0.72 }}>{done ? 'Logged' : idle ? 'Focus session' : sw.running ? 'Focusing' : 'Paused'}</div>
            <div style={{ fontSize: 19, fontWeight: 800, letterSpacing: -0.4, lineHeight: 1.08, marginTop: 2, textWrap: 'balance' }}>{g.title}</div>
            <div style={{ fontSize: 12, fontWeight: 700, opacity: 0.78, marginTop: 3 }}>
              {done ? `Nice — ${fmtSec(sw.sec) === '00:00' ? 'session' : fmtSec(sw.sec)} added` : `Target ${fmt(g.target)}`}
            </div>

            {/* controls */}
            <div style={{ display: 'flex', gap: 8, marginTop: 12 }}>
              {idle || done ? (
                <button onClick={start} disabled={done} style={{
                  flex: 1, height: 40, borderRadius: 12, border: 'none', cursor: done ? 'default' : 'pointer', fontFamily: FONT,
                  background: '#fff', color: th.ink, fontSize: 13, fontWeight: 800, letterSpacing: 0.3,
                  display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7, opacity: done ? 0.6 : 1,
                }}>
                  <svg width="12" height="14" viewBox="0 0 13 15" fill="currentColor"><path d="M2 1 L12 7.5 L2 14 Z"/></svg>
                  {done ? 'Session logged' : 'Start session'}
                </button>
              ) : (
                <React.Fragment>
                  <button onClick={() => sw.setRunning((r) => !r)} style={{
                    flex: 1, height: 40, borderRadius: 12, border: 'none', cursor: 'pointer', fontFamily: FONT,
                    background: 'rgba(255,255,255,0.55)', color: th.ink, fontSize: 13, fontWeight: 800,
                    display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7,
                  }}>
                    {sw.running
                      ? <React.Fragment><svg width="11" height="12" viewBox="0 0 12 13" fill="currentColor"><rect x="1.5" y="1" width="3" height="11" rx="1"/><rect x="7.5" y="1" width="3" height="11" rx="1"/></svg>Pause</React.Fragment>
                      : <React.Fragment><svg width="11" height="13" viewBox="0 0 13 15" fill="currentColor"><path d="M2 1 L12 7.5 L2 14 Z"/></svg>Resume</React.Fragment>}
                  </button>
                  <button onClick={end} style={{
                    width: 78, height: 40, borderRadius: 12, border: 'none', cursor: 'pointer', fontFamily: FONT,
                    background: '#fff', color: th.ink, fontSize: 13, fontWeight: 800,
                    display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 6,
                  }}>
                    <svg width="11" height="11" viewBox="0 0 14 14" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M2.5 7.5 L6 11 L11.5 3.5"/></svg>End
                  </button>
                </React.Fragment>
              )}
            </div>
          </div>
        </div>
      </W.Tile>
    );
  };

  // ─── SMALL · compact start ─────────────────────────────────────────────
  const StartSmall = ({ id = 'g3' }) => {
    const g = G(id); const th = THEME[g.cat];
    const targetSec = g.target * 60;
    const sw = useStopwatch();
    const pct = Math.min(1, sw.sec / targetSec);
    const idle = sw.sec === 0 && !sw.running;
    return (
      <W.Tile w={158} h={158} bg={th.grad} pad={15}>
        <div style={{ height: '100%', display: 'flex', flexDirection: 'column', color: th.ink }}>
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
            <div style={{ ...HINT, opacity: 0.72 }}>{idle ? 'Up next' : sw.running ? 'Focusing' : 'Paused'}</div>
            {!idle && <span style={{ fontSize: 11, fontWeight: 800, fontVariantNumeric: 'tabular-nums' }}>{fmtSec(sw.sec)}</span>}
          </div>
          <div style={{ flex: 1, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            {idle
              ? <div style={{ width: 44, height: 44, borderRadius: 22, background: 'rgba(255,255,255,0.45)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Glyph cat={g.cat} size={24} color={th.ink}/></div>
              : <W.Ring pct={pct} size={58} stroke={6} color={th.ink} track="rgba(255,255,255,0.4)"><Glyph cat={g.cat} size={20} color={th.ink}/></W.Ring>}
          </div>
          <div style={{ fontSize: 13, fontWeight: 800, letterSpacing: -0.3, lineHeight: 1.05, marginBottom: 8, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{g.title}</div>
          <button onClick={() => (idle ? sw.setRunning(true) : sw.setRunning((r) => !r))} style={{
            height: 36, borderRadius: 11, border: 'none', cursor: 'pointer', fontFamily: FONT,
            background: idle ? '#fff' : 'rgba(255,255,255,0.55)', color: th.ink, fontSize: 12.5, fontWeight: 800,
            display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 6,
          }}>
            {idle
              ? <React.Fragment><svg width="11" height="13" viewBox="0 0 13 15" fill="currentColor"><path d="M2 1 L12 7.5 L2 14 Z"/></svg>Start {fmt(g.target)}</React.Fragment>
              : sw.running
                ? <React.Fragment><svg width="10" height="11" viewBox="0 0 12 13" fill="currentColor"><rect x="1.5" y="1" width="3" height="11" rx="1"/><rect x="7.5" y="1" width="3" height="11" rx="1"/></svg>Pause</React.Fragment>
                : <React.Fragment><svg width="10" height="12" viewBox="0 0 13 15" fill="currentColor"><path d="M2 1 L12 7.5 L2 14 Z"/></svg>Resume</React.Fragment>}
          </button>
        </div>
      </W.Tile>
    );
  };

  // ─── MEDIUM · Check off today's plan ───────────────────────────────────
  const CheckRow = ({ id, when, mins, done, onToggle, last }) => {
    const g = G(id); const th = THEME[g.cat];
    return (
      <div style={{ display: 'flex', alignItems: 'center', gap: 11, padding: '7px 0', borderBottom: last ? 'none' : `0.5px solid ${PAPER_2}` }}>
        <span style={{ fontSize: 11, fontWeight: 800, color: INK_SOFT, width: 40, flexShrink: 0, fontVariantNumeric: 'tabular-nums' }}>{when}</span>
        <span style={{ width: 28, height: 28, borderRadius: 8, background: th.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, opacity: done ? 0.4 : 1 }}>
          <Glyph cat={g.cat} size={16} color={th.ink}/>
        </span>
        <span style={{ flex: 1, minWidth: 0, fontSize: 13.5, fontWeight: 700, color: done ? INK_SOFT : INK, letterSpacing: -0.2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', textDecoration: done ? 'line-through' : 'none' }}>{g.title}</span>
        <span style={{ fontSize: 11, fontWeight: 800, color: INK_SOFT, flexShrink: 0, fontVariantNumeric: 'tabular-nums', marginRight: 2 }}>{fmt(mins)}</span>
        <button onClick={onToggle} aria-label="Toggle done" style={{
          width: 26, height: 26, borderRadius: 13, flexShrink: 0, cursor: 'pointer', padding: 0,
          border: done ? 'none' : `2px solid ${PAPER_2}`, background: done ? '#7AD9A8' : '#fff',
          display: 'flex', alignItems: 'center', justifyContent: 'center', transition: 'all .15s',
        }}>
          {done && <svg width="13" height="13" viewBox="0 0 12 12" fill="none" stroke="#fff" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M2 6.5 L5 9.5 L10 3"/></svg>}
        </button>
      </div>
    );
  };

  const CheckablePlan = () => {
    const PLAN = [
      { id: 'g5', when: '2 PM', mins: 10 },
      { id: 'g3', when: '3 PM', mins: 25 },
      { id: 'g1', when: '4 PM', mins: 90 },
    ];
    const [done, setDone] = React.useState({ g5: true });
    const count = Object.values(done).filter(Boolean).length;
    const pct = count / PLAN.length;
    return (
      <W.Tile w={338} h={158} bg="#fff" pad={17}>
        <div style={{ height: '100%', display: 'flex', flexDirection: 'column' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 4 }}>
            <div>
              <div style={{ fontSize: 16, fontWeight: 800, color: INK, letterSpacing: -0.4 }}>Today's plan</div>
              <div style={{ fontSize: 11, fontWeight: 700, color: INK_SOFT, marginTop: 1 }}>Tap a circle to log it done</div>
            </div>
            <W.Ring pct={pct} size={40} stroke={6} color="url(#ixGrad)" track={PAPER_2}>
              <svg width="0" height="0"><defs><linearGradient id="ixGrad" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stopColor="#FF9D8E"/><stop offset="1" stopColor="#C580DD"/></linearGradient></defs></svg>
              <span style={{ fontSize: 11, fontWeight: 800, color: INK, fontVariantNumeric: 'tabular-nums' }}>{count}/{PLAN.length}</span>
            </W.Ring>
          </div>
          <div style={{ flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'center' }}>
            {PLAN.map((p, i) => (
              <CheckRow key={p.id} {...p} done={!!done[p.id]} last={i === PLAN.length - 1}
                onToggle={() => setDone((d) => ({ ...d, [p.id]: !d[p.id] }))}/>
            ))}
          </div>
        </div>
      </W.Tile>
    );
  };

  // ─── MEDIUM-TALL · House Cleaning checklist ────────────────────────────
  const ChecklistWidget = () => {
    const g = G('h1'); const th = THEME[g.cat];
    const [tasks, setTasks] = React.useState(g.tasks.map((t) => ({ ...t })));
    const doneN = tasks.filter((t) => t.done).length;
    const pct = doneN / tasks.length;
    const toggle = (id) => setTasks((ts) => ts.map((t) => t.id === id ? { ...t, done: !t.done } : t));
    return (
      <W.Tile w={338} h={250} bg="#fff" pad={18}>
        <div style={{ height: '100%', display: 'flex', flexDirection: 'column' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 11 }}>
            <span style={{ width: 34, height: 34, borderRadius: 10, background: th.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
              <Glyph cat={g.cat} size={19} color={th.ink}/>
            </span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 16, fontWeight: 800, color: INK, letterSpacing: -0.3 }}>{g.title}</div>
              <div style={{ fontSize: 11, fontWeight: 700, color: INK_SOFT }}>House Cleaning · {doneN} of {tasks.length} done</div>
            </div>
            <span style={{ fontSize: 20, fontWeight: 800, color: INK, fontVariantNumeric: 'tabular-nums' }}>{Math.round(pct * 100)}%</span>
          </div>
          {/* progress bar */}
          <div style={{ height: 6, borderRadius: 3, background: PAPER_2, marginTop: 12, overflow: 'hidden' }}>
            <div style={{ height: '100%', width: `${pct * 100}%`, background: th.grad, borderRadius: 3, transition: 'width .25s cubic-bezier(.2,.7,.3,1)' }}/>
          </div>
          {/* tasks */}
          <div style={{ flex: 1, marginTop: 8, display: 'flex', flexDirection: 'column', justifyContent: 'center', overflow: 'hidden' }}>
            {tasks.slice(0, 5).map((t) => (
              <button key={t.id} onClick={() => toggle(t.id)} style={{
                display: 'flex', alignItems: 'center', gap: 11, padding: '5px 0', border: 'none', background: 'transparent',
                cursor: 'pointer', fontFamily: FONT, textAlign: 'left', width: '100%',
              }}>
                <span style={{ width: 22, height: 22, borderRadius: 11, flexShrink: 0, border: t.done ? 'none' : `2px solid ${PAPER_2}`, background: t.done ? th.ink : '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                  {t.done && <svg width="11" height="11" viewBox="0 0 12 12" fill="none" stroke="#fff" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M2 6.5 L5 9.5 L10 3"/></svg>}
                </span>
                <span style={{ flex: 1, fontSize: 13.5, fontWeight: 700, color: t.done ? INK_SOFT : INK, textDecoration: t.done ? 'line-through' : 'none', letterSpacing: -0.2 }}>{t.label}</span>
              </button>
            ))}
          </div>
        </div>
      </W.Tile>
    );
  };

  // ─── Shared live-session hook for the Live Activity surfaces ───────────
  const useLiveSession = (id = 'g1', startSec = 2088) => {
    const g = G(id); const th = THEME[g.cat];
    const targetSec = g.target * 60;
    const [sec, setSec] = React.useState(startSec);
    const [running, setRunning] = React.useState(true);
    const [ended, setEnded] = React.useState(false);
    React.useEffect(() => {
      if (!running || ended) return;
      const t = setInterval(() => setSec((s) => Math.min(targetSec, s + 1)), 1000);
      return () => clearInterval(t);
    }, [running, ended]);
    const pct = Math.min(1, sec / targetSec);
    const remaining = Math.max(0, targetSec - sec);
    return { g, th, sec, pct, remaining, targetSec, running, ended,
      toggle: () => setRunning((r) => !r),
      end: () => { setRunning(false); setEnded(true); },
      restart: () => { setSec(startSec); setRunning(true); setEnded(false); } };
  };

  // ─── Interactive Live Activity · Lock-screen card ──────────────────────
  const LiveCardInteractive = ({ s }) => {
    const { g, th, sec, pct, remaining, running, ended } = s;
    return (
      <div style={{ width: '100%', borderRadius: 24, overflow: 'hidden', position: 'relative', fontFamily: FONT, background: 'rgba(255,255,255,0.16)', backdropFilter: 'blur(30px) saturate(160%)', WebkitBackdropFilter: 'blur(30px) saturate(160%)', border: '0.5px solid rgba(255,255,255,0.22)', boxShadow: '0 12px 40px rgba(0,0,0,0.3)' }}>
        <div style={{ position: 'absolute', top: 0, left: 0, right: 0, height: 80, background: th.grad, opacity: 0.22, pointerEvents: 'none' }}/>
        <div style={{ position: 'relative', padding: '15px 16px 16px' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 9, marginBottom: 13 }}>
            <span style={{ width: 22, height: 22, borderRadius: 7, background: ACCENT, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="2.8" strokeLinecap="round" strokeLinejoin="round"><path d="M3 18 L9 12 L13 15 L21 6"/><path d="M15 6 L21 6 L21 12"/></svg>
            </span>
            <span style={{ fontSize: 11, fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: '#fff' }}>Momentum · {ended ? 'Session logged' : running ? 'Focusing' : 'Paused'}</span>
            <span style={{ marginLeft: 'auto', display: 'inline-flex', alignItems: 'center', gap: 5, fontSize: 11, fontWeight: 700, color: 'rgba(255,255,255,0.7)' }}>
              <span style={{ width: 6, height: 6, borderRadius: 3, background: running && !ended ? '#7AD9A8' : 'rgba(255,255,255,0.5)' }}/>{ended ? 'Done' : 'Live'}
            </span>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 15 }}>
            <W.Ring pct={ended ? 1 : pct} size={66} stroke={7} color="#fff" track="rgba(255,255,255,0.25)">
              {ended
                ? <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round"><path d="M4 12.5 L10 18 L20 6"/></svg>
                : <Glyph cat={g.cat} size={26} color="#fff"/>}
            </W.Ring>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 19, fontWeight: 800, color: '#fff', letterSpacing: -0.4, lineHeight: 1.08, textWrap: 'balance' }}>{g.title}</div>
              <div style={{ fontSize: 12.5, fontWeight: 700, color: 'rgba(255,255,255,0.75)', marginTop: 4 }}>
                {ended ? `Logged ${fmtSec(sec)}` : `${fmt(Math.ceil(remaining / 60))} left · target ${fmt(s.targetSec / 60)}`}
              </div>
            </div>
            <div style={{ textAlign: 'right', flexShrink: 0 }}>
              <div style={{ fontSize: 30, fontWeight: 800, color: '#fff', fontVariantNumeric: 'tabular-nums', letterSpacing: -1.2, lineHeight: 1 }}>{fmtSec(sec)}</div>
              <div style={{ ...HINT, color: 'rgba(255,255,255,0.55)', marginTop: 3 }}>elapsed</div>
            </div>
          </div>
          {/* working controls */}
          <div style={{ display: 'flex', gap: 9, marginTop: 14 }}>
            {ended ? (
              <button onClick={s.restart} style={ctaStyle('rgba(255,255,255,0.18)', '#fff')}>
                <svg width="13" height="13" viewBox="0 0 16 16" fill="none" stroke="#fff" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 8 a5 5 0 1 0 1.5-3.5 M3 2.5 V5 H5.5"/></svg>Run demo again
              </button>
            ) : (
              <React.Fragment>
                <button onClick={s.toggle} style={ctaStyle('rgba(255,255,255,0.18)', '#fff')}>
                  {running
                    ? <React.Fragment><svg width="12" height="13" viewBox="0 0 12 13" fill="#fff"><rect x="1.5" y="1" width="3" height="11" rx="1"/><rect x="7.5" y="1" width="3" height="11" rx="1"/></svg>Pause</React.Fragment>
                    : <React.Fragment><svg width="12" height="14" viewBox="0 0 13 15" fill="#fff"><path d="M2 1 L12 7.5 L2 14 Z"/></svg>Resume</React.Fragment>}
                </button>
                <button onClick={s.end} style={ctaStyle('#fff', th.ink)}>
                  <svg width="13" height="13" viewBox="0 0 14 14" fill="none" stroke={th.ink} strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M2.5 7.5 L6 11 L11.5 3.5"/></svg>End session
                </button>
              </React.Fragment>
            )}
          </div>
        </div>
      </div>
    );
  };
  const ctaStyle = (bg, color) => ({ flex: 1, height: 44, borderRadius: 13, border: 'none', cursor: 'pointer', fontFamily: FONT, background: bg, color, fontSize: 13, fontWeight: 800, letterSpacing: 0.3, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7 });

  // ─── Interactive expanded Dynamic Island ───────────────────────────────
  const DIExpandedInteractive = ({ s }) => {
    const { g, sec, pct, remaining, running, ended } = s;
    return (
      <div style={{ width: '100%', maxWidth: 372, borderRadius: 38, background: '#000', padding: '18px 20px', boxSizing: 'border-box', fontFamily: FONT, color: '#fff' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
          <W.Ring pct={ended ? 1 : pct} size={62} stroke={6} color="#FF9D8E" track="rgba(255,255,255,0.18)">
            {ended ? <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#FF9D8E" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round"><path d="M4 12.5 L10 18 L20 6"/></svg> : <Glyph cat={g.cat} size={24} color="#fff"/>}
          </W.Ring>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ ...HINT, color: 'rgba(255,255,255,0.55)' }}>{ended ? 'Logged · Momentum' : running ? 'Focusing · Momentum' : 'Paused · Momentum'}</div>
            <div style={{ fontSize: 18, fontWeight: 800, letterSpacing: -0.4, lineHeight: 1.1, marginTop: 2 }}>{g.title}</div>
            <div style={{ fontSize: 12.5, fontWeight: 700, color: 'rgba(255,255,255,0.6)', marginTop: 3 }}>{ended ? `${fmtSec(sec)} added` : `${fmt(Math.ceil(remaining / 60))} left`}</div>
          </div>
          <div style={{ textAlign: 'right' }}>
            <div style={{ fontSize: 26, fontWeight: 800, color: '#FF9D8E', fontVariantNumeric: 'tabular-nums', letterSpacing: -1 }}>{fmtSec(sec)}</div>
            <div style={{ ...HINT, color: 'rgba(255,255,255,0.45)', marginTop: 1 }}>elapsed</div>
          </div>
        </div>
        <div style={{ display: 'flex', gap: 10, marginTop: 16 }}>
          {ended ? (
            <button onClick={s.restart} style={ctaStyle('rgba(255,255,255,0.14)', '#fff')}>
              <svg width="13" height="13" viewBox="0 0 16 16" fill="none" stroke="#fff" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M3 8 a5 5 0 1 0 1.5-3.5 M3 2.5 V5 H5.5"/></svg>Run demo again
            </button>
          ) : (
            <React.Fragment>
              <button onClick={s.toggle} style={ctaStyle('rgba(255,255,255,0.14)', '#fff')}>
                {running
                  ? <React.Fragment><svg width="12" height="13" viewBox="0 0 12 13" fill="#fff"><rect x="1.5" y="1" width="3" height="11" rx="1"/><rect x="7.5" y="1" width="3" height="11" rx="1"/></svg>Pause</React.Fragment>
                  : <React.Fragment><svg width="12" height="14" viewBox="0 0 13 15" fill="#fff"><path d="M2 1 L12 7.5 L2 14 Z"/></svg>Resume</React.Fragment>}
              </button>
              <button onClick={s.end} style={ctaStyle(ACCENT, '#fff')}>
                <svg width="13" height="13" viewBox="0 0 14 14" fill="none" stroke="#fff" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M2.5 7.5 L6 11 L11.5 3.5"/></svg>End session
              </button>
            </React.Fragment>
          )}
        </div>
      </div>
    );
  };

  return { useStopwatch, useLiveSession, StartFocus, StartSmall, CheckablePlan, ChecklistWidget, LiveCardInteractive, DIExpandedInteractive };
})();

window.GlowInteractive = GlowInteractive;

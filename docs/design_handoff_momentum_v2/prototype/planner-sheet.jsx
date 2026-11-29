// Glow — Planner sheet
// A bottom-sheet that lets you shape today's suggestions by three levers:
//   • Weather   — auto-read "now", overridable; sunny pushes outdoor goals up.
//   • Time you have — connect the calendar to AUTO-DERIVE your next free block
//                     (largest open gap before your next event), or set it by hand.
//   • Themes    — which categories you feel like working on.
// The sheet re-ranks a live preview as you tweak, so the plan is visible
// before you commit. Reads the same CONTEXT / SUGGESTIONS model the home
// recommender uses.

const PlannerSheet = (() => {
  const { THEME, ACCENT, INK, INK_SOFT, INK_DIM, PAPER, PAPER_2, FONT, CATS, Glyph } = window.GLOW_KIT;
  const { GOALS, CONTEXT, SUGGESTIONS, REASONS, fmt } = window.GOALS_DATA;

  const ALL_CATS = [...new Set(GOALS.map((g) => g.cat))];
  const NOW = 14.23;          // 2:14 pm — the prototype's afternoon "now"
  const DAY_END = 22;

  const fmtHour = (h) => {
    const hh = Math.floor(h);
    const half = (h - hh) >= 0.5;
    const ampm = hh < 12 ? 'am' : 'pm';
    let disp = hh % 12; if (disp === 0) disp = 12;
    return `${disp}${half ? ':30' : ''} ${ampm}`;
  };
  const fmtDur = (mins) => {
    if (mins >= 999) return 'Any';
    if (mins < 60) return `${mins} min`;
    const h = Math.floor(mins / 60), r = mins % 60;
    return r ? `${h}h ${r}m` : `${h} hr`;
  };

  // Largest free block from "now" to end of day; notes the event it ends before.
  const deriveFree = (events, now, dayEnd) => {
    const evs = [...events].filter((e) => e.eh > now).sort((a, b) => a.sh - b.sh);
    let cursor = now; const gaps = [];
    for (const e of evs) {
      if (e.sh > cursor) gaps.push({ start: cursor, end: e.sh, before: e.title });
      cursor = Math.max(cursor, e.eh);
    }
    if (cursor < dayEnd) gaps.push({ start: cursor, end: dayEnd, before: null });
    const pick = gaps.find((g) => g.end - g.start >= 0.75) || gaps.sort((a, b) => (b.end - b.start) - (a.end - a.start))[0];
    if (!pick) return null;
    return { mins: Math.round((pick.end - pick.start) * 60), startH: pick.start, endH: pick.end, before: pick.before };
  };

  // Reason key for a goal under the current plan.
  const reasonFor = (g, state) => {
    if (g.outdoor && state.weather === 'sunny') return 'sunny';
    if (g.outdoor && state.weather === 'rainy') return 'rainy';
    const r = SUGGESTIONS.afternoon.reasons[g.id];
    if (r && r[0]) return r[0];
    if (state.availTime < 999 && g.target <= state.availTime * 0.45) return 'quick';
    return 'pattern';
  };

  // Re-rank the suggestion list under the plan.
  const rank = (state) => {
    let list = SUGGESTIONS.afternoon.ranked
      .map((id) => GOALS.find((g) => g.id === id)).filter(Boolean)
      .filter((g) => state.cats.has(g.cat))
      .filter((g) => state.availTime >= 999 || g.target <= state.availTime);
    const w = state.weather;
    list = [...list].sort((a, b) => {
      const ao = a.outdoor ? 1 : 0, bo = b.outdoor ? 1 : 0;
      return w === 'sunny' ? bo - ao : w === 'rainy' ? ao - bo : 0;
    });
    return list;
  };

  const WEATHER = [
    { v: 'sunny',  label: 'Sunny',  icon: <svg width="16" height="16" viewBox="0 0 16 16"><circle cx="8" cy="8" r="3.2" fill="currentColor"/><g stroke="currentColor" strokeWidth="1.5" strokeLinecap="round"><path d="M8 1 V2.6 M8 13.4 V15 M1 8 H2.6 M13.4 8 H15 M3.2 3.2 L4.3 4.3 M11.7 11.7 L12.8 12.8 M3.2 12.8 L4.3 11.7 M11.7 4.3 L12.8 3.2"/></g></svg> },
    { v: 'cloudy', label: 'Cloudy', icon: <svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round"><path d="M4 12 a3 3 0 0 1 0-6 a3.5 3.5 0 0 1 6.5-1 a3 3 0 0 1 1.5 7 Z"/></svg> },
    { v: 'rainy',  label: 'Rainy',  icon: <svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round" strokeLinecap="round"><path d="M4 10 a3 3 0 0 1 0-6 a3.5 3.5 0 0 1 6.5-1 a3 3 0 0 1 1.5 7"/><path d="M5 12 V14 M8 12 V15 M11 12 V14"/></svg> },
  ];
  const TIME_OPTS = [15, 30, 45, 60, 90, 999];

  const SectionLabel = ({ children, right }) => (
    <div style={{ display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', marginBottom: 12 }}>
      <span style={{ fontSize: 11, fontWeight: 800, color: INK, letterSpacing: 1.2, textTransform: 'uppercase' }}>{children}</span>
      {right}
    </div>
  );

  // A faint, blurred home peeking behind the sheet for context.
  const Backdrop = () => (
    <div style={{ position: 'absolute', inset: 0, background: PAPER, padding: '60px 22px 0', filter: 'blur(1.5px)' }}>
      <div style={{ fontSize: 30, fontWeight: 800, color: INK, letterSpacing: -1.2, opacity: 0.5 }}>Afternoon push</div>
      <div style={{ fontSize: 13, color: INK_SOFT, fontWeight: 600, marginTop: 6, opacity: 0.5 }}>You've got 90 free minutes. Big moves first.</div>
      {['focus', 'move', 'create'].map((c, i) => (
        <div key={i} style={{ height: 92, borderRadius: 22, marginTop: 16, background: THEME[c].grad, opacity: 0.32 }}/>
      ))}
    </div>
  );

  const Screen = ({ time = '2:14', onBack = () => {} }) => {
    const ctx = CONTEXT.afternoon;
    const wNow = ctx.weather.reduce((p, c) => (c.h <= Math.round(NOW) ? c : p), ctx.weather[0]);
    const free = React.useMemo(() => deriveFree(ctx.events, NOW, DAY_END), []);

    const [open, setOpen] = React.useState(true);
    const [connected, setConnected] = React.useState(false);
    const [state, setState] = React.useState({ weather: 'sunny', availTime: 999, cats: new Set(ALL_CATS) });

    const connectCal = () => { setConnected(true); if (free) setState((s) => ({ ...s, availTime: 999 })); };

    const ranked = rank(state);
    const allCats = state.cats.size === ALL_CATS.length;

    const setCat = (k) => setState((s) => {
      const next = new Set(s.cats);
      if (next.has(k)) next.delete(k); else next.add(k);
      return { ...s, cats: next };
    });

    return (
      <div style={{ width: '100%', height: '100%', position: 'relative', background: PAPER, color: INK, overflow: 'hidden', fontFamily: FONT, WebkitFontSmoothing: 'antialiased' }}>
        <Backdrop/>
        <div onClick={onBack} style={{ position: 'absolute', inset: 0, background: 'rgba(29,24,20,0.42)' }}/>

        {/* sheet */}
        <div style={{
          position: 'absolute', left: 0, right: 0, bottom: 0, top: 78,
          background: PAPER, borderTopLeftRadius: 30, borderTopRightRadius: 30,
          display: 'flex', flexDirection: 'column', boxShadow: '0 -10px 40px rgba(29,24,20,0.25)',
        }}>
          {/* grabber + header */}
          <div style={{ padding: '12px 22px 0', flexShrink: 0 }}>
            <div style={{ width: 40, height: 4, background: 'rgba(29,24,20,0.18)', borderRadius: 2, margin: '0 auto 18px' }}/>
            <div style={{ display: 'flex', alignItems: 'flex-start', justifyContent: 'space-between' }}>
              <div>
                <div style={{ fontSize: 27, fontWeight: 800, letterSpacing: -1, lineHeight: 1 }}>
                  Plan your <span style={{ background: ACCENT, WebkitBackgroundClip: 'text', WebkitTextFillColor: 'transparent', backgroundClip: 'text' }}>session.</span>
                </div>
                <div style={{ fontSize: 12.5, color: INK_SOFT, fontWeight: 600, marginTop: 6 }}>Tune what we suggest for right now.</div>
              </div>
              <button onClick={onBack} aria-label="Close" style={{
                width: 34, height: 34, borderRadius: 17, border: 'none', cursor: 'pointer', flexShrink: 0,
                background: PAPER_2, color: INK, display: 'flex', alignItems: 'center', justifyContent: 'center',
              }}>
                <svg width="13" height="13" viewBox="0 0 14 14" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round"><path d="M2 2 L12 12 M12 2 L2 12"/></svg>
              </button>
            </div>
          </div>

          {/* scroll body */}
          <div onWheel={(e) => e.stopPropagation()} style={{ flex: 1, overflowY: 'auto', touchAction: 'pan-y', padding: '22px 22px 0' }}>
            {/* weather */}
            <SectionLabel right={<span style={{ fontSize: 11, fontWeight: 700, color: INK_SOFT }}>Now · {wNow.temp}°, {wNow.cond}</span>}>Weather</SectionLabel>
            <div style={{ display: 'flex', gap: 8, marginBottom: 26 }}>
              {WEATHER.map((o) => {
                const on = state.weather === o.v;
                return (
                  <button key={o.v} onClick={() => setState((s) => ({ ...s, weather: o.v }))} style={{
                    flex: 1, border: 'none', cursor: 'pointer', fontFamily: FONT, borderRadius: 15, padding: '13px 0',
                    display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 7,
                    background: on ? INK : '#fff', color: on ? '#fff' : INK,
                    boxShadow: on ? 'none' : '0 1px 2px rgba(60,40,30,0.05)',
                  }}>
                    {o.icon}
                    <span style={{ fontSize: 11, fontWeight: 800, letterSpacing: 0.3 }}>{o.label}</span>
                  </button>
                );
              })}
            </div>

            {/* time you have */}
            <SectionLabel right={connected
              ? <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4, fontSize: 10, fontWeight: 800, color: THEME.learn.ink, letterSpacing: 0.4, textTransform: 'uppercase' }}>
                  <span style={{ width: 6, height: 6, borderRadius: 3, background: THEME.learn.ink }}/> From calendar
                </span>
              : null}>Time you have</SectionLabel>

            {!connected ? (
              <button onClick={connectCal} style={{
                width: '100%', border: 'none', cursor: 'pointer', fontFamily: FONT, textAlign: 'left',
                background: '#fff', borderRadius: 16, padding: 16, display: 'flex', alignItems: 'center', gap: 13, marginBottom: 12,
                boxShadow: '0 1px 2px rgba(60,40,30,0.05), 0 4px 14px rgba(60,40,30,0.05)',
              }}>
                <div style={{ width: 40, height: 40, borderRadius: 13, background: THEME.learn.tint, flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                  <svg width="20" height="20" viewBox="0 0 18 18" fill="none" stroke={THEME.learn.ink} strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round"><rect x="2" y="3.5" width="14" height="12" rx="2.4"/><path d="M2 7 H16 M6 1.6 V4.4 M12 1.6 V4.4"/></svg>
                </div>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: 14, fontWeight: 800, letterSpacing: -0.2 }}>Connect your calendar</div>
                  <div style={{ fontSize: 11.5, color: INK_SOFT, fontWeight: 600, marginTop: 1 }}>Auto-fill your next free block</div>
                </div>
                <span style={{ flexShrink: 0, padding: '8px 14px', borderRadius: 999, background: INK, color: '#fff', fontSize: 11, fontWeight: 800, letterSpacing: 0.5, textTransform: 'uppercase' }}>Connect</span>
              </button>
            ) : free && (
              <div style={{ background: '#fff', borderRadius: 16, padding: 16, marginBottom: 12, display: 'flex', alignItems: 'center', gap: 13, boxShadow: '0 1px 2px rgba(60,40,30,0.05), 0 4px 14px rgba(60,40,30,0.05)' }}>
                <div style={{ width: 40, height: 40, borderRadius: 13, background: THEME.move.tint, flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', color: THEME.move.ink, fontWeight: 800 }}>
                  <svg width="20" height="20" viewBox="0 0 18 18" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round"><circle cx="9" cy="9" r="7"/><path d="M9 5 V9 L12 11"/></svg>
                </div>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: 15, fontWeight: 800, letterSpacing: -0.2 }}>~{fmtDur(free.mins)} free</div>
                  <div style={{ fontSize: 11.5, color: INK_SOFT, fontWeight: 600, marginTop: 1 }}>
                    {fmtHour(free.startH)}–{fmtHour(free.endH)}{free.before ? ` · before ${free.before}` : ''}
                  </div>
                </div>
              </div>
            )}

            {/* manual override chips */}
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 26 }}>
              {TIME_OPTS.map((m) => {
                const on = state.availTime === m;
                return (
                  <button key={m} onClick={() => setState((s) => ({ ...s, availTime: m }))} style={{
                    border: 'none', cursor: 'pointer', fontFamily: FONT, padding: '9px 15px', borderRadius: 12,
                    fontSize: 13, fontWeight: 800, letterSpacing: 0.2, fontVariantNumeric: 'tabular-nums',
                    background: on ? INK : '#fff', color: on ? '#fff' : INK,
                    boxShadow: on ? 'none' : '0 1px 2px rgba(60,40,30,0.05)',
                  }}>{m >= 999 ? 'Any' : `${m}m`}</button>
                );
              })}
            </div>

            {/* themes */}
            <SectionLabel right={
              <button onClick={() => setState((s) => ({ ...s, cats: allCats ? new Set() : new Set(ALL_CATS) }))} style={{
                border: 'none', background: 'transparent', cursor: 'pointer', color: INK_SOFT, fontFamily: FONT,
                fontSize: 10, fontWeight: 800, letterSpacing: 0.6, textTransform: 'uppercase', padding: 0,
              }}>{allCats ? 'Clear' : 'All'}</button>
            }>Themes</SectionLabel>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 26 }}>
              {ALL_CATS.map((k) => {
                const on = state.cats.has(k);
                const th = THEME[k];
                return (
                  <button key={k} onClick={() => setCat(k)} style={{
                    border: 'none', cursor: 'pointer', fontFamily: FONT, borderRadius: 12,
                    padding: '8px 13px 8px 8px', display: 'flex', alignItems: 'center', gap: 8,
                    fontSize: 13, fontWeight: 800, letterSpacing: 0.1,
                    background: on ? '#fff' : 'transparent', color: on ? INK : INK_SOFT,
                    boxShadow: on ? `0 0 0 1.5px ${th.ink} inset, 0 1px 2px rgba(60,40,30,0.05)` : '0 0 0 1.5px rgba(28,28,30,0.1) inset',
                  }}>
                    <span style={{ width: 26, height: 26, borderRadius: 9, background: on ? th.grad : PAPER_2, display: 'flex', alignItems: 'center', justifyContent: 'center', filter: on ? 'none' : 'grayscale(1)', opacity: on ? 1 : 0.6 }}>
                      <Glyph cat={k} size={14} color={on ? th.ink : INK_SOFT}/>
                    </span>
                    {CATS[k].name}
                  </button>
                );
              })}
            </div>

            {/* live preview */}
            <SectionLabel right={<span style={{ fontSize: 11, fontWeight: 800, color: INK_SOFT }}>{ranked.length} match{ranked.length === 1 ? '' : 'es'}</span>}>Your plan</SectionLabel>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
              {ranked.length === 0 && (
                <div style={{ background: '#fff', borderRadius: 16, padding: '22px 16px', textAlign: 'center', color: INK_SOFT, fontSize: 13, fontWeight: 600, boxShadow: '0 1px 2px rgba(60,40,30,0.05)' }}>
                  Nothing fits this plan. Loosen the time or add a theme.
                </div>
              )}
              {ranked.slice(0, 4).map((g, i) => {
                const th = THEME[g.cat];
                const rk = REASONS[reasonFor(g, state)];
                return (
                  <div key={g.id} style={{ background: '#fff', borderRadius: 16, padding: 12, display: 'flex', alignItems: 'center', gap: 12, boxShadow: '0 1px 2px rgba(60,40,30,0.05), 0 4px 14px rgba(60,40,30,0.04)' }}>
                    <div style={{ width: 42, height: 42, borderRadius: 13, background: th.grad, flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', position: 'relative' }}>
                      <Glyph cat={g.cat} size={22} color={th.ink}/>
                      {i === 0 && <span style={{ position: 'absolute', top: -5, left: -5, width: 18, height: 18, borderRadius: '50%', background: INK, color: '#fff', fontSize: 10, fontWeight: 800, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>1</span>}
                    </div>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontSize: 14, fontWeight: 800, letterSpacing: -0.2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{g.title}</div>
                      <div style={{ display: 'flex', alignItems: 'center', gap: 6, marginTop: 3 }}>
                        {rk && (
                          <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4, fontSize: 10, fontWeight: 800, color: th.ink, letterSpacing: 0.2, textTransform: 'uppercase' }}>
                            <span style={{ width: 12, height: 12, display: 'inline-flex', color: th.ink }} dangerouslySetInnerHTML={{ __html: rk.icon }}/>
                            {rk.label}
                          </span>
                        )}
                      </div>
                    </div>
                    <div style={{ fontSize: 13, fontWeight: 800, color: INK_SOFT, fontVariantNumeric: 'tabular-nums', flexShrink: 0 }}>{fmt(g.target)}</div>
                  </div>
                );
              })}
            </div>
            <div style={{ height: 16 }}/>
          </div>

          {/* footer */}
          <div style={{ flexShrink: 0, padding: '10px 22px 26px', display: 'flex', gap: 10, borderTop: '0.5px solid rgba(29,24,20,0.07)' }}>
            <button onClick={() => { setState({ weather: 'sunny', availTime: 999, cats: new Set(ALL_CATS) }); }} style={{
              width: 56, height: 54, borderRadius: 16, border: 'none', cursor: 'pointer', flexShrink: 0, fontFamily: FONT,
              background: PAPER_2, color: INK, display: 'flex', alignItems: 'center', justifyContent: 'center',
            }} aria-label="Reset">
              <svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round"><path d="M3 9 a6 6 0 1 0 1.8-4.3 M3 2 V5 H6"/></svg>
            </button>
            <button style={{
              flex: 1, height: 54, borderRadius: 16, border: 'none', cursor: 'pointer', fontFamily: FONT,
              background: ACCENT, color: '#fff', fontSize: 14, fontWeight: 800, letterSpacing: 0.5, textTransform: 'uppercase',
              display: 'flex', alignItems: 'center', justifyContent: 'center',
              boxShadow: '0 8px 24px rgba(237,122,156,0.4)', opacity: ranked.length ? 1 : 0.5,
            }}>{ranked.length ? `Show ${ranked.length} suggestion${ranked.length === 1 ? '' : 's'}` : 'No matches'}</button>
          </div>
        </div>
      </div>
    );
  };

  function App() { return <Screen/>; }

  return { Screen, App };
})();

window.PlannerSheetScreen = PlannerSheet.Screen;
window.PlannerSheetApp = PlannerSheet.App;

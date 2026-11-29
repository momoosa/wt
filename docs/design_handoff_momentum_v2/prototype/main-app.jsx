// Momentum — main design (current + Alt decisions)
// One prototype that strings together everything decided so far:
//   • look: Glow
//   • onboarding: Alt's flow in Glow (welcome → Callsign-style pager with the
//     morph → setup steps, blended permissions) → paywall v2
//   • Today: v3, moment-led (moment header, ranked top three, waiting list,
//     planner bar); tab bar Today · Goals · Stats · Me (Log lives in Stats)
//   • Now playing: v2 — single block ring, or Alt's interval setlist with the
//     ring minimised into the header
//   • goal detail: Alt's weekly framing ("35 of 90 min this week", pace)
//   • goals: Alt's list with pace badges, plus saved Moments
//   • weekly review: Glow's recap header + Alt's per-goal Keep / Lower / Raise
//   • lock-screen nudge: Alt's single quiet notification
//   • paywall: Alt's personal-proof hero + Glow's plan picker
//   • paired apps (unlock while you work); no points wallet
//   • from the TR pages: "Momentum noticed" insights (goal detail, review),
//     the morning recap + plan as Today's first open, "catch up" markers,
//     Stats as a portfolio (total, change, trend, ranges), dark mode start
// Exposes MomentumMainApp, PaywallV2, NudgeV2, GoalDetailV2, ReviewV2.

const MomentumMain = (() => {
  const { THEME, ACCENT, INK, INK_SOFT, INK_DIM, PAPER, PAPER_2, FONT, Glyph, StatusBar } = window.GLOW_KIT;
  const V3 = window.TODAY_V3;
  const STROKE = 'rgba(28,28,30,0.08)';
  const th = (c) => THEME[c] || THEME.focus;
  const fmt = (m) => (m >= 60 ? `${Math.floor(m / 60)}h ${String(m % 60).padStart(2, '0')}m` : `${m}m`);
  const Kicker = ({ children, color = INK_SOFT }) => <div style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1.4, color, textTransform: 'uppercase' }}>{children}</div>;
  const Card = ({ children, style }) => <div style={{ background: '#fff', borderRadius: 18, padding: 16, boxShadow: '0 1px 3px rgba(60,40,30,0.12)', ...style }}>{children}</div>;
  const Toggle = ({ on, onClick, label }) => (
    <button type="button" role="switch" aria-checked={on} aria-label={label} onClick={onClick} style={{ width: 46, height: 28, borderRadius: 99, border: 'none', cursor: 'pointer', padding: 3, flexShrink: 0, background: on ? INK : 'rgba(28,28,30,0.18)', display: 'flex' }}>
      <span style={{ width: 22, height: 22, borderRadius: 99, background: '#fff', transform: on ? 'translateX(18px)' : 'none', transition: 'transform .2s' }}/>
    </button>
  );
  const BackBtn = ({ onClick, color = INK }) => (
    <button type="button" onClick={onClick} aria-label="Back" style={{ width: 40, height: 40, borderRadius: 20, border: 'none', cursor: 'pointer', background: 'rgba(255,255,255,0.6)', color, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
      <svg width="16" height="14" viewBox="0 0 16 14" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M7 1 L1 7 L7 13 M1 7 H15"/></svg>
    </button>
  );
  const Scroll = ({ children, bg = PAPER, pb = 120 }) => (
    <div onWheel={(e) => e.stopPropagation()} style={{ position: 'absolute', inset: 0, overflowY: 'auto', background: bg, paddingBottom: pb, fontFamily: FONT, color: INK }}>{children}</div>
  );

  // Goals, extended for the main prototype: the run has intervals.
  const GOALS = V3.GOALS;
  const INTERVALS = {
    run: [
      { name: 'Warm-up walk', note: 'Brisk, arms loose', s: 60, kind: 'rest' },
      { name: 'Run', note: 'Conversational pace', s: 90 },
      { name: 'Walk', note: 'Catch your breath', s: 30, kind: 'rest' },
      { name: 'Run', note: 'Same pace again', s: 90 },
      { name: 'Walk', note: 'Shake out the legs', s: 30, kind: 'rest' },
      { name: 'Run', note: 'Last one, ease in', s: 90 },
      { name: 'Cool-down', note: 'Walk it home', s: 60, kind: 'rest' },
    ],
  };
  const PAIRED = { chores: ['Podcasts', 'Audible'], move: ['Spotify'] };
  const WEEK = { run: [0, 30, 0, 5, 0, 0, 0], guitar: [20, 0, 0, 0, 0, 0, 0], kitchen: [10, 10, 0, 10, 0, 0, 0], meditate: [10, 10, 10, 10, 0, 0, 0], spanish: [10, 10, 0, 10, 0, 0, 0], read: [15, 15, 0, 15, 0, 0, 0] };
  const WAITS_FOR = (id) => V3.MOMENTS.filter((m) => m.order[0] === id).map((m) => m.moment);
  const sessionGoal = (id) => {
    const g = GOALS[id];
    const ivs = INTERVALS[id];
    const mins = ivs ? ivs.reduce((a, b) => a + b.s, 0) / 60 : g.mins;
    return { title: g.name, cat: g.cat, target: g.mins, start: 0, lastWeek: Math.max(1, Math.round(mins * 0.6)), intervals: ivs, unlocks: PAIRED[g.cat] };
  };

  // ─── "Momentum noticed" insights (from TR) ──────────────────────────────
  // An observation, one suggested change, and the chart that justifies it.
  const INSIGHTS = {
    guitar: { text: ['You finish ', '80% of evening sessions', ' but only ', '25% before 17:00', '.'], ask: 'Make “You just got home” its main moment?', yes: 'Make it the main moment', done: 'Done. Guitar now waits for “You just got home”.', tod: [25, 40, 80] },
    run: { text: ['You ran on ', '4 of the last 5 dry mornings', ' and ', '0 of 3 after work', '.'], ask: 'Only offer the run before 09:00?', yes: 'Mornings only', done: 'Done. The run now only comes up before 09:00.', tod: [80, 35, 0] },
    meditate: { text: ['Meditation happened at ', 'wind-down 4 of 5 days', ', and ', 'once after a meeting', '.'], ask: 'Lead with the 21:30 moment instead?', yes: 'Lead with wind-down', done: 'Done. Meditation now leads at wind-down.', tod: [20, 20, 80] },
    kitchen: { text: ['Rainy evenings: ', 'done 5 of 5', '. Dry evenings: ', '2 of 6', '.'], ask: 'Let rain push it to the top more often?', yes: 'Yes, lean on rain', done: 'Done. Rain now gives the kitchen a bigger boost.', tod: [10, 30, 75] },
  };
  function Insight({ id, compact }) {
    const ins = INSIGHTS[id]; const [state, setState] = React.useState('open');
    if (!ins || state === 'dismissed') return null;
    const RED = '#c2412f', GREEN = '#1f7a4d';
    return (
      <div style={{ borderRadius: 18, padding: 16, background: '#fff', boxShadow: `0 1px 3px rgba(60,40,30,0.12), inset 0 0 0 1.5px rgba(197,128,221,0.35)` }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
          <span style={{ width: 22, height: 22, borderRadius: 99, background: ACCENT, color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 12 }} aria-hidden="true">✦</span>
          <Kicker color="#8a4fa0">Momentum noticed</Kicker>
        </div>
        {state === 'done' ? (
          <div style={{ fontSize: 14.5, fontWeight: 800, marginTop: 10 }}>{ins.done}</div>
        ) : (
          <>
            <div style={{ fontSize: 15.5, fontWeight: 800, lineHeight: 1.35, marginTop: 10 }}>
              {ins.text.map((t, i) => <span key={i} style={{ color: i === 1 ? GREEN : i === 3 ? RED : INK }}>{t}</span>)}
            </div>
            <div style={{ fontSize: 13, fontWeight: 600, color: INK_SOFT, marginTop: 6 }}>{ins.ask}</div>
            <div style={{ display: 'flex', gap: 8, marginTop: 12 }}>
              <button type="button" onClick={() => setState('done')} style={{ flex: 1.5, height: 42, borderRadius: 12, border: 'none', cursor: 'pointer', background: INK, color: '#fff', fontFamily: FONT, fontSize: 13, fontWeight: 800 }}>{ins.yes}</button>
              <button type="button" onClick={() => setState('dismissed')} style={{ flex: 1, height: 42, borderRadius: 12, border: 'none', cursor: 'pointer', background: PAPER_2, color: INK, fontFamily: FONT, fontSize: 13, fontWeight: 800 }}>Dismiss</button>
            </div>
            {!compact && (
              <div style={{ marginTop: 14, borderTop: `0.5px solid ${STROKE}`, paddingTop: 12 }}>
                <Kicker>Completion by time of day</Kicker>
                {['Morning', 'Afternoon', 'Evening'].map((l, i) => {
                  const v = ins.tod[i], c = v >= 60 ? GREEN : v >= 35 ? '#c98a12' : RED;
                  return (
                    <div key={l} style={{ display: 'flex', alignItems: 'center', gap: 10, marginTop: 8 }}>
                      <span style={{ width: 70, fontSize: 12.5, fontWeight: 700 }}>{l}</span>
                      <div style={{ flex: 1, height: 7, borderRadius: 4, background: PAPER_2, overflow: 'hidden' }}><div style={{ width: `${v}%`, height: '100%', background: c, borderRadius: 4 }}/></div>
                      <span style={{ width: 34, textAlign: 'right', fontSize: 12.5, fontWeight: 800, color: c, fontVariantNumeric: 'tabular-nums' }}>{v}%</span>
                    </div>
                  );
                })}
              </div>
            )}
          </>
        )}
      </div>
    );
  }

  // ─── Morning recap + plan (from TR) — Today's first open of the day ──────
  function RecapV2({ onStart = () => {}, onAdjust = () => {} }) {
    const yday = [['meditate', true], ['spanish', true], ['kitchen', true], ['guitar', false]];
    const plan = [['guitar', 'CATCH UP', 'Missed yesterday, so it leads today. 60 min a week stays on track.'], ['meditate', null, 'Before the house wakes · 10 min'], ['run', null, 'Dry until 11:00 · 30 min']];
    return (
      <Scroll pb={40}>
        <StatusBar time="7:52"/>
        <div style={{ padding: '6px 20px 0' }}>
          <Kicker>Friday · good morning</Kicker>
          <div style={{ fontSize: 30, fontWeight: 800, letterSpacing: -0.8, lineHeight: 1.08, marginTop: 6 }}>Yesterday you finished 3 of 4.</div>
          <div style={{ fontSize: 14, fontWeight: 600, color: INK_SOFT, marginTop: 8, lineHeight: 1.45 }}>Meditation is ahead of pace this week. Guitar slipped, so here’s today set up to fix it.</div>
          <Card style={{ marginTop: 16, display: 'flex', alignItems: 'center', gap: 8 }}>
            {yday.map(([id, ok]) => (
              <span key={id} title={GOALS[id].name} style={{ width: 34, height: 34, borderRadius: 10, background: ok ? th(GOALS[id].cat).grad : '#fff', boxShadow: ok ? 'none' : 'inset 0 0 0 2px #e3a59b', color: ok ? th(GOALS[id].cat).ink : '#c2412f', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 15, fontWeight: 800 }}>{ok ? '✓' : '×'}</span>
            ))}
            <div style={{ marginLeft: 6 }}>
              <div style={{ fontSize: 13.5, fontWeight: 800 }}>Missed: Guitar practice</div>
              <div style={{ fontSize: 12, fontWeight: 600, color: INK_SOFT }}>Now today’s first pick ↓</div>
            </div>
          </Card>
          <div style={{ marginTop: 20 }}><Kicker>Today’s plan</Kicker></div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10, marginTop: 10 }}>
            {plan.map(([id, tag, why], i) => {
              const g = GOALS[id], t = th(g.cat);
              return (
                <div key={id} style={{ borderRadius: 18, padding: 14, background: i === 0 ? t.grad : '#fff', color: i === 0 ? t.ink : INK, boxShadow: '0 1px 3px rgba(60,40,30,0.12)', display: 'flex', alignItems: 'center', gap: 12 }}>
                  <div style={{ width: 38, height: 38, borderRadius: 12, background: i === 0 ? 'rgba(255,255,255,0.55)' : t.tint, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Glyph cat={g.cat} size={20} color={t.ink}/></div>
                  <div style={{ flex: 1 }}>
                    {tag && <span style={{ fontSize: 9.5, fontWeight: 800, letterSpacing: 0.6, color: '#8a2f24', background: '#fff', borderRadius: 6, padding: '2px 6px' }}>{tag}</span>}
                    <div style={{ fontSize: 16, fontWeight: 800, marginTop: tag ? 4 : 0 }}>{g.name}</div>
                    <div style={{ fontSize: 12, fontWeight: 600, opacity: 0.8, marginTop: 2, lineHeight: 1.35 }}>{why}</div>
                  </div>
                  <span style={{ fontSize: 12, fontWeight: 800 }}>{g.mins}m</span>
                </div>
              );
            })}
          </div>
          <button type="button" onClick={onStart} style={{ width: '100%', height: 56, borderRadius: 18, border: 'none', cursor: 'pointer', background: ACCENT, color: '#fff', fontFamily: FONT, fontSize: 15, fontWeight: 800, letterSpacing: 0.4, textTransform: 'uppercase', marginTop: 18, boxShadow: '0 10px 26px rgba(237,122,156,0.45)' }}>Start my day</button>
          <button type="button" onClick={onAdjust} style={{ width: '100%', height: 44, border: 'none', background: 'transparent', cursor: 'pointer', color: INK_SOFT, fontFamily: FONT, fontSize: 13, fontWeight: 800, marginTop: 2 }}>Adjust the plan</button>
        </div>
      </Scroll>
    );
  }

  // ─── Goal detail (Alt's weekly framing, Glow look) ─────────────────────
  function GoalDetailV2({ id = 'run', onBack = () => {}, onStart = () => {} }) {
    const g = GOALS[id], t = th(g.cat), pct = Math.min(1, g.done / g.target);
    const behind = pct < 0.4, left = Math.max(0, g.target - g.done);
    const week = WEEK[id] || [0, 0, 0, 0, 0, 0, 0], max = Math.max(...week, g.mins);
    const waits = WAITS_FOR(id);
    const sessionsDone = week.filter(Boolean).length, sessionsPlanned = sessionsDone + Math.ceil(left / g.mins);
    const Circle = ({ children, label, onClick }) => (
      <button type="button" onClick={onClick} aria-label={label} style={{ width: 44, height: 44, borderRadius: 22, border: 'none', cursor: 'pointer', background: '#fff', color: INK, display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 1px 3px rgba(60,40,30,0.12)' }}>{children}</button>
    );
    const Tile = ({ icon, label }) => (
      <button type="button" style={{ flex: 1, height: 70, borderRadius: 18, border: 'none', cursor: 'pointer', background: '#fff', color: INK, fontFamily: FONT, fontSize: 11, fontWeight: 800, letterSpacing: 0.5, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 6, boxShadow: '0 1px 3px rgba(60,40,30,0.1)' }}>{icon}{label}</button>
    );
    return (
      <Scroll pb={40}>
        <StatusBar time="17:05"/>
        {/* top bar — as in Glow */}
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '4px 16px 0' }}>
          <Circle label="Back" onClick={onBack}><svg width="10" height="16" viewBox="0 0 10 16" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M8 2 L2 8 L8 14"/></svg></Circle>
          <div style={{ flex: 1, textAlign: 'center', fontSize: 11, fontWeight: 800, letterSpacing: 1.6, color: INK_SOFT }}>GOAL DETAIL</div>
          <Circle label="More"><svg width="18" height="4" viewBox="0 0 18 4" fill="currentColor" aria-hidden="true"><circle cx="2" cy="2" r="2"/><circle cx="9" cy="2" r="2"/><circle cx="16" cy="2" r="2"/></svg></Circle>
        </div>

        <div style={{ padding: '14px 16px 0' }}>
          {/* the goal card — Glow's card, Alt's weekly numbers */}
          <div style={{ position: 'relative', overflow: 'hidden', borderRadius: 26, padding: 20, background: t.grad, color: t.ink, boxShadow: '0 14px 30px rgba(60,40,30,0.16)' }}>
            <div aria-hidden="true" style={{ position: 'absolute', right: -40, bottom: -40, opacity: 0.18 }}><Glyph cat={g.cat} size={190} color={t.ink}/></div>
            <div style={{ position: 'relative', display: 'flex', alignItems: 'center', gap: 12 }}>
              <div style={{ width: 44, height: 44, borderRadius: 14, background: 'rgba(255,255,255,0.6)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Glyph cat={g.cat} size={24} color={t.ink}/></div>
              <div style={{ flex: 1 }}>
                <div style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.4, opacity: 0.75 }}>MOMENTUM</div>
                <div style={{ fontSize: 15, fontWeight: 800 }}>{(window.GOALS_DATA.CATS[g.cat] || {}).name || g.cat}</div>
              </div>
              <span style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 0.8, background: behind ? '#fff' : 'rgba(255,255,255,0.6)', color: behind ? '#8a2f24' : t.ink, borderRadius: 99, padding: '6px 11px' }}>{behind ? 'CATCH UP' : 'ON PACE'}</span>
            </div>
            <div style={{ position: 'relative', fontSize: 30, fontWeight: 800, letterSpacing: -0.9, marginTop: 26, lineHeight: 1.05 }}>{g.name}</div>
            <div style={{ position: 'relative', height: 8, borderRadius: 4, background: 'rgba(255,255,255,0.5)', marginTop: 14, overflow: 'hidden' }}><div style={{ width: `${pct * 100}%`, height: '100%', background: t.ink, borderRadius: 4 }}/></div>
            <div style={{ position: 'relative', display: 'flex', justifyContent: 'space-between', fontSize: 11, fontWeight: 800, letterSpacing: 0.8, marginTop: 8 }}>
              <span>{Math.round(pct * 100)}% OF THIS WEEK</span><span>{g.done} / {g.target}M</span>
            </div>
            <div style={{ position: 'relative', display: 'flex', marginTop: 16 }}>
              {[['THIS WEEK', `${g.done}`, 'min'], ['TARGET', fmt(g.target), ''], ['SESSIONS', `${sessionsDone}`, `of ${sessionsPlanned}`]].map(([k, v, u]) => (
                <div key={k} style={{ flex: 1 }}>
                  <div style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1.2, opacity: 0.75 }}>{k}</div>
                  <div style={{ fontSize: 26, fontWeight: 800, letterSpacing: -0.8, fontVariantNumeric: 'tabular-nums' }}>{v}<span style={{ fontSize: 13, fontWeight: 700, marginLeft: 3 }}>{u}</span></div>
                </div>
              ))}
            </div>
            {PAIRED[g.cat] && (
              <div style={{ position: 'relative', marginTop: 12, display: 'inline-flex', alignItems: 'center', gap: 6, fontSize: 11, fontWeight: 800, background: 'rgba(255,255,255,0.55)', borderRadius: 99, padding: '5px 10px' }}>
                <svg width="12" height="12" viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden="true"><rect x="3" y="7" width="10" height="7" rx="2"/><path d="M5.5 7 V5 a2.5 2.5 0 0 1 4.6-1.4"/></svg>
                Unlocks {PAIRED[g.cat].join(' & ')} while it runs
              </div>
            )}
          </div>

          {/* start + actions — as in Glow */}
          <button type="button" onClick={() => onStart(id)} style={{ width: '100%', height: 60, borderRadius: 20, border: 'none', cursor: 'pointer', background: t.ink, color: '#fff', fontFamily: FONT, fontSize: 16, fontWeight: 800, letterSpacing: 0.6, textTransform: 'uppercase', marginTop: 14, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 10 }}>
            <svg width="15" height="17" viewBox="0 0 13 15" fill="currentColor" aria-hidden="true"><path d="M1 0.5 L12 7 L1 13.5 Z"/></svg>
            Start session{INTERVALS[id] ? ' · intervals' : ''}
          </button>
          <div style={{ display: 'flex', gap: 10, marginTop: 10 }}>
            <Tile label="ADD ENTRY" icon={<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" aria-hidden="true"><path d="M9 3 V15 M3 9 H15"/></svg>}/>
            <Tile label="SKIP TODAY" icon={<svg width="18" height="18" viewBox="0 0 18 18" fill="currentColor" aria-hidden="true"><path d="M3 3 L11 9 L3 15 Z"/><rect x="12" y="3" width="3" height="12" rx="1"/></svg>}/>
            <Tile label="EDIT GOAL" icon={<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" strokeWidth="2" strokeLinejoin="round" aria-hidden="true"><path d="M3 15 L4 11 L12 3 L15 6 L7 14 Z"/></svg>}/>
          </div>
          <div style={{ fontSize: 12.5, fontWeight: 600, color: INK_SOFT, marginTop: 10, textAlign: 'center' }}>{left} min left this week · about {Math.ceil(left / g.mins)} sessions of {g.mins} min</div>
        </div>
        <div style={{ padding: '18px 16px 0', display: 'flex', flexDirection: 'column', gap: 12 }}>
          <Insight id={id}/>
          <Card>
            <Kicker>This week</Kicker>
            <div style={{ display: 'flex', alignItems: 'flex-end', gap: 8, height: 90, marginTop: 12 }}>
              {week.map((v, i) => (
                <div key={i} style={{ flex: 1, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 6 }}>
                  <div style={{ width: '100%', height: v ? (v / max) * 70 + 6 : 6, borderRadius: 6, background: v ? t.grad : PAPER_2 }}/>
                  <span style={{ fontSize: 10.5, fontWeight: 800, color: i === 3 ? INK : INK_SOFT }}>{'MTWTFSS'[i]}</span>
                </div>
              ))}
            </div>
          </Card>
          <Card>
            <Kicker>Waits for</Kicker>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 10 }}>
              {(waits.length ? waits : ['Whenever the week has room']).map((w) => <span key={w} style={{ fontSize: 12.5, fontWeight: 700, background: t.tint, color: t.ink, borderRadius: 99, padding: '6px 11px' }}>{w}</span>)}
            </div>
            <div style={{ fontSize: 12.5, fontWeight: 600, color: INK_SOFT, marginTop: 10 }}>Momentum surfaces it when one of these moments lands, and stays quiet otherwise.</div>
          </Card>
          {INTERVALS[id] && (
            <Card>
              <Kicker>Intervals</Kicker>
              <div style={{ fontSize: 14, fontWeight: 700, marginTop: 8 }}>{INTERVALS[id].filter((x) => x.kind !== 'rest').length} runs with walk breaks · warm-up and cool-down</div>
            </Card>
          )}
          {PAIRED[g.cat] && (
            <Card style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
              <div style={{ flex: 1 }}>
                <Kicker>Unlocks while you work</Kicker>
                <div style={{ fontSize: 14, fontWeight: 800, marginTop: 6 }}>{PAIRED[g.cat].join(' and ')}</div>
                <div style={{ fontSize: 12, fontWeight: 600, color: INK_SOFT, marginTop: 2 }}>Locked outside {g.cat === 'chores' ? 'chores' : 'movement'} sessions.</div>
              </div>
            </Card>
          )}
        </div>
      </Scroll>
    );
  }

  // ─── Goals tab: Alt's list with pace badges + saved Moments ────────────
  function GoalsTabV2({ onOpen, onStart }) {
    const [seg, setSeg] = React.useState('goals');
    const ids = Object.keys(GOALS);
    const total = ids.reduce((a, k) => a + GOALS[k].done, 0), target = ids.reduce((a, k) => a + GOALS[k].target, 0);
    const [momOn, setMomOn] = React.useState(() => V3.MOMENTS.map(() => true));
    return (
      <Scroll>
        <StatusBar time="17:05"/>
        <div style={{ padding: '4px 20px 0' }}>
          <div style={{ fontSize: 30, fontWeight: 800, letterSpacing: -0.8 }}>Goals</div>
          <div style={{ fontSize: 13, fontWeight: 600, color: INK_SOFT, marginTop: 2 }}>Weekly targets. Pace resets Monday.</div>
          <div style={{ display: 'flex', gap: 6, marginTop: 14, background: PAPER_2, borderRadius: 12, padding: 4 }}>
            {[['goals', 'Goals'], ['moments', 'Moments']].map(([k, l]) => (
              <button type="button" key={k} onClick={() => setSeg(k)} aria-pressed={seg === k} style={{ flex: 1, height: 36, borderRadius: 9, border: 'none', cursor: 'pointer', fontFamily: FONT, fontSize: 13, fontWeight: 800, background: seg === k ? '#fff' : 'transparent', color: INK, boxShadow: seg === k ? '0 1px 3px rgba(60,40,30,0.12)' : 'none' }}>{l}</button>
            ))}
          </div>
        </div>
        {seg === 'goals' ? (
          <div style={{ padding: '14px 16px 0', display: 'flex', flexDirection: 'column', gap: 10 }}>
            <div style={{ display: 'flex', gap: 10 }}>
              {[[fmt(total), 'this week'], [`${Math.round(total / target * 100)}%`, 'of targets'], [ids.length, 'active']].map(([v, l]) => (
                <div key={l} style={{ flex: 1, background: '#fff', borderRadius: 14, padding: '10px 12px', boxShadow: '0 1px 3px rgba(60,40,30,0.1)' }}>
                  <div style={{ fontSize: 18, fontWeight: 800, fontVariantNumeric: 'tabular-nums' }}>{v}</div>
                  <div style={{ fontSize: 11, fontWeight: 700, color: INK_SOFT }}>{l}</div>
                </div>
              ))}
            </div>
            {ids.map((id) => {
              const g = GOALS[id], t = th(g.cat), pct = Math.min(1, g.done / g.target), behind = pct < 0.4;
              return (
                <div key={id} role="button" tabIndex={0} onClick={() => onOpen(id)} onKeyDown={(e) => e.key === 'Enter' && onOpen(id)} style={{ background: '#fff', borderRadius: 18, padding: 14, boxShadow: '0 1px 3px rgba(60,40,30,0.12)', display: 'flex', alignItems: 'center', gap: 12, cursor: 'pointer' }}>
                  <div style={{ width: 42, height: 42, borderRadius: 13, background: t.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Glyph cat={g.cat} size={22} color={t.ink}/></div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                      <span style={{ fontSize: 15, fontWeight: 800 }}>{g.name}</span>
                      <span style={{ fontSize: 9.5, fontWeight: 800, letterSpacing: 0.6, borderRadius: 6, padding: '2px 6px', background: behind ? '#FFE4D2' : THEME.move.tint, color: behind ? '#8a2f24' : THEME.move.ink }}>{behind ? 'BEHIND' : 'ON PACE'}</span>
                    </div>
                    <div style={{ fontSize: 11.5, fontWeight: 700, color: INK_SOFT, marginTop: 2 }}>{g.done} of {g.target} min{INTERVALS[id] ? ' · intervals' : ''}</div>
                    <div style={{ height: 5, borderRadius: 3, background: PAPER_2, marginTop: 6, overflow: 'hidden' }}><div style={{ width: `${pct * 100}%`, height: '100%', background: t.ink, borderRadius: 3 }}/></div>
                  </div>
                  <V3.Play size={40} cat={g.cat} onClick={() => onStart(id)} label={`Start ${g.name}`}/>
                </div>
              );
            })}
          </div>
        ) : (
          <div style={{ padding: '14px 16px 0', display: 'flex', flexDirection: 'column', gap: 10 }}>
            <div style={{ fontSize: 13, fontWeight: 600, color: INK_SOFT, padding: '0 4px' }}>A moment is a batch of goals plus the conditions it waits for.</div>
            {V3.MOMENTS.map((m, i) => (
              <div key={m.when} style={{ background: '#fff', borderRadius: 18, padding: 14, boxShadow: '0 1px 3px rgba(60,40,30,0.12)', opacity: momOn[i] ? 1 : 0.55 }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                  <div style={{ flex: 1 }}>
                    <Kicker>{m.type}</Kicker>
                    <div style={{ fontSize: 16, fontWeight: 800, marginTop: 3 }}>{m.moment}</div>
                  </div>
                  <Toggle on={momOn[i]} label={m.moment} onClick={() => setMomOn(momOn.map((v, n) => (n === i ? !v : v)))}/>
                </div>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5, marginTop: 9 }}>
                  {m.chips.map((c) => <span key={c} style={{ fontSize: 11, fontWeight: 700, background: PAPER, borderRadius: 99, padding: '4px 9px' }}>{c}</span>)}
                </div>
                <div style={{ display: 'flex', alignItems: 'center', gap: 6, marginTop: 10 }}>
                  {m.order.slice(0, 3).map((id) => <span key={id} title={GOALS[id].name} style={{ width: 26, height: 26, borderRadius: 8, background: th(GOALS[id].cat).grad, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Glyph cat={GOALS[id].cat} size={14} color={th(GOALS[id].cat).ink}/></span>)}
                  <span style={{ fontSize: 12, fontWeight: 700, color: INK_SOFT }}>{GOALS[m.order[0]].name} first</span>
                </div>
              </div>
            ))}
            <button type="button" style={{ all: 'unset', boxSizing: 'border-box', cursor: 'pointer', borderRadius: 16, padding: 14, border: `1.5px dashed ${INK_DIM}`, fontSize: 14, fontWeight: 800, textAlign: 'center', fontFamily: FONT }}>+ New moment</button>
          </div>
        )}
      </Scroll>
    );
  }

  // ─── Weekly review: Glow recap header + Alt's per-goal adjust ──────────
  function ReviewV2({ onBack }) {
    const ids = Object.keys(GOALS);
    const [choice, setChoice] = React.useState({ run: 'keep', guitar: 'lower', kitchen: 'keep', meditate: 'raise', spanish: 'keep', read: 'keep' });
    const total = ids.reduce((a, k) => a + GOALS[k].done, 0);
    const days = [70, 75, 10, 50, 0, 0, 0], max = Math.max(...days);
    return (
      <Scroll pb={40}>
        <div style={{ background: ACCENT, color: '#fff', padding: '0 20px 22px', borderRadius: '0 0 28px 28px' }}>
          <StatusBar time="Sun 18:05" color="#fff"/>
          {onBack && <BackBtn onClick={onBack}/>}
          <div style={{ marginTop: 12 }}><Kicker color="rgba(255,255,255,0.8)">Sunday review · this week</Kicker></div>
          <div style={{ fontSize: 30, fontWeight: 800, letterSpacing: -0.8, marginTop: 6, lineHeight: 1.05 }}>You kept the momentum.</div>
          <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginTop: 12 }}>
            <span style={{ fontSize: 44, fontWeight: 800, letterSpacing: -1.5, fontVariantNumeric: 'tabular-nums' }}>{fmt(total)}</span>
            <span style={{ fontSize: 13, fontWeight: 800, background: 'rgba(255,255,255,0.25)', borderRadius: 99, padding: '3px 9px' }}>+34m vs last week</span>
          </div>
          <div style={{ display: 'flex', alignItems: 'flex-end', gap: 8, height: 56, marginTop: 12 }}>
            {days.map((v, i) => <div key={i} style={{ flex: 1, height: v ? (v / max) * 50 + 6 : 6, borderRadius: 5, background: v ? 'rgba(255,255,255,0.9)' : 'rgba(255,255,255,0.3)' }}/>)}
          </div>
        </div>
        <div style={{ padding: '18px 16px 0' }}>
          <div style={{ marginBottom: 16 }}><Insight id="meditate" compact/></div>
          <Kicker>Next week, per goal</Kicker>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10, marginTop: 10 }}>
            {ids.map((id) => {
              const g = GOALS[id], t = th(g.cat), c = choice[id];
              const next = c === 'lower' ? Math.round(g.target * 0.75 / 5) * 5 : c === 'raise' ? Math.round(g.target * 1.15 / 5) * 5 : g.target;
              return (
                <Card key={id} style={{ padding: 14 }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                    <div style={{ width: 34, height: 34, borderRadius: 11, background: t.grad, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Glyph cat={g.cat} size={18} color={t.ink}/></div>
                    <div style={{ flex: 1 }}>
                      <div style={{ fontSize: 15, fontWeight: 800 }}>{g.name}</div>
                      <div style={{ fontSize: 12, fontWeight: 600, color: INK_SOFT }}>{g.done} of {g.target} min · next week {next} min</div>
                    </div>
                  </div>
                  <div role="group" aria-label={`Next week for ${g.name}`} style={{ display: 'flex', gap: 6, marginTop: 10 }}>
                    {[['lower', 'Lower'], ['keep', 'Keep'], ['raise', 'Raise']].map(([k, l]) => (
                      <button type="button" key={k} onClick={() => setChoice({ ...choice, [id]: k })} aria-pressed={c === k} style={{ flex: 1, height: 34, borderRadius: 10, border: 'none', cursor: 'pointer', fontFamily: FONT, fontSize: 12.5, fontWeight: 800, background: c === k ? t.ink : PAPER, color: c === k ? '#fff' : INK }}>{l}</button>
                    ))}
                  </div>
                </Card>
              );
            })}
          </div>
        </div>
      </Scroll>
    );
  }

  // ─── Stats (Log folded in) ──────────────────────────────────────────────
  const RANGES = {
    '1W': { label: 'this week', total: '3h 25m', delta: 18, pts: [70, 75, 10, 50, 0, 0, 0].reduce((acc, v) => (acc.push((acc[acc.length - 1] || 0) + v), acc), []), ticks: 'MTWTFSS'.split('') },
    '1M': { label: 'this month', total: '14h 10m', delta: 9, pts: [40, 95, 160, 230, 300, 380, 430, 520, 600, 690, 760, 850], ticks: ['1', '8', '15', '22', '29'] },
    '3M': { label: 'last 3 months', total: '38h 40m', delta: 22, pts: [120, 300, 460, 610, 820, 1000, 1180, 1390, 1560, 1790, 2050, 2320], ticks: ['Sep', 'Oct', 'Nov'] },
    '1Y': { label: 'this year', total: '131h', delta: 41, pts: [300, 700, 1300, 1800, 2400, 3100, 3700, 4300, 5100, 5900, 6800, 7860], ticks: ['J', 'M', 'M', 'J', 'S', 'N'] },
  };
  function StatsV2({ onReview }) {
    const [range, setRange] = React.useState('1W');
    const R = RANGES[range], pts = R.pts, max = Math.max(...pts, 1);
    const W = 326, H = 120;
    const xy = pts.map((v, i) => [i * (W / (pts.length - 1)), H - (v / max) * (H - 10) - 4]);
    const line = xy.map((p, i) => `${i ? 'L' : 'M'}${p[0].toFixed(1)},${p[1].toFixed(1)}`).join(' ');
    const area = `${line} L${W},${H} L0,${H} Z`;
    const log = [['meditate', 'Today 07:12', 10], ['kitchen', 'Yesterday 18:44', 10], ['run', 'Tue 07:20', 30], ['spanish', 'Tue 08:25', 10], ['guitar', 'Mon 17:10', 20]];
    return (
      <Scroll>
        <StatusBar time="17:05"/>
        <div style={{ padding: '4px 20px 0' }}>
          <div style={{ fontSize: 30, fontWeight: 800, letterSpacing: -0.8 }}>Stats</div>
        </div>
        <div style={{ padding: '14px 16px 0', display: 'flex', flexDirection: 'column', gap: 12 }}>
          {/* portfolio-style total + trend (from TR) */}
          <Card>
            <Kicker>Focused {R.label}</Kicker>
            <div style={{ fontSize: 40, fontWeight: 800, letterSpacing: -1.4, marginTop: 4, fontVariantNumeric: 'tabular-nums' }}>{R.total}</div>
            <div style={{ fontSize: 13, fontWeight: 800, color: '#1f7a4d' }}>▲ {R.delta}% <span style={{ color: INK_SOFT, fontWeight: 700 }}>vs the period before</span></div>
            <svg width="100%" height={H} viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="none" style={{ display: 'block', marginTop: 12 }} role="img" aria-label={`Focused time ${R.label}, rising to ${R.total}`}>
              <defs><linearGradient id="statsFill" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stopColor="#ED7A9C" stopOpacity="0.35"/><stop offset="1" stopColor="#ED7A9C" stopOpacity="0"/></linearGradient>
                <linearGradient id="statsLine" x1="0" x2="1"><stop offset="0" stopColor="#FF9D8E"/><stop offset="0.5" stopColor="#ED7A9C"/><stop offset="1" stopColor="#C580DD"/></linearGradient></defs>
              <path d={area} fill="url(#statsFill)"/>
              <path d={line} fill="none" stroke="url(#statsLine)" strokeWidth="3" strokeLinejoin="round" strokeLinecap="round" vectorEffect="non-scaling-stroke"/>
              <circle cx={xy[xy.length - 1][0]} cy={xy[xy.length - 1][1]} r="5" fill="#fff" stroke="#C580DD" strokeWidth="3"/>
            </svg>
            <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 10.5, fontWeight: 800, color: INK_SOFT, marginTop: 4 }}>{R.ticks.map((t, i) => <span key={i}>{t}</span>)}</div>
            <div role="group" aria-label="Range" style={{ display: 'flex', gap: 6, marginTop: 12 }}>
              {Object.keys(RANGES).map((k) => (
                <button type="button" key={k} onClick={() => setRange(k)} aria-pressed={range === k} style={{ flex: 1, height: 32, borderRadius: 10, border: 'none', cursor: 'pointer', fontFamily: FONT, fontSize: 12, fontWeight: 800, background: range === k ? INK : PAPER, color: range === k ? '#fff' : INK }}>{k}</button>
              ))}
            </div>
          </Card>
          <button type="button" onClick={onReview} style={{ all: 'unset', boxSizing: 'border-box', cursor: 'pointer', borderRadius: 18, padding: 16, background: ACCENT, color: '#fff', display: 'flex', alignItems: 'center', gap: 12, fontFamily: FONT }}>
            <div style={{ flex: 1 }}>
              <div style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1.4, opacity: 0.85 }}>SUNDAY REVIEW</div>
              <div style={{ fontSize: 17, fontWeight: 800, marginTop: 3 }}>Set next week’s targets</div>
            </div>
            <span aria-hidden="true" style={{ fontSize: 22, fontWeight: 800 }}>›</span>
          </button>
          <Card>
            <Kicker>Log</Kicker>
            {log.map(([id, when, mins], i) => (
              <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '10px 0', borderTop: i ? `0.5px solid ${STROKE}` : 'none', marginTop: i ? 0 : 8 }}>
                <div style={{ width: 30, height: 30, borderRadius: 9, background: th(GOALS[id].cat).tint, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Glyph cat={GOALS[id].cat} size={15} color={th(GOALS[id].cat).ink}/></div>
                <div style={{ flex: 1 }}><div style={{ fontSize: 14, fontWeight: 800 }}>{GOALS[id].name}</div><div style={{ fontSize: 11.5, fontWeight: 600, color: INK_SOFT }}>{when}</div></div>
                <span style={{ fontSize: 13, fontWeight: 800, fontVariantNumeric: 'tabular-nums' }}>{mins}m</span>
              </div>
            ))}
          </Card>
        </div>
      </Scroll>
    );
  }

  // ─── Me: profile, signals, paired apps ─────────────────────────────────
  function MeV2() {
    const [sig, setSig] = React.useState({ Location: true, Calendar: true, Weather: true, 'Apple Health': false, Notifications: true });
    return (
      <Scroll>
        <StatusBar time="17:05"/>
        <div style={{ padding: '4px 20px 0', display: 'flex', alignItems: 'center', gap: 14 }}>
          <div style={{ width: 56, height: 56, borderRadius: 99, background: ACCENT, color: '#fff', fontSize: 22, fontWeight: 800, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>A</div>
          <div><div style={{ fontSize: 24, fontWeight: 800, letterSpacing: -0.5 }}>Alex Rivera</div><div style={{ fontSize: 12.5, fontWeight: 700, color: INK_SOFT }}>Momentum Pro · trial, 6 days left</div></div>
        </div>
        <div style={{ padding: '16px 16px 0', display: 'flex', flexDirection: 'column', gap: 12 }}>
          <Card style={{ padding: '6px 16px' }}>
            <div style={{ padding: '10px 0 4px' }}><Kicker>Signals Momentum reads</Kicker></div>
            {Object.keys(sig).map((k, i) => (
              <div key={k} style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '10px 0', borderTop: i ? `0.5px solid ${STROKE}` : 'none' }}>
                <span style={{ flex: 1, fontSize: 14.5, fontWeight: 700 }}>{k}</span>
                <Toggle on={sig[k]} label={k} onClick={() => setSig({ ...sig, [k]: !sig[k] })}/>
              </div>
            ))}
          </Card>
          <Card>
            <Kicker>Paired apps · unlock while you work</Kicker>
            {Object.entries(PAIRED).map(([cat, apps]) => (
              <div key={cat} style={{ display: 'flex', alignItems: 'center', gap: 10, marginTop: 12 }}>
                <div style={{ width: 32, height: 32, borderRadius: 10, background: th(cat).grad, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Glyph cat={cat} size={17} color={th(cat).ink}/></div>
                <div style={{ flex: 1, fontSize: 14, fontWeight: 800 }}>{cat === 'chores' ? 'Chores' : 'Movement'}</div>
                <span style={{ fontSize: 12.5, fontWeight: 700, color: INK_SOFT }}>{apps.join(', ')}</span>
              </div>
            ))}
          </Card>
          <Card style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
            <div style={{ width: 36, height: 36, borderRadius: 11, background: 'linear-gradient(175deg,#2a3a55,#0d1422)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><svg width="17" height="17" viewBox="0 0 16 16" aria-hidden="true"><path d="M11.5 10.5 A5.5 5.5 0 0 1 5.5 4.5 A5.5 5.5 0 1 0 11.5 10.5 Z" fill="#cfd8ef"/></svg></div>
            <div style={{ flex: 1 }}>
              <div style={{ fontSize: 14.5, fontWeight: 800 }}>Wind-down</div>
              <div style={{ fontSize: 12, fontWeight: 600, color: INK_SOFT }}>22:00–23:00 from your sleep data · 3 apps rest · screen-free goals first</div>
            </div>
            <span style={{ fontSize: 11, fontWeight: 800, color: INK_SOFT }}>OFF</span>
          </Card>
          <Card style={{ fontSize: 13, fontWeight: 600, color: INK_SOFT, lineHeight: 1.45 }}>No points, no streaks to defend. Momentum counts minutes against weekly targets.</Card>
        </div>
      </Scroll>
    );
  }

  // ─── Session complete (Glow reflection) ────────────────────────────────
  function CompleteV2({ id, secs, onDone }) {
    const g = GOALS[id], t = th(g.cat);
    const mins = Math.max(1, Math.round(secs / 60));
    const [mood, setMood] = React.useState(null);
    return (
      <div style={{ position: 'absolute', inset: 0, background: PAPER, fontFamily: FONT, color: INK, display: 'flex', flexDirection: 'column' }}>
        <StatusBar time="17:31"/>
        <div style={{ flex: 1, padding: '10px 22px', display: 'flex', flexDirection: 'column', alignItems: 'center', textAlign: 'center' }}>
          <div style={{ width: 92, height: 92, borderRadius: 99, background: t.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', marginTop: 30 }}><Glyph cat={g.cat} size={46} color={t.ink}/></div>
          <div style={{ fontSize: 30, fontWeight: 800, letterSpacing: -0.8, marginTop: 18 }}>{g.name} done</div>
          <div style={{ fontSize: 15, fontWeight: 700, color: INK_SOFT, marginTop: 4 }}>+{mins} min · {Math.min(g.target, g.done + mins)} of {g.target} this week</div>
          <Card style={{ width: '100%', marginTop: 24, textAlign: 'left' }}>
            <Kicker>How did it feel?</Kicker>
            <div style={{ display: 'flex', gap: 6, marginTop: 10 }}>
              {['Drained', 'Okay', 'Good', 'Strong', 'Flow'].map((l) => (
                <button type="button" key={l} onClick={() => setMood(l)} aria-pressed={mood === l} style={{ flex: 1, height: 40, borderRadius: 11, border: 'none', cursor: 'pointer', fontFamily: FONT, fontSize: 11.5, fontWeight: 800, background: mood === l ? t.ink : PAPER, color: mood === l ? '#fff' : INK }}>{l}</button>
              ))}
            </div>
            <div style={{ fontSize: 12, fontWeight: 600, color: INK_SOFT, marginTop: 10 }}>Feeds the “how you feel” condition, so drained days get shorter suggestions.</div>
          </Card>
          {PAIRED[g.cat] && (
            <Card style={{ width: '100%', marginTop: 12, textAlign: 'left', fontSize: 13.5, fontWeight: 700 }}>{PAIRED[g.cat].join(' and ')} locked again until your next {g.cat === 'chores' ? 'chores' : 'movement'} session.</Card>
          )}
        </div>
        <div style={{ padding: '0 22px 36px' }}>
          <button type="button" onClick={onDone} style={{ width: '100%', height: 56, borderRadius: 18, border: 'none', cursor: 'pointer', background: INK, color: '#fff', fontFamily: FONT, fontSize: 15, fontWeight: 800, letterSpacing: 0.4, textTransform: 'uppercase' }}>Back to Today</button>
        </div>
      </div>
    );
  }

  // ─── Paywall v2: Alt's personal-proof hero + Glow's plan picker ────────
  function PaywallV2({ onSubscribe = () => {}, onSkip = () => {} }) {
    const [plan, setPlan] = React.useState('annual');
    const rows = [['How many moments', 'One', 'As many as your life has'], ['What a moment waits for', 'Time of day', 'Place, weather, calendar gaps'], ['History and the plan', 'This week', 'Every week, plan that bends'], ['Paired apps', '—', 'Unlock apps while you work']];
    return (
      <Scroll pb={30}>
        <div style={{ background: ACCENT, color: '#fff', padding: '0 22px 24px', borderRadius: '0 0 28px 28px' }}>
          <StatusBar time="9:41" color="#fff"/>
          <Kicker color="rgba(255,255,255,0.85)">Momentum Pro · 7 days free</Kicker>
          <div style={{ fontSize: 30, fontWeight: 800, letterSpacing: -0.8, marginTop: 8, lineHeight: 1.05 }}>95 minutes last week. Your target was 90.</div>
          <div style={{ fontSize: 14, fontWeight: 600, opacity: 0.9, marginTop: 10, lineHeight: 1.45 }}>Three sessions came from a moment you didn’t plan. Pro lets every goal wait for its own moments.</div>
        </div>
        <div style={{ padding: '16px 16px 0' }}>
          <Card style={{ padding: '6px 14px' }}>
            <div style={{ display: 'grid', gridTemplateColumns: '1.3fr 0.8fr 1.2fr', gap: 8, padding: '10px 0 6px', fontSize: 10, fontWeight: 800, letterSpacing: 1.1, color: INK_SOFT }}><span/><span>FREE</span><span>PRO</span></div>
            {rows.map(([a, f, p]) => (
              <div key={a} style={{ display: 'grid', gridTemplateColumns: '1.3fr 0.8fr 1.2fr', gap: 8, padding: '10px 0', borderTop: `0.5px solid ${STROKE}`, fontSize: 12.5, alignItems: 'center' }}>
                <span style={{ fontWeight: 800 }}>{a}</span><span style={{ fontWeight: 600, color: INK_SOFT }}>{f}</span><span style={{ fontWeight: 700 }}>{p}</span>
              </div>
            ))}
          </Card>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8, marginTop: 14 }}>
            {[['annual', 'Annual', '£39.99 / year', '£3.33 a month · save 44%'], ['monthly', 'Monthly', '£5.99 / month', 'Cancel any time']].map(([k, l, p, sub]) => (
              <button type="button" key={k} onClick={() => setPlan(k)} aria-pressed={plan === k} style={{ all: 'unset', boxSizing: 'border-box', cursor: 'pointer', borderRadius: 16, padding: '14px 16px', background: plan === k ? INK : '#fff', color: plan === k ? '#fff' : INK, display: 'flex', alignItems: 'center', gap: 12, boxShadow: plan === k ? 'none' : `inset 0 0 0 1px ${STROKE}`, fontFamily: FONT }}>
                <span style={{ width: 20, height: 20, borderRadius: 99, border: plan === k ? '6px solid #fff' : `2px solid ${INK_DIM}`, boxSizing: 'border-box' }}/>
                <div style={{ flex: 1 }}><div style={{ fontSize: 15, fontWeight: 800 }}>{l}</div><div style={{ fontSize: 12, fontWeight: 600, opacity: 0.75 }}>{sub}</div></div>
                <span style={{ fontSize: 14, fontWeight: 800 }}>{p}</span>
              </button>
            ))}
          </div>
          <button type="button" onClick={onSubscribe} style={{ width: '100%', height: 56, borderRadius: 18, border: 'none', cursor: 'pointer', background: ACCENT, color: '#fff', fontFamily: FONT, fontSize: 15, fontWeight: 800, letterSpacing: 0.4, textTransform: 'uppercase', marginTop: 14, boxShadow: '0 10px 26px rgba(237,122,156,0.45)' }}>Start 7-day free trial</button>
          <button type="button" onClick={onSkip} style={{ width: '100%', height: 44, border: 'none', background: 'transparent', cursor: 'pointer', color: INK_SOFT, fontFamily: FONT, fontSize: 13, fontWeight: 800, marginTop: 4 }}>Continue with Free</button>
        </div>
      </Scroll>
    );
  }

  // ─── Lock-screen nudge v2: one quiet notification (Alt) ────────────────
  function NudgeV2() {
    const [answer, setAnswer] = React.useState(null);
    return (
      <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(175deg,#2a3a55 0%,#1b2740 50%,#0d1422 100%)', color: '#fff', fontFamily: FONT, display: 'flex', flexDirection: 'column' }}>
        <StatusBar time="20:35" color="#fff"/>
        <div style={{ textAlign: 'center', marginTop: 18 }}>
          <div style={{ fontSize: 15, fontWeight: 700, opacity: 0.75 }}>Tuesday 1 December</div>
          <div style={{ fontSize: 84, fontWeight: 700, letterSpacing: -3, lineHeight: 1, marginTop: 4 }}>20:35</div>
        </div>
        <div style={{ flex: 1 }}/>
        <div style={{ padding: '0 12px 120px' }}>
          {answer ? (
            <div style={{ borderRadius: 22, padding: 14, background: 'rgba(255,255,255,0.14)', fontSize: 14, fontWeight: 700, textAlign: 'center' }}>{answer === 'start' ? 'Reading · 20 min started' : 'Okay. Nothing else tonight.'}</div>
          ) : (
            <div style={{ borderRadius: 22, padding: 14, background: 'rgba(255,255,255,0.86)', backdropFilter: 'blur(20px)', WebkitBackdropFilter: 'blur(20px)', color: INK, boxShadow: '0 10px 30px rgba(0,0,0,0.3)' }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
                <div style={{ width: 34, height: 34, borderRadius: 9, background: ACCENT, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                  <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="2.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M3 18 L9 12 L13 15 L21 6"/><path d="M15 6 L21 6 L21 12"/></svg>
                </div>
                <div style={{ flex: 1 }}>
                  <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 11, fontWeight: 800, letterSpacing: 0.6, color: INK_SOFT }}><span>MOMENTUM</span><span>now</span></div>
                  <div style={{ fontSize: 15, fontWeight: 800 }}>Quiet evening at home just landed</div>
                </div>
              </div>
              <div style={{ fontSize: 13.5, fontWeight: 500, lineHeight: 1.4, color: '#3a3a3e', marginTop: 8 }}>Home, 45 minutes free, nothing after. Reading is at the top of Today.</div>
              <div style={{ display: 'flex', gap: 6, marginTop: 12 }}>
                <button type="button" onClick={() => setAnswer('start')} style={{ flex: 1, height: 38, borderRadius: 12, border: 'none', cursor: 'pointer', fontFamily: FONT, fontSize: 12.5, fontWeight: 800, background: INK, color: '#fff' }}>Start 20 min</button>
                <button type="button" onClick={() => setAnswer('no')} style={{ flex: 1, height: 38, borderRadius: 12, border: 'none', cursor: 'pointer', fontFamily: FONT, fontSize: 12.5, fontWeight: 800, background: PAPER_2, color: INK }}>Not now</button>
              </div>
            </div>
          )}
          <div style={{ textAlign: 'center', fontSize: 12, fontWeight: 600, opacity: 0.6, marginTop: 12 }}>One nudge per moment. Never a reminder you have to dismiss.</div>
        </div>
      </div>
    );
  }

  // ─── Dark mode starting point: TR's Tide and Graphite, in Glow's palette ──
  // Surfaces go dark; category gradients and the sunset accent stay as they are,
  // so goal colour reads the same in both modes.
  const DARK = {
    tide: { bg: 'linear-gradient(180deg,#0b2228 0%,#0a1a1f 55%,#081316 100%)', surf: 'rgba(255,255,255,0.07)', line: 'rgba(255,255,255,0.08)', ink: '#eaf6f6', soft: 'rgba(234,246,246,0.62)', glow: 'radial-gradient(circle at 80% 0%, rgba(111,211,216,0.28), transparent 55%)', name: 'Tide' },
    graphite: { bg: 'linear-gradient(180deg,#1b1b1e 0%,#141416 60%,#0f0f11 100%)', surf: 'rgba(255,255,255,0.06)', line: 'rgba(255,255,255,0.08)', ink: '#f2f2f4', soft: 'rgba(242,242,244,0.6)', glow: 'radial-gradient(circle at 80% 0%, rgba(237,122,156,0.18), transparent 55%)', name: 'Graphite' },
  };
  function DarkPreview({ variant = 'tide' }) {
    const D = DARK[variant], m = V3.MOMENTS[2];
    const order = m.order;
    const hero = GOALS[order[0]], ht = th(hero.cat);
    return (
      <div style={{ position: 'absolute', inset: 0, background: D.bg, color: D.ink, fontFamily: FONT, overflow: 'hidden' }}>
        <div aria-hidden="true" style={{ position: 'absolute', inset: 0, background: D.glow }}/>
        <div style={{ position: 'relative' }}><StatusBar time="17:05" color={D.ink}/></div>
        <div style={{ position: 'relative', padding: '8px 20px 0' }}>
          <span style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3, color: '#141416', background: D.ink, borderRadius: 7, padding: '4px 9px' }}>{m.type}</span>
          <div style={{ display: 'flex', alignItems: 'baseline', gap: 10, marginTop: 10 }}>
            <span style={{ fontSize: 46, fontWeight: 800, letterSpacing: -2, lineHeight: 0.95 }}>{m.when}</span>
            <span style={{ fontSize: 13, fontWeight: 800, color: D.soft }}>{m.place} · {m.weather}</span>
          </div>
          <div style={{ fontSize: 22, fontWeight: 800, letterSpacing: -0.4, marginTop: 4 }}>{m.moment}</div>
          <div style={{ display: 'flex', gap: 5, marginTop: 9 }}>{m.chips.map((c) => <span key={c} style={{ fontSize: 11, fontWeight: 700, background: D.surf, borderRadius: 99, padding: '4px 9px', boxShadow: `inset 0 0 0 0.5px ${D.line}` }}>{c}</span>)}</div>
        </div>
        <div style={{ position: 'relative', padding: '18px 16px 0' }}>
          <div style={{ borderRadius: 24, padding: 18, background: ht.grad, color: ht.ink, height: 204, boxSizing: 'border-box', display: 'flex', flexDirection: 'column', boxShadow: '0 18px 40px rgba(0,0,0,0.45)' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}><span style={{ width: 24, height: 24, borderRadius: 99, background: 'rgba(255,255,255,0.6)', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 12, fontWeight: 800 }}>1</span><Glyph cat={hero.cat} size={20} color={ht.ink}/><span style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3 }}>BEST RIGHT NOW</span></div>
            <div style={{ fontSize: 26, fontWeight: 800, letterSpacing: -0.7, marginTop: 6 }}>{hero.name}</div>
            <div style={{ flex: 1 }}/>
            <div style={{ display: 'flex', alignItems: 'flex-end', gap: 14 }}>
              <div style={{ flex: 1, fontSize: 11, fontWeight: 800 }}>{hero.done} of {hero.target} min this week</div>
              <span style={{ width: 54, height: 54, borderRadius: 99, background: ht.ink, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><svg width="18" height="18" viewBox="0 0 18 18"><path d="M5 3 L15 9 L5 15 Z" fill="#fff"/></svg></span>
            </div>
          </div>
          <div style={{ display: 'flex', gap: 10, marginTop: 10 }}>
            {order.slice(1, 3).map((id, i) => {
              const g = GOALS[id], t = th(g.cat);
              return (
                <div key={id} style={{ flex: 1, height: 118, borderRadius: 18, padding: 13, boxSizing: 'border-box', background: D.surf, boxShadow: `inset 0 0 0 0.5px ${D.line}`, display: 'flex', flexDirection: 'column' }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 7 }}><span style={{ width: 22, height: 22, borderRadius: 99, background: D.surf, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 11, fontWeight: 800 }}>{i + 2}</span><span style={{ width: 24, height: 24, borderRadius: 8, background: t.grad, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Glyph cat={g.cat} size={14} color={t.ink}/></span></div>
                  <div style={{ fontSize: 15, fontWeight: 800, marginTop: 8 }}>{g.name}</div>
                  <div style={{ fontSize: 11.5, fontWeight: 700, color: D.soft }}>{m.reason[id]}</div>
                  <div style={{ flex: 1 }}/>
                  <span style={{ alignSelf: 'flex-end', width: 36, height: 36, borderRadius: 99, background: t.grad, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><svg width="12" height="12" viewBox="0 0 18 18"><path d="M5 3 L15 9 L5 15 Z" fill={t.ink}/></svg></span>
                </div>
              );
            })}
          </div>
          <div style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1.4, color: D.soft, margin: '18px 0 10px' }}>WAITING ON A MOMENT</div>
          {order.slice(3, 5).map((id) => {
            const g = GOALS[id], t = th(g.cat);
            return (
              <div key={id} style={{ height: 58, borderRadius: 14, background: D.surf, boxShadow: `inset 0 0 0 0.5px ${D.line}`, display: 'flex', alignItems: 'center', gap: 12, padding: '0 14px', marginBottom: 8 }}>
                <span style={{ width: 32, height: 32, borderRadius: 10, background: t.grad, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Glyph cat={g.cat} size={16} color={t.ink}/></span>
                <div style={{ flex: 1 }}><div style={{ fontSize: 14.5, fontWeight: 800 }}>{g.name}</div><div style={{ fontSize: 12, fontWeight: 600, color: D.soft }}>{m.reason[id]}</div></div>
              </div>
            );
          })}
        </div>
        <div style={{ position: 'absolute', left: 14, right: 14, bottom: 22, height: 62, borderRadius: 28, background: 'rgba(40,40,44,0.6)', backdropFilter: 'blur(24px)', WebkitBackdropFilter: 'blur(24px)', boxShadow: `inset 0 0 0 0.5px ${D.line}, 0 14px 32px rgba(0,0,0,0.4)`, display: 'flex', alignItems: 'center', padding: '0 6px' }}>
          {['TODAY', 'GOALS', 'STATS', 'ME'].map((l, i) => <span key={l} style={{ flex: 1, textAlign: 'center', fontSize: 9.5, fontWeight: 800, letterSpacing: 0.5, color: i === 0 ? D.ink : D.soft, padding: '10px 0', borderRadius: 22, background: i === 0 ? D.surf : 'transparent' }}>{l}</span>)}
          <span style={{ width: 46, height: 46, borderRadius: 20, background: ACCENT, color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 22, fontWeight: 700, marginLeft: 4 }}>+</span>
        </div>
        <div style={{ position: 'absolute', top: 60, right: 18, fontSize: 10, fontWeight: 800, letterSpacing: 1.2, color: D.soft }}>DARK · {D.name.toUpperCase()}</div>
      </div>
    );
  }

  // ─── The shell ─────────────────────────────────────────────────────────
  function MomentumMainApp({ withOnboarding = true }) {
    const [stage, setStage] = React.useState(withOnboarding ? 'onboarding' : 'app');
    const [run, setRun] = React.useState(0);
    const [tab, setTab] = React.useState('today');
    const [overlay, setOverlay] = React.useState({ type: 'recap' }); // first open of the day starts with the recap
    const start = (id) => setOverlay({ type: 'session', id });
    const openGoal = (id) => setOverlay({ type: 'goal', id });
    const Onb = window.OnboardingAltApp;
    if (stage === 'onboarding') {
      return <Onb key={'ob' + run} Paywall={PaywallV2} onEnter={() => { setStage('app'); setOverlay(null); }}/>;
    }
    return (
      <div style={{ position: 'absolute', inset: 0, overflow: 'hidden', background: PAPER, fontFamily: FONT }}>
        {tab === 'today' && <window.TodayMomentApp embedded onStart={start} onOpenGoal={openGoal}/>}
        {tab === 'goals' && <GoalsTabV2 onOpen={openGoal} onStart={start}/>}
        {tab === 'stats' && <StatsV2 onReview={() => setOverlay({ type: 'review' })}/>}
        {tab === 'me' && <MeV2/>}
        <V3.TabBar4 active={tab} onTab={(k) => { setTab(k); setOverlay(null); }}/>
        {withOnboarding && (
          <button type="button" onClick={() => { setRun(run + 1); setStage('onboarding'); setTab('today'); setOverlay(null); }} style={{ position: 'absolute', top: 14, right: 64, zIndex: 25, border: 'none', borderRadius: 99, padding: '5px 9px', background: 'rgba(28,28,30,0.55)', color: '#fff', fontFamily: FONT, fontSize: 10, fontWeight: 800, cursor: 'pointer' }}>Replay onboarding</button>
        )}
        {overlay && (
          <div style={{ position: 'absolute', inset: 0, zIndex: 50, animation: 'mainIn .3s cubic-bezier(.2,.7,.3,1)' }}>
            <style>{`@keyframes mainIn { from { transform: translateY(30px); opacity: 0 } to { transform: none; opacity: 1 } }`}</style>
            {overlay.type === 'goal' && <GoalDetailV2 id={overlay.id} onBack={() => setOverlay(null)} onStart={start}/>}
            {overlay.type === 'session' && <window.NowPlayingV2App key={overlay.id} goal={sessionGoal(overlay.id)} onMinimise={() => setOverlay(null)} onStop={(secs) => setOverlay({ type: 'complete', id: overlay.id, secs })}/>}
            {overlay.type === 'complete' && <CompleteV2 id={overlay.id} secs={overlay.secs} onDone={() => setOverlay(null)}/>}
            {overlay.type === 'review' && <ReviewV2 onBack={() => setOverlay(null)}/>}
            {overlay.type === 'recap' && <RecapV2 onStart={() => setOverlay(null)} onAdjust={() => { setOverlay(null); setTab('goals'); }}/>}
          </div>
        )}
      </div>
    );
  }

  return { MomentumMainApp, PaywallV2, NudgeV2, GoalDetailV2, ReviewV2, GoalsTabV2, StatsV2, MeV2, RecapV2, DarkPreview };
})();

window.MomentumMainApp = MomentumMain.MomentumMainApp;
window.PaywallV2 = MomentumMain.PaywallV2;
window.NudgeV2 = MomentumMain.NudgeV2;
window.GoalDetailV2 = MomentumMain.GoalDetailV2;
window.ReviewV2 = MomentumMain.ReviewV2;
window.RecapV2 = MomentumMain.RecapV2;
window.StatsV2 = MomentumMain.StatsV2;
window.DarkPreview = MomentumMain.DarkPreview;

// Glow — Now playing v2
// Based on the current Glow timer sheet (big ring, last-week ghost arc + marker,
// stop / pause / add, coach line). Goals with intervals get Alt's setlist:
// the ring shrinks into a minimised progress circle in the header, and the
// interval list takes the screen — a "Now" card with the segment countdown,
// then every interval (done / now / up next). Tap the mini circle to expand
// back to the full ring; tap the list button to shrink again.
// One ring element interpolates between the two layouts (size + position).

const NowPlayingV2 = (() => {
  const { THEME, INK, PAPER, FONT, Glyph } = window.GLOW_KIT;
  const { CATS } = window.GOALS_DATA;
  const fmtSec = (s) => { s = Math.max(0, Math.round(s)); const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), x = s % 60; return h ? `${h}:${String(m).padStart(2, '0')}:${String(x).padStart(2, '0')}` : `${String(m).padStart(2, '0')}:${String(x).padStart(2, '0')}`; };
  const fmt = (m) => (m >= 60 ? `${Math.floor(m / 60)}h ${String(m % 60).padStart(2, '0')}m` : `${m}m`);

  const DEMO = {
    single: { title: 'Guitar practice', cat: 'create', target: 20, start: 7 * 60 + 12, lastWeek: 14 },
    intervals: {
      title: 'Stretching routine', cat: 'move', start: 75, lastWeek: 4,
      intervals: [
        { name: 'Warm-up', note: 'Easy march on the spot', s: 60, kind: 'rest' },
        { name: 'Hamstring', note: 'Left, then right', s: 40 },
        { name: 'Hip flexor', note: 'Lunge and hold', s: 40 },
        { name: 'Shoulders', note: 'Arm across, both sides', s: 40 },
        { name: 'Calves', note: 'Against the wall', s: 40 },
        { name: 'Lower back', note: 'Knees to chest', s: 40 },
        { name: 'Neck', note: 'Slow side tilts', s: 30 },
        { name: 'Cool-down', note: 'Breathe out longer than in', s: 60, kind: 'rest' },
      ],
    },
  };

  const IconBtn = ({ children, onClick, label, size = 60, ink, solid }) => (
    <button type="button" onClick={onClick} aria-label={label} style={{
      width: size, height: size, borderRadius: size / 2, border: 'none', cursor: 'pointer',
      background: solid ? ink : 'rgba(255,255,255,0.5)', color: solid ? '#fff' : ink,
      display: 'flex', alignItems: 'center', justifyContent: 'center',
      boxShadow: solid ? '0 12px 32px rgba(30,20,15,0.45)' : 'none', flexShrink: 0,
    }}>{children}</button>
  );

  // goal: optional override { title, cat, target, start, lastWeek, intervals? };
  // onStop(elapsedSeconds) / onMinimise: hooks for the main prototype shell.
  function NowPlayingV2App({ mode = 'single', goal: goalProp, onStop, onMinimise } = {}) {
    const goal = goalProp || DEMO[mode];
    const th = THEME[goal.cat];
    const ivs = goal.intervals || null;
    const total = ivs ? ivs.reduce((a, b) => a + b.s, 0) : goal.target * 60;
    const [elapsed, setElapsed] = React.useState(goal.start);
    const [running, setRunning] = React.useState(true);
    // intervals: open on the full ring for a beat, then shrink into the header
    const [view, setView] = React.useState('ring');
    React.useEffect(() => { if (!ivs) return; const t = setTimeout(() => setView('list'), 1400); return () => clearTimeout(t); }, []);
    React.useEffect(() => {
      if (!running) return;
      const id = setInterval(() => setElapsed((e) => Math.min(total, e + 1)), 1000);
      return () => clearInterval(id);
    }, [running, total]);

    const pct = Math.min(1, elapsed / total);
    const lwPct = Math.min(1, (goal.lastWeek * 60) / total);
    const deltaMin = Math.round(elapsed / 60 - goal.lastWeek);
    const ahead = deltaMin >= 0;

    // current interval
    let seg = null, segIdx = -1, segStart = 0;
    if (ivs) {
      let acc = 0;
      for (let i = 0; i < ivs.length; i++) { if (elapsed < acc + ivs[i].s || i === ivs.length - 1) { segIdx = i; segStart = acc; break; } acc += ivs[i].s; }
      seg = ivs[segIdx];
    }
    const segLeft = seg ? segStart + seg.s - elapsed : 0;
    const segPct = seg ? Math.min(1, (elapsed - segStart) / seg.s) : 0;
    const skip = () => { if (!ivs) return; const next = segStart + seg.s; setElapsed(Math.min(total, next)); };
    const work = ivs ? ivs.filter((x) => x.kind !== 'rest') : [];
    const workIdx = seg && seg.kind !== 'rest' ? work.indexOf(seg) : -1;

    const list = view === 'list';
    // ring geometry: full (centered) vs minimised (header, left)
    const R = list ? { left: 22, top: 58, size: 64 } : { left: 195 - 140, top: 196, size: 280 };
    const C = 2 * Math.PI * 120;
    const lwAng = (lwPct * 360 - 90) * Math.PI / 180;
    const ease = 'cubic-bezier(.3,.9,.3,1)';

    return (
      <div style={{ position: 'absolute', inset: 0, background: th.grad, color: th.ink, fontFamily: FONT, overflow: 'hidden', WebkitFontSmoothing: 'antialiased' }}>
        <style>{`@keyframes npIn { from { opacity: 0; transform: translateY(14px) } to { opacity: 1; transform: none } }`}</style>

        {/* header row: minimise · category · list/ring toggle */}
        <div style={{ position: 'absolute', left: 22, right: 22, top: 58, height: 40, display: 'flex', alignItems: 'center', justifyContent: 'space-between', opacity: list ? 0 : 1, transition: 'opacity .3s', pointerEvents: list ? 'none' : 'auto' }}>
          <IconBtn size={40} ink={th.ink} label="Minimise" onClick={onMinimise}><svg width="16" height="3" viewBox="0 0 16 3" fill="currentColor"><rect width="16" height="3" rx="1.5"/></svg></IconBtn>
          <div style={{ fontSize: 11, fontWeight: 800, opacity: 0.75, letterSpacing: 1.4, textTransform: 'uppercase' }}>{CATS[goal.cat].name}</div>
          {ivs
            ? <IconBtn size={40} ink={th.ink} label="Show intervals" onClick={() => setView('list')}><svg width="16" height="14" viewBox="0 0 16 14" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="M5 2 H15 M5 7 H15 M5 12 H15"/><circle cx="1.5" cy="2" r="1" fill="currentColor"/><circle cx="1.5" cy="7" r="1" fill="currentColor"/><circle cx="1.5" cy="12" r="1" fill="currentColor"/></svg></IconBtn>
            : <div style={{ width: 40 }}/>}
        </div>

        {/* full-view title */}
        <div style={{ position: 'absolute', left: 26, right: 26, top: 112, textAlign: 'center', opacity: list ? 0 : 1, transform: list ? 'translateY(-10px)' : 'none', transition: `opacity .3s, transform .5s ${ease}`, pointerEvents: 'none' }}>
          <div style={{ fontSize: 26, fontWeight: 800, letterSpacing: -0.6, lineHeight: 1.15 }}>{goal.title}</div>
          <div style={{ fontSize: 11, fontWeight: 800, opacity: 0.7, marginTop: 6, letterSpacing: 1.4, textTransform: 'uppercase' }}>
            {ivs ? `${work.length} stretches · ${fmtSec(total)}` : `Target ${fmt(goal.target)}`}
          </div>
        </div>

        {/* minimised-view title, beside the small ring */}
        <div style={{ position: 'absolute', left: 100, right: 22, top: 60, height: 60, display: 'flex', alignItems: 'center', gap: 10, opacity: list ? 1 : 0, transform: list ? 'none' : 'translateX(20px)', transition: `opacity .35s .15s, transform .5s ${ease}`, pointerEvents: list ? 'auto' : 'none' }}>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontSize: 10.5, fontWeight: 800, opacity: 0.7, letterSpacing: 1.3, textTransform: 'uppercase' }}>{CATS[goal.cat].name} · {Math.round(pct * 100)}%</div>
            <div style={{ fontSize: 19, fontWeight: 800, letterSpacing: -0.4, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{goal.title}</div>
          </div>
        </div>

        {/* Screen Time: paired apps open for exactly as long as this session */}
        {goal.unlocks && (
          <div style={{ position: 'absolute', left: 0, right: 0, top: list ? 'auto' : 166, bottom: list ? 150 : 'auto', display: 'flex', justifyContent: 'center', zIndex: 4, pointerEvents: 'none', transition: 'top .6s, bottom .6s' }}>
            <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, fontSize: 11.5, fontWeight: 800, background: 'rgba(255,255,255,0.7)', color: th.ink, borderRadius: 99, padding: '5px 11px' }}>
              <svg width="12" height="12" viewBox="0 0 16 16" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden="true"><rect x="3" y="7" width="10" height="7" rx="2"/><path d="M5.5 7 V5 a2.5 2.5 0 0 1 4.6-1.4"/></svg>
              {running ? `${goal.unlocks.join(' & ')} unlocked until you finish` : `${goal.unlocks.join(' & ')} lock again if paused 2 min`}
            </span>
          </div>
        )}

        {/* the ring — one element, interpolates between full and minimised */}
        <button type="button" onClick={() => ivs && setView(list ? 'ring' : 'list')} aria-label={list ? 'Expand timer' : ivs ? 'Show intervals' : `Elapsed ${fmtSec(elapsed)}`}
          style={{ all: 'unset', cursor: ivs ? 'pointer' : 'default', position: 'absolute', left: R.left, top: R.top, width: R.size, height: R.size, transition: `left .6s ${ease}, top .6s ${ease}, width .6s ${ease}, height .6s ${ease}`, zIndex: 3 }}>
          <svg width="100%" height="100%" viewBox="0 0 280 280" aria-hidden="true" style={{ position: 'absolute', inset: 0, transform: 'rotate(-90deg)', overflow: 'visible' }}>
            <circle cx="140" cy="140" r="120" fill={list ? 'rgba(255,255,255,0.35)' : 'none'} stroke="rgba(255,255,255,0.4)" strokeWidth={list ? 22 : 12} style={{ transition: 'stroke-width .6s, fill .4s' }}/>
            <circle cx="140" cy="140" r="120" fill="none" stroke={th.ink} strokeOpacity="0.22" strokeWidth={list ? 22 : 12} strokeLinecap="round" strokeDasharray={C} strokeDashoffset={C * (1 - lwPct)} style={{ transition: 'stroke-width .6s' }}/>
            <circle cx="140" cy="140" r="120" fill="none" stroke={th.ink} strokeWidth={list ? 22 : 12} strokeLinecap="round" strokeDasharray={C} strokeDashoffset={C * (1 - pct)} style={{ transition: 'stroke-dashoffset .4s, stroke-width .6s' }}/>
          </svg>
          {lwPct < 0.99 && !list && (
            <span aria-hidden="true" style={{ position: 'absolute', left: `${50 + 42.86 * Math.cos(lwAng)}%`, top: `${50 + 42.86 * Math.sin(lwAng)}%`, transform: 'translate(-50%,-50%)', width: 15, height: 15, borderRadius: 8, background: th.ink, border: '3px solid rgba(255,255,255,0.92)', boxShadow: '0 1px 5px rgba(0,0,0,0.22)', boxSizing: 'border-box' }}/>
          )}
          {/* full-ring centre */}
          <div style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', opacity: list ? 0 : 1, transition: 'opacity .25s' }}>
            <div style={{ fontSize: 56, fontWeight: 800, letterSpacing: -2, fontVariantNumeric: 'tabular-nums', lineHeight: 1 }}>{fmtSec(elapsed)}</div>
            <div style={{ fontSize: 11, opacity: 0.75, marginTop: 8, fontWeight: 800, letterSpacing: 1.4, textTransform: 'uppercase' }}>{Math.round(pct * 100)}% complete</div>
            <div style={{ marginTop: 11, display: 'inline-flex', alignItems: 'center', gap: 6, background: 'rgba(255,255,255,0.55)', padding: '5px 12px', borderRadius: 999, fontSize: 11, fontWeight: 800 }}>
              <svg width="9" height="9" viewBox="0 0 10 10" fill="currentColor" aria-hidden="true" style={{ transform: ahead ? 'none' : 'rotate(180deg)' }}><path d="M5 1 L9 7.5 L1 7.5 Z"/></svg>
              {ahead ? `${deltaMin} min past last Tue` : `${Math.abs(deltaMin)} min to last Tue`}
            </div>
          </div>
          {/* mini-ring centre */}
          <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', opacity: list ? 1 : 0, transition: 'opacity .3s .2s', fontSize: 12.5, fontWeight: 800, fontVariantNumeric: 'tabular-nums' }}>{fmtSec(elapsed)}</div>
        </button>

        {/* interval setlist (Alt) */}
        {ivs && (
          <div style={{ position: 'absolute', left: 0, right: 0, top: 136, bottom: 176, opacity: list ? 1 : 0, transform: list ? 'none' : 'translateY(40px)', transition: `opacity .35s ${list ? '.2s' : '0s'}, transform .6s ${ease}`, pointerEvents: list ? 'auto' : 'none' }}>
            <div style={{ margin: '0 18px', borderRadius: 22, padding: '16px 18px', background: 'rgba(255,255,255,0.72)', color: INK }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline' }}>
                <span style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3, color: th.ink }}>NOW{workIdx >= 0 ? ` · ${workIdx + 1} OF ${work.length}` : ''}</span>
                <span style={{ fontSize: 11.5, fontWeight: 800, color: th.ink, opacity: 0.8 }}>Next: {ivs[segIdx + 1] ? ivs[segIdx + 1].name : 'Done'}</span>
              </div>
              <div style={{ display: 'flex', alignItems: 'flex-end', justifyContent: 'space-between', marginTop: 4 }}>
                <div style={{ minWidth: 0 }}>
                  <div key={segIdx} style={{ fontSize: 28, fontWeight: 800, letterSpacing: -0.7, animation: 'npIn .35s ease both' }}>{seg.name}</div>
                  <div style={{ fontSize: 13, fontWeight: 600, color: '#3a3a3e' }}>{seg.note}</div>
                </div>
                <div style={{ fontSize: 40, fontWeight: 800, letterSpacing: -1.5, fontVariantNumeric: 'tabular-nums', color: th.ink, lineHeight: 1 }}>{fmtSec(segLeft)}</div>
              </div>
              <div style={{ height: 6, borderRadius: 3, background: 'rgba(28,28,30,0.08)', marginTop: 12, overflow: 'hidden' }}>
                <div style={{ width: `${segPct * 100}%`, height: '100%', background: th.ink, borderRadius: 3, transition: 'width 1s linear' }}/>
              </div>
            </div>
            <div onWheel={(e) => e.stopPropagation()} style={{ position: 'absolute', left: 0, right: 0, top: 146, bottom: 0, overflowY: 'auto', padding: '4px 18px 10px' }}>
              {ivs.map((iv, i) => {
                const done = i < segIdx, now = i === segIdx;
                return (
                  <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '10px 12px', borderRadius: 14, background: now ? 'rgba(255,255,255,0.55)' : 'transparent', opacity: done ? 0.55 : 1, transition: 'background .3s, opacity .3s' }}>
                    <span style={{ width: 22, height: 22, borderRadius: 99, flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 11, fontWeight: 800, background: done ? th.ink : now ? '#fff' : 'rgba(255,255,255,0.4)', color: done ? '#fff' : th.ink }}>
                      {done ? '✓' : iv.kind === 'rest' ? '·' : work.indexOf(iv) + 1}
                    </span>
                    <span style={{ flex: 1, fontSize: 14.5, fontWeight: now ? 800 : 700, textDecoration: done ? 'line-through' : 'none' }}>{iv.name}</span>
                    <span style={{ fontSize: 12.5, fontWeight: 800, fontVariantNumeric: 'tabular-nums', opacity: 0.8 }}>{now ? `${fmtSec(segLeft)} left` : `${iv.s}s`}</span>
                  </div>
                );
              })}
            </div>
          </div>
        )}

        {/* controls — same as current; with intervals, + becomes skip */}
        <div style={{ position: 'absolute', left: 0, right: 0, bottom: list ? 54 : 104, display: 'flex', flexDirection: 'column', alignItems: 'center', transition: `bottom .6s ${ease}` }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 22 }}>
            <IconBtn ink={th.ink} label="Stop" onClick={() => onStop && onStop(elapsed)}><svg width="20" height="20" viewBox="0 0 20 20" fill="currentColor"><rect x="3" y="3" width="14" height="14" rx="2"/></svg></IconBtn>
            <IconBtn size={list ? 76 : 90} ink={th.ink} solid label={running ? 'Pause' : 'Resume'} onClick={() => setRunning(!running)}>
              {running
                ? <svg width="28" height="28" viewBox="0 0 28 28" fill="currentColor"><rect x="6" y="4" width="6" height="20" rx="1.6"/><rect x="16" y="4" width="6" height="20" rx="1.6"/></svg>
                : <svg width="30" height="32" viewBox="0 0 30 32" fill="currentColor" style={{ marginLeft: 4 }}><path d="M3 1 L27 16 L3 31 Z"/></svg>}
            </IconBtn>
            {ivs
              ? <IconBtn ink={th.ink} label="Skip to next interval" onClick={skip}><svg width="22" height="22" viewBox="0 0 22 22" fill="currentColor"><path d="M4 4 L14 11 L4 18 Z"/><rect x="15" y="4" width="3" height="14" rx="1"/></svg></IconBtn>
              : <IconBtn ink={th.ink} label="Add time"><svg width="22" height="22" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round"><path d="M11 4 L11 18 M4 11 L18 11"/></svg></IconBtn>}
          </div>
          {!list && (
            <div style={{ fontSize: 12, fontWeight: 700, opacity: 0.75, marginTop: 24, textAlign: 'center', maxWidth: 280, lineHeight: 1.5 }}>
              {ivs ? 'Each stretch counts down on its own. Tap the list to see what’s next.' : 'Lock in. The next stretch is yours — phone face down, breathing slow.'}
            </div>
          )}
        </div>
      </div>
    );
  }

  return { App: NowPlayingV2App };
})();

window.NowPlayingV2App = NowPlayingV2.App;

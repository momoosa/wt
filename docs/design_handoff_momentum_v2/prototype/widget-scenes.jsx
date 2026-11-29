// Glow — Live Activity + device scenes for the widget gallery.
// Live Activity (active focus session): Dynamic Island compact / minimal /
// expanded, plus the Lock-Screen card presentation. Plus composed scenes
// that place the widgets on a real Home Screen, Lock Screen, and the
// Dynamic Island, so the set reads as shipping product, not floating cards.

const GlowLive = (() => {
  const { THEME, ACCENT, INK, INK_SOFT, PAPER, PAPER_2, FONT, CATS, Glyph, Flame } = window.GLOW_KIT;
  const { GOALS, fmt } = window.GLOW_KIT ? window.GOALS_DATA : {};
  const W = window.GlowWidgets;
  const G = (id) => GOALS.find((g) => g.id === id);

  // Active session used across the Live Activity surfaces.
  const SESSION = { id: 'g1', elapsed: '34:48', remaining: '55 min left', pct: 0.39, target: 90 };

  // ─── Dynamic Island · minimal (single app) ─────────────────────────────
  const DIMinimal = () => {
    const g = G(SESSION.id); const th = THEME[g.cat];
    return (
      <div style={{ width: 37, height: 37, borderRadius: 19, background: '#000', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
        <W.Ring pct={SESSION.pct} size={30} stroke={3.5} color={th.grad ? '#FF9D8E' : '#fff'} track="rgba(255,255,255,0.22)">
          <Glyph cat={g.cat} size={13} color="#fff"/>
        </W.Ring>
      </div>
    );
  };

  // ─── Dynamic Island · compact (around the camera) ──────────────────────
  const DICompact = () => {
    const g = G(SESSION.id); const th = THEME[g.cat];
    return (
      <div style={{ display: 'flex', alignItems: 'center', gap: 122, background: '#000', borderRadius: 22, height: 37, padding: '0 13px' }}>
        <span style={{ display: 'flex', alignItems: 'center' }}>
          <W.Ring pct={SESSION.pct} size={26} stroke={3.2} color="#FF9D8E" track="rgba(255,255,255,0.22)">
            <Glyph cat={g.cat} size={11} color="#fff"/>
          </W.Ring>
        </span>
        <span style={{ fontFamily: FONT, fontSize: 15, fontWeight: 800, color: '#FF9D8E', fontVariantNumeric: 'tabular-nums', letterSpacing: -0.3 }}>{SESSION.elapsed}</span>
      </div>
    );
  };

  // ─── Dynamic Island · expanded (long-press) ────────────────────────────
  const DIExpanded = () => {
    const g = G(SESSION.id); const th = THEME[g.cat];
    return (
      <div style={{ width: '100%', maxWidth: 372, borderRadius: 38, background: '#000', padding: '18px 20px 18px', boxSizing: 'border-box', fontFamily: FONT, color: '#fff' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
          <W.Ring pct={SESSION.pct} size={62} stroke={6} color="#FF9D8E" track="rgba(255,255,255,0.18)">
            <Glyph cat={g.cat} size={24} color="#fff"/>
          </W.Ring>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontSize: 10, fontWeight: 800, letterSpacing: 0.8, textTransform: 'uppercase', color: 'rgba(255,255,255,0.55)' }}>Focusing · Momentum</div>
            <div style={{ fontSize: 18, fontWeight: 800, letterSpacing: -0.4, lineHeight: 1.1, marginTop: 2 }}>{g.title}</div>
            <div style={{ fontSize: 12.5, fontWeight: 700, color: 'rgba(255,255,255,0.6)', marginTop: 3 }}>{SESSION.remaining} · target {fmt(SESSION.target)}</div>
          </div>
          <div style={{ textAlign: 'right' }}>
            <div style={{ fontSize: 26, fontWeight: 800, color: '#FF9D8E', fontVariantNumeric: 'tabular-nums', letterSpacing: -1 }}>{SESSION.elapsed}</div>
            <div style={{ fontSize: 9.5, fontWeight: 800, letterSpacing: 0.8, textTransform: 'uppercase', color: 'rgba(255,255,255,0.45)', marginTop: 1 }}>elapsed</div>
          </div>
        </div>
        <div style={{ display: 'flex', gap: 10, marginTop: 16 }}>
          <button style={{ flex: 1, height: 44, borderRadius: 13, border: 'none', cursor: 'pointer', fontFamily: FONT, background: 'rgba(255,255,255,0.14)', color: '#fff', fontSize: 13, fontWeight: 800, letterSpacing: 0.3, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7 }}>
            <svg width="12" height="13" viewBox="0 0 12 13" fill="currentColor"><rect x="1.5" y="1" width="3" height="11" rx="1"/><rect x="7.5" y="1" width="3" height="11" rx="1"/></svg>Pause
          </button>
          <button style={{ flex: 1, height: 44, borderRadius: 13, border: 'none', cursor: 'pointer', fontFamily: FONT, background: ACCENT, color: '#fff', fontSize: 13, fontWeight: 800, letterSpacing: 0.3, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7 }}>
            <svg width="13" height="13" viewBox="0 0 14 14" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M2.5 7.5 L6 11 L11.5 3.5"/></svg>End session
          </button>
        </div>
      </div>
    );
  };

  // ─── Live Activity · Lock-Screen card ──────────────────────────────────
  const LockCard = () => {
    const g = G(SESSION.id); const th = THEME[g.cat];
    return (
      <div style={{ width: '100%', borderRadius: 24, overflow: 'hidden', position: 'relative', fontFamily: FONT, background: 'rgba(255,255,255,0.16)', backdropFilter: 'blur(30px) saturate(160%)', WebkitBackdropFilter: 'blur(30px) saturate(160%)', border: '0.5px solid rgba(255,255,255,0.22)', boxShadow: '0 12px 40px rgba(0,0,0,0.3)' }}>
        <div style={{ position: 'absolute', top: 0, left: 0, right: 0, height: 80, background: th.grad, opacity: 0.22, pointerEvents: 'none' }}/>
        <div style={{ position: 'relative', padding: '15px 16px 16px' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 9, marginBottom: 13 }}>
            <span style={{ width: 22, height: 22, borderRadius: 7, background: ACCENT, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="2.8" strokeLinecap="round" strokeLinejoin="round"><path d="M3 18 L9 12 L13 15 L21 6"/><path d="M15 6 L21 6 L21 12"/></svg>
            </span>
            <span style={{ fontSize: 11, fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: '#fff' }}>Momentum · Focusing</span>
            <span style={{ marginLeft: 'auto', display: 'inline-flex', alignItems: 'center', gap: 5, fontSize: 11, fontWeight: 700, color: 'rgba(255,255,255,0.7)' }}>
              <span style={{ width: 6, height: 6, borderRadius: 3, background: '#7AD9A8' }}/>Live
            </span>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 15 }}>
            <W.Ring pct={SESSION.pct} size={66} stroke={7} color="#fff" track="rgba(255,255,255,0.25)">
              <Glyph cat={g.cat} size={26} color="#fff"/>
            </W.Ring>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 19, fontWeight: 800, color: '#fff', letterSpacing: -0.4, lineHeight: 1.08, textWrap: 'balance' }}>{g.title}</div>
              <div style={{ fontSize: 12.5, fontWeight: 700, color: 'rgba(255,255,255,0.75)', marginTop: 4 }}>{SESSION.remaining} · target {fmt(SESSION.target)}</div>
            </div>
            <div style={{ textAlign: 'right', flexShrink: 0 }}>
              <div style={{ fontSize: 30, fontWeight: 800, color: '#fff', fontVariantNumeric: 'tabular-nums', letterSpacing: -1.2, lineHeight: 1 }}>{SESSION.elapsed}</div>
              <div style={{ fontSize: 9, fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: 'rgba(255,255,255,0.55)', marginTop: 3 }}>elapsed</div>
            </div>
          </div>
        </div>
      </div>
    );
  };

  return { DIMinimal, DICompact, DIExpanded, LockCard, SESSION };
})();

window.GlowLive = GlowLive;

// ════════════════════════════════════════════════════════════════════════
//  Composed device scenes
// ════════════════════════════════════════════════════════════════════════
const GlowWidgetScenes = (() => {
  const { THEME, ACCENT, INK, INK_SOFT, PAPER, PAPER_2, FONT, Glyph, Flame } = window.GLOW_KIT;
  const W = window.GlowWidgets;
  const L = window.GlowLive;

  const HOME_WALL = 'linear-gradient(165deg, #FCE7D6 0%, #F6D9E6 38%, #E3D6F4 70%, #D2E2F2 100%)';
  const LOCK_WALL = 'linear-gradient(180deg, #221A30 0%, #4A2E4E 40%, #9A5566 74%, #E0936A 100%)';

  // Generic abstract app icon (no real brands) — keeps the home screen
  // believable while the Glow widgets stay the focus.
  const AppIcon = ({ grad, glyph, label }) => (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 5, width: 62 }}>
      <div style={{ width: 58, height: 58, borderRadius: 15, background: grad, display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 4px 10px rgba(40,30,25,0.12)' }}>{glyph}</div>
      <span style={{ fontSize: 11, fontWeight: 600, color: 'rgba(40,30,40,0.78)', textShadow: '0 1px 2px rgba(255,255,255,0.4)' }}>{label}</span>
    </div>
  );
  const ic = (d, sw = 2) => <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth={sw} strokeLinecap="round" strokeLinejoin="round">{d}</svg>;
  const ICONS = [
    { grad: 'linear-gradient(135deg,#7AC0F0,#4A86D8)', g: ic(<><rect x="4" y="5" width="16" height="14" rx="2"/><path d="M4 9 H20 M8 3 V7 M16 3 V7"/></>), label: 'Calendar' },
    { grad: 'linear-gradient(135deg,#9BE0B4,#5FC2D0)', g: ic(<><path d="M5 14 a7 7 0 0 1 14 0"/><path d="M12 3 V5 M3 14 H5 M19 14 H21"/><path d="M12 14 L15 10"/></>), label: 'Weather' },
    { grad: 'linear-gradient(135deg,#FFB37C,#F0846F)', g: ic(<><circle cx="12" cy="12" r="8"/><path d="M12 8 V12 L15 14"/></>), label: 'Clock' },
    { grad: 'linear-gradient(135deg,#C9A0F0,#9A7CE0)', g: ic(<><path d="M5 4 h14 v16 l-7 -4 l-7 4 Z"/></>), label: 'Notes' },
    { grad: 'linear-gradient(135deg,#F09AC0,#E06FA0)', g: ic(<><path d="M12 21 C 5 15 3 10 6 6 a4 4 0 0 1 6 1 a4 4 0 0 1 6 -1 c 3 4 1 9 -6 15 Z"/></>), label: 'Health' },
    { grad: 'linear-gradient(135deg,#9DAEF5,#7C84E8)', g: ic(<><rect x="4" y="4" width="16" height="16" rx="3"/><path d="M9 9 h6 M9 13 h6"/></>), label: 'Messages' },
    { grad: 'linear-gradient(135deg,#FFD27C,#F0A85F)', g: ic(<><circle cx="12" cy="10" r="3"/><path d="M5 20 a7 7 0 0 1 14 0"/></>), label: 'Profile' },
    { grad: 'linear-gradient(135deg,#8FD9C4,#5FB8A0)', g: ic(<><path d="M4 18 L9 11 L13 14 L20 6"/></>), label: 'Stocks' },
  ];

  const StatusBarLight = ({ time = '9:41', dark = false }) => (
    <div style={{ height: 54, padding: '18px 28px 0', display: 'flex', justifyContent: 'space-between', alignItems: 'center', color: dark ? INK : '#fff', fontFamily: FONT, fontSize: 15, fontWeight: 800, fontVariantNumeric: 'tabular-nums' }}>
      <span>{time}</span>
      <span style={{ display: 'flex', gap: 6, alignItems: 'center' }}>
        <svg width="17" height="11" viewBox="0 0 17 11" fill="currentColor"><rect x="0" y="6" width="3" height="5" rx="0.7"/><rect x="4.5" y="4" width="3" height="7" rx="0.7"/><rect x="9" y="2" width="3" height="9" rx="0.7"/><rect x="13.5" y="0" width="3" height="11" rx="0.7"/></svg>
        <svg width="15" height="11" viewBox="0 0 15 11" fill="currentColor"><path d="M7.5 3.4 a8 8 0 0 1 5.3 2 l1.4 -1.5 a10 10 0 0 0 -13.4 0 l1.4 1.5 a8 8 0 0 1 5.3 -2 Z M7.5 9 a1.5 1.5 0 1 0 0 -3 a1.5 1.5 0 0 0 0 3 Z"/></svg>
        <svg width="24" height="12" viewBox="0 0 24 12" fill="none"><rect x="0.5" y="0.5" width="21" height="11" rx="3" stroke="currentColor"/><rect x="2" y="2" width="18" height="8" rx="1.5" fill="currentColor"/></svg>
      </span>
    </div>
  );

  // ─── HOME SCREEN · small + medium widgets ──────────────────────────────
  const HomeScreenMixed = () => (
    <div style={{ width: '100%', height: '100%', background: HOME_WALL, fontFamily: FONT, position: 'relative', overflow: 'hidden' }}>
      <StatusBarLight time="9:41" dark/>
      <div style={{ padding: '14px 26px 0', display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 18 }}>
        <W.MediumPlan/>
        <div style={{ display: 'flex', gap: 16 }}>
          <W.SmallNext/>
          <W.SmallStreak/>
        </div>
        {/* one row of app icons */}
        <div style={{ display: 'flex', gap: 14, marginTop: 4 }}>
          {ICONS.slice(0, 4).map((a, i) => <AppIcon key={i} grad={a.grad} glyph={a.g} label={a.label}/>)}
        </div>
        <div style={{ display: 'flex', gap: 14 }}>
          {ICONS.slice(4, 8).map((a, i) => <AppIcon key={i} grad={a.grad} glyph={a.g} label={a.label}/>)}
        </div>
      </div>
      {/* page dots */}
      <div style={{ position: 'absolute', bottom: 104, left: '50%', transform: 'translateX(-50%)', display: 'flex', gap: 7 }}>
        {[0, 1, 2].map((i) => <span key={i} style={{ width: 6, height: 6, borderRadius: 3, background: i === 0 ? 'rgba(40,30,40,0.8)' : 'rgba(40,30,40,0.28)' }}/>)}
      </div>
      {/* dock */}
      <div style={{ position: 'absolute', bottom: 22, left: 14, right: 14, height: 78, borderRadius: 30, background: 'rgba(255,255,255,0.32)', backdropFilter: 'blur(20px)', WebkitBackdropFilter: 'blur(20px)', display: 'flex', alignItems: 'center', justifyContent: 'space-around', padding: '0 14px' }}>
        {[ICONS[2], ICONS[5], ICONS[1], { grad: ACCENT, g: ic(<><path d="M3 18 L9 12 L13 15 L21 6"/><path d="M15 6 L21 6 L21 12"/></>, 2.6), label: '' }].map((a, i) => (
          <div key={i} style={{ width: 58, height: 58, borderRadius: 15, background: a.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 4px 10px rgba(40,30,25,0.12)' }}>{a.g}</div>
        ))}
      </div>
    </div>
  );

  // ─── HOME SCREEN · large widget ────────────────────────────────────────
  const HomeScreenLarge = () => (
    <div style={{ width: '100%', height: '100%', background: HOME_WALL, fontFamily: FONT, position: 'relative', overflow: 'hidden' }}>
      <StatusBarLight time="9:41" dark/>
      <div style={{ padding: '14px 26px 0', display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 18 }}>
        <W.LargeTimeline/>
        <div style={{ display: 'flex', gap: 14, marginTop: 2 }}>
          {ICONS.slice(0, 4).map((a, i) => <AppIcon key={i} grad={a.grad} glyph={a.g} label={a.label}/>)}
        </div>
      </div>
      <div style={{ position: 'absolute', bottom: 22, left: 14, right: 14, height: 78, borderRadius: 30, background: 'rgba(255,255,255,0.32)', backdropFilter: 'blur(20px)', WebkitBackdropFilter: 'blur(20px)', display: 'flex', alignItems: 'center', justifyContent: 'space-around', padding: '0 14px' }}>
        {[ICONS[2], ICONS[5], ICONS[1], { grad: ACCENT, g: ic(<><path d="M3 18 L9 12 L13 15 L21 6"/><path d="M15 6 L21 6 L21 12"/></>, 2.6) }].map((a, i) => (
          <div key={i} style={{ width: 58, height: 58, borderRadius: 15, background: a.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 4px 10px rgba(40,30,25,0.12)' }}>{a.g}</div>
        ))}
      </div>
    </div>
  );

  // ─── HOME SCREEN · Top 3 hero widget ───────────────────────────────────
  const HomeScreenTop3 = () => (
    <div style={{ width: '100%', height: '100%', background: HOME_WALL, fontFamily: FONT, position: 'relative', overflow: 'hidden' }}>
      <StatusBarLight time="9:41" dark/>
      <div style={{ padding: '14px 26px 0', display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 18 }}>
        <W.LargeTop3/>
        <div style={{ display: 'flex', gap: 14, marginTop: 2 }}>
          {ICONS.slice(0, 4).map((a, i) => <AppIcon key={i} grad={a.grad} glyph={a.g} label={a.label}/>)}
        </div>
      </div>
      <div style={{ position: 'absolute', bottom: 22, left: 14, right: 14, height: 78, borderRadius: 30, background: 'rgba(255,255,255,0.32)', backdropFilter: 'blur(20px)', WebkitBackdropFilter: 'blur(20px)', display: 'flex', alignItems: 'center', justifyContent: 'space-around', padding: '0 14px' }}>
        {[ICONS[2], ICONS[5], ICONS[1], { grad: ACCENT, g: ic(<><path d="M3 18 L9 12 L13 15 L21 6"/><path d="M15 6 L21 6 L21 12"/></>, 2.6) }].map((a, i) => (
          <div key={i} style={{ width: 58, height: 58, borderRadius: 15, background: a.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 4px 10px rgba(40,30,25,0.12)' }}>{a.g}</div>
        ))}
      </div>
    </div>
  );

  // ─── LOCK SCREEN · complications + Live Activity ───────────────────────
  const LockScreen = () => (
    <div style={{ width: '100%', height: '100%', background: LOCK_WALL, fontFamily: FONT, position: 'relative', overflow: 'hidden' }}>
      <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(180deg, rgba(0,0,0,0.25) 0%, rgba(0,0,0,0) 20%, rgba(0,0,0,0) 55%, rgba(0,0,0,0.35) 100%)', pointerEvents: 'none' }}/>
      <StatusBarLight time="2:48"/>
      {/* clock cluster */}
      <div style={{ position: 'relative', textAlign: 'center', paddingTop: 16, color: '#fff' }}>
        {/* inline complication */}
        <div style={{ marginBottom: 8 }}><W.LockInline/></div>
        <div style={{ fontSize: 76, fontWeight: 700, letterSpacing: -3, lineHeight: 0.96, fontVariantNumeric: 'tabular-nums' }}>2:48</div>
        {/* widget row below time */}
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 16, marginTop: 18 }}>
          <W.LockCircular kind="ring"/>
          <div style={{ padding: '0 4px' }}><W.LockRect/></div>
          <W.LockCircular kind="streak"/>
        </div>
      </div>
      {/* Live Activity banner */}
      <div style={{ position: 'absolute', left: 14, right: 14, bottom: 96 }}>
        <L.LockCard/>
      </div>
      {/* flashlight / camera affordances */}
      <div style={{ position: 'absolute', left: 0, right: 0, bottom: 30, display: 'flex', justifyContent: 'space-between', padding: '0 38px' }}>
        {[
          <svg key="t" width="18" height="18" viewBox="0 0 18 18" fill="#fff" opacity="0.92"><path d="M7 1 h4 v3 a3 3 0 0 1 -1 2 v3 h-2 v-3 a3 3 0 0 1 -1 -2 Z M8 11 h2 l-0.5 5 h-1 Z"/></svg>,
          <svg key="c" width="20" height="18" viewBox="0 0 20 18" fill="none" stroke="#fff" strokeWidth="1.6" opacity="0.92"><path d="M2 5 h3 l1.5 -2 h7 L16 5 h2 a1 1 0 0 1 1 1 v8 a1 1 0 0 1 -1 1 H2 a1 1 0 0 1 -1 -1 V6 a1 1 0 0 1 1 -1 Z"/><circle cx="10" cy="9.5" r="3.2"/></svg>,
        ].map((icn, i) => (
          <div key={i} style={{ width: 48, height: 48, borderRadius: 24, background: 'rgba(0,0,0,0.28)', backdropFilter: 'blur(10px)', WebkitBackdropFilter: 'blur(10px)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>{icn}</div>
        ))}
      </div>
    </div>
  );

  // ─── DYNAMIC ISLAND · states on a home-screen top ──────────────────────
  const DynamicIslandStates = () => {
    const Label = ({ children }) => <div style={{ fontSize: 11, fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: INK_SOFT, fontFamily: FONT }}>{children}</div>;
    return (
      <div style={{ width: '100%', height: '100%', background: PAPER, fontFamily: FONT, padding: '34px 30px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: 30 }}>
        <div>
          <div style={{ fontSize: 22, fontWeight: 800, color: INK, letterSpacing: -0.5 }}>Live Activity</div>
          <div style={{ fontSize: 13, fontWeight: 600, color: INK_SOFT, marginTop: 2 }}>An active focus session, in the Dynamic Island</div>
        </div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 9 }}>
          <Label>Compact</Label>
          <div style={{ display: 'flex', justifyContent: 'center' }}><L.DICompact/></div>
        </div>

        <div style={{ display: 'flex', gap: 40 }}>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 9, alignItems: 'flex-start' }}>
            <Label>Minimal</Label>
            <L.DIMinimal/>
          </div>
          <div style={{ flex: 1, display: 'flex', flexDirection: 'column', gap: 9 }}>
            <Label>Attached app</Label>
            <div style={{ fontSize: 12.5, fontWeight: 600, color: INK_SOFT, lineHeight: 1.5 }}>The pill shows the session ring + live timer at a glance, anywhere in iOS.</div>
          </div>
        </div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 9 }}>
          <Label>Expanded · long-press</Label>
          <L.DIExpanded/>
        </div>
      </div>
    );
  };

  // ─── WIDGET GALLERY · isolated, true size ──────────────────────────────
  const Card = ({ title, sub, children, w }) => (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12, width: w }}>
      <div style={{ display: 'flex', justifycontent: 'center' }}>{children}</div>
      <div>
        <div style={{ fontSize: 13, fontWeight: 800, color: INK, letterSpacing: -0.2 }}>{title}</div>
        <div style={{ fontSize: 11.5, fontWeight: 600, color: INK_SOFT, marginTop: 1 }}>{sub}</div>
      </div>
    </div>
  );

  const Gallery = () => (
    <div style={{ width: '100%', minHeight: '100%', background: PAPER, fontFamily: FONT, padding: 48, boxSizing: 'border-box' }}>
      <div style={{ fontSize: 30, fontWeight: 800, color: INK, letterSpacing: -0.8 }}>Widget gallery</div>
      <div style={{ fontSize: 14, fontWeight: 600, color: INK_SOFT, marginTop: 4 }}>Every family at true size · Glow theme</div>

      <div style={{ marginTop: 36, fontSize: 12, fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: INK_SOFT }}>Home Screen</div>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 40, marginTop: 18, alignItems: 'flex-start' }}>
        <Card title="Small · Up next" sub="The one session worth doing now" w={158}><W.SmallNext/></Card>
        <Card title="Small · Streak" sub="Protect your longest chain" w={158}><W.SmallStreak/></Card>
        <Card title="Small · Today ring" sub="Sessions completed" w={158}><W.SmallRing/></Card>
        <Card title="Medium · Today's plan" sub="Next windows + progress" w={338}><W.MediumPlan/></Card>
        <Card title="Large · Day timeline" sub="Full day at a glance" w={338}><W.LargeTimeline/></Card>
        <Card title="Large · Top 3 picks" sub="Ranked hero recommendations" w={338}><W.LargeTop3/></Card>
      </div>

      <div style={{ marginTop: 44, fontSize: 12, fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: INK_SOFT }}>Lock Screen</div>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 40, marginTop: 18, alignItems: 'flex-start' }}>
        <Card title="Circular · ring" sub="Sessions done today" w={120}><div style={{ background: '#5A3A52', borderRadius: 16, padding: 16, display: 'inline-flex' }}><W.LockCircular kind="ring"/></div></Card>
        <Card title="Circular · streak" sub="Flame + count" w={120}><div style={{ background: '#5A3A52', borderRadius: 16, padding: 16, display: 'inline-flex' }}><W.LockCircular kind="streak"/></div></Card>
        <Card title="Rectangular · next" sub="Goal + window" w={190}><div style={{ background: '#5A3A52', borderRadius: 16, padding: '14px 16px', display: 'inline-flex' }}><W.LockRect/></div></Card>
        <Card title="Inline · above clock" sub="One-line nudge" w={300}><div style={{ background: '#5A3A52', borderRadius: 16, padding: '14px 16px', display: 'inline-flex' }}><W.LockInline/></div></Card>
      </div>
    </div>
  );

  // ════════════════════════════════════════════════════════════════════
  //  INTERACTIVE scenes (iOS 17 App-Intent widgets) — fully clickable
  // ════════════════════════════════════════════════════════════════════
  const IXget = () => window.GlowInteractive;

  // Home Screen with a working "Start session" widget.
  const IXStartHome = () => {
    const IX = IXget();
    return (
      <div style={{ width: '100%', height: '100%', background: HOME_WALL, fontFamily: FONT, position: 'relative', overflow: 'hidden' }}>
        <StatusBarLight time="9:41" dark/>
        <div style={{ padding: '14px 26px 0', display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 16 }}>
          <IX.StartFocus id="g1"/>
          <div style={{ display: 'flex', gap: 16 }}>
            <IX.StartSmall id="g3"/>
            <W.SmallStreak/>
          </div>
          <div style={{ display: 'flex', gap: 14, marginTop: 2 }}>
            {ICONS.slice(0, 4).map((a, i) => <AppIcon key={i} grad={a.grad} glyph={a.g} label={a.label}/>)}
          </div>
        </div>
        <div style={{ position: 'absolute', bottom: 22, left: 14, right: 14, height: 78, borderRadius: 30, background: 'rgba(255,255,255,0.32)', backdropFilter: 'blur(20px)', WebkitBackdropFilter: 'blur(20px)', display: 'flex', alignItems: 'center', justifyContent: 'space-around', padding: '0 14px' }}>
          {[ICONS[2], ICONS[5], ICONS[1], { grad: ACCENT, g: ic(<><path d="M3 18 L9 12 L13 15 L21 6"/><path d="M15 6 L21 6 L21 12"/></>, 2.6) }].map((a, i) => (
            <div key={i} style={{ width: 58, height: 58, borderRadius: 15, background: a.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 4px 10px rgba(40,30,25,0.12)' }}>{a.g}</div>
          ))}
        </div>
      </div>
    );
  };

  // Lock Screen with the running Live Activity (working controls + live timer).
  const IXLockLive = () => {
    const IX = IXget();
    const s = IX.useLiveSession('g1', 2088);
    return (
      <div style={{ width: '100%', height: '100%', background: LOCK_WALL, fontFamily: FONT, position: 'relative', overflow: 'hidden' }}>
        <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(180deg, rgba(0,0,0,0.25) 0%, rgba(0,0,0,0) 20%, rgba(0,0,0,0) 55%, rgba(0,0,0,0.4) 100%)', pointerEvents: 'none' }}/>
        <StatusBarLight time="2:48"/>
        <div style={{ position: 'relative', textAlign: 'center', paddingTop: 16, color: '#fff' }}>
          <div style={{ fontSize: 14, fontWeight: 700, letterSpacing: 0.3, opacity: 0.9 }}>Tuesday, June 1</div>
          <div style={{ fontSize: 74, fontWeight: 700, letterSpacing: -3, lineHeight: 0.96, marginTop: 2, fontVariantNumeric: 'tabular-nums' }}>2:48</div>
        </div>
        <div style={{ position: 'absolute', left: 14, right: 14, bottom: 92 }}>
          <IX.LiveCardInteractive s={s}/>
        </div>
        <div style={{ position: 'absolute', left: 0, right: 0, bottom: 30, display: 'flex', justifyContent: 'space-between', padding: '0 38px' }}>
          {[
            <svg key="t" width="18" height="18" viewBox="0 0 18 18" fill="#fff" opacity="0.92"><path d="M7 1 h4 v3 a3 3 0 0 1 -1 2 v3 h-2 v-3 a3 3 0 0 1 -1 -2 Z M8 11 h2 l-0.5 5 h-1 Z"/></svg>,
            <svg key="c" width="20" height="18" viewBox="0 0 20 18" fill="none" stroke="#fff" strokeWidth="1.6" opacity="0.92"><path d="M2 5 h3 l1.5 -2 h7 L16 5 h2 a1 1 0 0 1 1 1 v8 a1 1 0 0 1 -1 1 H2 a1 1 0 0 1 -1 -1 V6 a1 1 0 0 1 1 -1 Z"/><circle cx="10" cy="9.5" r="3.2"/></svg>,
          ].map((icn, i) => (
            <div key={i} style={{ width: 48, height: 48, borderRadius: 24, background: 'rgba(0,0,0,0.28)', backdropFilter: 'blur(10px)', WebkitBackdropFilter: 'blur(10px)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>{icn}</div>
          ))}
        </div>
      </div>
    );
  };

  // Interactive Dynamic Island (expanded) on a paper sheet.
  const IXDynamicIsland = () => {
    const IX = IXget();
    const s = IX.useLiveSession('g1', 2088);
    return (
      <div style={{ width: '100%', height: '100%', background: PAPER, fontFamily: FONT, padding: '40px 30px', boxSizing: 'border-box', display: 'flex', flexDirection: 'column', gap: 22 }}>
        <div>
          <div style={{ fontSize: 22, fontWeight: 800, color: INK, letterSpacing: -0.5 }}>Interactive Live Activity</div>
          <div style={{ fontSize: 13, fontWeight: 600, color: INK_SOFT, marginTop: 3 }}>The timer is live — tap Pause, Resume, or End. iOS 17 runs the controls right here.</div>
        </div>
        <IX.DIExpandedInteractive s={s}/>
        <div style={{ fontSize: 12, fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: INK_SOFT, marginTop: 6 }}>What you tap</div>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          {[['Pause / Resume', 'Stops the clock without leaving the session'], ['End session', 'Logs elapsed time, ring completes, activity dismisses'], ['Run demo again', 'Restarts the live timer to replay the flow']].map(([t, d], i) => (
            <div key={i} style={{ display: 'flex', gap: 11, alignItems: 'flex-start' }}>
              <span style={{ width: 7, height: 7, borderRadius: 4, background: ACCENT, marginTop: 6, flexShrink: 0 }}/>
              <div><span style={{ fontSize: 13.5, fontWeight: 800, color: INK }}>{t}</span><span style={{ fontSize: 13, fontWeight: 600, color: INK_SOFT }}> — {d}</span></div>
            </div>
          ))}
        </div>
      </div>
    );
  };

  // Interactive widget gallery — captioned, clickable tiles on a board.
  const IXCap = ({ title, sub, children, w }) => (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 11, width: w }}>
      <div>{children}</div>
      <div>
        <div style={{ fontSize: 13, fontWeight: 800, color: INK, letterSpacing: -0.2 }}>{title}</div>
        <div style={{ fontSize: 11.5, fontWeight: 600, color: INK_SOFT, marginTop: 1 }}>{sub}</div>
      </div>
    </div>
  );
  const IXGallery = () => {
    const IX = IXget();
    return (
      <div style={{ width: '100%', minHeight: '100%', background: PAPER, fontFamily: FONT, padding: 48, boxSizing: 'border-box' }}>
        <div style={{ fontSize: 30, fontWeight: 800, color: INK, letterSpacing: -0.8 }}>Interactive widgets</div>
        <div style={{ fontSize: 14, fontWeight: 600, color: INK_SOFT, marginTop: 4 }}>iOS 17 App Intents — buttons & toggles run without opening the app. Every tile below is live: tap them.</div>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 44, marginTop: 30, alignItems: 'flex-start' }}>
          <IXCap title="Medium · Start a session" sub="Start → live timer → Pause / End" w={338}><IX.StartFocus id="g1"/></IXCap>
          <IXCap title="Small · Tap to start" sub="Begin from the Home Screen" w={158}><IX.StartSmall id="g3"/></IXCap>
          <IXCap title="Medium · Check off the plan" sub="Toggle circles — ring updates live" w={338}><IX.CheckablePlan/></IXCap>
          <IXCap title="Medium · House Cleaning checklist" sub="Tick tasks — progress fills" w={338}><IX.ChecklistWidget/></IXCap>
        </div>
      </div>
    );
  };

  return { HomeScreenMixed, HomeScreenLarge, HomeScreenTop3, LockScreen, DynamicIslandStates, Gallery,
    IXStartHome, IXLockLive, IXDynamicIsland, IXGallery };
})();

window.GlowWidgetScenes = GlowWidgetScenes;

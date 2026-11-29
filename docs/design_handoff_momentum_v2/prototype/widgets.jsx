// Glow — Home Screen & Lock Screen widgets
// True-to-iOS widget families (small / medium / large), lock-screen
// complications (circular / rectangular / inline) rendered in the Glow
// language: pastel category gradients, paper surfaces, Inter Tight, the
// shared glyph + flame + ring vocabulary. Exposed on window.GlowWidgets.

const GlowWidgets = (() => {
  const { THEME, ACCENT, INK, INK_SOFT, PAPER, PAPER_2, FONT, CATS, Glyph, Flame } = window.GLOW_KIT;
  const { GOALS, REASONS, SUGGESTIONS, fmt } = window.GOALS_DATA;

  const G = (id) => GOALS.find((g) => g.id === id);

  // ─── Progress ring ───────────────────────────────────────────────────
  const Ring = ({ pct, size = 54, stroke = 7, color = '#fff', track = 'rgba(255,255,255,0.28)', children, rounded = true }) => {
    const r = (size - stroke) / 2;
    const C = 2 * Math.PI * r;
    return (
      <div style={{ position: 'relative', width: size, height: size, flexShrink: 0 }}>
        <svg width={size} height={size} style={{ transform: 'rotate(-90deg)' }}>
          <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke={track} strokeWidth={stroke}/>
          <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke={color} strokeWidth={stroke}
            strokeDasharray={C} strokeDashoffset={C * (1 - pct)} strokeLinecap={rounded ? 'round' : 'butt'}/>
        </svg>
        <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>{children}</div>
      </div>
    );
  };

  // App-tile shell: the rounded squircle every Home Screen widget sits in.
  const Tile = ({ w, h, pad = 16, bg = '#fff', children, style = {} }) => (
    <div style={{
      width: w, height: h, borderRadius: 24, background: bg, overflow: 'hidden',
      position: 'relative', fontFamily: FONT, WebkitFontSmoothing: 'antialiased',
      boxShadow: '0 1px 2px rgba(40,30,25,0.10), 0 18px 40px rgba(40,30,25,0.16)', ...style,
    }}>
      <div style={{ position: 'absolute', inset: 0, padding: pad, boxSizing: 'border-box' }}>{children}</div>
    </div>
  );

  const Wordmark = ({ color = 'rgba(255,255,255,0.9)', dark = false }) => (
    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 5 }}>
      <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke={color} strokeWidth="3" strokeLinecap="round" strokeLinejoin="round">
        <path d="M3 18 L9 12 L13 15 L21 6"/><path d="M15 6 L21 6 L21 12"/>
      </svg>
      <span style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1.4, textTransform: 'uppercase', color }}>Momentum</span>
    </span>
  );

  // Reason chip — tinted pill with the structured reason icon + caps label.
  // `ink` colors it for a gradient surface; default suits a paper surface.
  const ReasonChip = ({ keyName, ink, onGrad = false }) => {
    const r = REASONS[keyName];
    if (!r) return null;
    return (
      <span style={{
        display: 'inline-flex', alignItems: 'center', gap: 4, padding: '3px 7px', borderRadius: 7,
        background: onGrad ? 'rgba(255,255,255,0.5)' : PAPER_2, color: onGrad ? ink : INK_SOFT, flex: '0 0 auto',
      }}>
        <span style={{ display: 'inline-flex', width: 10, height: 10 }}
          dangerouslySetInnerHTML={{ __html: r.icon.replace('<svg ', '<svg width="10" height="10" ') }}/>
        <span style={{ fontSize: 8.5, fontWeight: 800, letterSpacing: 0.4, textTransform: 'uppercase', whiteSpace: 'nowrap' }}>{r.label}</span>
      </span>
    );
  };

  // ─── SMALL · Up next ───────────────────────────────────────────────────
  // The single most-worth-doing session right now, on its category gradient.
  const SmallNext = ({ id = 'g3', when = '3:00', mins = 25, reason = 'Sunny window' }) => {
    const g = G(id); const th = THEME[g.cat];
    return (
      <Tile w={158} h={158} bg={th.grad} pad={15}>
        <div style={{ height: '100%', display: 'flex', flexDirection: 'column', color: th.ink }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
            <div style={{ width: 34, height: 34, borderRadius: 11, background: 'rgba(255,255,255,0.45)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <Glyph cat={g.cat} size={20} color={th.ink}/>
            </div>
            <span style={{ fontSize: 9, fontWeight: 800, letterSpacing: 0.6, textTransform: 'uppercase', opacity: 0.72 }}>Up next</span>
          </div>
          <div style={{ marginTop: 'auto' }}>
            <div style={{ fontSize: 16, fontWeight: 800, letterSpacing: -0.4, lineHeight: 1.1, display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>{g.title}</div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 6, marginTop: 8 }}>
              <span style={{ fontSize: 11.5, fontWeight: 800, background: 'rgba(255,255,255,0.55)', padding: '3px 7px', borderRadius: 7, fontVariantNumeric: 'tabular-nums' }}>{when}</span>
              <span style={{ fontSize: 11.5, fontWeight: 700, opacity: 0.8 }}>{fmt(mins)}</span>
            </div>
            <div style={{ fontSize: 10, fontWeight: 700, opacity: 0.7, marginTop: 6, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{reason}</div>
          </div>
        </div>
      </Tile>
    );
  };

  // ─── SMALL · Streak ──────────────────────────────────────────────────
  const SmallStreak = ({ id = 'g5' }) => {
    const g = G(id); const th = THEME[g.cat];
    return (
      <Tile w={158} h={158} bg="#fff" pad={16}>
        <div style={{ height: '100%', display: 'flex', flexDirection: 'column', justifyContent: 'space-between' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
            <Wordmark color={INK_SOFT}/>
            <span style={{ width: 26, height: 26, borderRadius: 8, background: th.grad, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <Glyph cat={g.cat} size={15} color={th.ink}/>
            </span>
          </div>
          <div>
            <div style={{ display: 'flex', alignItems: 'baseline', gap: 4, color: '#ED7A9C' }}>
              <Flame size={26} color="#ED7A9C"/>
              <span style={{ fontSize: 54, fontWeight: 800, letterSpacing: -2.5, color: INK, lineHeight: 0.9, fontVariantNumeric: 'tabular-nums' }}>{g.streak}</span>
            </div>
            <div style={{ fontSize: 13, fontWeight: 800, color: INK, marginTop: 6 }}>day streak</div>
            <div style={{ fontSize: 11, fontWeight: 700, color: INK_SOFT, marginTop: 2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{g.title}</div>
          </div>
        </div>
      </Tile>
    );
  };

  // ─── SMALL · Today ring ──────────────────────────────────────────────
  const SmallRing = ({ done = 2, total = 5 }) => {
    const pct = done / total;
    return (
      <Tile w={158} h={158} bg="#fff" pad={16}>
        <div style={{ height: '100%', display: 'flex', flexDirection: 'column', justifyContent: 'space-between' }}>
          <Wordmark color={INK_SOFT}/>
          <div style={{ display: 'flex', alignItems: 'center', gap: 13 }}>
            <Ring pct={pct} size={62} stroke={9} color="url(#wgGrad)" track={PAPER_2}>
              <svg width="0" height="0"><defs><linearGradient id="wgGrad" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stopColor="#FF9D8E"/><stop offset="0.5" stopColor="#ED7A9C"/><stop offset="1" stopColor="#C580DD"/></linearGradient></defs></svg>
              <span style={{ fontSize: 17, fontWeight: 800, color: INK, fontVariantNumeric: 'tabular-nums' }}>{done}/{total}</span>
            </Ring>
            <div>
              <div style={{ fontSize: 15, fontWeight: 800, color: INK, letterSpacing: -0.3, lineHeight: 1.1 }}>Sessions<br/>today</div>
            </div>
          </div>
          <div style={{ fontSize: 11, fontWeight: 700, color: INK_SOFT }}>{total - done} left · {fmt(45)} planned</div>
        </div>
      </Tile>
    );
  };

  // ─── Row used in medium / large plan widgets ───────────────────────────
  const PlanRow = ({ id, when, mins, done = false, last = false }) => {
    const g = G(id); const th = THEME[g.cat];
    return (
      <div style={{ display: 'flex', alignItems: 'center', gap: 11, padding: '8px 0', borderBottom: last ? 'none' : `0.5px solid ${PAPER_2}` }}>
        <span style={{ fontSize: 11, fontWeight: 800, color: INK_SOFT, width: 42, flexShrink: 0, fontVariantNumeric: 'tabular-nums' }}>{when}</span>
        <span style={{ width: 30, height: 30, borderRadius: 9, background: th.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, opacity: done ? 0.45 : 1 }}>
          <Glyph cat={g.cat} size={17} color={th.ink}/>
        </span>
        <span style={{ flex: 1, minWidth: 0, fontSize: 13.5, fontWeight: 700, color: done ? INK_SOFT : INK, letterSpacing: -0.2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', textDecoration: done ? 'line-through' : 'none' }}>{g.title}</span>
        {done
          ? <span style={{ width: 18, height: 18, borderRadius: 9, background: '#7AD9A8', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><svg width="10" height="10" viewBox="0 0 12 12" fill="none" stroke="#fff" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round"><path d="M2 6.5 L5 9.5 L10 3"/></svg></span>
          : <span style={{ fontSize: 11.5, fontWeight: 800, color: INK_SOFT, flexShrink: 0, fontVariantNumeric: 'tabular-nums' }}>{fmt(mins)}</span>}
      </div>
    );
  };

  // ─── MEDIUM · Today's plan ─────────────────────────────────────────────
  const MediumPlan = () => (
    <Tile w={338} h={158} bg="#fff" pad={17}>
      <div style={{ height: '100%', display: 'flex', flexDirection: 'column' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 6 }}>
          <div>
            <div style={{ fontSize: 16, fontWeight: 800, color: INK, letterSpacing: -0.4 }}>Afternoon push</div>
            <div style={{ fontSize: 11, fontWeight: 700, color: INK_SOFT, marginTop: 1 }}>90 free minutes · 2 of 5 done</div>
          </div>
          <Ring pct={0.4} size={38} stroke={6} color="url(#wgGrad2)" track={PAPER_2}>
            <svg width="0" height="0"><defs><linearGradient id="wgGrad2" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stopColor="#FF9D8E"/><stop offset="1" stopColor="#C580DD"/></linearGradient></defs></svg>
            <span style={{ fontSize: 11, fontWeight: 800, color: INK }}>2/5</span>
          </Ring>
        </div>
        <div style={{ flex: 1, display: 'flex', flexDirection: 'column', justifyContent: 'center' }}>
          <PlanRow id="g3" when="3 PM" mins={25}/>
          <PlanRow id="g1" when="4 PM" mins={90}/>
          <PlanRow id="g5" when="Done" mins={10} done last/>
        </div>
      </div>
    </Tile>
  );

  // ─── LARGE · Day timeline ──────────────────────────────────────────────
  const LargeTimeline = () => {
    const g = G('g1'); const th = THEME[g.cat];
    return (
      <Tile w={338} h={354} bg="#fff" pad={20}>
        <div style={{ height: '100%', display: 'flex', flexDirection: 'column' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
            <div>
              <Wordmark color={INK_SOFT}/>
              <div style={{ fontSize: 22, fontWeight: 800, color: INK, letterSpacing: -0.6, marginTop: 7 }}>Today's plan</div>
              <div style={{ fontSize: 12.5, fontWeight: 700, color: INK_SOFT, marginTop: 1 }}>Tuesday · 5 picks for you</div>
            </div>
            <div style={{ display: 'flex', alignItems: 'center', gap: 4, color: '#ED7A9C', background: '#FFE4D2', padding: '6px 11px', borderRadius: 13 }}>
              <Flame size={14} color="#ED7A9C"/>
              <span style={{ fontSize: 14, fontWeight: 800, color: INK, fontVariantNumeric: 'tabular-nums' }}>24</span>
            </div>
          </div>

          {/* hero next */}
          <div style={{ marginTop: 16, borderRadius: 18, background: th.grad, padding: 15, color: th.ink, display: 'flex', alignItems: 'center', gap: 13 }}>
            <Ring pct={0.39} size={50} stroke={7} color={th.ink} track="rgba(255,255,255,0.4)">
              <Glyph cat={g.cat} size={20} color={th.ink}/>
            </Ring>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 10, fontWeight: 800, letterSpacing: 0.8, textTransform: 'uppercase', opacity: 0.72 }}>Up next · 4 PM</div>
              <div style={{ fontSize: 17, fontWeight: 800, letterSpacing: -0.3, lineHeight: 1.1, marginTop: 2 }}>{g.title}</div>
              <div style={{ fontSize: 11.5, fontWeight: 700, opacity: 0.8, marginTop: 3 }}>Peak focus window · {fmt(90)}</div>
            </div>
          </div>

          {/* rest of the day */}
          <div style={{ flex: 1, marginTop: 6, display: 'flex', flexDirection: 'column', justifyContent: 'center' }}>
            <PlanRow id="g5" when="Done" mins={10} done/>
            <PlanRow id="g3" when="3 PM" mins={25}/>
            <PlanRow id="g7" when="6 PM" mins={45} last/>
          </div>
        </div>
      </Tile>
    );
  };

  // ─── LARGE · Top 3 hero picks ──────────────────────────────────────────
  // The home screen's ranked top-3 recommendations: #1 as a full gradient
  // hero, #2 / #3 as compact ranked rows. Reason chips explain each pick.
  const Top3Row = ({ id, rank, when, last }) => {
    const g = G(id); const th = THEME[g.cat];
    const reasons = (SUGGESTIONS.afternoon.reasons[id] || []).slice(0, 1);
    return (
      <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '11px 0', borderBottom: last ? 'none' : `0.5px solid ${PAPER_2}` }}>
        <span style={{ fontSize: 14, fontWeight: 800, color: INK_SOFT, width: 14, flexShrink: 0, fontVariantNumeric: 'tabular-nums' }}>{rank}</span>
        <span style={{ width: 38, height: 38, borderRadius: 11, background: th.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
          <Glyph cat={g.cat} size={21} color={th.ink}/>
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontSize: 14.5, fontWeight: 800, color: INK, letterSpacing: -0.3, lineHeight: 1.1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{g.title}</div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 5, marginTop: 4 }}>
            {reasons.map((k) => <ReasonChip key={k} keyName={k}/>)}
            <span style={{ fontSize: 10.5, fontWeight: 700, color: INK_SOFT }}>{fmt(g.target)}</span>
          </div>
        </div>
        <span style={{ fontSize: 11, fontWeight: 800, color: INK_SOFT, flexShrink: 0, fontVariantNumeric: 'tabular-nums' }}>{when}</span>
      </div>
    );
  };

  const LargeTop3 = () => {
    const sug = SUGGESTIONS.afternoon;
    const heroId = sug.ranked[0];
    const hero = G(heroId); const th = THEME[hero.cat];
    const heroReasons = (sug.reasons[heroId] || []).slice(0, 3);
    return (
      <Tile w={338} h={354} bg="#fff" pad={18}>
        <div style={{ height: '100%', display: 'flex', flexDirection: 'column' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
            <Wordmark color={INK_SOFT}/>
            <span style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1, textTransform: 'uppercase', color: INK_SOFT }}>Top 3 · {sug.label}</span>
          </div>

          {/* #1 hero */}
          <div style={{ marginTop: 13, borderRadius: 20, background: th.grad, color: th.ink, padding: '14px 16px 15px' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8, opacity: 0.92, marginBottom: 9 }}>
              <span style={{ width: 20, height: 20, borderRadius: 10, background: 'rgba(255,255,255,0.55)', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 11, fontWeight: 800, fontVariantNumeric: 'tabular-nums', flexShrink: 0 }}>1</span>
              <span style={{ fontSize: 9.5, fontWeight: 800, letterSpacing: 1.2, textTransform: 'uppercase', whiteSpace: 'nowrap' }}>{CATS[hero.cat].name}</span>
              <span style={{ marginLeft: 'auto', fontSize: 12, fontWeight: 800, background: 'rgba(255,255,255,0.55)', padding: '3px 9px', borderRadius: 8, fontVariantNumeric: 'tabular-nums', flexShrink: 0, whiteSpace: 'nowrap' }}>{fmt(hero.target)}</span>
            </div>
            <div style={{ fontSize: 21, fontWeight: 800, letterSpacing: -0.5, lineHeight: 1.08, textWrap: 'balance' }}>{hero.title}</div>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5, marginTop: 11 }}>
              {heroReasons.map((k) => <ReasonChip key={k} keyName={k} ink={th.ink} onGrad/>)}
            </div>
          </div>

          {/* #2 / #3 */}
          <div style={{ flex: 1, marginTop: 4, display: 'flex', flexDirection: 'column', justifyContent: 'center' }}>
            <Top3Row id={sug.ranked[1]} rank={2} when="3 PM"/>
            <Top3Row id={sug.ranked[2]} rank={3} when="5 PM" last/>
          </div>
        </div>
      </Tile>
    );
  };

  // ─── LOCK · circular (progress) ────────────────────────────────────────
  const LockCircular = ({ kind = 'ring' }) => {
    if (kind === 'streak') {
      return (
        <div style={{ width: 68, height: 68, borderRadius: 34, background: 'rgba(255,255,255,0.16)', backdropFilter: 'blur(8px)', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', fontFamily: FONT, color: '#fff' }}>
          <Flame size={16} color="#fff"/>
          <span style={{ fontSize: 20, fontWeight: 800, lineHeight: 1, marginTop: 1, fontVariantNumeric: 'tabular-nums' }}>24</span>
          <span style={{ fontSize: 7.5, fontWeight: 800, letterSpacing: 0.8, textTransform: 'uppercase', opacity: 0.85 }}>streak</span>
        </div>
      );
    }
    return (
      <Ring pct={0.4} size={68} stroke={6} color="#fff" track="rgba(255,255,255,0.28)">
        <div style={{ textAlign: 'center', color: '#fff', fontFamily: FONT }}>
          <span style={{ fontSize: 18, fontWeight: 800, fontVariantNumeric: 'tabular-nums' }}>2</span>
          <span style={{ fontSize: 12, fontWeight: 700, opacity: 0.8 }}>/5</span>
        </div>
      </Ring>
    );
  };

  // ─── LOCK · rectangular (next session) ─────────────────────────────────
  const LockRect = ({ id = 'g3', when = '3:00', mins = 25 }) => {
    const g = G(id); const th = THEME[g.cat];
    return (
      <div style={{ width: 158, height: 68, display: 'flex', alignItems: 'center', gap: 10, fontFamily: FONT, color: '#fff' }}>
        <span style={{ width: 40, height: 40, borderRadius: 11, background: th.grad, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
          <Glyph cat={g.cat} size={22} color={th.ink}/>
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontSize: 9, fontWeight: 800, letterSpacing: 0.8, textTransform: 'uppercase', opacity: 0.7 }}>Up next · {when}</div>
          <div style={{ fontSize: 14, fontWeight: 800, letterSpacing: -0.3, lineHeight: 1.12, marginTop: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{g.title}</div>
          <div style={{ fontSize: 10.5, fontWeight: 700, opacity: 0.72, marginTop: 1 }}>Sunny window · {fmt(mins)}</div>
        </div>
      </div>
    );
  };

  const LockInline = () => (
    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 5, fontFamily: FONT, color: '#fff', fontSize: 13, fontWeight: 700 }}>
      <Flame size={12} color="#fff"/>
      <span style={{ opacity: 0.95 }}>Walk at 3 · sunny window closes 5 PM</span>
    </span>
  );

  return {
    Ring, Tile, Wordmark, ReasonChip,
    SmallNext, SmallStreak, SmallRing,
    MediumPlan, LargeTimeline, LargeTop3, PlanRow,
    LockCircular, LockRect, LockInline,
  };
})();

window.GlowWidgets = GlowWidgets;

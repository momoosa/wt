// Glow — Onboarding v2 (from Momentum Alt, restyled to Glow)
// Alt's newer first-run story, redrawn with Glow tokens:
//   welcome   → goal cards drifting in rails; tap one to start with it
//   intro ×5  → one swipeable pager (Callsign-style interpolation): a single
//               card reshapes page to page and becomes the phone in the morph.
//               "tracking ≠ doing", then How it works 1–4, where 4/4 is the
//               morph: Alt 1a's changing sky with Alt v2's goals re-ordering
//               inside the phone as the moment changes
//   steps 1–7 → enter a goal · week in slots · add another · permissions
//               (Alt "Permissions Options" 1b) · suggested moments ·
//               week on week · ready
// Finishing slides up the paywall, then hands off via onEnter (if given).
// The original Glow onboarding stays in onboarding.jsx (archived).

const OnboardingAlt = (() => {
  const { THEME, ACCENT, INK, INK_SOFT, INK_DIM, PAPER, PAPER_2, FONT, Glyph, StatusBar } = window.GLOW_KIT;
  const STROKE = 'rgba(28,28,30,0.08)';

  // ─── Data (copy from Alt) ─────────────────────────────────────────────
  const WEL = {
    run: ['Run', 'Run for 30 minutes', 3, 90, 'move'],
    read: ['Read', 'Read 20 pages', 5, 100, 'learn'],
    walk: ['Walk', 'Walk 10,000 steps', 5, 300, 'move'],
    meditate: ['Meditate', 'Meditate 10 minutes', 7, 70, 'meditate'],
    write: ['Write', 'Write 500 words', 4, 120, 'create'],
    guitar: ['Guitar', 'Practise guitar', 3, 90, 'create'],
    spanish: ['Spanish', 'Spanish, 15 minutes', 6, 90, 'learn'],
    stretch: ['Stretch', 'Stretch for 10 minutes', 7, 70, 'focus'],
    tidy: ['Tidy', 'Tidy one room', 2, 60, 'chores'],
    cycle: ['Cycle', 'Cycle 20km', 2, 120, 'move'],
    swim: ['Swim', 'Swim 40 lengths', 2, 80, 'move'],
    draw: ['Draw', 'Draw something', 3, 75, 'side'],
    cook: ['Cook', 'Cook from scratch', 3, 135, 'chores'],
  };
  const WEL_KEYS = ['read', 'walk', 'meditate', 'write', 'guitar', 'spanish', 'stretch', 'tidy', 'cycle', 'swim', 'draw', 'cook'];

  const OB_GOALS = [
    { key: 'run', name: 'Morning run', sub: 'Outdoors · needs dry weather and daylight', window: 'Dry mornings, before 09:00', cat: 'move', mins: 35 },
    { key: 'spanish', name: 'Spanish, 10 min', sub: 'Hands-free · works on a commute, offline', window: 'Any journey over 10 minutes', cat: 'learn', mins: 10 },
    { key: 'guitar', name: 'Guitar practice', sub: 'Needs a quiet house and 20 minutes', window: 'Evenings, home alone', cat: 'create', mins: 20 },
    { key: 'clean', name: 'House cleaning', sub: 'Batched · four goals in one block', window: 'Home after 18:00, rain helps', cat: 'chores', mins: 40 },
    { key: 'lawn', name: 'Mow the lawn', sub: 'Outdoors · needs sun and a free hour', window: 'Dry afternoons', cat: 'side', mins: 45 },
    { key: 'read', name: 'Read one chapter', sub: 'Quiet · 15 minutes before sleep', window: 'After 21:00, wind-down Focus', cat: 'meditate', mins: 15 },
    { key: 'stretch', name: 'Desk stretch', sub: 'Two minutes · allowed during Work Focus', window: 'Between meetings', cat: 'focus', mins: 2 },
  ];
  const OB_CHIPS = [
    { key: 'run', label: 'Run 3× a week', text: 'Run for 30 minutes', times: 3 },
    { key: 'guitar', label: 'Practice guitar 3×', text: 'Practice guitar', times: 3 },
    { key: 'spanish', label: 'Spanish 4×', text: 'Spanish, 10 minutes', times: 4 },
    { key: 'read', label: 'Read 5 chapters', text: 'Read one chapter', times: 5 },
  ];
  const DAY_ORDER = { run: [1, 3, 5, 0, 2, 4, 6], guitar: [0, 2, 4, 1, 3, 5, 6], spanish: [0, 1, 2, 3, 4, 5, 6], clean: [5, 2, 6, 0, 1, 3, 4], lawn: [5, 6, 3, 0, 1, 2, 4], read: [0, 1, 2, 3, 4, 5, 6], stretch: [0, 1, 2, 3, 4], custom: [1, 3, 5, 0, 2, 4, 6] };
  const DAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  // Morph + reorder: Alt's morph 1a sky around the phone, and inside it Alt
  // Prototype v2's "A day of moments" — the same three goals slide into a new
  // order every time the moment changes.
  const TRIO = {
    run: { name: 'Morning run', cat: 'move' },
    guitar: { name: 'Guitar practice', cat: 'create' },
    kitchen: { name: 'Kitchen, ten minutes', cat: 'chores' },
  };
  const BEATS = [
    { type: 'TIME OF DAY', moment: 'First thing, before work', when: '06:40', place: 'Kitchen', weather: 'Dry, 9°',
      line: 'Early, dry and nothing booked. The run goes first; the house is still asleep.',
      chips: ['Before 09:00', 'Dry, 9°', 'Nothing booked'],
      rank: [['run', '3.2 km · 22 exercise min'], ['kitchen', 'An evening job'], ['guitar', 'House still asleep']],
      gen: { run: 'Dry and light · {m} min', guitar: 'House still asleep', kitchen: 'An evening job' },
      cond: 'Early, dry and nothing booked.',
      bg: 'linear-gradient(175deg,#ffd9a8 0%,#f0a97f 40%,#8a6fa0 100%)', ink: '#3a2340', sun: '#ffe4b0', sunOp: 0.9, rain: 0 },
    { type: 'FOCUS MODE', moment: 'Personal Focus, lunch break', when: '12:35', place: 'Office', weather: 'Dry outside',
      line: 'A 35-minute gap and your rings are barely started. Guitar and the kitchen are at home, so they wait.',
      chips: ['Personal Focus', '35 min gap', 'Rings: 4/30 min'],
      rank: [['run', 'Short loop · 18 min'], ['guitar', 'Guitar is at home'], ['kitchen', 'Needs you in the house']],
      gen: { run: 'Short version · {h} min', guitar: 'Best done at home', kitchen: 'Needs you in the house' },
      cond: 'A 35-minute gap at the office, rings barely started.',
      bg: 'linear-gradient(175deg,#cfe9ef 0%,#7fb8c9 42%,#3d6f86 100%)', ink: '#123642', sun: '#fff1d0', sunOp: 0.7, rain: 0 },
    { type: 'LOCATION', moment: 'You just got home', when: '17:05', place: 'Home', weather: 'Nobody else in',
      line: 'Home, alone, twenty minutes free. Guitar jumps to the top; the run already closed your ring.',
      chips: ['Just arrived', 'Alone in the house', '20 min free'],
      rank: [['guitar', '3 segments · 20 min'], ['kitchen', 'Better after 18:00'], ['run', 'Ring already closed']],
      gen: { run: 'Done for today', guitar: '{m} min · quiet house', kitchen: 'Better after 18:00' },
      cond: 'Home, alone, twenty minutes free.',
      bg: 'linear-gradient(175deg,#e4ecf0 0%,#b3c6d0 44%,#6d8896 100%)', ink: '#22333d', sun: '#e8f1f6', sunOp: 0.45, rain: 0 },
    { type: 'WEATHER', moment: 'Rain has set in', when: '18:41', place: 'Home', weather: 'Raining, 12°',
      line: 'Rain rules the run out until Thursday, so the indoor job takes the evening.',
      chips: ['Raining', 'After 18:00', 'Indoors only'],
      rank: [['kitchen', '1 of 4 upkeep goals · 10 min'], ['guitar', 'Once the kitchen is done'], ['run', 'Rained off until Thursday']],
      gen: { run: 'Rained off until Thursday', guitar: 'Once upkeep is done', kitchen: '{m} min · indoors' },
      cond: 'Rain rules outdoor goals out until Thursday.',
      bg: 'linear-gradient(175deg,#6d879b 0%,#48606f 45%,#243642 100%)', ink: '#ffffff', sun: '#cfe3ef', sunOp: 0.28, rain: 1 },
    { type: 'MOOD', moment: 'Running on empty', when: '19:20', place: 'Home', weather: 'You said: drained',
      line: 'You said you’re drained. Only the short version is offered, and nothing is owed.',
      chips: ['You said: drained', 'Short version offered', 'Nothing owed'],
      rank: [['kitchen', 'Ten minutes, then stop'], ['guitar', 'Needs more of you tonight'], ['run', 'Not tonight']],
      gen: { run: 'Not tonight', guitar: 'Needs more of you tonight', kitchen: 'Ten minutes, then stop' },
      cond: 'You said you\u2019re drained, so only short versions, and nothing is owed.',
      bg: 'linear-gradient(175deg,#3a4a66 0%,#26324d 45%,#121a2c 100%)', ink: '#e8f2f8', sun: '#9fb6d4', sunOp: 0.22, rain: 0.35 },
  ];
  const DROPS = [4, 12, 20, 29, 37, 45, 53, 61, 68, 76, 84, 91, 96, 33].map((l, i) => ({
    left: l + '%', dur: (1.05 + (i % 4) * 0.22).toFixed(2) + 's', delay: ((i * 0.19) % 1.4).toFixed(2) + 's',
  }));

  // Alt "Permissions Options" 1b — each signal buys one kind of moment.
  // Blend of Alt v2 "Four permissions, four reasons" (the why, Apple Health,
  // the off-state footnote) and Alt Permissions Options 1b (the moment each unlocks).
  const PERMS = [
    { name: 'Location', why: 'Knows when you are home, at your desk, or out — the difference between a run and a tidy-up.', example: 'You get in at 18:41 and the house-cleaning batch is already waiting.', off: 'place conditions' },
    { name: 'Calendar', why: 'Finds the gaps. A meeting dropping off is how a 20-minute slot appears.', example: 'A meeting drops off and the gap becomes a guitar block instead of a scroll.', off: 'free-gap conditions' },
    { name: 'Weather', why: 'Holds outdoor goals back until it is dry, and offers indoor ones when it rains.', example: 'Rain sets in, so the run swaps itself for admin and laundry.', off: 'weather conditions' },
    { name: 'Apple Health', why: 'Reads your exercise minutes, so a goal stops asking once the ring is closed.', example: 'You close your ring on the walk home, and the run stops being offered.', off: 'activity-ring conditions' },
  ];

  const COPY = [
    { kicker: 'MOMENTUM', title: 'Tracking a goal is not the same as doing it.', body: 'Plenty of apps will count what you managed and remind you what you missed. Neither one gets you out of the door.', cta: 'So what is different' },
    { kicker: 'HOW IT WORKS · 1 OF 4', title: 'It starts with a weekly goal.', body: 'Then we chop it up into flexible sessions across the week.', cta: 'Next' },
    { kicker: 'HOW IT WORKS · 2 OF 4', title: 'It works around you.', body: 'Miss a session and the rest of the week re-plans itself, around the days your calendar leaves open.', cta: 'Next' },
    { kicker: 'HOW IT WORKS · 3 OF 4', title: 'Timed sessions keep you on it.', body: 'One goal, a live timer, nothing else on screen.', cta: 'Next' },
    { kicker: 'HOW IT WORKS · 4 OF 4', title: 'Same goals. Different moment. Different order.', body: 'Where you are, the time, the weather, your Focus mode and how you feel all re-rank what you see.', cta: 'Set my goal' },
    { kicker: 'STEP 1 OF 7', title: 'What do you want to do more of?', body: 'One goal, in your words, and how often in a normal week.', cta: 'Build my week' },
    { kicker: 'STEP 2 OF 7', title: 'Your week, in slots.', body: 'Slots, not appointments. Tap any one to see what happens when life gets in the way.', cta: 'Add another goal' },
    { kicker: 'STEP 3 OF 7', title: 'Anything else, while we are here?', body: 'Optional. A second goal gives Momentum something to choose between.', cta: 'Continue' },
    { kicker: 'STEP 4 OF 7', title: 'Four permissions, four reasons.', body: 'Each one is what lets a goal wait for the right moment instead of nagging you at 09:00. Nothing leaves your phone.', cta: 'Suggest my moments' },
    { kicker: 'STEP 5 OF 7', title: 'Location, time of day, how you feel.', body: 'A moment is a batch of goals plus the conditions it waits for. Keep the ones that sound like your life.', cta: 'What it adds up to' },
    { kicker: 'STEP 6 OF 7', title: 'Better than last week. Then better than that.', body: 'Every session runs on a timer, so the week is measured rather than remembered.', cta: 'Set my moments' },
    { kicker: 'STEP 7 OF 7', title: 'Your moments are live.', body: 'A weekly plan that bends, and moments that pick their own time.', cta: 'Go to Today' },
  ];
  const MORPH_STEP = 4;
  const FIRST_STEP = 5;

  const fmt = (m) => m >= 60 ? Math.floor(m / 60) + 'h ' + String(m % 60).padStart(2, '0') + 'm' : m + 'm';
  const th = (cat) => THEME[cat] || THEME.focus;

  // ─── Small pieces ────────────────────────────────────────────────────
  const Kicker = ({ children, color = INK_SOFT }) => (
    <div style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1.4, color, textTransform: 'uppercase' }}>{children}</div>
  );
  const Title = ({ children, color = INK, size = 28 }) => (
    <div style={{ fontSize: size, fontWeight: 800, letterSpacing: -0.8, lineHeight: 1.08, color, marginTop: 8, textWrap: 'pretty' }}>{children}</div>
  );
  const Body = ({ children, color = INK_SOFT }) => (
    <div style={{ fontSize: 14.5, fontWeight: 500, lineHeight: 1.45, color, marginTop: 10, textWrap: 'pretty' }}>{children}</div>
  );
  const Chip = ({ children, ink = INK, bg = 'rgba(255,255,255,0.7)' }) => (
    <span style={{ fontSize: 11, fontWeight: 700, color: ink, background: bg, borderRadius: 99, padding: '5px 10px', whiteSpace: 'nowrap' }}>{children}</span>
  );
  const GoalTile = ({ cat, size = 40, radius = 13 }) => (
    <div style={{ width: size, height: size, borderRadius: radius, background: th(cat).grad, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
      <Glyph cat={cat} size={size * 0.55} color={th(cat).ink}/>
    </div>
  );
  const Toggle = ({ on, onClick, label }) => (
    <button type="button" role="switch" aria-checked={on} aria-label={label} onClick={onClick} style={{
      width: 46, height: 28, borderRadius: 99, border: 'none', cursor: 'pointer', padding: 3, flexShrink: 0,
      background: on ? INK : 'rgba(28,28,30,0.18)', transition: 'background .2s', display: 'flex',
    }}>
      <span style={{ width: 22, height: 22, borderRadius: 99, background: '#fff', boxShadow: '0 1px 3px rgba(0,0,0,0.2)', transform: on ? 'translateX(18px)' : 'none', transition: 'transform .2s' }}/>
    </button>
  );
  const Card = ({ children, style }) => (
    <div style={{ background: '#fff', borderRadius: 16, boxShadow: '0 1px 3px rgba(60,40,30,0.12)', padding: 14, ...style }}>{children}</div>
  );

  // ─── Welcome ─────────────────────────────────────────────────────────
  const Welcome = ({ onPick, onOther, onHow, onSkip }) => {
    const row = (offset) => {
      const set = [0, 1, 2, 3, 4, 5].map((i) => WEL_KEYS[(offset + i) % WEL_KEYS.length]);
      set.splice(3, 0, 'other');
      return set.concat(set);
    };
    const Rail = ({ offset, top, dur, shift }) => (
      <div style={{ position: 'absolute', left: 0, right: 0, top, overflow: 'hidden',
        maskImage: 'linear-gradient(90deg,transparent 0,#000 13%,#000 87%,transparent 100%)',
        WebkitMaskImage: 'linear-gradient(90deg,transparent 0,#000 13%,#000 87%,transparent 100%)' }}>
        <div style={{ display: 'flex', width: 2632, marginLeft: shift, animation: `oaRail ${dur}s linear infinite` }}>
          {row(offset).map((k, i) => {
            if (k === 'other') return (
              <button type="button" key={k + i} onClick={onOther} style={{
                all: 'unset', boxSizing: 'border-box', cursor: 'pointer', width: 170, height: 72, marginRight: 18, flex: 'none',
                borderRadius: 20, padding: '12px 14px', border: '1.5px dashed rgba(255,255,255,0.45)', display: 'flex', alignItems: 'center', gap: 10,
              }}>
                <span aria-hidden="true" style={{ width: 24, height: 24, borderRadius: 8, background: 'rgba(255,255,255,0.16)', color: '#fff', fontSize: 18, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>+</span>
                <div>
                  <div style={{ fontSize: 15, fontWeight: 800, color: '#fff', fontFamily: FONT }}>Something else</div>
                  <div style={{ fontSize: 11.5, fontWeight: 600, color: 'rgba(255,255,255,0.65)', fontFamily: FONT }}>Type your own</div>
                </div>
              </button>
            );
            const [hero, , , mins, cat] = WEL[k];
            return (
              <button type="button" key={k + i} onClick={() => onPick(k)} style={{
                all: 'unset', boxSizing: 'border-box', cursor: 'pointer', width: 170, height: 72, marginRight: 18, flex: 'none',
                borderRadius: 20, padding: '12px 14px', background: th(cat).grad, display: 'flex', alignItems: 'center', gap: 10,
                boxShadow: '0 8px 20px rgba(0,0,0,0.25)',
              }}>
                <Glyph cat={cat} size={24} color={th(cat).ink}/>
                <div>
                  <div style={{ fontSize: 15, fontWeight: 800, color: th(cat).ink, fontFamily: FONT }}>{hero}</div>
                  <div style={{ fontSize: 11.5, fontWeight: 600, color: th(cat).ink, opacity: 0.75, fontFamily: FONT }}>{fmt(mins)} a week</div>
                </div>
              </button>
            );
          })}
        </div>
      </div>
    );
    return (
      <div style={{ position: 'absolute', inset: 0, background: INK, color: '#fff', overflow: 'hidden', display: 'flex', flexDirection: 'column' }}>
        <div style={{ position: 'absolute', left: '50%', top: 400, width: 480, height: 480, marginLeft: -240, marginTop: -240, borderRadius: 999,
          background: 'radial-gradient(circle, rgba(237,122,156,0.42) 0%, rgba(197,128,221,0.18) 45%, transparent 70%)', animation: 'oaGlow 6s ease-in-out infinite' }}/>
        <StatusBar time="9:41" color="#fff"/>
        {/* 1 · title */}
        <div style={{ position: 'relative', padding: '50px 24px 0', animation: 'oaIn .5s ease both' }}>
          <Kicker color="rgba(255,255,255,0.6)">Momentum</Kicker>
          <Title color="#fff" size={34}>Welcome to your Momentum</Title>
          <div style={{ fontSize: 14, fontWeight: 600, color: 'rgba(255,255,255,0.62)', marginTop: 8 }}>What do you want to do more of?</div>
        </div>
        {/* 2 · drifting goal cards */}
        <Rail offset={0} top={266} dur={74} shift={0}/>
        <Rail offset={2} top={356} dur={96} shift={-92}/>
        <Rail offset={4} top={446} dur={82} shift={-30}/>
        {/* 3 · example card, right under the cards */}
        <div style={{ position: 'absolute', left: 24, right: 24, top: 552, animation: 'oaIn .5s .1s ease both' }}>
          <button type="button" onClick={() => onPick('run')} style={{
            all: 'unset', boxSizing: 'border-box', cursor: 'pointer', width: '100%', marginTop: 0, borderRadius: 20, padding: '16px 18px',
            background: ACCENT, display: 'flex', alignItems: 'center', gap: 12, boxShadow: '0 12px 30px rgba(237,122,156,0.45)', animation: 'oaPulse 3.2s ease-in-out infinite',
          }}>
            <Glyph cat="move" size={28} color="#fff"/>
            <div style={{ flex: 1, fontFamily: FONT }}>
              <div style={{ fontSize: 17, fontWeight: 800, color: '#fff' }}>Run for 30 minutes</div>
              <div style={{ fontSize: 12.5, fontWeight: 600, color: 'rgba(255,255,255,0.85)', marginTop: 2 }}>3 slots · 90 minutes a week</div>
            </div>
            <span aria-hidden="true" style={{ fontSize: 22, fontWeight: 800, color: '#fff' }}>›</span>
          </button>
          <div style={{ fontSize: 12.5, fontWeight: 600, color: 'rgba(255,255,255,0.6)', textAlign: 'center', marginTop: 12 }}>
            Tap a card to start with it, or{' '}
            <button type="button" onClick={onOther} style={{ all: 'unset', cursor: 'pointer', color: '#fff', fontWeight: 800, textDecoration: 'underline', textUnderlineOffset: 3, fontFamily: FONT }}>type your own</button>
          </div>
        </div>
        <div style={{ flex: 1 }}/>
        {/* options pinned to the bottom */}
        <div style={{ position: 'relative', padding: '0 24px 30px' }}>
          <div style={{ display: 'flex', justifyContent: 'space-between' }}>
            <button type="button" onClick={onHow} style={{ all: 'unset', cursor: 'pointer', fontSize: 15, fontWeight: 800, color: '#fff', fontFamily: FONT }}>How does this work?</button>
            <button type="button" onClick={onSkip} style={{ all: 'unset', cursor: 'pointer', fontSize: 15, fontWeight: 700, color: 'rgba(255,255,255,0.65)', fontFamily: FONT }}>Skip</button>
          </div>
        </div>
      </div>
    );
  };

  // ─── Intro visuals ───────────────────────────────────────────────────
  const CostVisual = () => (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 10, marginTop: 24 }}>
      {[['Morning run', '0 of 3 this week', 'move'], ['Spanish', 'Streak lost · 12 days', 'learn'], ['Guitar practice', 'Overdue since Monday', 'create']].map(([n, s, c], i) => (
        <Card key={n} style={{ display: 'flex', alignItems: 'center', gap: 12, opacity: 0.9 - i * 0.18, animation: `oaIn .45s ${i * 0.12}s ease both` }}>
          <div style={{ width: 22, height: 22, borderRadius: 7, border: `2px solid ${INK_DIM}` }}/>
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 15, fontWeight: 800, color: INK }}>{n}</div>
            <div style={{ fontSize: 12, fontWeight: 600, color: '#b5475f', marginTop: 2 }}>{s}</div>
          </div>
          <span style={{ fontSize: 10, fontWeight: 800, letterSpacing: 1, color: INK_SOFT }}>REMINDER</span>
        </Card>
      ))}
    </div>
  );
  const WeekBars = ({ days, cat, missed = null, moved = null, onTap }) => (
    <div style={{ display: 'grid', gridTemplateColumns: 'repeat(7,1fr)', gap: 6 }}>
      {DAYS.map((d, i) => {
        const on = days.includes(i);
        const isMissed = missed === i;
        const isMoved = moved === i;
        const inner = (
          <>
            <div style={{
              height: 74, borderRadius: 12, position: 'relative',
              background: isMissed ? 'transparent' : on ? th(cat).grad : PAPER_2,
              border: isMissed ? `2px dashed ${INK_DIM}` : '2px solid transparent',
              boxShadow: isMoved ? `0 0 0 2.5px ${PAPER}, 0 0 0 4.5px ${INK}` : 'none',
              transition: 'all .3s', display: 'flex', alignItems: 'flex-end', justifyContent: 'center', paddingBottom: 6, boxSizing: 'border-box',
            }}>
              {on && !isMissed && <Glyph cat={cat} size={16} color={th(cat).ink}/>}
            </div>
            <div style={{ fontSize: 10.5, fontWeight: 800, color: on || isMissed ? INK : INK_SOFT, textAlign: 'center', marginTop: 6 }}>{d}</div>
          </>
        );
        return onTap && (on || isMissed)
          ? <button type="button" key={d} onClick={() => onTap(i)} aria-label={`${d} slot`} style={{ all: 'unset', cursor: 'pointer', display: 'block' }}>{inner}</button>
          : <div key={d}>{inner}</div>;
      })}
    </div>
  );
  const PlanVisual = () => (
    <Card style={{ marginTop: 24, padding: 18 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 12, marginBottom: 16 }}>
        <GoalTile cat="move"/>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 20, fontWeight: 800, color: INK, letterSpacing: -0.4 }}>Run</div>
          <div style={{ fontSize: 13, fontWeight: 600, color: INK_SOFT }}>90 minutes a week</div>
        </div>
        <Chip bg={th('move').tint} ink={th('move').ink}>EDITABLE</Chip>
      </div>
      <WeekBars days={[0, 2, 4]} cat="move"/>
    </Card>
  );
  const FlexVisual = () => {
    const [t, setT] = React.useState(0);
    React.useEffect(() => { const id = setInterval(() => setT((x) => x + 1), 1800); return () => clearInterval(id); }, []);
    const missedNow = t % 2 === 1;
    return (
      <Card style={{ marginTop: 24, padding: 18 }}>
        <div style={{ fontSize: 13, fontWeight: 700, color: missedNow ? '#b5475f' : INK_SOFT, marginBottom: 14, transition: 'color .3s' }}>
          {missedNow ? 'Wednesday got busy. Thursday is open, so the run moves.' : 'Mon · Wed · Fri — three runs this week.'}
        </div>
        <WeekBars days={missedNow ? [0, 3, 4] : [0, 2, 4]} missed={missedNow ? 2 : null} moved={missedNow ? 3 : null} cat="move"/>
      </Card>
    );
  };
  const TimerVisual = () => {
    const [s, setS] = React.useState(1147);
    React.useEffect(() => { const id = setInterval(() => setS((x) => x + 1), 1000); return () => clearInterval(id); }, []);
    const pct = (s % 1800) / 1800;
    const R = 82, C = 2 * Math.PI * R;
    return (
      <div style={{ marginTop: 24, borderRadius: 24, background: th('move').grad, padding: '26px 18px', display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
        <Kicker color={th('move').ink}>Morning run · now</Kicker>
        <div style={{ position: 'relative', width: 200, height: 200, marginTop: 12 }}>
          <svg width="200" height="200" viewBox="0 0 200 200" aria-hidden="true" style={{ transform: 'rotate(-90deg)' }}>
            <circle cx="100" cy="100" r={R} stroke="rgba(255,255,255,0.45)" strokeWidth="12" fill="none"/>
            <circle cx="100" cy="100" r={R} stroke={th('move').ink} strokeWidth="12" fill="none" strokeLinecap="round" strokeDasharray={C} strokeDashoffset={C * (1 - pct)} style={{ transition: 'stroke-dashoffset 1s linear' }}/>
          </svg>
          <div style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', color: th('move').ink }}>
            <div style={{ fontSize: 40, fontWeight: 800, fontVariantNumeric: 'tabular-nums', letterSpacing: -1 }}>{String(Math.floor(s / 60)).padStart(2, '0')}:{String(s % 60).padStart(2, '0')}</div>
            <div style={{ fontSize: 12, fontWeight: 700, opacity: 0.8 }}>of 30:00</div>
          </div>
        </div>
      </div>
    );
  };

  // ─── Intro pager (Callsign-style interpolation) ───────────────────────
  // One continuous `pos` (0…4) drives everything, following the finger:
  //   • a single hero card reshapes between pages (rect, tilt, radius) and
  //     cross-fades its content; on the last page it grows a dark frame and
  //     becomes the phone standing in the morph scene
  //   • two satellite chips per page fly in at different speeds (k), with
  //     vertical drift (dy) and rotation drift (dr), as in Callsign
  //   • titles slide 70px and fade, page dots stretch
  // Release snaps with velocity; arrow keys work; buttons animate 620ms ease-out.
  const PW = 390;
  const lerp = (a, b, t) => a + (b - a) * t;
  const clamp01 = (v) => Math.max(0, Math.min(1, v));
  const HERO = [
    { x: 40, y: 182, w: 310, h: 180, r: -3, rad: 22, frame: 0 },
    { x: 28, y: 160, w: 334, h: 240, r: 0, rad: 24, frame: 0 },
    { x: 36, y: 176, w: 318, h: 226, r: 2, rad: 24, frame: 0 },
    { x: 66, y: 112, w: 258, h: 330, r: -2, rad: 30, frame: 0 },
    { x: 86, y: 262, w: 218, h: 480, r: 0, rad: 38, frame: 7 },
  ];
  const SAT = [
    [{ x: -76, y: 388, r: -4, k: 1.6, dy: 70, dr: -12, t: 'Streak lost · 12 days', tone: 'bad' }, { x: 92, y: 158, r: 5, k: 2.2, dy: -80, dr: 16, t: 'Reminder · 09:00', tone: 'dark' }],
    [{ x: 104, y: 150, r: 5, k: 1.6, dy: -70, dr: 14, t: 'Editable', tone: 'dark' }, { x: -90, y: 424, r: -4, k: 2.2, dy: 80, dr: -16, t: '3 slots · 90 min', tone: 'light' }],
    [{ x: -88, y: 164, r: -5, k: 1.6, dy: -70, dr: -14, t: 'Wednesday got busy', tone: 'bad' }, { x: 90, y: 424, r: 4, k: 2.2, dy: 90, dr: 18, t: 'Moved to Thursday', tone: 'good' }],
    [{ x: 96, y: 128, r: 6, k: 1.6, dy: -80, dr: 16, t: '18 min to last Tue', tone: 'dark' }, { x: -100, y: 432, r: -5, k: 2.2, dy: 80, dr: -14, t: 'Phone face down', tone: 'light' }],
    [], // morph page: no chips, so the moment itself is the focus
  ];
  const SAT_TONE = {
    bad: { bg: '#fff', fg: '#b5475f' }, good: { bg: THEME.move.tint, fg: THEME.move.ink },
    dark: { bg: INK, fg: '#fff' }, light: { bg: '#fff', fg: INK },
  };

  // Hero content, one layer per page (each drawn at its own page's size).
  const HeroCost = () => (
    <div style={{ padding: 16, display: 'flex', flexDirection: 'column', gap: 10 }}>
      {[['Morning run', '0 of 3 this week'], ['Spanish', 'Streak lost'], ['Guitar practice', 'Overdue since Monday']].map(([n, s2]) => (
        <div key={n} style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
          <span style={{ width: 22, height: 22, borderRadius: 7, border: `2px solid ${INK_DIM}`, flexShrink: 0 }}/>
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 15, fontWeight: 800, color: INK }}>{n}</div>
            <div style={{ fontSize: 12, fontWeight: 600, color: '#b5475f' }}>{s2}</div>
          </div>
        </div>
      ))}
    </div>
  );
  const HeroWeek = ({ days, missed, moved, label, sub }) => (
    <div style={{ padding: 18 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 12, marginBottom: 16 }}>
        <GoalTile cat="move"/>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 20, fontWeight: 800, color: INK, letterSpacing: -0.4 }}>{label}</div>
          <div style={{ fontSize: 13, fontWeight: 600, color: INK_SOFT }}>{sub}</div>
        </div>
      </div>
      <WeekBars days={days} missed={missed} moved={moved} cat="move"/>
    </div>
  );
  const HeroFlex = () => {
    const [t, setT] = React.useState(0);
    React.useEffect(() => { const id = setInterval(() => setT((x) => x + 1), 1700); return () => clearInterval(id); }, []);
    const m = t % 2 === 1;
    return <HeroWeek days={m ? [0, 3, 4] : [0, 2, 4]} missed={m ? 2 : null} moved={m ? 3 : null} label="Run" sub={m ? 'Re-planned around Wednesday' : 'Mon · Wed · Fri'}/>;
  };
  const HeroTimer = () => {
    const [s2, setS] = React.useState(1147);
    React.useEffect(() => { const id = setInterval(() => setS((x) => x + 1), 1000); return () => clearInterval(id); }, []);
    const R = 76, C = 2 * Math.PI * R, pct = (s2 % 1800) / 1800, t = th('move');
    return (
      <div style={{ height: '100%', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', color: t.ink }}>
        <Kicker color={t.ink}>Morning run · now</Kicker>
        <div style={{ position: 'relative', width: 184, height: 184, marginTop: 14 }}>
          <svg width="184" height="184" viewBox="0 0 184 184" aria-hidden="true" style={{ transform: 'rotate(-90deg)' }}>
            <circle cx="92" cy="92" r={R} stroke="rgba(255,255,255,0.45)" strokeWidth="12" fill="none"/>
            <circle cx="92" cy="92" r={R} stroke={t.ink} strokeWidth="12" fill="none" strokeLinecap="round" strokeDasharray={C} strokeDashoffset={C * (1 - pct)} style={{ transition: 'stroke-dashoffset 1s linear' }}/>
          </svg>
          <div style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center' }}>
            <div style={{ fontSize: 38, fontWeight: 800, fontVariantNumeric: 'tabular-nums', letterSpacing: -1 }}>{String(Math.floor(s2 / 60)).padStart(2, '0')}:{String(s2 % 60).padStart(2, '0')}</div>
            <div style={{ fontSize: 12, fontWeight: 700, opacity: 0.8 }}>of 30:00</div>
          </div>
        </div>
        <div style={{ display: 'flex', gap: 14, marginTop: 18 }}>
          {['■', '❚❚', '+'].map((g, n) => (
            <span key={n} aria-hidden="true" style={{ width: n === 1 ? 52 : 40, height: n === 1 ? 52 : 40, borderRadius: 99, background: n === 1 ? t.ink : 'rgba(255,255,255,0.5)', color: n === 1 ? '#fff' : t.ink, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 13, fontWeight: 800 }}>{g}</span>
          ))}
        </div>
      </div>
    );
  };
  // The phone's Today screen in the morph: the same three goals re-rank.
  const ReorderScreen = ({ s, i, carried }) => {
    const TOP_H = 104, ROW_H = 62, GAP = 8;
    return (
      <div style={{ padding: '10px 12px 14px' }}>
        <div aria-hidden="true" style={{ position: 'absolute', top: 9, left: '50%', width: 78, height: 22, marginLeft: -39, borderRadius: 14, background: '#141416' }}/>
        <div style={{ display: 'flex', justifyContent: 'space-between', padding: '3px 10px 0', fontSize: 11, fontWeight: 800, color: INK, fontVariantNumeric: 'tabular-nums' }}>
          <span>{s.when}</span><span aria-hidden="true">●●● ▭</span>
        </div>
        <div style={{ height: 16 }}/>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', padding: '2px 4px 0' }}>
          <Kicker>Today</Kicker>
          <span style={{ fontSize: 10, fontWeight: 800, color: INK_SOFT }}>{s.place}</span>
        </div>
        <div style={{ height: 10 }}/>
        <div style={{ position: 'relative', height: TOP_H + 2 * (ROW_H + GAP) }}>
          {Object.keys(TRIO).map((key) => {
            const pos = s.rank.findIndex((r) => r[0] === key);
            const top = pos === 0;
            const mine = carried && carried.slot === key;
            const g = mine ? { name: carried.short, cat: carried.cat } : TRIO[key], t = th(g.cat);
            const reason = mine ? s.gen[key].replace('{m}', carried.mins).replace('{h}', Math.max(2, Math.round(carried.mins / 2))) : s.rank[pos][1];
            const y = top ? 0 : TOP_H + GAP + (pos - 1) * (ROW_H + GAP);
            return (
              <div key={key} style={{
                position: 'absolute', left: 0, right: 0, top: y, height: top ? TOP_H : ROW_H, borderRadius: top ? 18 : 14, overflow: 'hidden',
                background: '#fff', boxShadow: top ? '0 10px 24px rgba(60,40,30,0.18)' : '0 1px 3px rgba(60,40,30,0.12)',
                transition: 'top .7s cubic-bezier(.3,.9,.3,1), height .7s cubic-bezier(.3,.9,.3,1), border-radius .5s, box-shadow .5s', zIndex: top ? 2 : 1,
              }}>
                <div aria-hidden="true" style={{ position: 'absolute', inset: 0, background: t.grad, opacity: top ? 1 : 0, transition: 'opacity .6s ease' }}/>
                <div style={{ position: 'relative', height: '100%', boxSizing: 'border-box', padding: top ? '12px 13px' : '10px 12px', display: 'flex', flexDirection: 'column', justifyContent: top ? 'space-between' : 'center' }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 9 }}>
                    <span style={{ width: top ? 24 : 20, height: top ? 24 : 20, borderRadius: 99, flexShrink: 0, background: top ? 'rgba(255,255,255,0.55)' : PAPER_2, color: top ? t.ink : INK_SOFT, fontSize: 11, fontWeight: 800, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>{pos + 1}</span>
                    <Glyph cat={g.cat} size={top ? 20 : 16} color={top ? t.ink : INK_SOFT}/>
                    <div style={{ flex: 1, minWidth: 0, paddingRight: mine ? 40 : 0 }}>
                      <div style={{ fontSize: top ? 15 : 13.5, fontWeight: 800, letterSpacing: top ? -0.2 : 0, color: top ? t.ink : INK, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{g.name}</div>
                      <div key={reason} style={{ fontSize: 11.5, fontWeight: 700, color: top ? t.ink : INK_SOFT, opacity: top ? 0.85 : 1, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', animation: 'oaIn .45s ease both' }}>{reason}</div>
                    </div>
                  </div>
                  {mine && <span style={{ position: 'absolute', top: top ? 10 : 8, right: 10, fontSize: 8.5, fontWeight: 800, letterSpacing: 1, color: '#fff', background: INK, borderRadius: 5, padding: '2px 5px' }}>YOURS</span>}
                  {top && <div style={{ height: 30, borderRadius: 10, background: t.ink, color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 11.5, fontWeight: 800, letterSpacing: 0.5 }}>START</div>}
                </div>
              </div>
            );
          })}
        </div>
      </div>
    );
  };

  function IntroPager({ startAt = 0, carried, onBack, onDone, onSkip }) {
    const N = 5, LAST = N - 1;
    const [pos, setPos] = React.useState(startAt);
    const [beat, setBeat] = React.useState(0);
    const [pinned, setPinned] = React.useState(false);
    const raf = React.useRef(0), drag = React.useRef(null), posRef = React.useRef(startAt);
    posRef.current = pos;
    const go = React.useCallback((t, dur = 620) => {
      t = Math.max(0, Math.min(LAST, t));
      cancelAnimationFrame(raf.current);
      const from = posRef.current, t0 = performance.now();
      const step = () => {
        const k = clamp01((performance.now() - t0) / dur), e = 1 - Math.pow(1 - k, 4);
        setPos(k >= 1 ? t : from + (t - from) * e);
        if (k < 1) raf.current = requestAnimationFrame(step);
      };
      raf.current = requestAnimationFrame(step);
    }, []);
    React.useEffect(() => () => cancelAnimationFrame(raf.current), []);
    React.useEffect(() => {
      const onKey = (e) => {
        if (e.key === 'ArrowRight') go(Math.round(posRef.current) + 1);
        if (e.key === 'ArrowLeft') go(Math.round(posRef.current) - 1);
      };
      window.addEventListener('keydown', onKey);
      return () => window.removeEventListener('keydown', onKey);
    }, [go]);
    const nearMorph = clamp01(1 - Math.abs(pos - LAST));
    React.useEffect(() => {
      if (nearMorph < 0.5 || pinned) return;
      const id = setInterval(() => setBeat((x) => (x + 1) % BEATS.length), 3600);
      return () => clearInterval(id);
    }, [nearMorph >= 0.5, pinned]);

    const down = (e) => {
      if (e.target.closest('button')) return;
      cancelAnimationFrame(raf.current);
      drag.current = { x: e.clientX, start: posRef.current, lx: e.clientX, lt: performance.now(), v: 0 };
      try { e.currentTarget.setPointerCapture(e.pointerId); } catch (err) { /* synthetic or unsupported */ }
    };
    const move = (e) => {
      const d = drag.current; if (!d) return;
      const now = performance.now(), dt = now - d.lt;
      if (dt > 0) d.v = 0.7 * ((e.clientX - d.lx) / dt) + 0.3 * d.v;
      d.lx = e.clientX; d.lt = now;
      let raw = d.start - (e.clientX - d.x) / PW;
      if (raw < 0) raw *= 0.35;
      if (raw > LAST) raw = LAST + (raw - LAST) * 0.35;
      setPos(raw);
    };
    const up = () => {
      const d = drag.current; if (!d) return;
      drag.current = null;
      const v = performance.now() - d.lt > 100 ? 0 : d.v, p = posRef.current;
      let t = Math.round(p);
      if (v < -0.3) t = Math.ceil(p); else if (v > 0.3) t = Math.floor(p);
      go(t, 480);
    };

    // Hero rect: interpolate between the two nearest pages.
    const a = Math.max(0, Math.min(LAST, Math.floor(pos))), b = Math.min(LAST, a + 1), f = clamp01(pos - a);
    const H = {}; ['x', 'y', 'w', 'h', 'r', 'rad', 'frame'].forEach((k) => { H[k] = lerp(HERO[a][k], HERO[b][k], f); });
    const s = BEATS[beat];
    const page = Math.round(pos);
    const ink = nearMorph > 0.5 ? s.ink : INK;
    const copy = COPY[Math.min(LAST, Math.max(0, page))];
    const layers = [<HeroCost/>, <HeroWeek days={[0, 2, 4]} label="Run" sub="90 minutes a week"/>, <HeroFlex/>, <HeroTimer/>, <ReorderScreen s={s} i={beat} carried={carried}/>];
    const layerBg = ['#fff', '#fff', '#fff', th('move').grad, PAPER];
    const last = page === LAST;
    const cta = last ? (carried ? `Plan my ${carried.short.toLowerCase()} week` : 'Set my goal') : copy.cta;

    return (
      <div onPointerDown={down} onPointerMove={move} onPointerUp={up} onPointerCancel={up}
        style={{ position: 'absolute', inset: 0, overflow: 'hidden', background: PAPER, touchAction: 'pan-y', userSelect: 'none' }}>
        {/* morph sky fades in as the hero becomes the phone */}
        <div aria-hidden="true" style={{ position: 'absolute', inset: 0, opacity: nearMorph }}>
          {BEATS.map((bb, n) => <div key={n} style={{ position: 'absolute', inset: 0, background: bb.bg, opacity: n === beat ? 1 : 0, transition: 'opacity 1.2s ease' }}/>)}
          <div style={{ position: 'absolute', right: 30, top: 86, width: 88, height: 88, borderRadius: 99, background: s.sun, opacity: s.sunOp, filter: 'blur(2px)', transition: 'all 1.2s ease', boxShadow: `0 0 60px ${s.sun}` }}/>
          <div style={{ position: 'absolute', inset: 0, opacity: s.rain, transition: 'opacity 1s' }}>
            {DROPS.map((d, n) => <span key={n} style={{ position: 'absolute', top: 60, left: d.left, width: 1.5, height: 18, borderRadius: 2, background: 'rgba(255,255,255,0.55)', animation: `oaDrop ${d.dur} ${d.delay} linear infinite` }}/>)}
          </div>
        </div>

        <div style={{ position: 'relative', zIndex: 4 }}><StatusBar time={nearMorph > 0.5 ? s.when : '9:41'} color={ink}/></div>
        <div style={{ position: 'relative', zIndex: 4, display: 'flex', alignItems: 'center', gap: 12, padding: '0 22px' }}>
          <button type="button" onClick={() => (pos < 0.5 ? onBack() : go(page - 1))} aria-label="Back" style={{ all: 'unset', cursor: 'pointer', color: ink, display: 'flex' }}>
            <svg width="16" height="14" viewBox="0 0 16 14" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M7 1 L1 7 L7 13 M1 7 H15"/></svg>
          </button>
          <div style={{ flex: 1 }}/>
          {!last && <button type="button" onClick={onSkip} style={{ all: 'unset', cursor: 'pointer', fontFamily: FONT, fontSize: 11, fontWeight: 800, letterSpacing: 0.6, color: INK_SOFT, opacity: 1 - nearMorph }}>SKIP</button>}
        </div>

        {/* the moment, written large in the sky above the phone */}
        {nearMorph > 0 && (
          <div aria-live="polite" style={{ position: 'absolute', zIndex: 3, left: 22, right: 22, top: 96, opacity: nearMorph, color: s.ink, transition: 'color 1s', pointerEvents: 'none' }}>
            <div key={'h' + beat} style={{ animation: 'oaIn .45s ease both' }}>
              <span style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3, color: s.ink === '#ffffff' || s.ink === '#e8f2f8' ? INK : '#fff', background: s.ink, borderRadius: 7, padding: '4px 9px' }}>{s.type}</span>
              <div style={{ display: 'flex', alignItems: 'baseline', gap: 10, marginTop: 10 }}>
                <span style={{ fontSize: 52, fontWeight: 800, letterSpacing: -2, lineHeight: 0.95, fontVariantNumeric: 'tabular-nums' }}>{s.when}</span>
                <span style={{ fontSize: 13, fontWeight: 800, letterSpacing: 0.4, opacity: 0.8 }}>{s.place} · {s.weather}</span>
              </div>
              <div style={{ fontSize: 22, fontWeight: 800, letterSpacing: -0.4, marginTop: 6 }}>{s.moment}</div>
              <div style={{ display: 'flex', gap: 5, marginTop: 9, flexWrap: 'wrap' }}>
                {s.chips.map((c) => <span key={c} style={{ fontSize: 11, fontWeight: 700, color: INK, background: 'rgba(255,255,255,0.72)', borderRadius: 99, padding: '4px 9px' }}>{c}</span>)}
              </div>
            </div>
          </div>
        )}

        {/* satellites behind and in front of the hero */}
        {SAT.map((pair, i) => pair.map((c, j) => {
          const d = i - pos, ad = Math.min(1, Math.abs(d));
          const o = Math.max(0, 1 - Math.abs(d) * 1.15);
          if (o <= 0) return null;
          const tone = SAT_TONE[c.tone];
          return (
            <div key={i + '-' + j} aria-hidden={o < 0.5} style={{
              position: 'absolute', zIndex: 3, left: '50%', top: 0, opacity: o, pointerEvents: 'none',
              transform: `translate(-50%,-50%) translate(${c.x + d * PW * c.k}px, ${c.y + d * Math.abs(d) * c.dy}px) rotate(${c.r + d * c.dr}deg) scale(${1 - 0.1 * ad})`,
              background: tone.bg, color: tone.fg, borderRadius: 14, padding: '9px 13px', fontSize: 13, fontWeight: 800, whiteSpace: 'nowrap',
              boxShadow: '0 10px 24px rgba(30,20,15,0.16)',
            }}>{c.t}</div>
          );
        }))}

        {/* the one card that morphs between pages */}
        <div style={{
          position: 'absolute', zIndex: 2, left: H.x, top: H.y, width: H.w, height: H.h, transform: `rotate(${H.r}deg)`,
          borderRadius: H.rad, padding: H.frame, boxSizing: 'border-box', background: `rgba(20,20,22,${Math.min(1, H.frame / 7)})`,
          boxShadow: `0 ${14 + 16 * nearMorph}px ${30 + 30 * nearMorph}px rgba(30,20,15,${0.16 + 0.18 * nearMorph})`,
        }} onMouseEnter={() => setPinned(true)} onMouseLeave={() => setPinned(false)}>
          <div style={{ position: 'relative', width: '100%', height: '100%', borderRadius: Math.max(0, H.rad - H.frame), overflow: 'hidden' }}>
            {layers.map((L, i) => {
              const o = clamp01(1 - Math.abs(pos - i) * 1.4);
              if (o <= 0) return null;
              const inner = HERO[i];
              return (
                <div key={i} style={{ position: 'absolute', left: 0, top: 0, width: inner.w - inner.frame * 2, height: inner.h - inner.frame * 2, opacity: o, background: layerBg[i], pointerEvents: Math.round(pos) === i ? 'auto' : 'none' }}>
                  {i === LAST
                    ? <div style={{ position: 'absolute', left: 0, top: 0, width: 260, height: (inner.h - inner.frame * 2) * 260 / (inner.w - inner.frame * 2), transform: `scale(${(inner.w - inner.frame * 2) / 260})`, transformOrigin: 'top left' }}>{L}</div>
                    : <div style={{ position: 'absolute', inset: 0 }}>{L}</div>}
                </div>
              );
            })}
          </div>
        </div>

        {/* bottom sheet: copy slides and fades with the pages */}
        <div style={{ position: 'absolute', zIndex: 5, left: 0, right: 0, bottom: 0, height: 300, background: PAPER, borderRadius: `${26 * nearMorph}px ${26 * nearMorph}px 0 0`, boxShadow: `0 -14px 34px rgba(0,0,0,${0.18 * nearMorph})`, padding: '18px 20px 22px', boxSizing: 'border-box' }}>
          <div style={{ display: 'flex', gap: 5, marginBottom: 12 }}>
            {COPY.slice(0, N).map((_, i) => {
              const ad = Math.min(1, Math.abs(i - pos));
              return <button type="button" key={i} aria-label={`Page ${i + 1} of ${N}`} onClick={() => go(i)} style={{ all: 'unset', cursor: 'pointer', height: 6, width: 6 + 16 * (1 - ad), borderRadius: 3, background: `rgba(28,28,30,${0.18 + 0.82 * (1 - ad)})` }}/>;
            })}
          </div>
          <div style={{ position: 'relative', height: 150 }}>
            {COPY.slice(0, N).map((c, i) => {
              const d = i - pos, o = 1 - Math.min(1, Math.abs(d) * 1.7);
              if (o <= 0) return null;
              const morph = i === LAST;
              return (
                <div key={i} aria-hidden={o < 0.5} style={{ position: 'absolute', inset: 0, opacity: o, transform: `translateX(${d * 70}px)` }}>
                  <Kicker>{morph && carried ? 'How it works · with your goal' : c.kicker}</Kicker>
                  <Title size={24}>{c.title}</Title>
                  {morph
                    ? <div key={'l' + beat} style={{ fontSize: 13.5, fontWeight: 700, lineHeight: 1.4, color: INK, marginTop: 8, animation: 'oaIn .4s ease both' }}>
                        {carried ? `${s.cond} ${s.rank[0][0] === carried.slot ? carried.short : TRIO[s.rank[0][0]].name} goes first.` : s.line}
                      </div>
                    : <Body>{c.body}</Body>}
                </div>
              );
            })}
          </div>
          <button type="button" onClick={() => (last ? onDone() : go(page + 1))} style={{ ...ctaStyle(true, false), marginTop: 6 }}>{cta}</button>
          <div style={{ textAlign: 'center', fontSize: 11, fontWeight: 600, color: INK_SOFT, marginTop: 8 }}>Swipe, tap the dots, or use the arrow keys</div>
        </div>
      </div>
    );
  }

  // ─── Steps ───────────────────────────────────────────────────────────
  const EnterGoal = ({ text, setText, times, setTimes, setKey }) => (
    <div style={{ marginTop: 20 }}>
      <label htmlFor="oa-goal" style={{ position: 'absolute', width: 1, height: 1, overflow: 'hidden', clip: 'rect(0 0 0 0)' }}>Your goal</label>
      <input id="oa-goal" value={text} onChange={(e) => { setText(e.target.value); setKey('custom'); }} placeholder="e.g. Run for 30 minutes" style={{
        width: '100%', boxSizing: 'border-box', height: 56, borderRadius: 16, border: `1.5px solid ${INK}`, padding: '0 16px',
        fontFamily: FONT, fontSize: 18, fontWeight: 700, color: INK, background: '#fff', outline: 'none',
      }}/>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginTop: 12 }}>
        {OB_CHIPS.map((c) => (
          <button type="button" key={c.key} onClick={() => { setText(c.text); setTimes(c.times); setKey(c.key); }} style={{
            all: 'unset', cursor: 'pointer', fontSize: 13, fontWeight: 700, color: INK, background: '#fff', borderRadius: 99, padding: '8px 13px',
            boxShadow: `inset 0 0 0 1px ${STROKE}`, fontFamily: FONT,
          }}>{c.label}</button>
        ))}
      </div>
      <Card style={{ marginTop: 22, display: 'flex', alignItems: 'center', gap: 12 }}>
        <div style={{ flex: 1 }}>
          <Kicker>How often</Kicker>
          <div style={{ fontSize: 22, fontWeight: 800, color: INK, marginTop: 4 }}>{times}× <span style={{ fontSize: 14, color: INK_SOFT }}>a week</span></div>
        </div>
        {[['−', -1], ['+', 1]].map(([l, d]) => (
          <button type="button" key={l} aria-label={d < 0 ? 'Fewer' : 'More'} onClick={() => setTimes(Math.max(1, Math.min(7, times + d)))} style={{
            width: 42, height: 42, borderRadius: 13, border: 'none', background: PAPER_2, color: INK, fontSize: 22, fontWeight: 800, cursor: 'pointer', fontFamily: FONT,
          }}>{l}</button>
        ))}
      </Card>
    </div>
  );

  const WeekSlots = ({ primary, plan, setMissed }) => (
    <div style={{ marginTop: 20 }}>
      <Card style={{ padding: 18 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 12, marginBottom: 16 }}>
          <GoalTile cat={primary.cat}/>
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 17, fontWeight: 800, color: INK }}>{primary.name}</div>
            <div style={{ fontSize: 12.5, fontWeight: 600, color: INK_SOFT }}>{plan.slots.length} slots · {fmt(primary.mins * plan.slots.length)} this week</div>
          </div>
        </div>
        <WeekBars days={plan.slots} missed={plan.missed} moved={plan.moved} cat={primary.cat} onTap={(d) => setMissed(plan.missed === d ? null : d)}/>
      </Card>
      <div style={{ fontSize: 13, fontWeight: 700, color: plan.missed !== null ? '#b5475f' : INK_SOFT, marginTop: 14, lineHeight: 1.45, minHeight: 38 }}>
        {plan.missed !== null
          ? (plan.moved !== null ? `${DAYS[plan.missed]} fell through. The slot moved to ${DAYS[plan.moved]}; the week still adds up.` : `${DAYS[plan.missed]} fell through, and the week has no room left. It counts what you did.`)
          : 'Tap a slot to miss it.'}
      </div>
    </div>
  );

  const AddGoal = ({ primaryKey, second, setSecond }) => (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 8, marginTop: 18 }}>
      {OB_GOALS.filter((g) => g.key !== primaryKey).map((g) => {
        const on = second === g.key;
        return (
          <button type="button" key={g.key} onClick={() => setSecond(on ? null : g.key)} aria-pressed={on} style={{
            all: 'unset', cursor: 'pointer', display: 'flex', alignItems: 'center', gap: 12, padding: 12, borderRadius: 16,
            background: on ? th(g.cat).tint : '#fff', boxShadow: on ? `inset 0 0 0 2px ${th(g.cat).ink}` : '0 1px 3px rgba(60,40,30,0.12)', fontFamily: FONT,
          }}>
            <GoalTile cat={g.cat} size={36} radius={11}/>
            <div style={{ flex: 1 }}>
              <div style={{ fontSize: 15, fontWeight: 800, color: INK }}>{g.name}</div>
              <div style={{ fontSize: 12, fontWeight: 600, color: INK_SOFT, marginTop: 1 }}>{g.sub}</div>
            </div>
            <span aria-hidden="true" style={{ width: 22, height: 22, borderRadius: 99, background: on ? th(g.cat).ink : 'transparent', border: on ? 'none' : `2px solid ${INK_DIM}`, color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 13, fontWeight: 800 }}>{on ? '✓' : ''}</span>
          </button>
        );
      })}
    </div>
  );

  const Permissions = ({ on, setOn, notif, setNotif }) => {
    const offNames = PERMS.filter((_, i) => !on[i]);
    return (
      <div style={{ marginTop: 18 }}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          {PERMS.map((p, i) => {
            const a = on[i];
            return (
              <div key={p.name} style={{ borderRadius: 16, padding: 14, background: a ? '#fff' : 'rgba(255,255,255,0.45)', boxShadow: a ? '0 1px 3px rgba(60,40,30,0.12)' : `inset 0 0 0 1px ${STROKE}`, transition: 'all .25s' }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
                  <div style={{ flex: 1 }}>
                    <div style={{ fontSize: 16, fontWeight: 800, color: a ? INK : 'rgba(28,28,30,0.5)' }}>{p.name}</div>
                    <div style={{ fontSize: 13, fontWeight: 500, lineHeight: 1.4, color: a ? '#3a3a3e' : 'rgba(28,28,30,0.45)', marginTop: 3 }}>{p.why}</div>
                  </div>
                  <Toggle on={a} label={p.name} onClick={() => setOn(on.map((v, n) => (n === i ? !v : v)))}/>
                </div>
                <div style={{ marginTop: 10, display: 'flex', gap: 10, borderRadius: 12, padding: '9px 11px', background: a ? THEME.focus.tint : PAPER_2, opacity: a ? 1 : 0.6, transition: 'all .25s' }}>
                  <span aria-hidden="true" style={{ width: 3, borderRadius: 2, background: a ? ACCENT : INK_DIM, flexShrink: 0 }}/>
                  <div style={{ fontSize: 12, fontWeight: 600, lineHeight: 1.4, color: a ? '#4a1f23' : 'rgba(28,28,30,0.5)', textDecoration: a ? 'none' : 'line-through' }}>{p.example}</div>
                </div>
              </div>
            );
          })}
        </div>
        <div aria-live="polite" style={{ fontSize: 12.5, fontWeight: 600, color: INK_SOFT, lineHeight: 1.45, marginTop: 10, minHeight: 18 }}>
          {offNames.length ? `${offNames.map((p) => p.name).join(' and ')} off: ${offNames.map((p) => p.off).join(' and ')} stay unavailable, and goals that need them will ask you instead.` : 'You can change any of these later in Settings.'}
        </div>
        <div style={{ marginTop: 14, borderRadius: 16, padding: '12px 14px', background: PAPER_2, display: 'flex', alignItems: 'center', gap: 12 }}>
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 14, fontWeight: 800 }}>And notifications</div>
            <div style={{ fontSize: 12, fontWeight: 600, color: INK_SOFT, marginTop: 2, lineHeight: 1.35 }}>One quiet nudge when a moment lands. Never a reminder to dismiss.</div>
          </div>
          <Toggle on={notif} label="Notifications" onClick={() => setNotif(!notif)}/>
        </div>
      </div>
    );
  };

  const Moments = ({ moments, kept, setKept }) => (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 10, marginTop: 18 }}>
      {moments.map((m) => {
        const on = kept.has(m.id);
        return (
          <div key={m.id} style={{ borderRadius: 18, padding: 14, background: on ? th(m.cat).grad : '#fff', boxShadow: on ? 'none' : `inset 0 0 0 1px ${STROKE}`, transition: 'all .25s' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
              <Glyph cat={m.cat} size={22} color={on ? th(m.cat).ink : INK_SOFT}/>
              <div style={{ flex: 1 }}>
                <div style={{ fontSize: 16, fontWeight: 800, color: on ? th(m.cat).ink : INK }}>{m.name}</div>
                <div style={{ fontSize: 12, fontWeight: 600, color: on ? th(m.cat).ink : INK_SOFT, opacity: 0.85, marginTop: 1 }}>{m.when}</div>
              </div>
              <Toggle on={on} label={`Keep ${m.name}`} onClick={() => { const n = new Set(kept); on ? n.delete(m.id) : n.add(m.id); setKept(n); }}/>
            </div>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 5, marginTop: 10 }}>
              {m.chips.map((c) => <Chip key={c} ink={on ? th(m.cat).ink : INK_SOFT} bg={on ? 'rgba(255,255,255,0.55)' : PAPER}>{c}</Chip>)}
            </div>
          </div>
        );
      })}
    </div>
  );

  const WeekOnWeek = ({ week }) => {
    const all = week.hist.concat(week.mins);
    const max = Math.max(...all);
    const labels = ['3 wks ago', '2 wks ago', 'Last week', 'This week'];
    return (
      <Card style={{ marginTop: 20, padding: 18 }}>
        <div style={{ display: 'flex', alignItems: 'baseline', gap: 8 }}>
          <div style={{ fontSize: 34, fontWeight: 800, color: INK, letterSpacing: -1, fontVariantNumeric: 'tabular-nums' }}>{fmt(week.mins)}</div>
          <div style={{ fontSize: 13, fontWeight: 800, color: '#16402f', background: THEME.move.tint, borderRadius: 99, padding: '3px 9px' }}>+{fmt(week.mins - week.hist[2])}</div>
        </div>
        <div style={{ fontSize: 12.5, fontWeight: 600, color: INK_SOFT }}>planned this week, against {fmt(week.hist[2])} last week</div>
        <div style={{ display: 'flex', alignItems: 'flex-end', gap: 12, height: 150, marginTop: 18 }}>
          {all.map((m, i) => (
            <div key={i} style={{ flex: 1, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 6 }}>
              <div style={{ fontSize: 11, fontWeight: 800, color: i === 3 ? INK : INK_SOFT, fontVariantNumeric: 'tabular-nums' }}>{fmt(m)}</div>
              <div style={{ width: '100%', height: Math.max(10, (m / max) * 110), borderRadius: 10, background: i === 3 ? ACCENT : PAPER_2, animation: `oaGrow .6s ${i * 0.1}s cubic-bezier(.2,.7,.3,1) both`, transformOrigin: 'bottom' }}/>
              <div style={{ fontSize: 10, fontWeight: 700, color: INK_SOFT, textAlign: 'center' }}>{labels[i]}</div>
            </div>
          ))}
        </div>
      </Card>
    );
  };

  const Ready = ({ armed, permCount }) => (
    <div style={{ marginTop: 18 }}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
        {armed.map((a, i) => (
          <div key={a.name} style={{ display: 'flex', alignItems: 'center', gap: 12, borderRadius: 16, padding: 12, background: th(a.cat).grad, animation: `oaIn .4s ${i * 0.1}s ease both` }}>
            <Glyph cat={a.cat} size={24} color={th(a.cat).ink}/>
            <div style={{ flex: 1 }}>
              <div style={{ fontSize: 15, fontWeight: 800, color: th(a.cat).ink }}>{a.name}</div>
              <div style={{ fontSize: 12, fontWeight: 600, color: th(a.cat).ink, opacity: 0.8 }}>{a.window}</div>
            </div>
            <span style={{ fontSize: 11, fontWeight: 800, color: th(a.cat).ink }}>{a.target}</span>
          </div>
        ))}
      </div>
      <div style={{ display: 'flex', gap: 8, marginTop: 14 }}>
        <Chip bg="#fff">{permCount} of 4 signals on</Chip>
        <Chip bg="#fff">Week re-plans itself</Chip>
      </div>
    </div>
  );

  const ctaStyle = (enabled, accent) => ({
    width: '100%', height: 56, borderRadius: 18, border: 'none', marginTop: 16,
    cursor: enabled ? 'pointer' : 'default',
    background: enabled ? (accent ? ACCENT : INK) : 'rgba(28,28,30,0.12)',
    color: enabled ? '#fff' : 'rgba(28,28,30,0.45)',
    fontSize: 15, fontWeight: 800, fontFamily: FONT, letterSpacing: 0.4, textTransform: 'uppercase',
    boxShadow: enabled && accent ? '0 10px 26px rgba(237,122,156,0.45)' : 'none', transition: 'background .2s',
  });
  const skipStyle = {
    width: '100%', border: 'none', background: 'transparent', cursor: 'pointer', marginTop: 10,
    color: INK_SOFT, fontFamily: FONT, fontSize: 11, fontWeight: 800, letterSpacing: 0.6, textTransform: 'uppercase', padding: 4,
  };

  // ─── App ─────────────────────────────────────────────────────────────
  function OnboardingAltApp({ onEnter, Paywall } = {}) {
    const [screen, setScreen] = React.useState('welcome'); // welcome | flow | paywall | done
    const [step, setStep] = React.useState(0);
    const [goalText, setGoalText] = React.useState('Run for 30 minutes');
    const [goalKey, setGoalKey] = React.useState('run');
    const [times, setTimes] = React.useState(3);
    const [missed, setMissed] = React.useState(null);
    const [second, setSecond] = React.useState(null);
    const [perms, setPerms] = React.useState([true, true, true, false]);
    const [notif, setNotif] = React.useState(true);
    const [kept, setKept] = React.useState(new Set(['primary', 'second', 'batch']));
    const [plan, setPlanChoice] = React.useState(null);
    const [carried, setCarried] = React.useState(null); // goal picked on the welcome screen

    const primary = (() => {
      const g = OB_GOALS.find((x) => x.key === goalKey);
      if (g) return g;
      return { key: 'custom', name: goalText || 'Your goal', cat: carried ? carried.cat : 'focus', window: '', mins: carried ? carried.mins : 25 };
    })();
    const weekPlan = (() => {
      const order = DAY_ORDER[primary.key] || DAY_ORDER.custom;
      let slots = order.slice(0, times).sort((a, b) => a - b);
      const m = missed !== null && slots.includes(missed) ? missed : null;
      let moved = null;
      if (m !== null) {
        const free = [0, 1, 2, 3, 4, 5, 6].filter((d) => !slots.includes(d) && d > m);
        slots = slots.filter((d) => d !== m);
        if (free.length) { moved = free[0]; slots = slots.concat(moved).sort((a, b) => a - b); }
      }
      return { slots, missed: m, moved };
    })();
    const sec = second ? OB_GOALS.find((g) => g.key === second) : null;
    const moments = [
      { id: 'primary', name: primary.name, cat: primary.cat, when: primary.window || 'Whenever the week has room',
        chips: primary.key === 'run' ? ['Dry', 'Daylight', 'Rings not closed'] : primary.key === 'guitar' ? ['Home alone', 'After 17:00', '20 min free'] : primary.key === 'spanish' ? ['Moving', 'Headphones in', 'Offline'] : primary.key === 'read' ? ['Home', 'After 21:00', 'Quiet'] : ['Home', 'Free time', 'No meetings'] },
      sec ? { id: 'second', name: sec.name, cat: sec.cat, when: sec.window, chips: sec.sub.split(' · ') } : null,
      { id: 'batch', name: 'Evening upkeep', cat: 'chores', when: 'Four small things in one block, home after 18:00', chips: ['Home', 'After 18:00', 'Low energy is fine'] },
    ].filter(Boolean);
    const week = (() => {
      const mins = primary.mins * times + (sec ? sec.mins * 3 : 0);
      const r5 = (m) => Math.max(10, Math.round(m / 5) * 5);
      return { mins, hist: [r5(mins * 0.32), r5(mins * 0.52), r5(mins * 0.74)] };
    })();
    const armed = [
      { name: primary.name, cat: primary.cat, window: weekPlan.slots.length + ' slots this week · ' + (primary.window || 'window to set'), target: times + '× / week' },
      sec ? { name: sec.name, cat: sec.cat, window: sec.window, target: '3× / week' } : null,
      kept.has('batch') ? { name: 'Evening upkeep', cat: 'chores', window: 'Home after 18:00, rain helps', target: '2× / week' } : null,
    ].filter(Boolean);

    const slotFor = (cat) => (cat === 'move' ? 'run' : cat === 'chores' ? 'kitchen' : 'guitar');
    // Tapping a card carries the goal into the short explainer (the morph),
    // where it takes one of the three reordering slots, then on to the week.
    const startWith = (welKey) => {
      const [hero, text, t, weekMins, cat] = WEL[welKey];
      setCarried({ name: text, short: hero, cat, mins: Math.round(weekMins / t), slot: slotFor(cat) });
      setGoalText(text); setTimes(Math.min(7, t)); setMissed(null);
      setGoalKey(['run', 'guitar', 'spanish', 'read', 'stretch'].includes(welKey) ? welKey : 'custom');
      setScreen('flow'); setStep(MORPH_STEP);
    };
    const startOther = () => {
      setCarried(null); setGoalText(''); setGoalKey('custom'); setMissed(null);
      setScreen('flow'); setStep(FIRST_STEP);
    };
    const finish = () => setScreen(Paywall || (window.PaywallParts && window.PaywallParts.Screen) ? 'paywall' : 'done');
    const enterApp = () => (onEnter ? onEnter() : (setScreen('welcome'), setStep(0), setPlanChoice(null)));
    const next = () => (step >= COPY.length - 1 ? finish() : setStep(step + 1));
    const back = () => (step === 0 || (carried && step === MORPH_STEP) ? setScreen('welcome') : carried && step === FIRST_STEP + 1 ? setStep(MORPH_STEP) : setStep(step - 1));

    const c = COPY[step];
    const permCount = perms.filter(Boolean).length;
    const canGo = step === FIRST_STEP ? goalText.trim().length > 0 : true;
    const cta = step === 8 ? (permCount === 4 ? 'Suggest my moments' : `Continue with ${permCount} of 4`)
      : step === 7 && !second ? 'Skip for now' : c.cta;
    const inSteps = step >= FIRST_STEP;
    const PaywallScreen = Paywall || (window.PaywallParts && window.PaywallParts.Screen);

    const visual = (() => {
      switch (step) {
        case 0: return <CostVisual/>;
        case 1: return <PlanVisual/>;
        case 2: return <FlexVisual/>;
        case 3: return <TimerVisual/>;
        case 5: return <EnterGoal text={goalText} setText={(v) => { setGoalText(v); setCarried(null); }} times={times} setTimes={(t) => { setTimes(t); setMissed(null); }} setKey={setGoalKey}/>;
        case 6: return <WeekSlots primary={primary} plan={weekPlan} setMissed={setMissed}/>;
        case 7: return <AddGoal primaryKey={primary.key} second={second} setSecond={setSecond}/>;
        case 8: return <Permissions on={perms} setOn={setPerms} notif={notif} setNotif={setNotif}/>;
        case 9: return <Moments moments={moments} kept={kept} setKept={setKept}/>;
        case 10: return <WeekOnWeek week={week}/>;
        case 11: return <Ready armed={armed} permCount={permCount}/>;
        default: return null;
      }
    })();

    return (
      <div style={{ width: '100%', height: '100%', position: 'relative', overflow: 'hidden', background: PAPER, color: INK, fontFamily: FONT, WebkitFontSmoothing: 'antialiased' }}>
        <style>{`
          @keyframes oaRail { from { transform: none } to { transform: translateX(-1316px) } }
          @keyframes oaGlow { 0%,100% { opacity: .6 } 50% { opacity: 1 } }
          @keyframes oaPulse { 0%,100% { transform: scale(1) } 50% { transform: scale(1.02) } }
          @keyframes oaIn { from { opacity: 0; transform: translateY(10px) } to { opacity: 1; transform: none } }
          @keyframes oaSwap { from { opacity: 0; transform: translateX(40px) } to { opacity: 1; transform: none } }
          @keyframes oaDrop { 0% { transform: translateY(0); opacity: 0 } 18% { opacity: 1 } 100% { transform: translateY(620px); opacity: 0 } }
          @keyframes oaGrow { from { transform: scaleY(0) } to { transform: scaleY(1) } }
          @keyframes oaFade { from { opacity: 0 } to { opacity: 1 } }
          @media (prefers-reduced-motion: reduce) { * { animation-duration: .01ms !important; animation-iteration-count: 1 !important } }
        `}</style>

        {screen === 'welcome' && (
          <Welcome onPick={startWith} onOther={startOther} onHow={() => { setCarried(null); setScreen('flow'); setStep(0); }} onSkip={enterApp}/>
        )}

        {screen !== 'welcome' && step <= MORPH_STEP && (
          <IntroPager key={'intro-' + step} startAt={step} carried={carried}
            onBack={() => setScreen('welcome')}
            onDone={() => setStep(carried ? FIRST_STEP + 1 : FIRST_STEP)}
            onSkip={() => setStep(carried ? FIRST_STEP + 1 : FIRST_STEP)}/>
        )}

        {screen !== 'welcome' && step > MORPH_STEP && (
          <div style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column' }}>
            <StatusBar time="9:41"/>
            <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '4px 22px 10px' }}>
              <button type="button" onClick={back} aria-label="Back" style={{ border: 'none', background: 'transparent', cursor: 'pointer', padding: 0, width: 24, height: 24, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                <svg width="16" height="14" viewBox="0 0 16 14" fill="none" stroke={INK} strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M7 1 L1 7 L7 13 M1 7 H15"/></svg>
              </button>
              <div style={{ flex: 1, display: 'flex', gap: 5 }}>
                {(inSteps ? [0, 1, 2, 3, 4, 5, 6] : [0, 1, 2, 3, 4]).map((n) => {
                  const cur = inSteps ? step - FIRST_STEP : step;
                  return (
                    <div key={n} style={{ flex: 1, height: 4, borderRadius: 2, background: 'rgba(28,28,30,0.10)', overflow: 'hidden' }}>
                      <div style={{ height: '100%', width: n <= cur ? '100%' : '0%', background: INK, transition: 'width .35s cubic-bezier(.2,.7,.3,1)' }}/>
                    </div>
                  );
                })}
              </div>
              {!inSteps && (
                <button type="button" onClick={() => setStep(FIRST_STEP)} style={{ border: 'none', background: 'transparent', cursor: 'pointer', fontFamily: FONT, fontSize: 11, fontWeight: 800, letterSpacing: 0.6, color: INK_SOFT }}>SKIP</button>
              )}
            </div>
            <div key={step} onWheel={(e) => e.stopPropagation()} style={{ flex: 1, overflowY: 'auto', padding: '6px 20px 16px', animation: 'oaIn .35s ease both' }}>
              <Kicker>{c.kicker}</Kicker>
              <Title>{c.title}</Title>
              <Body>{c.body}</Body>
              {visual}
            </div>
            <div style={{ padding: '0 18px 26px', background: PAPER, borderTop: `0.5px solid ${STROKE}` }}>
              <button type="button" onClick={next} disabled={!canGo} style={ctaStyle(canGo, step === COPY.length - 1)}>{cta}</button>
            </div>
          </div>
        )}

        {PaywallScreen && (
          <div style={{
            position: 'absolute', inset: 0, zIndex: 45,
            transform: screen === 'paywall' ? 'translateY(0)' : 'translateY(100%)',
            opacity: screen === 'paywall' ? 1 : 0, transition: 'transform .4s cubic-bezier(.2,.7,.2,1), opacity .3s ease',
            pointerEvents: screen === 'paywall' ? 'auto' : 'none', boxShadow: '0 -16px 40px rgba(0,0,0,0.12)',
          }}>
            <PaywallScreen highlightToggl={false} onSubscribe={() => { setPlanChoice('pro'); setScreen('done'); }} onSkip={() => { setPlanChoice('free'); setScreen('done'); }}/>
          </div>
        )}

        {screen === 'done' && (
          <button type="button" onClick={enterApp} style={{
            all: 'unset', position: 'absolute', inset: 0, zIndex: 50, background: 'rgba(244,244,247,0.94)',
            backdropFilter: 'blur(8px)', WebkitBackdropFilter: 'blur(8px)', cursor: 'pointer',
            display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 16, padding: 40, textAlign: 'center', animation: 'oaFade .25s ease',
          }}>
            <div style={{ width: 64, height: 64, borderRadius: 18, background: ACCENT, display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 8px 22px rgba(237,122,156,0.4)' }}>
              <svg width="32" height="32" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M3 18 L9 12 L13 15 L21 6"/><path d="M15 6 L21 6 L21 12"/></svg>
            </div>
            <div style={{ fontSize: 20, fontWeight: 800, color: INK, letterSpacing: -0.5, fontFamily: FONT }}>{plan === 'pro' ? 'Welcome to Momentum Pro' : 'Welcome to Momentum'}</div>
            <div style={{ fontSize: 13, color: INK_SOFT, lineHeight: 1.45, maxWidth: 250, fontFamily: FONT }}>
              Your moments are live and Today has its first picks. {onEnter ? 'Tap anywhere to open Today.' : 'Tap anywhere to replay.'}
            </div>
          </button>
        )}
      </div>
    );
  }

  return { App: OnboardingAltApp };
})();

window.OnboardingAltApp = OnboardingAlt.App;

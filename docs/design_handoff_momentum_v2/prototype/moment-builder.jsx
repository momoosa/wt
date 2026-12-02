// Glow — Moment builder (README §19)
//
// A delightful, low-friction editor for moments, in the spirit of the onboarding morph:
//   • a living SCENE that reacts to every condition (house appears, sun rises along its
//     arc, rain falls, another goal floats in with a filling ring, a calendar gap opens…)
//   • a STICKER palette — tap to add a condition; it pops into the scene and the sentence
//   • a SENTENCE of tokens — "When I'm at home · it's sunny · in the morning"; tap to tweak
//   • an auto NAME ("Sunny mornings at home") and a FREQUENCY gut-check
//     ("About 4× last week · next: Sat ~08:40") so over-specific moments are obvious.
//
// Exposes window.MomentBuilderApp({ preset, goalName, onClose, onSave }) and window.MOMENT_BUILDER.

const MomentBuilder = (() => {
  const { THEME, INK, INK_SOFT, INK_DIM, PAPER, PAPER_2, FONT, Glyph, StatusBar } = window.GLOW_KIT;
  const SUNSET = 'linear-gradient(135deg, #FF9D8E 0%, #ED7A9C 50%, #C580DD 100%)';
  const STROKE = 'rgba(28,28,30,0.08)';

  // ─── reference data ────────────────────────────────────────────────────
  const GOALS = [
    { id: 'run', t: 'Morning run', short: 'a run', ing: 'running', cat: 'move' },
    { id: 'kitchen', t: 'Kitchen ten minutes', short: 'the kitchen', ing: 'tidying the kitchen', cat: 'chores' },
    { id: 'deep', t: 'Deep work', short: 'deep work', ing: 'in deep work', cat: 'focus' },
    { id: 'guitar', t: 'Guitar practice', short: 'guitar', ing: 'playing guitar', cat: 'create' },
    { id: 'meditate', t: 'Meditate', short: 'meditating', ing: 'meditating', cat: 'meditate' },
    { id: 'gym', t: 'Gym session', short: 'the gym', ing: 'at the gym', cat: 'move' },
  ];
  const goalById = (id) => GOALS.find((g) => g.id === id) || GOALS[0];

  const PLACES = { home: 'at home', work: 'at work', gym: 'at the gym', out: 'out and about' };
  const WEATHER = { sun: "it's sunny", dry: "it's dry", rain: "it's raining", cold: "it's cold", warm: "it's warm" };
  const WEATHER_ADJ = { sun: 'Sunny', dry: 'Dry', rain: 'Rainy', cold: 'Chilly', warm: 'Warm' };
  const MOODS = { low: "I'm drained", ok: "I'm feeling okay", high: "I'm feeling great" };
  const FOCI = { work: 'in Work Focus', personal: 'in Personal Focus', reading: 'in Reading Focus' };
  const DAYPARTS = [
    ['morning', 'Morning', 360, 660], ['midday', 'Lunchtime', 690, 840], ['afternoon', 'Afternoon', 840, 1050],
    ['evening', 'Evening', 1050, 1290], ['night', 'Night', 1260, 1410],
  ];
  const hhmm = (m) => `${String(Math.floor(m / 60) % 24).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
  const daypartOf = (start, end) => {
    const mid = (start + end) / 2;
    return (DAYPARTS.find(([, , s, e]) => mid >= s && mid < e) || DAYPARTS[mid < 360 ? 4 : 3]);
  };

  const STICKERS = [
    { type: 'place', label: 'Where', icon: 'house' },
    { type: 'time', label: 'Time of day', icon: 'sun' },
    { type: 'weather', label: 'Weather', icon: 'cloud' },
    { type: 'goal', label: 'Another goal', icon: 'link' },
    { type: 'calendar', label: 'Calendar', icon: 'cal' },
    { type: 'mood', label: 'How I feel', icon: 'face' },
    { type: 'bedtime', label: 'Before bed', icon: 'moon' },
    { type: 'focus', label: 'Focus mode', icon: 'focus' },
  ];
  const DEFAULTS = {
    place: { v: 'home' }, time: { start: 360, end: 660, days: 'every' }, weather: { v: 'sun' },
    goal: { goal: 'run', mode: 'after', amount: 20, unit: 'min', period: 'today' },
    calendar: { mode: 'gap', min: 20 }, mood: { v: 'low' }, bedtime: { min: 60 }, focus: { v: 'work' },
  };

  // ─── "or" within a sticker ─────────────────────────────────────────────
  // Multi-select stickers (place, weather, time, mood, focus) keep a primary value
  // plus alternatives: { v, alts: [] } / { start, end, extra: [{start, end}] }.
  // Across stickers it's always AND — an "or" between stickers is a second moment.
  const vals = (c) => [c.v, ...(c.alts || [])];
  function toggleVal(c, k) {
    const vs = vals(c);
    if (vs.includes(k)) {
      if (vs.length === 1) return c;
      const n = vs.filter((x) => x !== k);
      return { ...c, v: n[0], alts: n.slice(1) };
    }
    return { ...c, alts: [...(c.alts || []), k] };
  }
  const windows = (c) => [{ start: c.start, end: c.end }, ...(c.extra || [])];
  function toggleWindow(c, s, e) {
    const ws = windows(c);
    const i = ws.findIndex((w) => w.start === s && w.end === e);
    if (i >= 0) {
      if (ws.length === 1) return c;
      const n = ws.filter((_, j) => j !== i);
      return { ...c, start: n[0].start, end: n[0].end, extra: n.slice(1) };
    }
    return { ...c, extra: [...(c.extra || []), { start: s, end: e }] };
  }
  const MULTI = ['place', 'weather', 'time', 'mood', 'focus'];
  const WEATHER_WORD = { sun: 'sunny', dry: 'dry', rain: 'raining', cold: 'cold', warm: 'warm' };
  const MOOD_WORD = { low: 'drained', ok: 'okay', high: 'feeling great' };
  const FOCUS_WORD = { work: 'Work', personal: 'Personal', reading: 'Reading' };

  // ─── words ─────────────────────────────────────────────────────────────
  function phrase(c) {
    switch (c.type) {
      case 'place': return vals(c).map((v, i) => (i === 0 ? PLACES[v] : PLACES[v].replace(/^at /, ''))).join(' or ');
      case 'time': {
        const ws = windows(c);
        const exact = ws.every((w) => { const [, , s, e] = daypartOf(w.start, w.end); return w.start === s && w.end === e; });
        const days = c.days === 'weekdays' ? ' on weekdays' : c.days === 'weekends' ? ' at weekends' : '';
        const core = exact
          ? `in the ${ws.map((w) => daypartOf(w.start, w.end)[1].toLowerCase()).join(' or ')}`
          : ws.map((w) => `${hhmm(w.start)}–${hhmm(w.end)}`).join(' or ');
        return core + days;
      }
      case 'weather': return `it's ${vals(c).map((v) => WEATHER_WORD[v]).join(' or ')}`;
      case 'goal': {
        const g = goalById(c.goal);
        if (c.mode === 'during') return `while I'm ${g.ing}`;
        const amt = c.unit === 'min' ? `${c.amount} min of ${g.t}` : `${c.amount} × ${g.t}`;
        return `after ${amt} ${c.period === 'week' ? 'this week' : 'today'}`;
      }
      case 'calendar': return c.mode === 'gap' ? `I have ${c.min}+ min free` : 'right after a meeting';
      case 'mood': return `I'm ${vals(c).map((v) => MOOD_WORD[v]).join(' or ')}`;
      case 'bedtime': return `${c.min} min before bed`;
      case 'focus': return `in ${vals(c).map((v) => FOCUS_WORD[v]).join(' or ')} Focus`;
      default: return '';
    }
  }

  function autoName(conds) {
    if (!conds.length) return 'A new moment';
    const find = (t) => conds.find((c) => c.type === t);
    const w = find('weather'), t = find('time'), p = find('place'), g = find('goal'), cal = find('calendar'),
      m = find('mood'), b = find('bedtime'), f = find('focus');
    const NOUNS = { morning: 'mornings', midday: 'lunchtimes', afternoon: 'afternoons', evening: 'evenings', night: 'nights' };
    const noun = t ? windows(t).map((x) => NOUNS[daypartOf(x.start, x.end)[0]]).filter((v, i, a) => a.indexOf(v) === i).join(' & ') : null;
    // Lead with the most distinctive part, then add at most two qualifiers.
    let lead;
    if (noun || w) lead = `${w ? vals(w).map((v, i) => (i ? WEATHER_ADJ[v].toLowerCase() : WEATHER_ADJ[v])).join(' or ') + ' ' : ''}${noun || 'days'}`;
    else if (g) lead = g.mode === 'during' ? `While ${goalById(g.goal).ing}` : `After ${goalById(g.goal).short}`;
    else if (cal) lead = cal.mode === 'gap' ? 'Free gaps' : 'Between meetings';
    else if (b) lead = 'Before bed';
    else if (m) lead = { low: 'Drained moments', ok: 'Okay moments', high: 'Good-mood moments' }[m.v];
    else if (f) lead = `${f.v === 'work' ? 'Work' : f.v === 'personal' ? 'Personal' : 'Reading'} Focus time`;
    else lead = 'Moments';
    const quals = [];
    if (p) quals.push(vals(p).length > 1 ? `at ${vals(p).map((v) => PLACES[v].replace(/^at (the )?/, '')).join(' or ')}` : PLACES[p.v]);
    if (g && (noun || w)) quals.push(g.mode === 'during' ? `while ${goalById(g.goal).ing}` : `after ${goalById(g.goal).short}`);
    if (cal && !lead.startsWith('Free') && !lead.startsWith('Between')) quals.push(cal.mode === 'gap' ? 'with time to spare' : 'between meetings');
    if (b && lead !== 'Before bed') quals.push('before bed');
    if (m && !lead.includes('moments')) quals.push({ low: 'when drained', ok: '', high: 'when buzzing' }[m.v]);
    const s = [lead, ...quals.filter(Boolean).slice(0, 2)].join(' ');
    return s.charAt(0).toUpperCase() + s.slice(1);
  }

  // Rough "how often" from last week's signals (demo model — real app replays history).
  function frequency(conds) {
    if (!conds.length) return null;
    let f = 14;
    for (const c of conds) {
      const sum = (map) => Math.min(1, vals(c).reduce((a, v) => a + map[v], 0));
      if (c.type === 'place') f *= sum({ home: 0.65, work: 0.4, gym: 0.15, out: 0.35 });
      if (c.type === 'time') f *= Math.min(1, (windows(c).reduce((a, w) => a + w.end - w.start, 0) / 960) * 1.7) * (c.days === 'every' ? 1 : c.days === 'weekdays' ? 0.72 : 0.3);
      if (c.type === 'weather') f *= sum({ sun: 0.4, dry: 0.7, rain: 0.3, cold: 0.35, warm: 0.4 });
      if (c.type === 'goal') f *= c.mode === 'during' ? 0.3 : (c.period === 'week' ? 0.45 : 0.35);
      if (c.type === 'calendar') f *= c.mode === 'gap' ? Math.max(0.2, 0.85 - c.min / 100) : 0.5;
      if (c.type === 'mood') f *= Math.min(1, 0.3 * vals(c).length);
      if (c.type === 'bedtime') f *= 0.9;
      if (c.type === 'focus') f *= Math.min(1, 0.5 * vals(c).length);
    }
    const n = Math.round(f);
    const t = conds.find((c) => c.type === 'time');
    const day = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][(conds.length * 3 + Math.round(f * 7)) % 7];
    const at = t ? hhmm(t.start + 40) : '18:10';
    return { n, next: `${day} ~${at}` };
  }

  // ─── scene ─────────────────────────────────────────────────────────────
  const SKIES = {
    morning: ['#FFD3B8', '#FDEBDD'], midday: ['#AFD6FF', '#E5F1FF'], afternoon: ['#C9DEF7', '#F5EADB'],
    evening: ['#FFAE8A', '#D8A2D8'], night: ['#24285A', '#5C4F92'], none: ['#DCE7F4', '#F4F4F7'],
  };

  function Scene({ conds, onTap, celebrate }) {
    const find = (t) => conds.find((c) => c.type === t);
    const t = find('time'), w = find('weather'), p = find('place'), g = find('goal'), cal = find('calendar'),
      m = find('mood'), b = find('bedtime'), f = find('focus');
    const part = b ? 'night' : t ? daypartOf(t.start, t.end)[0] : 'none';
    const rain = w && w.v === 'rain';
    const night = part === 'night';
    // sun / moon along an arc 06:00 → 22:00
    const mid = t ? (t.start + t.end) / 2 : 780;
    const k = Math.min(Math.max((mid - 360) / 960, 0), 1);
    const sunX = 40 + k * 310, sunY = 190 - Math.sin(Math.PI * k) * 130;
    const sunny = w && (w.v === 'sun' || w.v === 'warm');

    return (
      <div style={{ position: 'relative', height: 330, overflow: 'hidden' }}>
        {/* sky layers cross-fade */}
        {Object.entries(SKIES).map(([key, [a, c]]) => (
          <div key={key} style={{ position: 'absolute', inset: 0, background: `linear-gradient(180deg, ${a} 0%, ${c} 100%)`, opacity: key === part ? 1 : 0, transition: 'opacity .7s ease' }}/>
        ))}
        <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(180deg, #8C9BB0 0%, #C3CCD8 100%)', opacity: rain ? 0.75 : 0, transition: 'opacity .7s ease' }}/>
        {w && w.v === 'cold' && <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(180deg, rgba(210,235,255,0.6), rgba(255,255,255,0))' }}/>}

        {/* stars */}
        {night && Array.from({ length: 14 }).map((_, i) => (
          <span key={i} style={{ position: 'absolute', left: (i * 71) % 370 + 10, top: (i * 37) % 120 + 14, width: 3, height: 3, borderRadius: 2, background: '#fff', opacity: 0.8, animation: `mb-twinkle ${1.6 + (i % 4) * 0.4}s ease-in-out ${i * 0.2}s infinite` }}/>
        ))}

        {/* sun or moon */}
        <div style={{ position: 'absolute', left: sunX - 26, top: sunY - 26, width: 52, height: 52, transition: 'left .7s cubic-bezier(.3,1.3,.5,1), top .7s cubic-bezier(.3,1.3,.5,1)', opacity: rain ? 0.35 : 1 }}>
          {night ? (
            <div style={{ width: 44, height: 44, borderRadius: 22, background: '#FFF6D8', boxShadow: '0 0 30px rgba(255,246,216,0.7)', position: 'relative' }}>
              <div style={{ position: 'absolute', left: 12, top: -4, width: 40, height: 40, borderRadius: 20, background: '#2E3268' }}/>
            </div>
          ) : (
            <div style={{ position: 'relative', width: 52, height: 52 }}>
              {sunny && <div style={{ position: 'absolute', inset: -16, borderRadius: '50%', background: 'repeating-conic-gradient(rgba(255,214,120,0.55) 0 8deg, transparent 8deg 30deg)', animation: 'mb-spin 18s linear infinite', maskImage: 'radial-gradient(circle, transparent 38%, #000 40%, transparent 72%)', WebkitMaskImage: 'radial-gradient(circle, transparent 38%, #000 40%, transparent 72%)' }}/>}
              <div style={{ position: 'absolute', inset: 0, borderRadius: 26, background: 'radial-gradient(circle at 35% 35%, #FFF3B0, #FFC85A 60%, #FFA94D)', boxShadow: `0 0 ${sunny ? 40 : 18}px rgba(255,190,80,${sunny ? 0.8 : 0.45})` }}/>
            </div>
          )}
        </div>
        {t && (t.extra || []).map((x, i) => {
          const kk = Math.min(Math.max(((x.start + x.end) / 2 - 360) / 960, 0), 1);
          return <div key={'ghost' + i} style={{ position: 'absolute', left: 40 + kk * 310 - 18, top: 190 - Math.sin(Math.PI * kk) * 130 - 18, width: 36, height: 36, borderRadius: 18,
            background: 'radial-gradient(circle at 35% 35%, #FFF3B0, #FFC85A 60%, #FFA94D)', opacity: 0.45, animation: 'mb-pop .55s cubic-bezier(.3,1.6,.5,1) both' }}/>;
        })}
        {t && (
          <svg width="390" height="220" style={{ position: 'absolute', left: 0, top: 0, pointerEvents: 'none' }}>
            <path d="M40 190 Q195 -70 350 190" fill="none" stroke="rgba(255,255,255,0.55)" strokeWidth="1.5" strokeDasharray="3 6"/>
          </svg>
        )}

        {/* clouds */}
        {(w && (w.v === 'dry' || w.v === 'rain' || w.v === 'cold')) && [0, 1, 2].map((i) => (
          <div key={i} style={{ position: 'absolute', top: 40 + i * 34, left: -120, animation: `mb-drift ${22 + i * 7}s linear ${-i * 8}s infinite`, opacity: rain ? 0.95 : 0.85 }}>
            <Cloud dark={rain} scale={1 - i * 0.18}/>
          </div>
        ))}
        {rain && Array.from({ length: 34 }).map((_, i) => (
          <span key={i} style={{ position: 'absolute', left: (i * 53) % 390, top: -20, width: 1.6, height: 14, borderRadius: 1, background: 'rgba(255,255,255,0.75)', animation: `mb-rain ${0.7 + (i % 5) * 0.12}s linear ${(i % 7) * 0.13}s infinite` }}/>
        ))}
        {w && w.v === 'cold' && Array.from({ length: 16 }).map((_, i) => (
          <span key={i} style={{ position: 'absolute', left: (i * 61) % 380, top: -10, width: 5, height: 5, borderRadius: 3, background: '#fff', animation: `mb-snow ${3 + (i % 4)}s linear ${i * 0.3}s infinite` }}/>
        ))}

        {/* ground */}
        <svg width="390" height="120" viewBox="0 0 390 120" style={{ position: 'absolute', bottom: 0, left: 0 }}>
          <path d="M0 50 Q90 18 200 40 T390 30 V120 H0 Z" fill={night ? '#3E5A4F' : rain ? '#8FB49B' : '#B9E2B0'} style={{ transition: 'fill .7s' }}/>
          <path d="M0 78 Q120 56 240 74 T390 66 V120 H0 Z" fill={night ? '#2F4A40' : rain ? '#7AA287' : '#9FD69A'} style={{ transition: 'fill .7s' }}/>
        </svg>

        {/* place */}
        {p && <Pop key={'p' + p.v} onClick={() => onTap('place')} style={{ left: (p.alts || []).length ? 104 : 150, bottom: 52 }}><PlaceProp v={p.v} lit={night || part === 'evening'}/></Pop>}
        {p && (p.alts || []).slice(0, 1).map((v) => (
          <Pop key={'p2' + v} onClick={() => onTap('place')} style={{ left: 214, bottom: 58, transform: 'scale(.78)', transformOrigin: 'bottom left' }}>
            <div style={{ position: 'relative' }}>
              <PlaceProp v={v} lit={night || part === 'evening'}/>
              <span style={{ position: 'absolute', left: -14, top: 18, background: '#fff', borderRadius: 999, padding: '2px 7px', fontSize: 11, fontWeight: 800, color: INK }}>or</span>
            </div>
          </Pop>
        ))}
        {w && (w.alts || []).length > 0 && <Pop key={'wo' + w.alts.join()} onClick={() => onTap('weather')} style={{ right: 20, top: 104 }}><Badge>or {w.alts.map((v) => WEATHER_WORD[v]).join(' / ')}</Badge></Pop>}

        {/* another goal */}
        {g && (
          <Pop key={'g' + g.goal + g.mode} onClick={() => onTap('goal')} style={{ left: 16, top: 108 }}>
            <GoalBubble c={g}/>
          </Pop>
        )}
        {/* calendar */}
        {cal && <Pop key={'c' + cal.mode} onClick={() => onTap('calendar')} style={{ right: 16, top: 104 }}><CalendarCard c={cal}/></Pop>}
        {/* mood */}
        {m && <Pop key={'m' + m.v} onClick={() => onTap('mood')} style={{ right: cal ? 120 : 26, bottom: 118 }}><MoodBubble v={m.v}/></Pop>}
        {/* bedtime */}
        {b && <Pop key="b" onClick={() => onTap('bedtime')} style={{ left: 268, bottom: 54 }}><Bed/></Pop>}
        {/* focus */}
        {f && <Pop key={'f' + f.v} onClick={() => onTap('focus')} style={{ left: 18, bottom: 112 }}><FocusBadge v={f.v}/></Pop>}
        {/* weather badge for warm */}
        {w && w.v === 'warm' && <Pop key="warm" onClick={() => onTap('weather')} style={{ right: 20, top: 104 }}><Badge>🌡 22°+</Badge></Pop>}

        {!conds.length && (
          <div style={{ position: 'absolute', left: 0, right: 0, top: 120, textAlign: 'center', color: INK, opacity: 0.6, fontSize: 14, fontWeight: 700 }}>
            Add stickers to build the moment ↓
          </div>
        )}
        {celebrate && (
          <div style={{ position: 'absolute', inset: 0, pointerEvents: 'none' }}>
            {Array.from({ length: 18 }).map((_, i) => (
              <span key={i} style={{ position: 'absolute', left: 195, top: 170, width: 8, height: 8, borderRadius: 2, background: ['#FF9D8E', '#ED7A9C', '#C580DD', '#FFD36E', '#8FDFD0'][i % 5], animation: `mb-burst-${i % 6} .9s cubic-bezier(.2,.8,.3,1) forwards` }}/>
            ))}
          </div>
        )}
      </div>
    );
  }

  const Pop = ({ children, style, onClick }) => (
    <div onClick={onClick} style={{ position: 'absolute', cursor: 'pointer', animation: 'mb-pop .55s cubic-bezier(.3,1.6,.5,1) both', ...style }}>{children}</div>
  );
  const Badge = ({ children }) => (
    <span style={{ display: 'inline-block', background: 'rgba(255,255,255,0.85)', borderRadius: 999, padding: '5px 10px', fontSize: 12, fontWeight: 800, color: INK, boxShadow: '0 4px 12px rgba(0,0,0,0.12)' }}>{children}</span>
  );
  const Cloud = ({ dark, scale = 1 }) => (
    <svg width={130 * scale} height={52 * scale} viewBox="0 0 130 52">
      <path d="M20 46 a18 18 0 0 1 6-35 a24 24 0 0 1 44-6 a20 20 0 0 1 36 12 a16 16 0 0 1 4 29 Z" fill={dark ? '#7F8DA3' : '#fff'}/>
    </svg>
  );

  function PlaceProp({ v, lit }) {
    const win = lit ? '#FFD86B' : '#CFE6FF';
    if (v === 'home') return (
      <svg width="96" height="86" viewBox="0 0 96 86">
        <path d="M8 40 L48 8 L88 40" fill="#E86F5C" stroke="#C9573F" strokeWidth="3" strokeLinejoin="round"/>
        <rect x="18" y="38" width="60" height="44" rx="4" fill="#FFF4E6"/>
        <rect x="28" y="50" width="16" height="14" rx="2" fill={win} style={{ transition: 'fill .6s' }}/>
        <rect x="54" y="56" width="14" height="26" rx="2" fill="#8C5A3C"/>
        <rect x="64" y="14" width="10" height="16" fill="#C9573F"/>
        {lit && <circle cx="36" cy="57" r="16" fill="rgba(255,216,107,0.25)"/>}
      </svg>
    );
    if (v === 'work') return (
      <svg width="90" height="110" viewBox="0 0 90 110">
        <rect x="14" y="6" width="62" height="102" rx="4" fill="#E8EEF6"/>
        {Array.from({ length: 12 }).map((_, i) => <rect key={i} x={22 + (i % 3) * 17} y={16 + Math.floor(i / 3) * 20} width="11" height="12" rx="1.5" fill={win}/>)}
        <rect x="38" y="90" width="14" height="18" fill="#8693A6"/>
      </svg>
    );
    if (v === 'gym') return (
      <svg width="104" height="80" viewBox="0 0 104 80">
        <rect x="8" y="24" width="88" height="54" rx="5" fill="#FDE7D9"/>
        <rect x="8" y="16" width="88" height="14" rx="4" fill="#ED7A9C"/>
        <g transform="translate(36 40)"><rect x="0" y="7" width="32" height="5" rx="2" fill="#4A2A3A"/><rect x="-6" y="0" width="7" height="19" rx="2" fill="#4A2A3A"/><rect x="31" y="0" width="7" height="19" rx="2" fill="#4A2A3A"/></g>
      </svg>
    );
    return (
      <svg width="120" height="84" viewBox="0 0 120 84">
        <path d="M10 82 Q60 60 110 82" fill="#E9D8B5"/>
        <circle cx="26" cy="36" r="20" fill="#6CBF7E"/><rect x="23" y="50" width="6" height="26" fill="#7A5A3C"/>
        <circle cx="90" cy="30" r="24" fill="#58AE6E"/><rect x="87" y="48" width="6" height="30" fill="#7A5A3C"/>
      </svg>
    );
  }

  function GoalBubble({ c }) {
    const g = goalById(c.goal);
    const th = THEME[g.cat];
    const frac = c.mode === 'after' ? 0.72 : null;
    return (
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '8px 12px 8px 8px', borderRadius: 18, background: th.grad, color: th.ink, boxShadow: '0 8px 18px rgba(60,40,30,0.2)', animation: 'mb-bob 3.2s ease-in-out infinite' }}>
        <div style={{ position: 'relative', width: 36, height: 36 }}>
          <svg width="36" height="36" style={{ position: 'absolute', inset: 0 }}>
            <circle cx="18" cy="18" r="15" fill="rgba(255,255,255,0.5)"/>
            {frac != null && <circle cx="18" cy="18" r="15" fill="none" stroke={th.ink} strokeWidth="3" strokeLinecap="round" strokeDasharray={`${2 * Math.PI * 15}`} strokeDashoffset={`${2 * Math.PI * 15 * (1 - frac)}`} transform="rotate(-90 18 18)" style={{ animation: 'mb-fill 1.2s ease-out both' }}/>}
          </svg>
          <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Glyph cat={g.cat} size={17} color={th.ink}/></div>
          {c.mode === 'during' && <span style={{ position: 'absolute', right: -2, top: -2, width: 11, height: 11, borderRadius: 6, background: '#FF5A5A', border: '2px solid #fff', animation: 'mb-pulse 1.2s ease-in-out infinite' }}/>}
        </div>
        <div>
          <div style={{ fontSize: 12.5, fontWeight: 800 }}>{g.t}</div>
          <div style={{ fontSize: 10.5, fontWeight: 700, opacity: 0.75 }}>{c.mode === 'during' ? 'now playing' : c.unit === 'min' ? `${c.amount} min ${c.period === 'week' ? 'this week' : 'today'} ✓` : `${c.amount} done ${c.period === 'week' ? 'this week' : 'today'} ✓`}</div>
        </div>
      </div>
    );
  }

  function CalendarCard({ c }) {
    return (
      <div style={{ width: 92, background: '#fff', borderRadius: 14, overflow: 'hidden', boxShadow: '0 8px 18px rgba(60,40,30,0.18)', animation: 'mb-bob 3.6s ease-in-out .4s infinite' }}>
        <div style={{ background: '#ED7A9C', color: '#fff', fontSize: 9.5, fontWeight: 800, letterSpacing: 1, padding: '4px 8px' }}>TODAY</div>
        <div style={{ padding: 6 }}>
          <div style={{ height: 10, borderRadius: 3, background: PAPER_2, marginBottom: 4 }}/>
          <div style={{ height: c.mode === 'gap' ? 22 : 10, borderRadius: 4, border: '1.5px dashed #2E8B57', background: 'rgba(46,139,87,0.08)', marginBottom: 4, fontSize: 9, fontWeight: 800, color: '#2E8B57', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>{c.mode === 'gap' ? `${c.min}+ min` : ''}</div>
          <div style={{ height: 10, borderRadius: 3, background: c.mode === 'afterMeeting' ? '#B9C1CF' : PAPER_2 }}/>
          {c.mode === 'afterMeeting' && <div style={{ fontSize: 9, fontWeight: 800, color: '#2E8B57', marginTop: 3, textAlign: 'center' }}>meeting ends ↓</div>}
        </div>
      </div>
    );
  }

  const MoodBubble = ({ v }) => (
    <div style={{ position: 'relative', background: '#fff', borderRadius: 16, padding: '6px 10px', fontSize: 22, boxShadow: '0 6px 14px rgba(0,0,0,0.14)', animation: 'mb-bob 2.8s ease-in-out infinite' }}>
      {{ low: '😮‍💨', ok: '🙂', high: '🤩' }[v]}
      <span style={{ position: 'absolute', left: 10, bottom: -6, width: 12, height: 12, background: '#fff', transform: 'rotate(45deg)' }}/>
    </div>
  );
  const Bed = () => (
    <div style={{ position: 'relative' }}>
      <svg width="78" height="50" viewBox="0 0 78 50"><rect x="4" y="22" width="70" height="16" rx="4" fill="#C8B7F0"/><rect x="4" y="12" width="20" height="14" rx="4" fill="#fff"/><rect x="4" y="36" width="5" height="12" fill="#7A6BA8"/><rect x="69" y="36" width="5" height="12" fill="#7A6BA8"/></svg>
      <span style={{ position: 'absolute', left: 50, top: -18, fontSize: 14, fontWeight: 800, color: '#fff', animation: 'mb-zz 2s ease-in-out infinite' }}>z z</span>
    </div>
  );
  const FocusBadge = ({ v }) => <Badge>☾ {v === 'work' ? 'Work' : v === 'personal' ? 'Personal' : 'Reading'} Focus</Badge>;

  // ─── sticker icons ─────────────────────────────────────────────────────
  function StickerIcon({ k, color = INK }) {
    const s = { fill: 'none', stroke: color, strokeWidth: 2, strokeLinecap: 'round', strokeLinejoin: 'round' };
    const map = {
      house: <path d="M4 12 L12 5 L20 12 V20 H4 Z M10 20 V15 H14 V20" {...s}/>,
      sun: <g {...s}><circle cx="12" cy="12" r="4"/><path d="M12 2 V4 M12 20 V22 M2 12 H4 M20 12 H22 M5 5 L6.5 6.5 M17.5 17.5 L19 19 M5 19 L6.5 17.5 M17.5 6.5 L19 5"/></g>,
      cloud: <path d="M7 18 a4 4 0 0 1 0-8 a6 6 0 0 1 11 2 a3 3 0 0 1 0 6 Z" {...s}/>,
      link: <g {...s}><circle cx="8" cy="12" r="4"/><circle cx="16" cy="12" r="4"/></g>,
      cal: <g {...s}><rect x="4" y="5" width="16" height="15" rx="2"/><path d="M4 10 H20 M9 3 V7 M15 3 V7"/></g>,
      face: <g {...s}><circle cx="12" cy="12" r="8"/><path d="M9 14 Q12 17 15 14"/><path d="M9.5 10 h.01 M14.5 10 h.01"/></g>,
      moon: <path d="M19 14 A8 8 0 1 1 10 5 A6 6 0 0 0 19 14 Z" {...s}/>,
      focus: <g {...s}><circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="3"/></g>,
    };
    return <svg width="22" height="22" viewBox="0 0 24 24">{map[k]}</svg>;
  }

  // ─── condition editors ─────────────────────────────────────────────────
  const Opt = ({ on, onClick, children, sub, basis }) => (
    <button type="button" onClick={onClick} style={{ flex: basis ? `1 1 ${basis}` : 1, minWidth: 0, border: 'none', borderRadius: 14, padding: '10px 6px', cursor: 'pointer', fontFamily: FONT, background: on ? INK : '#fff', color: on ? '#fff' : INK, boxShadow: on ? 'none' : '0 1px 2px rgba(0,0,0,0.06)', transition: 'transform .15s', transform: on ? 'scale(1.03)' : 'scale(1)' }}>
      <div style={{ fontSize: 13.5, fontWeight: 800 }}>{children}</div>
      {sub && <div style={{ fontSize: 10.5, opacity: 0.7, marginTop: 2 }}>{sub}</div>}
    </button>
  );
  const Row = ({ children, wrap }) => <div style={{ display: 'flex', gap: 6, flexWrap: wrap ? 'wrap' : 'nowrap' }}>{children}</div>;
  const MiniStep = ({ value, onChange, min, max, step = 1, suffix }) => (
    <div style={{ display: 'inline-flex', alignItems: 'center', gap: 6, background: '#fff', borderRadius: 12, padding: 4 }}>
      <button type="button" onClick={() => onChange(Math.max(min, value - step))} style={miniBtn}>−</button>
      <span style={{ minWidth: 54, textAlign: 'center', fontSize: 16, fontWeight: 800 }}>{value}{suffix}</span>
      <button type="button" onClick={() => onChange(Math.min(max, value + step))} style={miniBtn}>+</button>
    </div>
  );
  const miniBtn = { width: 32, height: 32, borderRadius: 9, border: 'none', background: PAPER, fontSize: 17, fontWeight: 800, cursor: 'pointer', fontFamily: FONT };

  // Two-handle slider over a sky-coloured day track (05:00 → 24:00)
  function DaySlider({ start, end, onChange }) {
    const ref = React.useRef(null);
    const MIN = 300, MAX = 1440;
    const pct = (m) => ((m - MIN) / (MAX - MIN)) * 100;
    const drag = (which) => (e) => {
      e.preventDefault();
      const move = (ev) => {
        const r = ref.current.getBoundingClientRect();
        const x = ((ev.touches ? ev.touches[0].clientX : ev.clientX) - r.left) / r.width;
        let m = Math.round((MIN + x * (MAX - MIN)) / 15) * 15;
        m = Math.max(MIN, Math.min(MAX, m));
        if (which === 'a') onChange(Math.min(m, end - 30), end); else onChange(start, Math.max(m, start + 30));
      };
      const up = () => { window.removeEventListener('pointermove', move); window.removeEventListener('pointerup', up); };
      window.addEventListener('pointermove', move); window.addEventListener('pointerup', up);
    };
    const Handle = ({ m, w }) => (
      <div onPointerDown={drag(w)} style={{ position: 'absolute', left: `calc(${pct(m)}% - 14px)`, top: -8, width: 28, height: 40, cursor: 'grab', touchAction: 'none' }}>
        <div style={{ width: 28, height: 28, borderRadius: 14, background: '#fff', boxShadow: '0 2px 8px rgba(0,0,0,0.25)', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 9.5, fontWeight: 800 }}>{hhmm(m).replace(':00', '')}</div>
      </div>
    );
    return (
      <div style={{ padding: '12px 4px 4px' }}>
        <div ref={ref} style={{ position: 'relative', height: 14, borderRadius: 7, background: 'linear-gradient(90deg, #2B2D5C 0%, #FFD3B8 10%, #AFD6FF 35%, #C9DEF7 60%, #FFAE8A 78%, #5C4F92 90%, #24285A 100%)' }}>
          <div style={{ position: 'absolute', top: -3, bottom: -3, left: `${pct(start)}%`, width: `${pct(end) - pct(start)}%`, borderRadius: 9, border: '3px solid #fff', boxShadow: '0 0 0 1px rgba(0,0,0,0.08)' }}/>
          <Handle m={start} w="a"/><Handle m={end} w="b"/>
        </div>
        <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 10.5, color: INK_SOFT, marginTop: 14 }}>
          <span>05</span><span>09</span><span>13</span><span>17</span><span>21</span><span>24</span>
        </div>
      </div>
    );
  }

  function CondEditor({ c, update, remove, done }) {
    const set = (patch) => update({ ...c, ...patch });
    let body = null;
    if (c.type === 'place') body = (
      <Row>{Object.entries({ home: 'Home', work: 'Work', gym: 'Gym', out: 'Out' }).map(([k, l]) => <Opt key={k} on={vals(c).includes(k)} onClick={() => update(toggleVal(c, k))}>{l}</Opt>)}</Row>
    );
    if (c.type === 'weather') body = (
      <Row>{Object.entries({ sun: 'Sunny', dry: 'Dry', rain: 'Rainy', cold: 'Cold', warm: 'Warm' }).map(([k, l]) => <Opt key={k} on={vals(c).includes(k)} onClick={() => update(toggleVal(c, k))}>{l}</Opt>)}</Row>
    );
    if (c.type === 'time') body = (
      <>
        <Row wrap>{DAYPARTS.map(([k, l, s, e]) => <Opt key={k} basis="30%" on={windows(c).some((w) => w.start === s && w.end === e)} onClick={() => update(toggleWindow(c, s, e))} sub={`${hhmm(s)}–${hhmm(e)}`}>{l}</Opt>)}</Row>
        <DaySlider start={c.start} end={c.end} onChange={(s, e) => set({ start: s, end: e })}/>
        <Row>{[['every', 'Every day'], ['weekdays', 'Weekdays'], ['weekends', 'Weekends']].map(([k, l]) => <Opt key={k} on={c.days === k} onClick={() => set({ days: k })}>{l}</Opt>)}</Row>
      </>
    );
    if (c.type === 'goal') body = (
      <>
        <div style={{ display: 'flex', gap: 6, overflowX: 'auto', paddingBottom: 4 }}>
          {GOALS.map((g) => {
            const th = THEME[g.cat];
            const on = c.goal === g.id;
            return (
              <button key={g.id} type="button" onClick={() => set({ goal: g.id })} style={{ flexShrink: 0, display: 'inline-flex', alignItems: 'center', gap: 6, border: on ? `2px solid ${th.ink}` : '2px solid transparent', borderRadius: 999, padding: '6px 11px 6px 7px', background: on ? th.grad : th.tint, color: th.ink, fontFamily: FONT, fontWeight: 800, fontSize: 12.5, cursor: 'pointer' }}>
                <Glyph cat={g.cat} size={14} color={th.ink}/>{g.t}
              </button>
            );
          })}
        </div>
        <Row>
          <Opt on={c.mode === 'during'} onClick={() => set({ mode: 'during' })} sub="e.g. stretch while the kettle boils">While I'm doing it</Opt>
          <Opt on={c.mode === 'after'} onClick={() => set({ mode: 'after' })} sub="once you've done some">After I've done…</Opt>
        </Row>
        {c.mode === 'after' && (
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap', marginTop: 10 }}>
            <MiniStep value={c.amount} min={1} max={c.unit === 'min' ? 240 : 14} step={c.unit === 'min' ? 5 : 1} onChange={(v) => set({ amount: v })}/>
            <Row>
              <Opt on={c.unit === 'min'} onClick={() => set({ unit: 'min', amount: 20 })}>min</Opt>
              <Opt on={c.unit === 'sessions'} onClick={() => set({ unit: 'sessions', amount: 1 })}>sessions</Opt>
            </Row>
            <Row>
              <Opt on={c.period === 'today'} onClick={() => set({ period: 'today' })}>today</Opt>
              <Opt on={c.period === 'week'} onClick={() => set({ period: 'week' })}>this week</Opt>
            </Row>
          </div>
        )}
      </>
    );
    if (c.type === 'calendar') body = (
      <>
        <Row>
          <Opt on={c.mode === 'gap'} onClick={() => set({ mode: 'gap' })} sub="times only, never titles">A free gap</Opt>
          <Opt on={c.mode === 'afterMeeting'} onClick={() => set({ mode: 'afterMeeting' })} sub="for 10 min after it ends">Right after a meeting</Opt>
        </Row>
        {c.mode === 'gap' && <div style={{ marginTop: 10 }}><MiniStep value={c.min} min={5} max={120} step={5} suffix=" min" onChange={(v) => set({ min: v })}/></div>}
      </>
    );
    if (c.type === 'mood') body = (
      <Row>{[['low', 'Drained'], ['ok', 'Okay'], ['high', 'Great']].map(([k, l]) => <Opt key={k} on={vals(c).includes(k)} onClick={() => update(toggleVal(c, k))}>{l}</Opt>)}</Row>
    );
    if (c.type === 'bedtime') body = <MiniStep value={c.min} min={15} max={120} step={15} suffix=" min" onChange={(v) => set({ min: v })}/>;
    if (c.type === 'focus') body = (
      <Row>{[['work', 'Work'], ['personal', 'Personal'], ['reading', 'Reading']].map(([k, l]) => <Opt key={k} on={vals(c).includes(k)} onClick={() => update(toggleVal(c, k))}>{l}</Opt>)}</Row>
    );
    const title = STICKERS.find((s) => s.type === c.type).label;
    return (
      <div style={{ animation: 'mb-up .3s ease-out both' }}>
        <div style={{ display: 'flex', alignItems: 'center', marginBottom: 10 }}>
          <span style={{ width: 30, height: 30, borderRadius: 10, background: '#fff', display: 'inline-flex', alignItems: 'center', justifyContent: 'center', marginRight: 8 }}><StickerIcon k={STICKERS.find((s) => s.type === c.type).icon}/></span>
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 15, fontWeight: 800 }}>{title}</div>
            <div style={{ fontSize: 12, color: INK_SOFT }}>…when {phrase(c)}</div>
          </div>
          <button type="button" onClick={remove} style={{ border: 'none', background: 'transparent', color: '#C0392B', fontFamily: FONT, fontWeight: 800, fontSize: 13, cursor: 'pointer', marginRight: 6 }}>Remove</button>
          <button type="button" onClick={done} style={{ border: 'none', background: INK, color: '#fff', borderRadius: 999, padding: '7px 14px', fontFamily: FONT, fontWeight: 800, fontSize: 13, cursor: 'pointer' }}>Done</button>
        </div>
        {body}
        {MULTI.includes(c.type) && <div style={{ fontSize: 11.5, color: INK_SOFT, marginTop: 10 }}>Tap more than one for “or” — e.g. {c.type === 'time' ? 'morning or evening' : c.type === 'place' ? 'home or the gym' : c.type === 'weather' ? 'sunny or dry' : 'either'}.</div>}
      </div>
    );
  }

  // ─── presets ───────────────────────────────────────────────────────────
  const PRESETS = {
    empty: { conds: [], goals: ['Walk'] },
    meditateOr: { cat: 'meditate', conds: [{ type: 'time', start: 360, end: 660, days: 'every', extra: [{ start: 1050, end: 1290 }] }, { type: 'place', v: 'home' }], goals: ['Meditate'] },
    homeOrGym: { cat: 'move', conds: [{ type: 'place', v: 'home', alts: ['gym'] }, { type: 'weather', v: 'sun', alts: ['dry'] }, { type: 'time', start: 360, end: 660, days: 'weekdays' }], goals: ['Stretching routine'] },
    sunnyHome: { cat: 'move', conds: [{ type: 'weather', v: 'sun' }, { type: 'time', start: 360, end: 660, days: 'every' }, { type: 'place', v: 'home' }], goals: ['Walk', 'Stretching routine'] },
    afterRun: { cat: 'move', conds: [{ type: 'goal', goal: 'run', mode: 'after', amount: 20, unit: 'min', period: 'today' }, { type: 'place', v: 'home' }], goals: ['Stretching routine'] },
    whileKitchen: { cat: 'learn', conds: [{ type: 'goal', goal: 'kitchen', mode: 'during' }], goals: ['Spanish podcast'] },
    rainyEvening: { cat: 'chores', conds: [{ type: 'weather', v: 'rain' }, { type: 'time', start: 1050, end: 1290, days: 'every' }, { type: 'place', v: 'home' }], goals: ['All Chores', 'Guitar practice'] },
    wfh: { cat: 'meditate', conds: [{ type: 'calendar', mode: 'afterMeeting', min: 15 }, { type: 'place', v: 'home' }, { type: 'mood', v: 'low' }], goals: ['Meditate'] },
    bedtime: { cat: 'side', conds: [{ type: 'bedtime', min: 60 }, { type: 'place', v: 'home' }], goals: ['Read before bed', 'All Mindfulness'] },
  };

  // ─── app ───────────────────────────────────────────────────────────────
  function App({ preset = 'empty', goalName, cat, onClose, onSave, startEditing = null }) {
    const p = PRESETS[preset] || PRESETS.empty;
    const th = THEME[cat || p.cat || 'meditate'];
    const [savedWays, setSavedWays] = React.useState([]);
    const [conds, setConds] = React.useState(() => p.conds.map((c) => ({ ...c })));
    const [goals, setGoals] = React.useState(() => (goalName ? [goalName] : p.goals));
    const [editing, setEditing] = React.useState(startEditing);
    const [customName, setCustomName] = React.useState(null);
    const [celebrate, setCelebrate] = React.useState(false);
    const [justAdded, setJustAdded] = React.useState(null);
    const name = customName ?? autoName(conds);
    const freq = frequency(conds);
    const tc = conds.find((c) => c.type === 'time');
    const isDark = conds.some((c) => c.type === 'bedtime') || (tc && daypartOf(tc.start, tc.end)[0] === 'night');

    const add = (type) => {
      if (conds.some((c) => c.type === type)) { setEditing(type); return; }
      setConds((cs) => [...cs, { type, ...DEFAULTS[type] }]);
      setJustAdded(type);
      setEditing(type);
      setTimeout(() => setJustAdded(null), 600);
    };
    const update = (c) => setConds((cs) => cs.map((x) => (x.type === c.type ? c : x)));
    const remove = (type) => { setConds((cs) => cs.filter((x) => x.type !== type)); setEditing(null); };
    const current = editing && conds.find((c) => c.type === editing);

    // An "or" across stickers = a second moment for the same goals.
    const orAnotherWay = () => {
      setCelebrate(true);
      setTimeout(() => {
        setCelebrate(false);
        setSavedWays((w) => [...w, name]);
        onSave && onSave(name, { keepOpen: true });
        setConds([]);
        setCustomName(null);
        setEditing(null);
      }, 700);
    };

    const save = () => {
      setCelebrate(true);
      setTimeout(() => { setCelebrate(false); onSave && onSave(name); }, 950);
    };

    return (
      <div style={{ position: 'absolute', inset: 0, background: PAPER, fontFamily: FONT, color: INK, display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
        <style>{`
          @keyframes mb-pop { 0% { transform: scale(.3) translateY(18px); opacity: 0 } 100% { transform: scale(1) translateY(0); opacity: 1 } }
          @keyframes mb-bob { 0%,100% { transform: translateY(0) } 50% { transform: translateY(-5px) } }
          @keyframes mb-spin { to { transform: rotate(360deg) } }
          @keyframes mb-drift { from { transform: translateX(0) } to { transform: translateX(640px) } }
          @keyframes mb-rain { from { transform: translateY(0) } to { transform: translateY(360px) } }
          @keyframes mb-snow { from { transform: translateY(0) translateX(0) } to { transform: translateY(340px) translateX(20px) } }
          @keyframes mb-twinkle { 0%,100% { opacity: .2 } 50% { opacity: 1 } }
          @keyframes mb-pulse { 0%,100% { transform: scale(1) } 50% { transform: scale(1.35) } }
          @keyframes mb-fill { from { stroke-dashoffset: ${2 * Math.PI * 15} } }
          @keyframes mb-zz { 0%,100% { transform: translateY(0); opacity: .5 } 50% { transform: translateY(-6px); opacity: 1 } }
          @keyframes mb-up { from { transform: translateY(14px); opacity: 0 } to { transform: none; opacity: 1 } }
          @keyframes mb-wiggle { 0%,100% { transform: rotate(0) } 25% { transform: rotate(-6deg) } 75% { transform: rotate(6deg) } }
          ${[0, 1, 2, 3, 4, 5].map((i) => `@keyframes mb-burst-${i} { to { transform: translate(${Math.cos(i) * 150}px, ${Math.sin(i * 1.7) * 140 - 40}px) rotate(${i * 90}deg); opacity: 0 } }`).join('\n')}
        `}</style>

        <div style={{ position: 'relative' }}>
          <Scene conds={conds} onTap={(t) => setEditing(t)} celebrate={celebrate}/>
          <div style={{ position: 'absolute', top: 0, left: 0, right: 0 }}><StatusBar color={isDark ? '#fff' : INK}/></div>
          <div style={{ position: 'absolute', top: 54, left: 16, right: 16, display: 'flex', alignItems: 'center' }}>
            <button type="button" onClick={onClose} style={{ width: 38, height: 38, borderRadius: 19, border: 'none', background: 'rgba(255,255,255,0.75)', fontSize: 16, cursor: 'pointer' }}>✕</button>
            <div style={{ flex: 1 }}/>
            <span style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3, background: 'rgba(255,255,255,0.75)', borderRadius: 999, padding: '6px 10px' }}>NEW MOMENT</span>
          </div>
        </div>

        <div style={{ flex: 1, overflowY: 'auto', padding: '14px 18px 120px', marginTop: -18, background: PAPER, borderRadius: '22px 22px 0 0', position: 'relative' }}>
          {/* name */}
          <div style={{ display: 'flex', alignItems: 'flex-start', gap: 8 }}>
            <textarea value={name} rows={name.length > 24 ? 2 : 1} onChange={(e) => setCustomName(e.target.value.replace(/\n/g, ''))}
              style={{ flex: 1, minWidth: 0, resize: 'none', border: 'none', outline: 'none', background: 'transparent', fontFamily: FONT, fontSize: 25, fontWeight: 800, letterSpacing: -0.6, lineHeight: 1.12, color: INK, padding: 0 }}/>
            {customName != null
              ? <button type="button" onClick={() => setCustomName(null)} style={{ marginTop: 4, border: 'none', background: PAPER_2, borderRadius: 999, padding: '5px 9px', fontFamily: FONT, fontWeight: 800, fontSize: 11, cursor: 'pointer' }}>✦ auto</button>
              : <span style={{ marginTop: 6, fontSize: 13, color: INK_DIM }}>✎</span>}
          </div>

          {/* sentence — same tokens as the goal editor's sentence builder */}
          {savedWays.length > 0 && (
            <div style={{ fontSize: 12.5, color: INK_SOFT, margin: '2px 0 4px' }}>
              Saved {savedWays.map((n) => `“${n}”`).join(', ')} — now another way to offer the same goals.
            </div>
          )}
          <div style={{ marginTop: 4, lineHeight: 1.6 }}>
            <span style={{ fontSize: 22, fontWeight: 800, color: INK, letterSpacing: -0.4, margin: '0 4px 0 0' }}>When</span>
            {conds.length === 0 && <span style={{ fontSize: 22, color: INK_DIM, fontWeight: 800, letterSpacing: -0.4 }}>…</span>}
            {conds.map((c, i) => {
              const sel = editing === c.type;
              const parts = phrase(c).split(' or ');
              return (
                <React.Fragment key={c.type}>
                  {i > 0 && <span style={{ fontSize: 22, fontWeight: 800, color: INK, letterSpacing: -0.4, margin: '0 2px' }}>and</span>}
                  <button type="button" onClick={() => setEditing(c.type)} style={{
                    display: 'inline-flex', alignItems: 'center', border: 'none', cursor: 'pointer',
                    background: sel ? th.ink : th.tint, color: sel ? '#fff' : th.ink,
                    fontFamily: FONT, fontWeight: 800, fontSize: 22, letterSpacing: -0.4, lineHeight: 1.15,
                    padding: '3px 10px', borderRadius: 11, margin: '3px 2px',
                    animation: justAdded === c.type ? 'mb-pop .5s cubic-bezier(.3,1.6,.5,1)' : 'none',
                  }}>
                    {parts.map((pt, j) => (
                      <React.Fragment key={j}>
                        {j > 0 && <span style={{ fontWeight: 700, opacity: 0.55, margin: '0 5px' }}>or</span>}
                        {pt}
                      </React.Fragment>
                    ))}
                  </button>
                </React.Fragment>
              );
            })}
            <span style={{ fontSize: 22, fontWeight: 800, color: INK }}>{conds.length ? '.' : ''}</span>
          </div>
          {conds.length > 0 && (
            <button type="button" onClick={orAnotherWay} style={{ marginTop: 8, border: `1.5px dashed ${INK_DIM}`, background: 'transparent', borderRadius: 999, padding: '6px 12px', fontFamily: FONT, fontWeight: 800, fontSize: 12.5, color: INK, cursor: 'pointer' }}>
              + Or another way…
            </button>
          )}

          {/* frequency gut check */}
          {freq && (
            <div style={{ marginTop: 10, display: 'flex', alignItems: 'center', gap: 8, fontSize: 12.5, color: freq.n < 1 ? '#B7791F' : INK_SOFT }}>
              <span style={{ width: 8, height: 8, borderRadius: 4, background: freq.n < 1 ? '#E0A030' : freq.n > 10 ? '#7FB3E0' : '#2E8B57' }}/>
              {freq.n < 1 ? 'Rare — less than once a week. Try fewer stickers.' : freq.n > 10 ? `Very often — about ${freq.n}× last week. Add a sticker to narrow it.` : `About ${freq.n}× last week · next likely ${freq.next}`}
            </div>
          )}

          {/* editor or palette */}
          <div style={{ marginTop: 14, background: '#EDEDF2', borderRadius: 20, padding: 14 }}>
            {current ? (
              <CondEditor key={current.type} c={current} update={update} remove={() => remove(current.type)} done={() => setEditing(null)}/>
            ) : (
              <>
                <div style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3, color: INK_SOFT, marginBottom: 10 }}>STICKERS · TAP TO ADD</div>
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: 8 }}>
                  {STICKERS.map((s, i) => {
                    const on = conds.some((c) => c.type === s.type);
                    return (
                      <button key={s.type} type="button" onClick={() => add(s.type)} style={{
                        border: 'none', borderRadius: 16, padding: '12px 4px 9px', cursor: 'pointer', fontFamily: FONT,
                        background: on ? INK : '#fff', color: on ? '#fff' : INK, boxShadow: on ? 'none' : '0 2px 6px rgba(60,40,30,0.08)',
                        transform: `rotate(${[-2, 1.5, -1, 2, 1, -2, 2, -1.5][i]}deg)`, transition: 'transform .2s',
                      }}
                        onMouseEnter={(e) => { e.currentTarget.style.transform = 'rotate(0) scale(1.06)'; }}
                        onMouseLeave={(e) => { e.currentTarget.style.transform = `rotate(${[-2, 1.5, -1, 2, 1, -2, 2, -1.5][i]}deg)`; }}>
                        <StickerIcon k={s.icon} color={on ? '#fff' : INK}/>
                        <div style={{ fontSize: 11, fontWeight: 800, marginTop: 4, lineHeight: 1.15 }}>{s.label}</div>
                      </button>
                    );
                  })}
                </div>
                <div style={{ fontSize: 11.5, color: INK_SOFT, marginTop: 10 }}>Stickers combine with “and”. For “or”, pick several options inside a sticker — or tap “Or another way”.</div>
              </>
            )}
          </div>

          {/* goals */}
          <div style={{ marginTop: 16 }}>
            <div style={{ fontSize: 10.5, fontWeight: 800, letterSpacing: 1.3, color: INK_SOFT, marginBottom: 8 }}>OFFERS THESE GOALS</div>
            {goals.map((gname) => (
              <span key={gname} style={{ display: 'inline-flex', alignItems: 'center', gap: 6, background: '#fff', borderRadius: 999, padding: '6px 11px', margin: '0 6px 6px 0', fontSize: 12.5, fontWeight: 800, boxShadow: '0 1px 2px rgba(0,0,0,0.06)' }}>
                {gname}<span onClick={() => setGoals((gs) => gs.filter((x) => x !== gname))} style={{ opacity: 0.45, cursor: 'pointer' }}>✕</span>
              </span>
            ))}
            <span style={{ display: 'inline-flex', border: `1.5px dashed ${INK_DIM}`, borderRadius: 999, padding: '5px 11px', fontSize: 12.5, fontWeight: 800 }}>+ goals or whole themes</span>
          </div>
        </div>

        <div style={{ position: 'absolute', left: 0, right: 0, bottom: 0, padding: '10px 18px 24px', background: PAPER, boxShadow: `0 -16px 16px -4px ${PAPER}` }}>
          <button type="button" disabled={!conds.length} onClick={save} style={{ width: '100%', height: 56, borderRadius: 18, border: 'none', background: conds.length ? SUNSET : PAPER_2, color: '#fff', fontFamily: FONT, fontWeight: 800, fontSize: 15.5, cursor: conds.length ? 'pointer' : 'default' }}>
            {celebrate ? '✨ Moment saved' : conds.length ? `Save “${name.length > 26 ? name.slice(0, 24) + '…' : name}”` : 'Add a sticker first'}
          </button>
        </div>
      </div>
    );
  }

  return { App, PRESETS, phrase, autoName, frequency };
})();

window.MomentBuilderApp = MomentBuilder.App;
window.MOMENT_BUILDER = MomentBuilder;

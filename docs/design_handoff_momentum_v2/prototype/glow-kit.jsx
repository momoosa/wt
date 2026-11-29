// Glow — shared kit
// Theme tokens, the category glyph set, a paper status bar and the bottom
// tab bar, factored out so the newer Glow screens (session complete, log,
// profile) stay consistent with glow.jsx without re-declaring everything.
// Exposed on window.GLOW_KIT.

window.GLOW_KIT = (() => {
  const { CATS } = window.GOALS_DATA;

  const THEME = {
    focus:    { grad: 'linear-gradient(135deg, #FFC79A 0%, #FF9D8E 55%, #ED7A9C 100%)', ink: '#4a1f23', tint: '#FFE4D2' },
    learn:    { grad: 'linear-gradient(135deg, #CCB6FF 0%, #9D9CF5 55%, #84A6F0 100%)', ink: '#231a52', tint: '#E3D9FF' },
    move:     { grad: 'linear-gradient(135deg, #A8EFC9 0%, #8FDFD0 55%, #82C7DE 100%)', ink: '#16402f', tint: '#D4F2E0' },
    create:   { grad: 'linear-gradient(135deg, #FFDC8A 0%, #FFB47C 55%, #F08B97 100%)', ink: '#4a2a0e', tint: '#FFEBC1' },
    meditate: { grad: 'linear-gradient(135deg, #B6D6FF 0%, #ACBBF5 55%, #BAA0EB 100%)', ink: '#1a2a52', tint: '#D6E5FF' },
    chores:   { grad: 'linear-gradient(135deg, #CFE8AE 0%, #B0DAA8 55%, #93D2BB 100%)', ink: '#22401f', tint: '#DEEEC4' },
    side:     { grad: 'linear-gradient(135deg, #FFB6D2 0%, #EE93C7 55%, #C580DD 100%)', ink: '#42143a', tint: '#FFCAE0' },
  };
  const ACCENT = 'linear-gradient(135deg, #FF9D8E 0%, #ED7A9C 50%, #C580DD 100%)';
  const INK = '#1c1c1e';
  const INK_SOFT = '#6e6e73';
  const INK_DIM = 'rgba(28,28,30,0.28)';
  const PAPER = '#F4F4F7';
  const PAPER_2 = '#E7E7EC';
  const FONT = '"Inter Tight", "Inter", -apple-system, system-ui, sans-serif';

  const Glyph = ({ cat, size = 28, color = '#fff' }) => {
    const s = { stroke: color, strokeWidth: 2, fill: 'none', strokeLinecap: 'round' };
    if (cat === 'focus')    return <svg width={size} height={size} viewBox="0 0 28 28"><circle cx="14" cy="14" r="10" {...s}/><circle cx="14" cy="14" r="5" {...s}/><circle cx="14" cy="14" r="1.5" fill={color}/></svg>;
    if (cat === 'learn')    return <svg width={size} height={size} viewBox="0 0 28 28"><path d="M4 8 L14 5 L24 8 L24 22 L14 19 L4 22 Z" {...s} strokeLinejoin="round"/><path d="M14 5 L14 19" {...s}/></svg>;
    if (cat === 'move')     return <svg width={size} height={size} viewBox="0 0 28 28"><path d="M5 22 L11 12 L16 18 L23 7" {...s} strokeLinejoin="round"/><circle cx="23" cy="7" r="2" fill={color}/></svg>;
    if (cat === 'create')   return <svg width={size} height={size} viewBox="0 0 28 28"><path d="M6 22 L18 10 M14 6 L22 14 M18 10 L14 6 L18 2 L22 6 Z" {...s} strokeLinejoin="round"/></svg>;
    if (cat === 'meditate') return <svg width={size} height={size} viewBox="0 0 28 28"><circle cx="14" cy="14" r="10" {...s}/><path d="M14 4 Q24 14 14 24 Q4 14 14 4" {...s}/></svg>;
    if (cat === 'chores')   return <svg width={size} height={size} viewBox="0 0 28 28"><path d="M6 9 L22 9 L20 23 L8 23 Z" {...s} strokeLinejoin="round"/><path d="M10 9 L10 6 Q14 4 18 6 L18 9" {...s} strokeLinejoin="round"/></svg>;
    if (cat === 'side')     return <svg width={size} height={size} viewBox="0 0 28 28"><rect x="5" y="6" width="18" height="14" rx="2" {...s}/><path d="M5 10 L23 10 M10 14 L18 14" {...s}/></svg>;
    return null;
  };

  // Flame glyph — used wherever a streak is shown.
  const Flame = ({ size = 13, color = 'currentColor' }) => (
    <svg width={size} height={size * 16 / 14} viewBox="0 0 14 16" fill={color}><path d="M7 0 C 8 3 13 4 12 9 a5 5 0 0 1 -10 0 C 2 6 5 5 6 2 C 6 5 7 5.5 7 7 C 8 6 8 4 7 0 Z"/></svg>
  );

  // Paper status bar — dark ink glyphs on the paper background. 54px tall.
  const StatusBar = ({ time = '2:14', color = INK }) => (
    <div style={{
      height: 54, padding: '16px 24px 0', display: 'flex',
      justifyContent: 'space-between', alignItems: 'center',
      fontSize: 15, fontWeight: 800, color, fontVariantNumeric: 'tabular-nums',
    }}>
      <span>{time}</span>
      <span style={{ display: 'flex', gap: 5, alignItems: 'center' }}>
        <svg width="17" height="11" viewBox="0 0 17 11" fill="currentColor"><rect x="0" y="6" width="3" height="5" rx="0.7"/><rect x="4.5" y="4" width="3" height="7" rx="0.7"/><rect x="9" y="2" width="3" height="9" rx="0.7"/><rect x="13.5" y="0" width="3" height="11" rx="0.7"/></svg>
        <svg width="24" height="12" viewBox="0 0 24 12" fill="none"><rect x="0.5" y="0.5" width="21" height="11" rx="3" stroke="currentColor"/><rect x="2" y="2" width="18" height="8" rx="1.5" fill="currentColor"/></svg>
      </span>
    </div>
  );

  // Bottom tab bar — Today · Stats · (+) · Log · Me. `active` highlights one.
  // Liquid glass: floats clear of the edge, layered translucency + specular
  // rim light for depth, and a glass "lens" that slides under the active tab.
  const TabBar = ({ active = 'today', onTab = () => {}, onAdd = () => {} }) => {
    const ORDER = ['today', 'stats', 'history', 'me'];
    const Tab = ({ k, label, icon }) => {
      const on = active === k;
      return (
        <button onClick={() => onTab(k)} style={{
          position: 'relative', zIndex: 1, flex: 1, border: 'none', background: 'transparent', cursor: 'pointer',
          display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 3,
          color: on ? INK : 'rgba(28,28,30,0.5)', padding: '9px 0 8px', fontFamily: FONT,
          transition: 'color .2s',
        }}>
          {icon}
          <span style={{ fontSize: 9.5, fontWeight: 800, letterSpacing: 0.5 }}>{label}</span>
        </button>
      );
    };
    const idx = ORDER.indexOf(active);
    return (
      <div style={{
        position: 'absolute', left: 14, right: 14, bottom: 22, zIndex: 15,
        borderRadius: 28, padding: '4px 6px', display: 'flex', alignItems: 'center', gap: 2,
        background: 'linear-gradient(180deg, rgba(255,255,255,0.62) 0%, rgba(255,255,255,0.4) 100%)',
        backdropFilter: 'blur(24px) saturate(1.7)', WebkitBackdropFilter: 'blur(24px) saturate(1.7)',
        boxShadow: 'inset 0 1px 1px rgba(255,255,255,0.9), inset 0 -1px 1px rgba(28,20,15,0.06), 0 1px 0 rgba(255,255,255,0.5), 0 14px 32px rgba(30,20,15,0.16), 0 3px 10px rgba(30,20,15,0.08)',
        border: '0.5px solid rgba(255,255,255,0.7)',
      }}>
        {/* sliding glass lens under the active tab */}
        {idx >= 0 && (
          <div style={{
            position: 'absolute', top: 4, bottom: 4, left: 6,
            width: `calc((100% - 12px) / ${ORDER.length})`,
            transform: `translateX(${idx * 100}%)`, transition: 'transform .28s cubic-bezier(.32,.9,.4,1)',
            borderRadius: 22, background: 'rgba(255,255,255,0.72)',
            boxShadow: 'inset 0 1px 1px rgba(255,255,255,0.95), inset 0 -1px 2px rgba(28,20,15,0.05), 0 2px 6px rgba(30,20,15,0.1)',
          }}></div>
        )}
        <Tab k="today" label="TODAY" icon={<svg width="21" height="21" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><circle cx="11" cy="11" r="8"/><circle cx="11" cy="11" r="3" fill="currentColor"/></svg>}/>
        <Tab k="stats" label="STATS" icon={<svg width="21" height="21" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="M4 18 L4 12 M11 18 L11 6 M18 18 L18 9"/></svg>}/>
        <Tab k="history" label="LOG" icon={<svg width="21" height="21" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="M3 11 a8 8 0 1 0 3-6"/><path d="M3 4 L3 8 L7 8"/><path d="M11 7 L11 11 L14 13"/></svg>}/>
        <Tab k="me" label="ME" icon={<svg width="21" height="21" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><circle cx="11" cy="8" r="3.5"/><path d="M4 19 Q11 13 18 19"/></svg>}/>
        <button onClick={onAdd} aria-label="New goal" style={{
          position: 'relative', zIndex: 1, width: 46, height: 46, borderRadius: 20, border: 'none', cursor: 'pointer',
          background: ACCENT, color: '#fff', flexShrink: 0,
          display: 'flex', alignItems: 'center', justifyContent: 'center', marginLeft: 4,
          boxShadow: 'inset 0 1px 1px rgba(255,255,255,0.5), 0 6px 16px rgba(237,122,156,0.5)',
        }}>
          <svg width="20" height="20" viewBox="0 0 22 22" fill="none" stroke="currentColor" strokeWidth="2.8" strokeLinecap="round"><path d="M11 4 L11 18 M4 11 L18 11"/></svg>
        </button>
      </div>
    );
  };

  // Mulberry32 — deterministic RNG so generated logs/heatmaps are stable.
  const seeded = (seed) => {
    let t = seed >>> 0;
    return () => {
      t = (t + 0x6D2B79F5) >>> 0;
      let r = Math.imul(t ^ (t >>> 15), 1 | t);
      r = (r + Math.imul(r ^ (r >>> 7), 61 | r)) ^ r;
      return ((r ^ (r >>> 14)) >>> 0) / 4294967296;
    };
  };

  return { THEME, ACCENT, INK, INK_SOFT, INK_DIM, PAPER, PAPER_2, FONT, CATS, Glyph, Flame, StatusBar, TabBar, seeded };
})();

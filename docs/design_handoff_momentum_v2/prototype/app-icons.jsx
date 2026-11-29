// App icon explorations for Momentum.
// Marks are simple geometry (bars, chevrons, arcs, rings, a play glyph, an M)
// rendered in white on the signature "Sunset" gradient from the Glow direction.

const ICON_GRAD  = 'linear-gradient(150deg, #FF9D8E 0%, #ED7A9C 50%, #C580DD 100%)';
const SUNSET_STOPS = ['#FF9D8E', '#ED7A9C', '#C580DD'];
const OCEAN_GRAD   = 'linear-gradient(150deg, #A8DCFF 0%, #6FB3E8 50%, #3D7FB8 100%)';
const OCEAN_STOPS  = ['#A8DCFF', '#6FB3E8', '#3D7FB8'];
const OCEAN_DARK_GRAD  = 'linear-gradient(150deg, #2C6CA6 0%, #184A7C 52%, #0A2B4C 100%)';
const OCEAN_DARK_STOPS = ['#7FC0F2', '#4E94D4', '#2A6BAA'];
const INK        = '#1b1820';
const CREAM      = '#f4f1ea';
const GLOW_OVER  = 'radial-gradient(125% 120% at 24% 16%, rgba(255,255,255,0.50) 0%, rgba(255,255,255,0) 46%)';
const ICON_R     = 0.2237;   // iOS squircle-ish corner ratio

// ── Squircle tile ──────────────────────────────────────────────────────────
function Squircle({ size = 220, bg = ICON_GRAD, glow = true, dark = false, square = false, shadow = true, children }) {
  return (
    <div style={{
      width: size, height: size, borderRadius: square ? 0 : size * ICON_R, position: 'relative',
      background: bg, overflow: 'hidden',
      boxShadow: !shadow ? 'none' : (dark
        ? '0 1px 2px rgba(0,0,0,0.25), 0 18px 44px rgba(20,10,30,0.30)'
        : '0 1px 2px rgba(90,40,70,0.16), 0 18px 44px rgba(150,70,130,0.24)'),
    }}>
      {glow && <div style={{ position: 'absolute', inset: 0, background: GLOW_OVER, pointerEvents: 'none' }}/>}
      <div style={{
        position: 'absolute', inset: 0, borderRadius: 'inherit', pointerEvents: 'none',
        boxShadow: dark
          ? 'inset 0 1px 0 rgba(255,255,255,0.06), inset 0 0 0 1px rgba(255,255,255,0.05)'
          : 'inset 0 1px 0 rgba(255,255,255,0.30), inset 0 0 0 1px rgba(255,255,255,0.14)',
      }}/>
      <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
        {children}
      </div>
    </div>
  );
}

// ── Marks (viewBox 0 0 100 100) ──────────────────────────────────────────────
// Each accepts pixel size `s` and a color `c` (white on gradient, gradient on ink).
function gradDef(id) {
  return (
    <defs>
      <linearGradient id={id} x1="0" y1="0" x2="1" y2="1">
        <stop offset="0%"  stopColor="#FF9D8E"/>
        <stop offset="50%" stopColor="#ED7A9C"/>
        <stop offset="100%" stopColor="#C580DD"/>
      </linearGradient>
    </defs>
  );
}

// 1 · Ascend — three rising rounded bars
function MarkAscend({ s = 120, c = '#fff' }) {
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      <rect x="20" y="56" width="15" height="24" rx="7.5" fill={c} opacity="0.78"/>
      <rect x="42.5" y="40" width="15" height="40" rx="7.5" fill={c} opacity="0.89"/>
      <rect x="65" y="22" width="15" height="58" rx="7.5" fill={c}/>
    </svg>
  );
}

// 2 · Surge — stacked upward chevrons
function MarkSurge({ s = 120, c = '#fff' }) {
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      <polyline points="26,52 50,30 74,52" stroke={c} strokeWidth="11"
        strokeLinecap="round" strokeLinejoin="round"/>
      <polyline points="26,72 50,50 74,72" stroke={c} strokeWidth="11"
        strokeLinecap="round" strokeLinejoin="round" opacity="0.55"/>
    </svg>
  );
}

// 3 · Comet — an upward swoosh with a leading dot (motion / momentum)
function MarkComet({ s = 120, c = '#fff' }) {
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      <path d="M22 76 C 34 46, 56 32, 74 30" stroke={c} strokeWidth="11"
        strokeLinecap="round"/>
      <circle cx="76" cy="29" r="9.5" fill={c}/>
    </svg>
  );
}

// 4 · Ring — momentum building, ~72% arc with a round cap
function MarkRing({ s = 120, c = '#fff' }) {
  const r = 31, cx = 50, cy = 50;
  const circ = 2 * Math.PI * r;
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      <circle cx={cx} cy={cy} r={r} stroke={c} strokeWidth="11" opacity="0.32"/>
      <circle cx={cx} cy={cy} r={r} stroke={c} strokeWidth="11" strokeLinecap="round"
        strokeDasharray={`${circ * 0.72} ${circ}`}
        transform={`rotate(-90 ${cx} ${cy})`}/>
      <circle cx={cx} cy={cy} r="5.5" fill={c}/>
    </svg>
  );
}

// 5 · Go — rounded play glyph (echoes the in-app "start session" button)
function MarkGo({ s = 120, c = '#fff' }) {
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      <path d="M40 30 L74 50 L40 70 Z" fill={c} stroke={c} strokeWidth="11"
        strokeLinejoin="round" strokeLinecap="round"/>
    </svg>
  );
}

// 6 · Monogram — bold Inter Tight M
function MarkEm({ s = 120, c = '#fff' }) {
  return (
    <svg width={s} height={s} viewBox="0 0 100 100">
      <text x="50" y="52" textAnchor="middle" dominantBaseline="central"
        fontFamily="'Inter Tight', sans-serif" fontWeight="800" fontSize="74"
        letterSpacing="-3" fill={c}>M</text>
    </svg>
  );
}

// ── Round 2: momentum / weekly-chart ideas ───────────────────────────────────
const WEEK_BARS = [20, 27, 23, 37, 43, 53, 64];   // a week trending up
const BX0 = 14, BW = 7, BSTEP = 10.83, BASE = 82;
const barX = (i) => BX0 + i * BSTEP;

// 7 · Week — a real weekly bar chart, today (last bar) brightest
function MarkWeek({ s = 120, c = '#fff' }) {
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      {WEEK_BARS.map((h, i) => (
        <rect key={i} x={barX(i)} y={BASE - h} width={BW} height={h} rx="3.5"
          fill={c} opacity={i === WEEK_BARS.length - 1 ? 1 : 0.72}/>
      ))}
    </svg>
  );
}

// 8 · Climb — weekly bars under a rising trend line + leading dot
function MarkClimb({ s = 120, c = '#fff' }) {
  const pts = WEEK_BARS.map((h, i) => `${barX(i) + BW / 2},${BASE - h}`).join(' ');
  const last = WEEK_BARS.length - 1;
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      {WEEK_BARS.map((h, i) => (
        <rect key={i} x={barX(i)} y={BASE - h} width={BW} height={h} rx="3.5" fill={c} opacity="0.34"/>
      ))}
      <polyline points={pts} stroke={c} strokeWidth="5.5" strokeLinecap="round" strokeLinejoin="round"/>
      <circle cx={barX(last) + BW / 2} cy={BASE - WEEK_BARS[last]} r="6.5" fill={c}/>
    </svg>
  );
}

// 9 · Streak — the app's 7-day weekly dots, last five active
function MarkStreak({ s = 120, c = '#fff' }) {
  const n = 7, x0 = 19, step = 10.3, y = 50;
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      {Array.from({ length: n }).map((_, i) => {
        const active = i >= 2;
        const cx = x0 + i * step;
        return active
          ? <circle key={i} cx={cx} cy={y} r="5.4" fill={c}/>
          : <circle key={i} cx={cx} cy={y} r="4.6" stroke={c} strokeWidth="2.4" opacity="0.55"/>;
      })}
    </svg>
  );
}

// 10 · Trend — filled sparkline rising to a leading dot
function MarkTrend({ s = 120, c = '#fff' }) {
  const line = 'M16 68 L31 58 L45 62 L59 46 L73 40 L86 27';
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      <path d={`${line} L86 80 L16 80 Z`} fill={c} opacity="0.20"/>
      <path d={line} stroke={c} strokeWidth="5.5" strokeLinecap="round" strokeLinejoin="round"/>
      <circle cx="86" cy="27" r="6.5" fill={c}/>
    </svg>
  );
}

// 11 · Velocity — forward arrow with trailing motion lines
function MarkVelocity({ s = 120, c = '#fff' }) {
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      <path d="M52 32 L76 50 L52 68 Z" fill={c} stroke={c} strokeWidth="9" strokeLinejoin="round"/>
      <line x1="20" y1="38" x2="40" y2="38" stroke={c} strokeWidth="8" strokeLinecap="round" opacity="0.45"/>
      <line x1="14" y1="50" x2="44" y2="50" stroke={c} strokeWidth="8" strokeLinecap="round" opacity="0.7"/>
      <line x1="20" y1="62" x2="40" y2="62" stroke={c} strokeWidth="8" strokeLinecap="round" opacity="0.45"/>
    </svg>
  );
}

// 12 · Roll — a ball gathering speed down a ramp (physical momentum)
function MarkRoll({ s = 120, c = '#fff' }) {
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      <path d="M22 30 C 30 58, 48 70, 72 71" stroke={c} strokeWidth="6" strokeLinecap="round" opacity="0.45"/>
      <circle cx="72" cy="69" r="11" fill={c}/>
      <line x1="46" y1="50" x2="56" y2="56" stroke={c} strokeWidth="5" strokeLinecap="round" opacity="0.4"/>
    </svg>
  );
}

// ── Round 3: heatmap + symmetry ──────────────────────────────────────────────
// GitHub-contribution grid. `lit` is a 0/1 matrix; lit cells glow, the rest
// stay as a faint field — so the bright cells spell an M.
function HeatGrid({ s = 120, c = '#fff', n, pad, gap, lit, field = 0.15,
                    intensityOf, showField = true, rxRatio = 0.3 }) {
  const avail = 100 - 2 * pad;
  const cell = (avail - gap * (n - 1)) / n;
  const rx = cell * rxRatio;
  const cells = [];
  for (let r = 0; r < n; r++) {
    for (let col = 0; col < n; col++) {
      const x = pad + col * (cell + gap);
      const y = pad + r * (cell + gap);
      let op;
      if (lit) {
        if (lit[r][col] === 1) op = intensityOf ? intensityOf(r, col) : 1;
        else if (showField) op = field;
        else continue;
      } else {
        op = intensityOf(r, col);
      }
      cells.push(<rect key={`${r}-${col}`} x={x} y={y} width={cell} height={cell} rx={rx} fill={c} opacity={op}/>);
    }
  }
  return <svg width={s} height={s} viewBox="0 0 100 100">{cells}</svg>;
}

const M7 = [
  [1,0,0,0,0,0,1],
  [1,1,0,0,0,1,1],
  [1,0,1,0,1,0,1],
  [1,0,0,1,0,0,1],
  [1,0,0,0,0,0,1],
  [1,0,0,0,0,0,1],
  [1,0,0,0,0,0,1],
];
const M5 = [
  [1,0,0,0,1],
  [1,1,0,1,1],
  [1,0,1,0,1],
  [1,0,0,0,1],
  [1,0,0,0,1],
];
const HEAT = [
  [.20,.50,.80,1.0,.80,.50,.20],
  [.50,.80,.30,.60,.30,.80,.50],
  [.80,.30,1.0,.40,1.0,.30,.80],
  [1.0,.60,.40,.30,.40,.60,1.0],
  [.30,.90,.50,.70,.50,.90,.30],
  [.60,.40,.90,.50,.90,.40,.60],
  [.20,.70,.30,.80,.30,.70,.20],
];

// 13 · Heatmap M — contribution grid, the M lit on a faint field
function MarkHeatM({ s = 120, c = '#fff' }) {
  return <HeatGrid s={s} c={c} n={7} pad={13} gap={2.6} lit={M7} field={0.16}/>;
}
// 14 · Heatmap M, graded — lit cells fade top→bottom like real activity
function MarkHeatMGrad({ s = 120, c = '#fff' }) {
  return <HeatGrid s={s} c={c} n={7} pad={13} gap={2.6} lit={M7} field={0.13}
    intensityOf={(r) => 1 - 0.42 * (r / 6)}/>;
}
// 15 · Pixel M — chunky 5×5 M, no field (reads at tiny sizes)
function MarkPixelM({ s = 120, c = '#fff' }) {
  return <HeatGrid s={s} c={c} n={5} pad={18} gap={3.4} lit={M5} showField={false} rxRatio={0.32}/>;
}
// 16 · Heatmap — pure activity grid, mirror-symmetric, no letter
function MarkHeatmap({ s = 120, c = '#fff' }) {
  return <HeatGrid s={s} c={c} n={7} pad={13} gap={2.6} intensityOf={(r, col) => HEAT[r][col]}/>;
}
// 17 · Peak — symmetric weekly bars cresting to a summit
function MarkPeak({ s = 120, c = '#fff' }) {
  const heights = [22, 34, 48, 64, 48, 34, 22];
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      {heights.map((h, i) => (
        <rect key={i} x={barX(i)} y={BASE - h} width={BW} height={h} rx="3.5"
          fill={c} opacity={i === 3 ? 1 : 0.74}/>
      ))}
    </svg>
  );
}
// 18 · Apex — symmetric rounded summit
function MarkApex({ s = 120, c = '#fff' }) {
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" fill="none">
      <path d="M50 26 L78 73 L22 73 Z" fill={c} stroke={c} strokeWidth="10"
        strokeLinejoin="round" strokeLinecap="round"/>
    </svg>
  );
}

const CONCEPTS3 = [
  { key: 'heatm',  name: 'Heatmap M',  note: 'Contribution grid spells M', Mark: MarkHeatM },
  { key: 'heatmg', name: 'Heatmap M ·',note: 'Same, graded intensity',     Mark: MarkHeatMGrad },
  { key: 'pixelm', name: 'Pixel M',    note: 'Chunky 5×5 M, no field',     Mark: MarkPixelM },
  { key: 'heat',   name: 'Heatmap',    note: 'Activity grid, no letter',   Mark: MarkHeatmap },
  { key: 'peak',   name: 'Peak',       note: 'Symmetric bar summit',       Mark: MarkPeak },
  { key: 'apex',   name: 'Apex',       note: 'Symmetric summit',           Mark: MarkApex },
];

// ── Round 3b: full-bleed heatmap M with a scattered activity field ───────────
// The grid fills the whole icon; the M is lit bright and embedded in a field
// of deterministic, mirror-symmetric low-opacity cells so it isn't cleanly cut.
const _heatFields = {};
function heatField(N) {
  if (_heatFields[N]) return _heatFields[N];
  const off = (N - 7) / 2;
  const lit = Array.from({ length: N }, () => Array(N).fill(0));
  for (let r = 0; r < 7; r++) for (let c = 0; c < 7; c++) if (M7[r][c]) lit[r + off][c + off] = 1;
  let seed = 1337 + N * 17;
  const rnd = () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x7fffffff; };
  const op = Array.from({ length: N }, () => Array(N).fill(0));
  const half = Math.ceil(N / 2);
  for (let r = 0; r < N; r++) for (let c = 0; c < half; c++) {
    const x = rnd(); let v;
    if (x < 0.46)      v = 0.07 + rnd() * 0.05;
    else if (x < 0.75) v = 0.14 + rnd() * 0.09;
    else if (x < 0.92) v = 0.26 + rnd() * 0.12;
    else               v = 0.42 + rnd() * 0.10;
    op[r][c] = v; op[r][N - 1 - c] = v;       // mirror left↔right
  }
  for (let r = 0; r < N; r++) for (let c = 0; c < N; c++)
    if (lit[r][c]) op[r][c] = 1 - 0.16 * ((r - off) / 6);  // M cells, gentle top→bottom fade
  _heatFields[N] = op;
  return op;
}

// Pure activity field — same scattered, mirror-symmetric heatmap, but with NO M
// overlaid. A few deterministic bright clusters give it a live, data-like read.
const _pureFields = {};
function pureField(N) {
  if (_pureFields[N]) return _pureFields[N];
  let seed = 9173 + N * 29;
  const rnd = () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x7fffffff; };
  const op = Array.from({ length: N }, () => Array(N).fill(0));
  const half = Math.ceil(N / 2);
  for (let r = 0; r < N; r++) for (let c = 0; c < half; c++) {
    const x = rnd(); let v;
    if (x < 0.34)      v = 0.10 + rnd() * 0.07;
    else if (x < 0.62) v = 0.22 + rnd() * 0.12;
    else if (x < 0.85) v = 0.40 + rnd() * 0.16;
    else               v = 0.66 + rnd() * 0.30;
    op[r][c] = v; op[r][N - 1 - c] = v;       // mirror left↔right
  }
  _pureFields[N] = op;
  return op;
}

// Fills its parent (ignores any `s`). c='#fff' or 'grad' for a gradient mark.
function HeatMFull({ N = 11, c = '#fff', stops = SUNSET_STOPS, litFill, fieldFill, noM = false }) {
  const uid = React.useId().replace(/:/g, '');
  const op = noM ? pureField(N) : heatField(N);
  const gap = 1.6;
  const cell = (100 - gap * (N - 1)) / N;
  const rx = cell * 0.28;
  const useGrad = c === 'grad';
  const fill = useGrad ? `url(#hg-${uid})` : c;
  const off = (N - 7) / 2;
  const isLit = (r, col) => r >= off && r < off + 7 && col >= off && col < off + 7 && M7[r - off][col - off] === 1;
  const split = litFill || fieldFill;
  const cells = [];
  for (let r = 0; r < N; r++) for (let col = 0; col < N; col++) {
    const f = split ? (isLit(r, col) ? (litFill || fill) : (fieldFill || fill)) : fill;
    cells.push(<rect key={`${r}-${col}`} x={col * (cell + gap)} y={r * (cell + gap)}
      width={cell} height={cell} rx={rx} fill={f} opacity={op[r][col]}/>);
  }
  return (
    <svg width="100%" height="100%" viewBox="0 0 100 100" preserveAspectRatio="none" style={{ display: 'block' }}>
      {useGrad && (
        <defs><linearGradient id={`hg-${uid}`} x1="0" y1="0" x2="1" y2="1">
          <stop offset="0%" stopColor={stops[0]}/><stop offset="50%" stopColor={stops[1]}/><stop offset="100%" stopColor={stops[2]}/>
        </linearGradient></defs>
      )}
      {cells}
    </svg>
  );
}

function HeatDensityRow() {
  const cap = { fontFamily: "'Inter Tight', sans-serif", color: '#2a2530', textAlign: 'center' };
  const Item = ({ N, label }) => (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 14 }}>
      <Squircle size={208}><HeatMFull N={N}/></Squircle>
      <div style={{ ...cap, fontSize: 13, fontWeight: 600, opacity: 0.6 }}>{label}</div>
    </div>
  );
  return (
    <div style={{ display: 'flex', gap: 40, padding: 44, background: CREAM, borderRadius: 28, width: 'fit-content' }}>
      <Item N={9}  label="9 × 9 — chunky"/>
      <Item N={11} label="11 × 11 — balanced"/>
      <Item N={13} label="13 × 13 — fine"/>
    </div>
  );
}

function HeatFinishRow({ N = 11, grad = ICON_GRAD, stops = SUNSET_STOPS, lightLitFill, lightFieldFill }) {
  const cap = { fontFamily: "'Inter Tight', sans-serif", color: '#2a2530', textAlign: 'center' };
  const Item = ({ label, node }) => (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 14 }}>
      {node}
      <div style={{ ...cap, fontSize: 13, fontWeight: 600, opacity: 0.6 }}>{label}</div>
    </div>
  );
  const lightNode = lightLitFill
    ? <Squircle size={200} bg={'#fbf8f2'} glow={false}><HeatMFull N={N} litFill={lightLitFill} fieldFill={lightFieldFill}/></Squircle>
    : <Squircle size={200} bg={'#fbf8f2'} glow={false}><HeatMFull N={N} c="grad" stops={stops}/></Squircle>;
  return (
    <div style={{ display: 'flex', gap: 40, padding: 44, background: CREAM, borderRadius: 28, width: 'fit-content' }}>
      <Item label="Primary — gradient" node={<Squircle size={200} bg={grad}><HeatMFull N={N}/></Squircle>}/>
      <Item label="Dark — ink + gradient grid" node={<Squircle size={200} bg={INK} glow={false} dark><HeatMFull N={N} c="grad" stops={stops}/></Squircle>}/>
      <Item label={lightLitFill ? "Light — cream + dark-blue M" : "Light — cream + gradient grid"} node={lightNode}/>
    </div>
  );
}

const HeatM13 = (p) => <HeatMFull N={13} {...p}/>;

// Heatmap, no letter — pure activity field on a darker Ocean gradient.
function OceanDarkHeatRow() {
  const cap = { fontFamily: "'Inter Tight', sans-serif", color: '#2a2530', textAlign: 'center' };
  const Item = ({ label, node }) => (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 14 }}>
      {node}
      <div style={{ ...cap, fontSize: 13, fontWeight: 600, opacity: 0.6 }}>{label}</div>
    </div>
  );
  return (
    <div style={{ display: 'flex', gap: 40, padding: 44, background: CREAM, borderRadius: 28, width: 'fit-content', alignItems: 'flex-end' }}>
      <Item label="Heatmap — Dark Ocean · 13"
        node={<Squircle size={220} bg={OCEAN_DARK_GRAD} dark><HeatMFull N={13} c="grad" stops={OCEAN_DARK_STOPS} noM/></Squircle>}/>
      <Item label="Finer · 17"
        node={<Squircle size={200} bg={OCEAN_DARK_GRAD} dark><HeatMFull N={17} c="grad" stops={OCEAN_DARK_STOPS} noM/></Squircle>}/>
      <Item label="Solid white field · 13"
        node={<Squircle size={200} bg={OCEAN_DARK_GRAD} dark><HeatMFull N={13} c="#ffffff" noM/></Squircle>}/>
    </div>
  );
}
const OceanDarkHeat = (p) => <HeatMFull N={13} {...p} c="grad" stops={OCEAN_DARK_STOPS} noM/>;
const OceanDarkLadder = () => <SizeLadder LeadMark={OceanDarkHeat} bg={OCEAN_DARK_GRAD}/>;

// Liquid-glass tinted finish — frosted glass tiles on a dark tinted base.
function GlassTile({ size = 200, N = 13, square = false, shadow = true }) {
  const op = heatField(N);
  const off = (N - 7) / 2;
  const isLit = (r, c) => r >= off && r < off + 7 && c >= off && c < off + 7 && M7[r - off][c - off] === 1;
  const gap = 1.6, cell = (100 - gap * (N - 1)) / N;
  const cells = [];
  for (let r = 0; r < N; r++) for (let c = 0; c < N; c++) {
    const m = isLit(r, c), o = op[r][c];
    cells.push(<div key={`${r}-${c}`} style={{
      position: 'absolute', left: `${c * (cell + gap)}%`, top: `${r * (cell + gap)}%`,
      width: `${cell}%`, height: `${cell}%`, borderRadius: '26%',
      background: m
        ? `linear-gradient(to bottom, rgba(235,247,255,${0.85 * o}), rgba(150,200,245,${0.32 * o}))`
        : `linear-gradient(to bottom, rgba(255,255,255,${0.17 * o}), rgba(255,255,255,${0.035 * o}))`,
      boxShadow: m
        ? 'inset 0 0.6px 0 rgba(255,255,255,0.9), 0 1px 2px rgba(0,0,0,0.35)'
        : 'inset 0 0.6px 0 rgba(255,255,255,0.25)',
    }}/>);
  }
  return (
    <div style={{
      width: size, height: size, borderRadius: square ? 0 : size * ICON_R, position: 'relative', overflow: 'hidden',
      background: 'linear-gradient(135deg, #1a4e7e 0%, #0d3257 55%, #06182c 100%)',
      boxShadow: shadow ? '0 1px 2px rgba(0,0,0,0.25), 0 18px 44px rgba(10,30,55,0.40)' : 'none',
    }}>
      <div style={{ position: 'absolute', inset: 0, background: 'radial-gradient(95% 90% at 28% 4%, rgba(255,255,255,0.16), rgba(255,255,255,0) 60%)' }}/>
      <div style={{ position: 'absolute', inset: 0 }}>{cells}</div>
      <div style={{ position: 'absolute', inset: 0, borderRadius: 'inherit', boxShadow: 'inset 0 0 0 1px rgba(255,255,255,0.08)' }}/>
    </div>
  );
}

// Ocean finishes — Primary (navy M) · Dark · Light (navy M) · Tinted (liquid glass)
function OceanFinishRow() {
  const cap = { fontFamily: "'Inter Tight', sans-serif", color: '#2a2530', textAlign: 'center' };
  const Item = ({ label, node }) => (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 14 }}>
      {node}
      <div style={{ ...cap, fontSize: 13, fontWeight: 600, opacity: 0.6 }}>{label}</div>
    </div>
  );
  return (
    <div style={{ display: 'flex', gap: 36, padding: 44, background: CREAM, borderRadius: 28, width: 'fit-content' }}>
      <Item label="Primary — navy M" node={<Squircle size={200} bg={OCEAN_GRAD}><HeatMFull N={13} litFill="#0C355F" fieldFill="#ffffff"/></Squircle>}/>
      <Item label="Dark — ink" node={<Squircle size={200} bg={INK} glow={false} dark><HeatMFull N={13} c="grad" stops={OCEAN_STOPS}/></Squircle>}/>
      <Item label="Light — cream" node={<Squircle size={200} bg={'#fbf8f2'} glow={false}><HeatMFull N={13} litFill="#134A7E" fieldFill="#6FB3E8"/></Squircle>}/>
      <Item label="Tinted — liquid glass" node={<GlassTile size={200}/>}/>
    </div>
  );
}

// Sunset vs Ocean at 13×13, side by side
function OceanCompareRow() {
  const cap = { fontFamily: "'Inter Tight', sans-serif", color: '#2a2530', textAlign: 'center' };
  const Item = ({ bg, label }) => (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 14 }}>
      <Squircle size={220} bg={bg}><HeatMFull N={13}/></Squircle>
      <div style={{ ...cap, fontSize: 13, fontWeight: 600, opacity: 0.6 }}>{label}</div>
    </div>
  );
  return (
    <div style={{ display: 'flex', gap: 44, padding: 44, background: CREAM, borderRadius: 28, width: 'fit-content' }}>
      <Item bg={ICON_GRAD} label="Signature Sunset"/>
      <Item bg={OCEAN_GRAD} label="Ocean"/>
    </div>
  );
}
// Dark-mode alternates — solid (flat) square fills instead of the shared
// gradient, plus a denser 17×17 grid with smaller squares.
function DarkAltRow() {
  const cap = { fontFamily: "'Inter Tight', sans-serif", color: '#2a2530', textAlign: 'center' };
  const Item = ({ label, node }) => (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 14 }}>
      {node}
      <div style={{ ...cap, fontSize: 13, fontWeight: 600, opacity: 0.6 }}>{label}</div>
    </div>
  );
  const tile = (inner) => <Squircle size={190} bg={INK} glow={false} dark>{inner}</Squircle>;
  return (
    <div style={{ display: 'flex', gap: 34, padding: 44, background: CREAM, borderRadius: 28, width: 'fit-content' }}>
      <Item label="Solid white · 13" node={tile(<HeatMFull N={13} c="#fff"/>)}/>
      <Item label="Solid blue · 13" node={tile(<HeatMFull N={13} litFill="#7FBEEC" fieldFill="#7FBEEC"/>)}/>
      <Item label="Dense white · 17" node={tile(<HeatMFull N={17} c="#fff"/>)}/>
      <Item label="Dense blue · 17" node={tile(<HeatMFull N={17} litFill="#7FBEEC" fieldFill="#7FBEEC"/>)}/>
    </div>
  );
}

const OceanLadder = () => <SizeLadder LeadMark={HeatM13} bg={OCEAN_GRAD}/>;
const OceanHome = () => <HomeScreen LeadMark={HeatM13} bg={OCEAN_GRAD}/>;

const CONCEPTS2 = [
  { key: 'week',     name: 'Week',     note: 'Weekly bar chart — today brightest', Mark: MarkWeek },
  { key: 'climb',    name: 'Climb',    note: 'Weekly bars + rising trend line',    Mark: MarkClimb },
  { key: 'streak',   name: 'Streak',   note: "The app's 7-day dots",               Mark: MarkStreak },
  { key: 'trend',    name: 'Trend',    note: 'Filled sparkline',                   Mark: MarkTrend },
  { key: 'velocity', name: 'Velocity', note: 'Arrow + motion lines',               Mark: MarkVelocity },
  { key: 'roll',     name: 'Roll',     note: 'Ball gathering speed',               Mark: MarkRoll },
];

const CONCEPTS = [
  { key: 'ascend', name: 'Ascend',   note: 'Rising bars — progress',        Mark: MarkAscend },
  { key: 'comet',  name: 'Comet',    note: 'Swoosh + dot — forward motion', Mark: MarkComet },
  { key: 'surge',  name: 'Surge',    note: 'Double chevron — accelerate',   Mark: MarkSurge },
  { key: 'ring',   name: 'Ring',     note: 'Arc — momentum building',       Mark: MarkRing },
  { key: 'go',     name: 'Go',       note: 'Play glyph — start a session',  Mark: MarkGo },
  { key: 'em',     name: 'Monogram', note: 'Inter Tight M',                 Mark: MarkEm },
];

// ── A single concept tile with caption (for the grid) ────────────────────────
function ConceptTile({ name, note, Mark }) {
  const cap = { fontFamily: "'Inter Tight', sans-serif", color: '#2a2530' };
  return (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 16, padding: '8px 0' }}>
      <Squircle size={208}><Mark s={120} c="#fff"/></Squircle>
      <div style={{ textAlign: 'center' }}>
        <div style={{ ...cap, fontSize: 16, fontWeight: 700, letterSpacing: -0.2 }}>{name}</div>
        <div style={{ ...cap, fontSize: 12.5, fontWeight: 500, opacity: 0.55, marginTop: 2 }}>{note}</div>
      </div>
    </div>
  );
}

function ConceptGrid() {
  return (
    <div style={{
      display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 40,
      padding: 44, background: CREAM, borderRadius: 28, width: 'fit-content',
    }}>
      {CONCEPTS.map((c) => <ConceptTile key={c.key} {...c}/>)}
    </div>
  );
}

function ConceptGrid2() {
  return (
    <div style={{
      display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 40,
      padding: 44, background: CREAM, borderRadius: 28, width: 'fit-content',
    }}>
      {CONCEPTS2.map((c) => <ConceptTile key={c.key} {...c}/>)}
    </div>
  );
}

function ConceptGrid3() {
  return (
    <div style={{
      display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 40,
      padding: 44, background: CREAM, borderRadius: 28, width: 'fit-content',
    }}>
      {CONCEPTS3.map((c) => <ConceptTile key={c.key} {...c}/>)}
    </div>
  );
}

// ── Finishes of the lead mark ────────────────────────────────────────────────
function FinishRow({ LeadMark = MarkComet }) {
  const uid = React.useId().replace(/:/g, '');
  const cap = { fontFamily: "'Inter Tight', sans-serif", color: '#2a2530', textAlign: 'center' };
  const Item = ({ label, node }) => (
    <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 14 }}>
      {node}
      <div style={{ ...cap, fontSize: 13, fontWeight: 600, opacity: 0.6 }}>{label}</div>
    </div>
  );
  return (
    <div style={{ display: 'flex', gap: 40, padding: 44, background: CREAM, borderRadius: 28, width: 'fit-content' }}>
      <Item label="Primary — gradient" node={<Squircle size={200}><LeadMark s={116} c="#fff"/></Squircle>}/>
      <Item label="Dark — ink + gradient mark" node={
        <Squircle size={200} bg={INK} glow={false} dark>
          <svg width="116" height="116" viewBox="0 0 100 100" fill="none">
            {gradDef(`g-${uid}`)}
            <g style={{ color: `url(#g-${uid})` }}>
              <LeadMark s={100} c={`url(#g-${uid})`}/>
            </g>
          </svg>
        </Squircle>
      }/>
      <Item label="Light — cream + gradient mark" node={
        <Squircle size={200} bg={'#fbf8f2'} glow={false}>
          <svg width="116" height="116" viewBox="0 0 100 100" fill="none">
            {gradDef(`gl-${uid}`)}
            <LeadMark s={100} c={`url(#gl-${uid})`}/>
          </svg>
        </Squircle>
      }/>
    </div>
  );
}

// ── Size ladder (App Store 1024 down to a 40pt notification badge) ───────────
function SizeLadder({ LeadMark = MarkComet, bg = ICON_GRAD }) {
  const sizes = [
    { px: 180, label: '1024 · App Store' },
    { px: 120, label: '180 · Home' },
    { px: 84,  label: '120 · Spotlight' },
    { px: 58,  label: '87 · Settings' },
    { px: 40,  label: '60 · Notif.' },
  ];
  const cap = { fontFamily: "'Inter Tight', sans-serif", color: '#2a2530', textAlign: 'center' };
  return (
    <div style={{
      display: 'flex', alignItems: 'flex-end', gap: 34, padding: 44,
      background: CREAM, borderRadius: 28, width: 'fit-content',
    }}>
      {sizes.map((z) => (
        <div key={z.px} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 12 }}>
          <Squircle size={z.px} bg={bg}><LeadMark s={z.px * 0.56} c="#fff"/></Squircle>
          <div style={{ ...cap, fontSize: 11, fontWeight: 600, opacity: 0.55, whiteSpace: 'nowrap' }}>{z.label}</div>
        </div>
      ))}
    </div>
  );
}

// ── Home-screen context ──────────────────────────────────────────────────────
function HomeScreen({ LeadMark = MarkComet, bg = ICON_GRAD }) {
  // generic neighbour icons — soft solid squircles, no glyphs
  const others = [
    '#6F86FF', '#34C77B', '#FF8FA3', '#FFC24B',
    null, '#8E8E93', '#5AC8FA', '#FF6B5C',
    '#B57BFF', '#3AC0C9', '#FFD23F', '#7C8AA0',
  ];
  const tile = 62, lab = { fontFamily: "'Inter Tight', sans-serif", fontSize: 11, fontWeight: 500, color: 'rgba(255,255,255,0.92)', textAlign: 'center', textShadow: '0 1px 3px rgba(0,0,0,0.3)' };
  return (
    <div style={{
      width: 360, height: 660, borderRadius: 44, overflow: 'hidden', position: 'relative',
      background: 'linear-gradient(165deg, #2a2440 0%, #5b3a6b 45%, #b5658a 100%)',
    }}>
      {/* soft glow */}
      <div style={{ position: 'absolute', top: -80, left: -40, width: 320, height: 320, borderRadius: '50%', background: 'radial-gradient(circle, rgba(255,180,160,0.45), transparent 60%)' }}/>
      <div style={{
        position: 'absolute', inset: 0, padding: '70px 30px 0',
        display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: 26, alignContent: 'start',
      }}>
        {others.slice(0, 4).map((c, i) => <div key={i} style={{ width: tile, height: tile, borderRadius: tile * ICON_R, background: c, opacity: 0.92 }}/>)}
        {/* Momentum, with label */}
        <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 6 }}>
          <Squircle size={tile} bg={bg}><LeadMark s={tile * 0.56} c="#fff"/></Squircle>
          <div style={lab}>Momentum</div>
        </div>
        {others.slice(5, 12).map((c, i) => <div key={i} style={{ width: tile, height: tile, borderRadius: tile * ICON_R, background: c || 'rgba(255,255,255,0.14)', opacity: 0.9 }}/>)}
      </div>
      {/* dock */}
      <div style={{
        position: 'absolute', left: 18, right: 18, bottom: 20, height: 92, borderRadius: 34,
        background: 'rgba(255,255,255,0.16)', backdropFilter: 'blur(20px)',
        display: 'flex', alignItems: 'center', justifyContent: 'space-around', padding: '0 18px',
      }}>
        {['#6F86FF', '#34C77B', '#FF8FA3', '#FFC24B'].map((c, i) => (
          <div key={i} style={{ width: tile, height: tile, borderRadius: tile * ICON_R, background: c }}/>
        ))}
      </div>
    </div>
  );
}

Object.assign(window, {
  Squircle, ConceptGrid, ConceptGrid2, ConceptGrid3, FinishRow, SizeLadder, HomeScreen,
  MarkAscend, MarkComet, MarkSurge, MarkRing, MarkGo, MarkEm,
  MarkWeek, MarkClimb, MarkStreak, MarkTrend, MarkVelocity, MarkRoll,
  MarkHeatM, MarkHeatMGrad, MarkPixelM, MarkHeatmap, MarkPeak, MarkApex,
  HeatMFull, HeatDensityRow, HeatFinishRow, GlassTile,
  OceanCompareRow, OceanFinishRow, OceanLadder, OceanHome, DarkAltRow,
  OceanDarkHeatRow, OceanDarkHeat, OceanDarkLadder,
});

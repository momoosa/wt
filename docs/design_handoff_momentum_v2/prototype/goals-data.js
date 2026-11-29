// Shared sample data for goal app prototypes.
// Each direction renders these differently but uses the same underlying model.

window.GOALS_DATA = (() => {
  // Categories with a generic glyph slug. Each direction maps the slug to its
  // own icon system (emoji, geometric sticker, custom SVG, etc).
  const CATS = {
    focus:    { name: 'Deep work',    glyph: 'focus' },
    learn:    { name: 'Learning',     glyph: 'learn' },
    move:     { name: 'Movement',     glyph: 'move' },
    create:   { name: 'Creative',     glyph: 'create' },
    meditate: { name: 'Mindfulness',  glyph: 'meditate' },
    chores:   { name: 'Chores',       glyph: 'chores' },
    side:     { name: 'Side project', glyph: 'side' },
  };

  // Themes — user-created COLLECTIONS that group several related goals.
  // Distinct from `cat` (the 7 visual/semantic categories): a theme is a
  // project the user makes, e.g. "House Cleaning" holding two checklist goals.
  const THEMES = {
    house: { id: 'house', name: 'House Cleaning', cat: 'chores' },
  };

  // The full set of goals the user has set up.
  const GOALS = [
    { id: 'g1', title: 'Ship the launch deck',     cat: 'focus',    target: 90, today: 35, weekly: [40, 60, 25, 90, 0, 35, 0], streak: 5,  reason: 'Your most-focused block lands at 2 pm Tuesdays.', schedule: { days: [1, 3], start: 13, end: 15 } },
    { id: 'g2', title: 'Read “The Creative Act”',   cat: 'learn',    target: 30, today: 0,  weekly: [20, 30, 15, 30, 0, 0, 0], streak: 12, reason: 'You usually wind down with a chapter around now.', schedule: { days: [0, 1, 2, 3, 4, 5, 6], start: 21, end: 22 } },
    { id: 'g3', title: 'Afternoon walk',           cat: 'move',     target: 25, today: 0,  weekly: [25, 0, 25, 25, 25, 0, 0], streak: 3,  reason: 'Sunlight before 4 pm — energy bump tomorrow.', outdoor: true, schedule: { days: [0, 2, 3, 4], start: 15, end: 16 } },
    { id: 'g4', title: 'Sketch one panel',         cat: 'create',   target: 20, today: 0,  weekly: [0, 20, 0, 20, 0, 30, 20], streak: 2,  reason: 'A short creative sprint between meetings.', schedule: { days: [1, 3, 5, 6], start: 11, end: 13 } },
    { id: 'g5', title: 'Box breathing',            cat: 'meditate', target: 10, today: 10, weekly: [10, 10, 10, 10, 10, 10, 10], streak: 24, reason: 'Reset before your 3:30 standup.', schedule: { days: [0, 1, 2, 3, 4, 5, 6], start: 15, end: 15.5 } },
    { id: 'g6', title: 'Inbox + tidy desk',        cat: 'chores',   target: 15, today: 0,  weekly: [15, 0, 0, 15, 15, 0, 0], streak: 1,  reason: 'Clear it now, sleep easier tonight.', schedule: { days: [0, 3, 4], start: 17, end: 18 } },
    { id: 'g7', title: 'Build settings screen',    cat: 'side',     target: 45, today: 0,  weekly: [0, 60, 0, 30, 0, 90, 45], streak: 4,  reason: 'You shipped two commits this week — keep momentum.', schedule: { days: [1, 3, 5, 6], start: 20, end: 22 } },
    { id: 'g8', title: 'Spanish — 1 lesson',       cat: 'learn',    target: 15, today: 0,  weekly: [15, 15, 0, 15, 15, 15, 15], streak: 18, reason: 'Short repetition keeps the streak alive.', schedule: { days: [0, 1, 3, 4, 5, 6], start: 8, end: 9 } },

    // ── Interval-kind goal · an ordered series of timed moves ───────────
    // kind:'intervals' → the session plays through `intervals` like podcast
    // chapters; progress is "which chapter, how far through it" (not minutes),
    // though the session still keeps a total clock.
    { id: 'm1', title: 'Morning Mobility',        cat: 'move',     kind: 'intervals',
      target: 7,  today: 0,  weekly: [7, 7, 7, 7, 7, 0, 0], streak: 6,
      reason: 'A gentle sequence to loosen up before the day gets going.',
      schedule: { days: [0, 1, 2, 3, 4], start: 7, end: 8 },
      intervals: [
        { id: 'm1i1', name: 'Neck rolls',            dur: 30 },
        { id: 'm1i2', name: 'Shoulder openers',      dur: 45 },
        { id: 'm1i3', name: 'Cat–cow',               dur: 60 },
        { id: 'm1i4', name: 'Standing forward fold', dur: 45 },
        { id: 'm1i5', name: 'Low lunge', side: 'L',  dur: 45 },
        { id: 'm1i6', name: 'Low lunge', side: 'R',  dur: 45 },
        { id: 'm1i7', name: 'Seated twist', side: 'L', dur: 30 },
        { id: 'm1i8', name: 'Seated twist', side: 'R', dur: 30 },
        { id: 'm1i9', name: "Child's pose",          dur: 60 },
      ] },

    // ── Checklist-kind goals · "House Cleaning" theme ───────────────────
    // kind:'checklist' → progress is tasks done ÷ total (not minutes), but
    // every goal still keeps a timer (target minutes + the session clock).
    { id: 'h1', title: 'Kitchen & counters',       cat: 'chores',   theme: 'house', kind: 'checklist',
      target: 30, today: 12, weekly: [30, 0, 0, 25, 0, 35, 0], streak: 2,
      reason: 'A clean kitchen tonight makes tomorrow morning calmer.',
      schedule: { days: [5], start: 10, end: 11.5 },
      tasks: [
        { id: 'h1t1', label: 'Wipe down the counters',     done: true  },
        { id: 'h1t2', label: 'Clean the stovetop',         done: true  },
        { id: 'h1t3', label: 'Wipe out a fridge shelf',    done: false },
        { id: 'h1t4', label: 'Run the dishwasher',         done: false },
        { id: 'h1t5', label: 'Take out trash & recycling', done: false },
        { id: 'h1t6', label: 'Sweep the floor',            done: false },
      ] },
    { id: 'h2', title: 'Bathrooms & floors',       cat: 'chores',   theme: 'house', kind: 'checklist',
      target: 35, today: 0,  weekly: [0, 0, 25, 0, 0, 40, 0], streak: 1,
      reason: 'Fifteen minutes now beats an hour next weekend.',
      schedule: { days: [6], start: 11, end: 12 },
      tasks: [
        { id: 'h2t1', label: 'Scrub the sink & taps',      done: false },
        { id: 'h2t2', label: 'Clean the toilet',           done: false },
        { id: 'h2t3', label: 'Wipe the mirror',            done: false },
        { id: 'h2t4', label: 'Mop the floors',             done: false },
        { id: 'h2t5', label: 'Put out fresh towels',       done: false },
        { id: 'h2t6', label: 'Empty the bin',              done: false },
      ] },
  ];

  // Map of structured reason keys → inline-renderable chips. The Home
  // suggestion list (SUGGESTIONS.reasons) references these by key, so the
  // hero card can render scannable "why this is top 3" signals.
  const REASONS = {
    peak:     { label: 'Peak hour',    icon: '<svg viewBox="0 0 16 16"><path d="M9 1 L3 9 L7 9 L5 15 L13 7 L9 7 L11 1 Z" fill="currentColor"/></svg>' },
    open:     { label: 'Open block',   icon: '<svg viewBox="0 0 16 16"><rect x="2" y="3" width="12" height="11" rx="1.5" fill="none" stroke="currentColor" stroke-width="1.6"/><path d="M2 7 H14 M5 1 V5 M11 1 V5" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>' },
    sunny:    { label: 'Sunny out',    icon: '<svg viewBox="0 0 16 16"><circle cx="8" cy="8" r="3" fill="currentColor"/><g stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><path d="M8 1 V3 M8 13 V15 M1 8 H3 M13 8 H15 M3.1 3.1 L4.5 4.5 M11.5 11.5 L12.9 12.9 M3.1 12.9 L4.5 11.5 M11.5 4.5 L12.9 3.1"/></g></svg>' },
    rainy:    { label: 'Cozy inside',  icon: '<svg viewBox="0 0 16 16"><path d="M3 10 a3 3 0 0 1 0 -6 a3.5 3.5 0 0 1 6.5 -1 a3 3 0 0 1 3.5 4 a2.5 2.5 0 0 1 0 5 Z" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/><path d="M5 12 V14 M8 12 V15 M11 12 V14" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>' },
    morning:  { label: 'Quiet morning',icon: '<svg viewBox="0 0 16 16"><path d="M2 11 H14 M3 13 H13" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/><path d="M3 11 a5 5 0 0 1 10 0" fill="currentColor"/><path d="M8 1 V3 M2 5 L3.4 6.4 M14 5 L12.6 6.4" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>' },
    evening:  { label: 'Wind-down',    icon: '<svg viewBox="0 0 16 16"><path d="M11 2 a6 6 0 1 0 3 11 A5 5 0 0 1 11 2 Z" fill="currentColor"/></svg>' },
    streak:   { label: 'Streak alive', icon: '<svg viewBox="0 0 16 16"><path d="M8 1 C 9 4 13 5 12 9 a4 4 0 0 1 -8 0 C 4 6 6 5 7 3 C 7 5 8 5.5 8 7 C 9 6 9 4 8 1 Z" fill="currentColor"/></svg>' },
    pattern:  { label: 'Your pattern', icon: '<svg viewBox="0 0 16 16"><path d="M2 14 L2 9 M7 14 L7 3 M12 14 L12 7" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>' },
    tuesday:  { label: 'Tuesday habit',icon: '<svg viewBox="0 0 16 16"><rect x="2" y="3" width="12" height="11" rx="1.5" fill="none" stroke="currentColor" stroke-width="1.6"/><path d="M2 7 H14" stroke="currentColor" stroke-width="1.6"/><circle cx="6" cy="10.5" r="1.5" fill="currentColor"/></svg>' },
    quick:    { label: 'Quick win',    icon: '<svg viewBox="0 0 16 16"><circle cx="8" cy="9" r="6" fill="none" stroke="currentColor" stroke-width="1.6"/><path d="M8 6 V9 L10 10.5 M6 1 H10" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/></svg>' },
    energy:   { label: 'Energy bump',  icon: '<svg viewBox="0 0 16 16"><path d="M8 1 L9.5 6.5 L15 8 L9.5 9.5 L8 15 L6.5 9.5 L1 8 L6.5 6.5 Z" fill="currentColor"/></svg>' },
  };

  // Per-time-of-day context the recommender pulls from: hourly weather +
  // today's calendar. These power the at-a-glance Today strip on the home
  // screen and supply the specific event names referenced in band copy.
  const CONTEXT = {
    morning: {
      nowHour: 9,                    // 8:42 am rounds to the 9am block
      weather: [
        { h: 7,  temp: 58, cond: 'clear',  icon: 'sun'   },
        { h: 9,  temp: 62, cond: 'sunny',  icon: 'sun'   },
        { h: 11, temp: 66, cond: 'sunny',  icon: 'sun'   },
        { h: 13, temp: 70, cond: 'sunny',  icon: 'sun'   },
        { h: 15, temp: 71, cond: 'sunny',  icon: 'sun'   },
        { h: 17, temp: 65, cond: 'clouds', icon: 'cloud' },
        { h: 19, temp: 60, cond: 'clouds', icon: 'cloud' },
        { h: 21, temp: 55, cond: 'clear',  icon: 'moon'  },
      ],
      events: [
        { sh: 9,    eh: 9.5,  title: 'Team standup',  color: '#84A6F0' },
        { sh: 11.5, eh: 12,   title: '1:1 · Maya',     color: '#C580DD' },
        { sh: 13,   eh: 14,   title: 'Design review', color: '#FF9D8E' },
        { sh: 17,   eh: 17.5, title: 'Gym buddy',     color: '#7AD9A8' },
      ],
      summary: '☀ Clear all day · high 71°F · 4 meetings',
    },
    afternoon: {
      nowHour: 14,
      weather: [
        { h: 12, temp: 68, cond: 'sunny',  icon: 'sun'   },
        { h: 14, temp: 70, cond: 'sunny',  icon: 'sun'   },
        { h: 15, temp: 71, cond: 'sunny',  icon: 'sun'   },
        { h: 16, temp: 69, cond: 'sunny',  icon: 'sun'   },
        { h: 17, temp: 64, cond: 'clouds', icon: 'partly'},
        { h: 19, temp: 60, cond: 'clouds', icon: 'cloud' },
        { h: 21, temp: 56, cond: 'clear',  icon: 'moon'  },
      ],
      events: [
        { sh: 14.5, eh: 15,   title: '1:1 · Maya',     color: '#C580DD' },
        { sh: 17,   eh: 17.75,title: 'Gym buddy',     color: '#7AD9A8' },
        { sh: 18.5, eh: 19.5, title: 'Dinner · Sam',   color: '#FFB47C' },
      ],
      summary: '☀ Sunny window closes at 5 · high 71°F · next: Maya 1:1 in 16 min',
    },
    evening: {
      nowHour: 19,
      weather: [
        { h: 17, temp: 64, cond: 'clouds', icon: 'partly'},
        { h: 19, temp: 60, cond: 'clear',  icon: 'moon'  },
        { h: 21, temp: 55, cond: 'clear',  icon: 'moon'  },
        { h: 23, temp: 52, cond: 'clear',  icon: 'moon'  },
      ],
      events: [
        { sh: 20, eh: 21, title: 'Call · parents', color: '#84A6F0' },
      ],
      summary: '🌙 Clear and 60°F · 1 event tonight · sunrise tomorrow 6:14',
    },
  };

  // Three rankings keyed by time of day. Top 3 = hero cards; remainder = list.
  // These pretend to come from a recommender that mixes calendar + streak +
  // historical patterns + day-of-week. Each top-3 entry also has a reasons[]
  // array (rendered as chips inside the hero card) so the user can see why.
  const SUGGESTIONS = {
    morning: {
      label: 'Good morning, Alex',
      kicker: 'Tuesday · 8:42 am',
      coach: 'Quiet hour ahead. Here\'s where it counts most today.',
      ranked: ['g5', 'g1', 'g3', 'g8', 'g7', 'g6'],
      reasons: {
        g5: ['morning', 'streak', 'pattern'],
        g1: ['peak', 'open'],
        g3: ['sunny', 'energy'],
      },
      bands: [
        { time: '11 am',         reason: 'peak',    why: 'Sharpest 90 min before your Maya 1:1 at 11:30',     ids: ['g1'] },
        { time: '1–2 pm · ☀ 70°',  reason: 'sunny',   why: 'Clear and 70° — walk before clouds roll in at 5',     ids: ['g3'] },
        { time: '3 pm',          reason: 'open',    why: '90 free minutes after design review wraps',          ids: ['g7', 'g4'] },
        { time: '6–7 pm',        reason: 'evening', why: 'After your gym — quieter screens, lower stakes',     ids: ['g2', 'g8'] },
        { time: 'Anytime',       reason: 'quick',   why: 'Flexible — squeeze in between calls',                  ids: ['g6'] },
      ],
    },
    afternoon: {
      label: 'Afternoon push',
      kicker: 'Tuesday · 2:14 pm',
      coach: 'You\'ve got 90 free minutes. Big moves first.',
      ranked: ['g1', 'g3', 'g4', 'g7', 'g8', 'g6'],
      reasons: {
        g1: ['peak', 'open', 'tuesday'],
        g3: ['sunny', 'energy'],
        g4: ['quick', 'pattern'],
      },
      bands: [
        { time: '3–4 pm · ☀ 71°', reason: 'sunny',   why: 'Sunniest window of the day — catch it before clouds at 5', ids: ['g3'] },
        { time: '4–5 pm',        reason: 'open',    why: 'Free block before Gym at 5 — ~55 min',                ids: ['g7', 'g6'] },
        { time: '7:30–9 pm',     reason: 'evening', why: 'After dinner with Sam — wind-down hours, 60° and quiet', ids: ['g2', 'g5', 'g8'] },
      ],
    },
    evening: {
      label: 'Evening wind-down',
      kicker: 'Tuesday · 7:38 pm',
      coach: 'Soft landing. One short streak, one quiet hour.',
      ranked: ['g2', 'g5', 'g8', 'g4', 'g6', 'g7'],
      reasons: {
        g2: ['evening', 'pattern', 'streak'],
        g5: ['evening', 'streak'],
        g8: ['quick', 'streak'],
      },
      bands: [
        { time: '8 pm',          reason: 'evening', why: 'Quiet hour before your 8:30 call with parents',  ids: ['g2'] },
        { time: '9:15 pm',       reason: 'streak',  why: 'Habit cues you keep every night — 24-day streak',  ids: ['g8', 'g5'] },
        { time: 'Tomorrow am',   reason: 'morning', why: 'Sunrise at 6:14 · set up before sleep',            ids: ['g1', 'g3'] },
        { time: 'Anytime',       reason: 'quick',   why: 'Flexible — fit them in if you have a minute',     ids: ['g4', 'g6', 'g7'] },
      ],
    },
  };

  // Format minutes → "1h 05m" or "45m"
  const fmt = (m) => {
    if (m < 60) return m + 'm';
    const h = Math.floor(m / 60), r = m % 60;
    return r ? `${h}h ${String(r).padStart(2, '0')}m` : `${h}h`;
  };

  // Format seconds → "MM:SS" or "H:MM:SS"
  const fmtSec = (s) => {
    s = Math.max(0, Math.floor(s));
    const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
    const pad = (n) => String(n).padStart(2, '0');
    return h ? `${h}:${pad(m)}:${pad(sec)}` : `${pad(m)}:${pad(sec)}`;
  };

  return { CATS, THEMES, GOALS, SUGGESTIONS, REASONS, CONTEXT, fmt, fmtSec };
})();

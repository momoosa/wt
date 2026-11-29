// Glow gradients — light + dark mode palettes (20 each).
// Each entry carries its 3 stops AND the dark "ink" color that text and
// dark controls land in when the gradient is used as a card background.
// On dark mode every gradient pairs with white ink + a dark control bg.

window.GLOW_GRADIENTS = (() => {
  const LIGHT = [
    // ── Goal categories (7) ─────────────────────────────────────────────
    { key: 'focus',    group: 'category', name: 'Focus',       use: 'Deep work',    stops: ['#FFC79A', '#FF9D8E', '#ED7A9C'], ink: '#4a1f23' },
    { key: 'learn',    group: 'category', name: 'Learning',    use: 'Study',        stops: ['#CCB6FF', '#9D9CF5', '#84A6F0'], ink: '#231a52' },
    { key: 'move',     group: 'category', name: 'Movement',    use: 'Walks · runs', stops: ['#A8EFC9', '#8FDFD0', '#82C7DE'], ink: '#16402f' },
    { key: 'create',   group: 'category', name: 'Creative',    use: 'Write · draw', stops: ['#FFDC8A', '#FFB47C', '#F08B97'], ink: '#4a2a0e' },
    { key: 'meditate', group: 'category', name: 'Mindfulness', use: 'Reset',        stops: ['#B6D6FF', '#ACBBF5', '#BAA0EB'], ink: '#1a2a52' },
    { key: 'chores',   group: 'category', name: 'Chores',      use: 'Tidy · admin', stops: ['#CFE8AE', '#B0DAA8', '#93D2BB'], ink: '#22401f' },
    { key: 'side',     group: 'category', name: 'Side project',use: 'Build',        stops: ['#FFB6D2', '#EE93C7', '#C580DD'], ink: '#42143a' },

    // ── Accents (3) ─────────────────────────────────────────────────────
    { key: 'sunset',   group: 'accent',   name: 'Sunset',  use: 'Header · CTA',     stops: ['#FF9D8E', '#ED7A9C', '#C580DD'], ink: '#3a1230' },
    { key: 'streak',   group: 'accent',   name: 'Streak',  use: 'Milestone badge',  stops: ['#FFE0A8', '#FFB347', '#FF7A3D'], ink: '#4a2200' },
    { key: 'done',     group: 'accent',   name: 'Done',    use: 'Completion',       stops: ['#C2F0D4', '#7AD9A8', '#2A9D6E'], ink: '#0e3a25' },

    // ── Library (10) ────────────────────────────────────────────────────
    { key: 'sunrise',  group: 'library',  name: 'Sunrise',   use: 'Warm',  stops: ['#FFE7A8', '#FFC773', '#FF9D5C'], ink: '#4a2a0e' },
    { key: 'coral',    group: 'library',  name: 'Coral',     use: 'Warm',  stops: ['#FFCAA8', '#FFA88A', '#F58772'], ink: '#4a1f1a' },
    { key: 'cherry',   group: 'library',  name: 'Cherry',    use: 'Warm',  stops: ['#FFB5C2', '#FF8AA0', '#E55C7E'], ink: '#4a0a1f' },
    { key: 'bubblegum',group: 'library',  name: 'Bubblegum', use: 'Bold',  stops: ['#FFC9E8', '#FF93D6', '#E66BCF'], ink: '#4a103a' },
    { key: 'berry',    group: 'library',  name: 'Berry',     use: 'Bold',  stops: ['#E5A3D8', '#C982C4', '#8E5BA8'], ink: '#2a0a3a' },
    { key: 'cosmic',   group: 'library',  name: 'Cosmic',    use: 'Bold',  stops: ['#A29CFF', '#7575E0', '#5A4FB8'], ink: '#1a1a4a' },
    { key: 'ocean',    group: 'library',  name: 'Ocean',     use: 'Cool',  stops: ['#A8DCFF', '#6FB3E8', '#3D7FB8'], ink: '#0a2a4a' },
    { key: 'glacier',  group: 'library',  name: 'Glacier',   use: 'Cool',  stops: ['#DCE6F2', '#B8C8DE', '#8FA8C8'], ink: '#1a2a4a' },
    { key: 'forest',   group: 'library',  name: 'Forest',    use: 'Earth', stops: ['#B5D8A8', '#82B580', '#5C8F62'], ink: '#1a3a1f' },
    { key: 'sand',     group: 'library',  name: 'Sand',      use: 'Earth', stops: ['#F5E2BD', '#E6CB95', '#C9A875'], ink: '#4a3a0e' },
  ];

  // Dark variants — same hue families, higher chroma, deeper end stops so
  // they read as vivid neon on a deep-ink background. White ink for all.
  const DARK = [
    // categories
    { key: 'focus',    group: 'category', name: 'Focus',       use: 'Deep work',    stops: ['#FFB07C', '#FF6F3D', '#E03058'], ink: '#fff' },
    { key: 'learn',    group: 'category', name: 'Learning',    use: 'Study',        stops: ['#B7A2FF', '#8F7AFF', '#4A8FFF'], ink: '#fff' },
    { key: 'move',     group: 'category', name: 'Movement',    use: 'Walks · runs', stops: ['#8AF0DD', '#3DE0C2', '#3DA0FF'], ink: '#fff' },
    { key: 'create',   group: 'category', name: 'Creative',    use: 'Write · draw', stops: ['#FFD988', '#FFC23D', '#FF6A3D'], ink: '#fff' },
    { key: 'meditate', group: 'category', name: 'Mindfulness', use: 'Reset',        stops: ['#B5D2FF', '#7AB7FF', '#BD7AFF'], ink: '#fff' },
    { key: 'chores',   group: 'category', name: 'Chores',      use: 'Tidy · admin', stops: ['#C9F0A0', '#9FE03D', '#3DE0A0'], ink: '#fff' },
    { key: 'side',     group: 'category', name: 'Side project',use: 'Build',        stops: ['#FFA8E0', '#FF5DC4', '#B83DEE'], ink: '#fff' },
    // accents
    { key: 'sunset',   group: 'accent',   name: 'Sunset',  use: 'Header · CTA',     stops: ['#FFAA8F', '#FF5DA0', '#A85DFF'], ink: '#fff' },
    { key: 'streak',   group: 'accent',   name: 'Streak',  use: 'Milestone badge',  stops: ['#FFD988', '#FF9A2D', '#FF4A3D'], ink: '#fff' },
    { key: 'done',     group: 'accent',   name: 'Done',    use: 'Completion',       stops: ['#8AF0BD', '#3DE090', '#1F9A6E'], ink: '#fff' },
    // library
    { key: 'sunrise',  group: 'library',  name: 'Sunrise',   use: 'Warm',  stops: ['#FFD988', '#FFB047', '#FF7A2D'], ink: '#fff' },
    { key: 'coral',    group: 'library',  name: 'Coral',     use: 'Warm',  stops: ['#FFB294', '#FF8268', '#E55E47'], ink: '#fff' },
    { key: 'cherry',   group: 'library',  name: 'Cherry',    use: 'Warm',  stops: ['#FF8AA0', '#FF4D75', '#D62B5F'], ink: '#fff' },
    { key: 'bubblegum',group: 'library',  name: 'Bubblegum', use: 'Bold',  stops: ['#FFA0DC', '#FF5DC9', '#DD3DBE'], ink: '#fff' },
    { key: 'berry',    group: 'library',  name: 'Berry',     use: 'Bold',  stops: ['#DD75D0', '#B855C3', '#7A3D9C'], ink: '#fff' },
    { key: 'cosmic',   group: 'library',  name: 'Cosmic',    use: 'Bold',  stops: ['#948CFF', '#5D5DDD', '#3D2D9F'], ink: '#fff' },
    { key: 'ocean',    group: 'library',  name: 'Ocean',     use: 'Cool',  stops: ['#75CDFF', '#3D9DDE', '#1F6FBE'], ink: '#fff' },
    { key: 'glacier',  group: 'library',  name: 'Glacier',   use: 'Cool',  stops: ['#BAD0E8', '#7DA5CC', '#4A78A8'], ink: '#fff' },
    { key: 'forest',   group: 'library',  name: 'Forest',    use: 'Earth', stops: ['#95D080', '#5DAD5D', '#2E8554'], ink: '#fff' },
    { key: 'sand',     group: 'library',  name: 'Sand',      use: 'Earth', stops: ['#F0D078', '#DAB060', '#B58940'], ink: '#fff' },
  ];

  const grad = (stops) =>
    `linear-gradient(135deg, ${stops[0]} 0%, ${stops[1]} 55%, ${stops[2]} 100%)`;

  return { LIGHT, DARK, grad };
})();

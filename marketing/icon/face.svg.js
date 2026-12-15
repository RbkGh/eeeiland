// Builds the Eeeiland icon SVG ("eeei" = shocked). Variants: gold, midnight, ghana.
module.exports = function icon(variant) {
  const V = {
    gold:     { bg: ['#FFE066', '#FF8A1F'], ink: '#14110F', sclera: '#FFFFFF', pupil: '#14110F', drop: '#6FD3FF', mouthInner: '#3A0A0A', notch: '#14110F', glow: false },
    midnight: { bg: ['#2B2D6E', '#07071A'], ink: '#FFFFFF', sclera: '#FFFFFF', pupil: '#0B0B22', drop: '#7FE0FF', mouthInner: '#0B0B22', notch: '#000000', glow: true },
    ghana:    { bg: ['#E8343F', '#FCD116', '#0E8A4F'], ink: '#14110F', sclera: '#FFFFFF', pupil: '#14110F', drop: '#6FD3FF', mouthInner: '#3A0A0A', notch: '#14110F', glow: false },
  }[variant];
  const stops = V.bg.map((c, i) => `<stop offset="${i / (V.bg.length - 1)}" stop-color="${c}"/>`).join('');
  const glow = V.glow ? `<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="10" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>` : '';
  const g = V.glow ? 'filter="url(#glow)"' : '';
  // Notch hanging from the top edge: concave ears, rounded bottom (same silhouette as the app's island).
  const notch = (cx, top, w, h, ear, r) => {
    const l = cx - w / 2, rr = cx + w / 2, b = top + h;
    return `M${l - ear},${top} Q${l},${top} ${l},${top + ear} L${l},${b - r} Q${l},${b} ${l + r},${b} L${rr - r},${b} Q${rr},${b} ${rr},${b - r} L${rr},${top + ear} Q${rr},${top} ${rr + ear},${top} Z`;
  };
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
  <defs>
    <linearGradient id="bg" x1="0.15" y1="0" x2="0.85" y2="1">${stops}</linearGradient>
    <radialGradient id="sheen" cx="0.3" cy="0.12" r="0.9">
      <stop offset="0" stop-color="#fff" stop-opacity="${V.glow ? 0.18 : 0.38}"/><stop offset="0.55" stop-color="#fff" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="mouth" cx="0.5" cy="0.35" r="0.7">
      <stop offset="0" stop-color="${V.mouthInner}"/><stop offset="1" stop-color="#000"/>
    </radialGradient>
    <linearGradient id="tongue" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FF6B6B"/><stop offset="1" stop-color="#D93A4A"/></linearGradient>
    <linearGradient id="dropg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#E6FAFF"/><stop offset="1" stop-color="${V.drop}"/></linearGradient>
    <clipPath id="sq"><rect x="100" y="100" width="824" height="824" rx="186"/></clipPath>
    <filter id="shadow" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="#000" flood-opacity="0.32"/></filter>
    ${glow}
  </defs>
  <g filter="url(#shadow)"><rect x="100" y="100" width="824" height="824" rx="186" fill="url(#bg)"/></g>
  <g clip-path="url(#sq)">
    <rect x="100" y="100" width="824" height="824" fill="url(#sheen)"/>
    <path d="${notch(512, 100, 236, 64, 16, 26)}" fill="${V.notch}"/>
    <circle cx="512" cy="128" r="9" fill="#1E2A3A" opacity="0.9"/>
    <!-- shock lines -->
    <g stroke="${V.ink}" stroke-width="20" stroke-linecap="round" opacity="0.9" ${g}>
      <path d="M196,300 L250,338"/><path d="M178,392 L240,404"/>
      <path d="M828,300 L774,338"/><path d="M846,392 L784,404"/>
    </g>
    <!-- eyebrows, raised high -->
    <g fill="none" stroke="${V.ink}" stroke-width="30" stroke-linecap="round" ${g}>
      <path d="M296,318 Q368,250 438,300"/>
      <path d="M586,300 Q656,250 728,318"/>
    </g>
    <!-- eyes -->
    <g ${g}>
      <ellipse cx="372" cy="452" rx="96" ry="106" fill="${V.sclera}" stroke="${V.ink}" stroke-width="18"/>
      <ellipse cx="652" cy="452" rx="96" ry="106" fill="${V.sclera}" stroke="${V.ink}" stroke-width="18"/>
    </g>
    <circle cx="378" cy="446" r="34" fill="${V.pupil}"/><circle cx="646" cy="446" r="34" fill="${V.pupil}"/>
    <circle cx="390" cy="432" r="11" fill="#fff"/><circle cx="658" cy="432" r="11" fill="#fff"/>
    <!-- the "eeei!" mouth: a tall island-shaped O -->
    <g ${g}>
      <rect x="444" y="608" width="136" height="214" rx="68" fill="url(#mouth)" stroke="${V.ink === '#FFFFFF' ? '#FFFFFF' : V.ink}" stroke-width="${V.ink === '#FFFFFF' ? 14 : 0}"/>
    </g>
    <path d="M462,778 Q512,734 562,778 Q562,812 512,814 Q462,812 462,778 Z" fill="url(#tongue)"/>
    <!-- sweat drop -->
    <path d="M806,214 C806,214 774,266 774,290 C774,312 789,326 806,326 C823,326 838,312 838,290 C838,266 806,214 806,214 Z" fill="url(#dropg)" stroke="${V.ink}" stroke-width="10"/>
    <ellipse cx="797" cy="290" rx="7" ry="12" fill="#fff" opacity="0.8"/>
  </g>
</svg>`;
};

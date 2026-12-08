// Draws a still frame of the living sky into <div class="sky" data-scene="…">.
// Colors come from design/tokens.json → weather (sky keyframes, condition shades).
const SKY = {
  night: ['#05070f', '#0b1226', '#182340'], civil: ['#2b3a78', '#8a6a9a', '#f19a73'],
  golden: ['#3f6bb0', '#c99a8f', '#ffc27a'], day: ['#2f73c9', '#5d9be0', '#a9cff2'],
  nautical: ['#18204a', '#3b3b72', '#8a5a7a'],
};
const SHADE = { night: '#04060c', civil: '#1a1f45', golden: '#22325c', day: '#163a6b', nautical: '#0e1230',
  overcast: '#2c3440', fog: '#30363e', rain: '#232b36', storm: '#151a22', snow: '#2f3642' };
function rnd(seed) { let s = seed; return () => (s = (s * 16807) % 2147483647) / 2147483647; }
function mix(a, b, t) {
  const p = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
  const A = p(a), B = p(b); return 'rgb(' + A.map((v, i) => Math.round(v + (B[i] - v) * t)).join(',') + ')';
}
function drawSky(el) {
  const o = Object.assign({ time: 'day', gray: 0, clouds: 0, precip: 'none', rate: 0, wind: 12, sun: true, moon: false, stars: false, fog: 0, lightning: false, seed: 7 }, JSON.parse(el.dataset.scene));
  const W = el.clientWidth, H = el.clientHeight, r = rnd(o.seed);
  const c = SKY[o.time].map(h => o.gray ? mix(h, '#7c8590', o.gray * (o.time === 'night' ? 0.25 : 1)) : h);
  let svg = `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" style="position:absolute;inset:0" aria-hidden="true">
   <defs><linearGradient id="g${o.seed}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${c[0]}"/><stop offset=".55" stop-color="${c[1]}"/><stop offset="1" stop-color="${c[2]}"/></linearGradient>
   <filter id="b${o.seed}" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="${Math.max(6, W / 90)}"/></filter>
   <filter id="s${o.seed}"><feGaussianBlur stdDeviation="2"/></filter>
   <radialGradient id="sun${o.seed}"><stop offset="0" stop-color="#fff6dc"/><stop offset=".18" stop-color="#fff1c8"/><stop offset=".22" stop-color="#ffe2a0" stop-opacity=".55"/><stop offset="1" stop-color="#ffd27a" stop-opacity="0"/></radialGradient></defs>
   <rect width="${W}" height="${H}" fill="url(#g${o.seed})"/>`;
  if (o.lightning) svg += `<rect width="${W}" height="${H}" fill="#c9d4ff" opacity=".22"/>`;
  if (o.stars) for (let i = 0; i < W * H / 2600; i++) { const s = r() * 1.4 + .3; svg += `<circle cx="${r() * W}" cy="${r() * H * .8}" r="${s}" fill="#fff" opacity="${.35 + r() * .65}"/>`; }
  if (o.sun) { const sx = o.sunX ?? W * .78, sy = o.sunY ?? H * .2, R = o.time === 'golden' || o.time === 'civil' ? W * .32 : W * .22; svg += `<circle cx="${sx}" cy="${sy}" r="${R}" fill="url(#sun${o.seed})"/>`; }
  if (o.moon) { const mx = W * .76, my = H * .2, R = Math.max(14, W * .035); svg += `<circle cx="${mx}" cy="${my}" r="${R * 3}" fill="#c9d6ff" opacity=".08"/><circle cx="${mx}" cy="${my}" r="${R}" fill="#e9ecf5"/><circle cx="${mx + R * .55}" cy="${my - R * .1}" r="${R * .95}" fill="${c[0]}" opacity=".92"/>`; }
  const cl = o.clouds, n = Math.round(cl * 9);
  for (let layer = 0; layer < 2; layer++) for (let i = 0; i < n; i++) {
    const x = r() * W * 1.2 - W * .1, y = (layer ? .18 : .04) * H + r() * H * (cl > .8 ? .35 : .25), w = W * (.18 + r() * .22) * (layer ? 1.2 : 1);
    const col = o.gray >= .4 ? mix('#c3c9d2', '#4a5260', o.gray - .25) : (o.time === 'night' ? '#2a3350' : o.time === 'golden' ? '#ffd9c0' : '#ffffff');
    svg += `<g filter="url(#b${o.seed})" opacity="${layer ? .95 : .75}"><ellipse cx="${x}" cy="${y + w * .12}" rx="${w * .6}" ry="${w * .16}" fill="${col}"/><ellipse cx="${x - w * .15}" cy="${y}" rx="${w * .25}" ry="${w * .2}" fill="${col}"/><ellipse cx="${x + w * .15}" cy="${y - w * .05}" rx="${w * .3}" ry="${w * .25}" fill="${col}"/></g>`;
  }
  if (o.lightning) { let x = W * .3, y = H * .12, d = `M${x} ${y}`; for (let i = 0; i < 7; i++) { x += (r() - .5) * 40; y += H * .07; d += `L${x} ${y}`; } svg += `<path d="${d}" stroke="#fff" stroke-width="3" fill="none" filter="url(#s${o.seed})"/><path d="${d}" stroke="#f4f6ff" stroke-width="1.4" fill="none"/>`; }
  if (o.fog) for (let i = 0; i < 4; i++) svg += `<rect x="${-W * .2}" y="${H * (.35 + i * .16)}" width="${W * 1.4}" height="${H * .18}" rx="${H * .09}" fill="#dfe3e8" opacity="${.16 + i * .06}" filter="url(#b${o.seed})"/>`;
  const slant = o.wind * .9;
  if (o.precip === 'rain') for (let i = 0; i < W * H / 900 * o.rate; i++) { const x = r() * (W + slant * 3), y = r() * H, l = 14 + r() * 16; svg += `<line x1="${x}" y1="${y}" x2="${x - slant * l / 40}" y2="${y + l}" stroke="#dbe6f5" stroke-opacity="${.25 + r() * .35}" stroke-width="1.1" stroke-linecap="round"/>`; }
  if (o.precip === 'snow') for (let i = 0; i < W * H / 1400 * o.rate; i++) { const s = [1.2, 2, 3][Math.floor(r() * 3)]; svg += `<circle cx="${r() * W}" cy="${r() * H}" r="${s}" fill="#fff" opacity="${.55 + r() * .45}"/>`; }
  svg += '</svg>';
  el.insertAdjacentHTML('afterbegin', svg);
  el.parentElement.style.setProperty('--shade', SHADE[o.shade || o.time]);
}
document.querySelectorAll('.sky').forEach(drawSky);

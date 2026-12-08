// M3E-ish shapes for the apps mockups: <svg data-cookie="12" data-fill="var(--sch)"> gets a cookie path.
function cookiePath(n, size, amp) {
  const c = size / 2, pts = [];
  for (let i = 0; i <= 360; i++) {
    const a = (i / 360) * Math.PI * 2;
    const r = c * (1 - amp + amp * Math.cos(n * a)) ;
    pts.push((c + r * Math.cos(a - Math.PI / 2)).toFixed(2) + ' ' + (c + r * Math.sin(a - Math.PI / 2)).toFixed(2));
  }
  return 'M' + pts.join('L') + 'Z';
}
document.querySelectorAll('svg[data-cookie]').forEach(s => {
  const size = +s.getAttribute('width'), n = +s.dataset.cookie, amp = +(s.dataset.amp || 0.06);
  s.setAttribute('viewBox', `0 0 ${size} ${size}`);
  s.innerHTML = `<path d="${cookiePath(n, size, amp)}" style="fill:${s.dataset.fill || 'var(--sch)'}"/>` + s.innerHTML;
});

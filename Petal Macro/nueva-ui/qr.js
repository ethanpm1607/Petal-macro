// Modified version of Natro Macro (Natro Team), GPL-3.0.
// Draws a QR code (version 5, level L, up to 106 letters) as an SVG. It is made here: the link has the key, so it never goes to a website.
function qrSvg(text) {
  const N = 37, d = [...new TextEncoder().encode(text)]; if (d.length > 106) return '';
  // the data: 4 bits of mode, 8 of length, the text, 4 of end, and filler up to 108 bytes
  const half = [4, d.length >> 4, d.length & 15, ...d.flatMap((x) => [x >> 4, x & 15]), 0], bytes = [];
  for (let i = 0; i < half.length; i += 2) bytes.push(half[i] << 4 | half[i + 1]);
  for (let i = 0; bytes.length < 108; i++) bytes.push(i % 2 ? 17 : 236);
  // 26 bytes to correct errors (Reed-Solomon)
  const mul = (a, b) => { let r = 0; for (; b; b >>= 1) { if (b & 1) r ^= a; a = a << 1 ^ (a & 128 ? 285 : 0); } return r; };
  let gen = [1], root = 1; for (let i = 0; i < 26; i++) { const g = [...gen, 0]; gen.forEach((x, j) => g[j + 1] ^= mul(x, root)); gen = g; root = mul(root, 2); }
  const rest = [...bytes, ...Array(26).fill(0)]; for (let i = 0; i < 108; i++) { const f = rest[i]; if (f) gen.forEach((x, j) => rest[i + j] ^= mul(x, f)); }
  const all = [...bytes, ...rest.slice(108)], m = Array.from({ length: N }, () => Array(N).fill(-1));
  // the fixed parts
  const square = (r, c, n, f) => { for (let y = -n; y <= n; y++) for (let x = -n; x <= n; x++) if (m[r + y] && m[r + y][c + x] !== undefined) m[r + y][c + x] = f(Math.max(Math.abs(x), Math.abs(y))) ? 1 : 0; };
  [[3, 3], [3, N - 4], [N - 4, 3]].forEach(([r, c]) => square(r, c, 4, (k) => k !== 2 && k !== 4)); square(30, 30, 2, (k) => k !== 1);
  for (let i = 8; i < N - 8; i++) m[6][i] = m[i][6] = i % 2 ? 0 : 1;
  const F = '111011111000100'; for (let i = 0; i < 15; i++) { const b = +F[i];
    if (i < 6) m[8][i] = b; else if (i < 8) m[8][i + 1] = b; else if (i === 8) m[7][8] = b; else m[14 - i][8] = b;
    if (i < 7) m[N - 1 - i][8] = b; else m[8][N - 15 + i] = b; }
  m[N - 8][8] = 1;
  // the bytes, in columns of two, from the right, up and down
  let i = 0, up = true; for (let c = N - 1; c > 0; c -= 2) { if (c === 6) c--; for (let k = 0; k < N; k++) { const r = up ? N - 1 - k : k; for (const x of [c, c - 1]) if (m[r][x] === -1) { const b = i < 1072 ? all[i >> 3] >> 7 - (i & 7) & 1 : 0; m[r][x] = b ^ ((r + x) % 2 ? 0 : 1); i++; } } up = !up; }
  return `<svg viewBox="-4 -4 45 45" role="img" aria-label="QR code" shape-rendering="crispEdges"><path fill="#fff" d="M-4-4h45v45h-45z"/><path fill="#000" d="${m.map((row, r) => row.map((v, c) => v ? `M${c} ${r}h1v1h-1z` : '').join('')).join('')}"/></svg>`;
}

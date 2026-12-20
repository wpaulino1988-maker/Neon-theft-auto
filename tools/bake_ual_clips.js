// Bakes Universal Animation Library clips into scripts/pedestrian_clips.gd rows, without Blender.
// Same math as the old Blender bake (bone heads in Blender Z-up space, 32 samples, 13 channels),
// checked to match the committed IDLE/WALK/WALK_FORMAL/JOG_FWD/SPRINT clips to the 4th decimal.
// Usage: node tools/bake_ual_clips.js build/UAL1.glb TALK_LOOP=Idle_Talking_Loop [...] >> clips.txt
const fs = require("fs");
const [file, ...pairs] = process.argv.slice(2);
const clips = pairs.map((p) => p.split("=")[1]);
const d = fs.readFileSync(file);
const jl = d.readUInt32LE(12);
const j = JSON.parse(d.slice(20, 20 + jl).toString());
const binStart = 20 + jl + 8;
const bin = d.slice(binStart, binStart + d.readUInt32LE(20 + jl));
const NC = { 5126: 4 };
function acc(i) {
  const a = j.accessors[i], bv = j.bufferViews[a.bufferView];
  const n = { SCALAR: 1, VEC3: 3, VEC4: 4, MAT4: 16 }[a.type];
  const off = (bv.byteOffset || 0) + (a.byteOffset || 0);
  const stride = bv.byteStride || n * 4;
  const out = [];
  for (let k = 0; k < a.count; k++) {
    const row = [];
    for (let c = 0; c < n; c++) row.push(bin.readFloatLE(off + k * stride + c * 4));
    out.push(n === 1 ? row[0] : row);
  }
  return out;
}
const parent = {};
j.nodes.forEach((n, i) => (n.children || []).forEach((c) => (parent[c] = i)));
const byName = {};
j.nodes.forEach((n, i) => (byName[n.name] = i));
function qmul(a, b) {
  const [ax, ay, az, aw] = a, [bx, by, bz, bw] = b;
  return [aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz];
}
function qrot(q, v) {
  const p = qmul(qmul(q, [v[0], v[1], v[2], 0]), [-q[0], -q[1], -q[2], q[3]]);
  return [p[0], p[1], p[2]];
}
function sample(ch, t) {
  const { times, vals, path } = ch;
  if (t <= times[0]) return vals[0];
  if (t >= times[times.length - 1]) return vals[vals.length - 1];
  let k = 0;
  while (times[k + 1] < t) k++;
  const u = (t - times[k]) / (times[k + 1] - times[k]);
  const a = vals[k]; let b = vals[k + 1];
  if (path === "rotation" && a[0]*b[0]+a[1]*b[1]+a[2]*b[2]+a[3]*b[3] < 0) b = b.map((x) => -x);
  let r = a.map((x, c) => x + (b[c] - x) * u);
  if (path === "rotation") { const l = Math.hypot(...r); r = r.map((x) => x / l); }
  return r;
}
function pose(anim, t) {
  const trs = j.nodes.map((n) => ({ t: n.translation || [0, 0, 0], r: n.rotation || [0, 0, 0, 1], s: n.scale || [1, 1, 1] }));
  for (const ch of anim) trs[ch.node][{ translation: "t", rotation: "r", scale: "s" }[ch.path]] = sample(ch, t);
  const memo = {};
  function world(i) {
    if (memo[i]) return memo[i];
    const L = trs[i];
    let W;
    if (parent[i] === undefined) W = { p: L.t, r: L.r, s: L.s };
    else {
      const P = world(parent[i]);
      const sp = [L.t[0] * P.s[0], L.t[1] * P.s[1], L.t[2] * P.s[2]];
      const rp = qrot(P.r, sp);
      W = { p: [P.p[0] + rp[0], P.p[1] + rp[1], P.p[2] + rp[2]], r: qmul(P.r, L.r), s: [P.s[0] * L.s[0], P.s[1] * L.s[1], P.s[2] * L.s[2]] };
    }
    return (memo[i] = W);
  }
  return (name) => { const g = world(byName[name]).p; return { x: g[0], y: -g[2], z: g[1] }; };
}
const rem = (x) => x - 2 * Math.PI * Math.round(x / (2 * Math.PI));
const out = {};
for (const clip of clips) {
  const a = j.animations.find((x) => x.name === clip);
  if (!a) { console.error("missing", clip); continue; }
  const chans = a.channels.map((c) => {
    const s = a.samplers[c.sampler];
    return { node: c.target.node, path: c.target.path, times: acc(s.input), vals: acc(s.output) };
  }).filter((c) => c.path !== "weights");
  const lo = Math.min(...chans.map((c) => c.times[0])), hi = Math.max(...chans.map((c) => c.times[c.times.length - 1]));
  const frames = [];
  for (let i = 0; i < 32; i++) {
    const p = pose(chans, lo + ((hi - lo) * i) / 32);
    const sub = (a, b) => { const A = p(a), B = p(b); return { x: B.x - A.x, y: B.y - A.y, z: B.z - A.z }; };
    const angle = (s, e) => { const v = sub(s, e); return Math.atan2(v.y, -v.z); };
    const row = [];
    for (const side of ["_r", "_l"]) {
      const leg = angle("thigh" + side, "calf" + side), arm = angle("upperarm" + side, "lowerarm" + side);
      row.push(leg, rem(angle("calf" + side, "foot" + side) - leg), arm, rem(angle("lowerarm" + side, "hand" + side) - arm));
    }
    row.push(p("pelvis").z, p("pelvis").x);
    for (const side of ["_r", "_l"]) { const v = sub("foot" + side, "ball" + side); row.push(Math.atan2(-v.z, -v.y) - 0.5); }
    row.push(p("thigh_l").y - p("thigh_r").y);
    frames.push(row);
  }
  out[clip] = { lo, hi, frames };
}
const conv = (g) => [g[1], g[5], g[3], g[7], g[0], g[4], g[2], g[6], rem(g[10] - g[0] - g[1]), rem(g[11] - g[4] - g[5]), g[8] - 0.917, g[9], g[12]];
const fmt = (v) => { const t = v.toFixed(4); return t === "-0.0000" ? "0.0000" : t; };
for (const p of pairs) {
  const [name, clip] = p.split("=");
  if (!out[clip]) continue;
  console.log("const " + name + " := [");
  for (const f of out[clip].frames) console.log("\t[" + conv(f).map(fmt).join(", ") + "],");
  console.log("]\n");
}

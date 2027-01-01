//! Everything that is not dirt, as triangles with feathered rims: worms, ropes,
//! grenades, crumbs, dust, and the eyes in the first hole. Colours come from
//! the ground around, so nothing looks pasted on.
use crate::{bits::{fire, Kind}, guns::*, rope::*, terrain::CELL, util::*, worms::*, World};

#[repr(C)] #[derive(Clone, Copy)] pub struct Vertex { pub x: f32, pub y: f32, pub r: u8, pub g: u8, pub b: u8, pub a: u8 }
type Tone = [f32; 3];
pub const CAPS: [Tone; 1] = [[194.0, 69.0, 59.0]];

fn vert(x: f32, y: f32, c: Tone, a: f32) -> Vertex {
    let a = clamp(a, 0.0, 1.0); let q = |v: f32| (clamp(v, 0.0, 255.0) * a + 0.5) as u8;
    Vertex { x, y, r: q(c[0]), g: q(c[1]), b: q(c[2]), a: (a * 255.0 + 0.5) as u8 }
}
pub fn lum(c: Tone) -> f32 { c[0] * 0.3 + c[1] * 0.59 + c[2] * 0.11 }
pub fn shade(c: Tone, k: f32) -> Tone { [c[0] * k, c[1] * k, c[2] * k] }
fn blend(a: Tone, b: Tone, t: f32) -> Tone { [mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t)] }

/// Ellipse, turned by `rot`; `soft` px of feather split over the rim.
#[allow(clippy::too_many_arguments)]
fn blob(v: &mut Vec<Vertex>, x: f32, y: f32, rx: f32, ry: f32, rot: f32, c: Tone, a: f32, soft: f32) {
    let n = (6.0 + rx.max(ry) * 1.3).min(22.0) as usize;
    let (cr, sr) = (rot.cos(), rot.sin());
    let at = |k: usize, d: f32| { let t = k as f32 / n as f32 * 6.2832; let (px, py) = (t.cos() * (rx + d).max(0.0), t.sin() * (ry + d).max(0.0)); (x + px * cr - py * sr, y + px * sr + py * cr) };
    let mid = vert(x, y, c, a);
    for k in 0..n {
        let (i0, i1, o0, o1) = (at(k, -soft * 0.5), at(k + 1, -soft * 0.5), at(k, soft * 0.5), at(k + 1, soft * 0.5));
        let (p, q, r, s) = (vert(i0.0, i0.1, c, a), vert(i1.0, i1.1, c, a), vert(o0.0, o0.1, c, 0.0), vert(o1.0, o1.1, c, 0.0));
        v.extend_from_slice(&[mid, p, q, p, r, s, p, s, q]);
    }
}
/// A soft puff: full in the middle, nothing at the rim.
fn haze(v: &mut Vec<Vertex>, x: f32, y: f32, r: f32, c: Tone, a: f32) {
    let n = 14; let at = |k: usize, d: f32| { let t = k as f32 / n as f32 * 6.2832; (x + t.cos() * d, y + t.sin() * d) };
    let mid = vert(x, y, c, a);
    for k in 0..n {
        let (i0, i1, o0, o1) = (at(k, r * 0.5), at(k + 1, r * 0.5), at(k, r), at(k + 1, r));
        let (p, q, r, s) = (vert(i0.0, i0.1, c, a * 0.55), vert(i1.0, i1.1, c, a * 0.55), vert(o0.0, o0.1, c, 0.0), vert(o1.0, o1.1, c, 0.0));
        v.extend_from_slice(&[mid, p, q, p, r, s, p, s, q]);
    }
}
/// Light: adds to what is under it. (No alpha of its own: colours are premultiplied.)
fn glow(v: &mut Vec<Vertex>, x: f32, y: f32, r: f32, c: Tone, a: f32) {
    let from = v.len(); let n = 20; let at = |k: usize, d: f32| { let t = k as f32 / n as f32 * 6.2832; (x + t.cos() * d, y + t.sin() * d) };
    let ring = [(0.0, 1.0), (0.22, 0.72), (0.5, 0.3), (0.78, 0.07), (1.0, 0.0f32)];
    for q in ring.windows(2) { for k in 0..n {
        let (i0, i1, o0, o1) = (at(k, r * q[0].0), at(k + 1, r * q[0].0), at(k, r * q[1].0), at(k + 1, r * q[1].0));
        let (a0, a1) = (a * q[0].1, a * q[1].1);
        let (p, q, s, t) = (vert(i0.0, i0.1, c, a0), vert(i1.0, i1.1, c, a0), vert(o0.0, o0.1, c, a1), vert(o1.0, o1.1, c, a1));
        v.extend_from_slice(&[p, s, t, p, t, q]);
    } }
    for q in &mut v[from..] { q.a = 0 }
}
fn hoop(v: &mut Vec<Vertex>, x: f32, y: f32, r: f32, w: f32, c: Tone, a: f32) {
    let n = 36; let p: Vec<_> = (0..=n).map(|k| { let t = k as f32 / n as f32 * 6.2832; (x + t.cos() * r, y + t.sin() * r, w, c, a) }).collect();
    tube(v, &p, 0.0, 1.6);
}
/// A tube through points (x, y, radius, colour, alpha), lit from above, feathered both sides.
fn tube(v: &mut Vec<Vertex>, p: &[(f32, f32, f32, Tone, f32)], lit: f32, soft: f32) {
    let n = p.len(); if n < 2 { return }
    let mut last: Option<[Vertex; 5]> = None;
    for k in 0..n {
        let (a, b) = (p[k.saturating_sub(1)], p[(k + 1).min(n - 1)]);
        let (dx, dy) = unit(b.0 - a.0, b.1 - a.1); let (nx, ny) = (-dy, dx);
        let (x, y, r, c, al) = p[k];
        let side = |s: f32, d: f32, a: f32| { let m = (r + d).max(0.0) * s; vert(x + nx * m, y + ny * m, shade(c, 1.0 - lit * ny * s), a) };
        let row = [side(-1.0, soft * 0.5, 0.0), side(-1.0, -soft * 0.5, al), vert(x, y, c, al), side(1.0, -soft * 0.5, al), side(1.0, soft * 0.5, 0.0)];
        if let Some(l) = last { for j in 0..4 { v.extend_from_slice(&[l[j], l[j + 1], row[j], l[j + 1], row[j + 1], row[j]]) } }
        last = Some(row);
    }
}

impl World {
    pub fn pixel(&self, buf: &[u8], x: f32, y: f32) -> Tone { let i = self.terr.idx(x, y) * 3; [buf[i] as f32, buf[i + 1] as f32, buf[i + 2] as f32] }
    /// The general colour around a spot: the desktop's own while it is there, else its blur.
    pub fn ground(&self, x: f32, y: f32) -> Tone {
        if self.shot.is_empty() || self.terr.earth(x, y) > 128 { return self.pixel(&self.fog, x, y) }
        let mut s = [0.0; 3];
        for k in 0..12 { let a = k as f32 * 2.4; let d = 2.0 + k as f32 * 1.5; let c = self.pixel(&self.shot, x + a.cos() * d, y + a.sin() * d); for j in 0..3 { s[j] += c[j] / 12.0 } }
        s
    }
    /// What a bit broken off here looks like: the colour that stands out most.
    pub fn bit_tone(&self, x: f32, y: f32) -> Tone {
        let base = self.ground(x, y);
        if self.shot.is_empty() || self.terr.earth(x, y) > 128 {
            // soil shows a shade lighter or darker than its blur; stone greyer
            let k = if lum(base) < 110.0 { 26.0 } else { -26.0 };
            return [base[0] + k, base[1] + k * 0.94, base[2] + k * 0.86];
        }
        let mut best = (-1.0, base);
        for b in -3..=3 { for a in -3..=3 { let c = self.pixel(&self.shot, x + a as f32 * CELL, y + b as f32 * CELL); let d = (0..3).map(|j| (c[j] - base[j]).abs()).sum::<f32>(); if d > best.0 { best = (d, c) } } }
        best.1
    }
    /// A worm's colour: the ground's own hue, warmed, and far enough from it to be seen.
    pub fn skin(&self, i: usize, x: f32, y: f32) -> Tone {
        let g = self.ground(x, y); let b = self.bit_tone(x, y);
        let c = blend(g, b, 0.5); let l = lum(c);
        let warm = [[1.16, 0.95, 0.89], [1.10, 0.99, 0.84], [1.12, 0.92, 0.98], [1.04, 1.01, 0.88]][i % 4];
        let bg = lum(g);
        // in the earth it is seen against the back wall, which is always dark
        let want = if self.shot.is_empty() || self.terr.earth(x, y) > 128 { clamp(bg * 0.55 + 98.0, 122.0, 206.0) }
            else if bg < 135.0 { clamp(bg + 78.0, 98.0, 200.0) } else { clamp(bg - 88.0, 62.0, 130.0) };
        let mut o = [0.0; 3];
        for j in 0..3 { o[j] = clamp((want + (c[j] - l) * 1.25) * warm[j], 24.0, 238.0) }
        o
    }
    pub fn tint(&mut self, dt: f32) {
        let i = (self.now * 60.0) as usize % self.worms.len();
        if !self.worms[i].shown() { return }
        let to = self.skin(i, self.worms[i].x, self.worms[i].y);
        let k = (dt * 0.5 * self.worms.len() as f32).min(1.0);
        self.worms[i].tone = blend(self.worms[i].tone, to, k);
    }

    pub fn draw(&mut self) {
        let mut back = std::mem::take(&mut self.layers[0]); back.clear();
        let mut front = std::mem::take(&mut self.layers[1]); front.clear();
        if let Some((x, y)) = self.dir.hole { self.draw_hole(&mut front, x, y) }
        for b in &self.bits { if b.kind == Kind::Stain { let u = clamp((b.life - b.age) / 2.5, 0.0, 1.0); blob(&mut front, b.x, b.y, b.r * 1.15, b.r * 0.8, b.turn, b.tone, b.a * u, 1.2) } }
        for b in &self.bits {
            let fade = clamp((b.life - b.age) / 0.45, 0.0, 1.0);
            match b.kind {
                Kind::Stain | Kind::Fire | Kind::Spark | Kind::Glow | Kind::Ring => {}
                Kind::Dust => { let u = b.age / b.life; haze(&mut front, b.x, b.y, b.r, b.tone, b.a * smooth(0.0, 0.12, u) * (1.0 - u)) }
                Kind::Drop => blob(&mut front, b.x, b.y, b.r, b.r * 0.85, 0.0, b.tone, fade, 1.0),
                Kind::Meat => meat(&mut front, b.x, b.y, b.r, b.turn, b.hue, b.tone, clamp((b.life - b.age) / 1.2, 0.0, 1.0)),
                Kind::Eye => {
                    // what it hung by trails behind in the air, and lies on the ground beside it at rest
                    let look = if b.vy == 0.0 { (b.turn.cos().signum() * 0.96, -0.28) } else { (b.turn.cos(), b.turn.sin()) };
                    let a = clamp((b.life - b.age) / 0.8, 0.0, 1.0) * if self.steered(0) { 0.85 } else { 0.7 };
                    tube(&mut front, &[(b.x - look.0 * b.r * 0.8, b.y - look.1 * b.r * 0.8, b.r * 0.4, [104.0, 20.0, 26.0], a), (b.x - look.0 * b.r * 2.1, b.y - look.1 * b.r * 2.1, b.r * 0.2, [80.0, 14.0, 20.0], a)], 0.0, 1.0);
                    eye(&mut front, b.x, b.y, b.r * (1.0 + 0.18 * b.a), b.tone[2], (b.tone[0], b.tone[1]), a);
                }
                Kind::Crumb | Kind::Rest => {
                    // a lump with a lit upper side
                    blob(&mut front, b.x, b.y, b.r, b.r * 0.78, b.turn, shade(b.tone, 0.78), fade, 1.1);
                    if b.r > 1.6 { blob(&mut front, b.x - b.r * 0.12, b.y - b.r * 0.2, b.r * 0.62, b.r * 0.46, b.turn, shade(b.tone, 1.06), fade, 1.0) }
                }
            }
        }
        for w in &self.worms { if w.shown() { self.draw_rope(&mut front, w) } }
        for i in 0..self.worms.len() { if self.worms[i].shown() { self.draw_worm(&mut back, &mut front, i) } }
        for g in &self.shots {
            let (dx, dy) = unit(g.vx, g.vy);
            match g.k {
                Shell::Bullet => {
                    let c = [226.0, 216.0, 184.0]; let l = hyp(g.vx, g.vy) / TICK * 0.9;
                    tube(&mut front, &[(g.x - dx * l, g.y - dy * l, 0.3, c, 0.1), (g.x, g.y, 0.8, c, 0.95)], 0.0, 1.1); continue
                }
                Shell::Clod => {
                    let s = g.r / CLOD;
                    blob(&mut front, g.x, g.y, 5.4 * s, 4.8 * s, g.age * 9.0, [10.0, 9.0, 10.0], 0.45, 1.8);
                    blob(&mut front, g.x, g.y, 4.6 * s, 4.0 * s, g.age * 9.0, shade(g.tone, 1.12), 1.0, 1.2);
                    blob(&mut front, g.x - 0.9, g.y - 1.3, 2.2 * s, 1.5 * s, g.age * 9.0, shade(g.tone, 1.4), 0.8, 1.1); continue
                }
                Shell::Round => {}
            }
            // light against the back wall, dark on a light screen
            let here = self.ground(g.x, g.y); let dark = self.shot.is_empty() || self.terr.earth(g.x, g.y) > 128 || lum(here) < 120.0;
            let c = blend(here, if dark { [226.0, 214.0, 186.0] } else { [24.0, 22.0, 24.0] }, 0.74);
            let mut p: Vec<(f32, f32, f32, Tone, f32)> = vec![];
            let smoke = blend(here, if dark { [190.0, 184.0, 172.0] } else { [90.0, 86.0, 84.0] }, 0.5);
            for (k, q) in g.past.iter().enumerate() { let u = k as f32 / 6.0; p.push((q.0, q.1, 0.6 + 1.5 * u, smoke, 0.34 * u)) }
            p.push((g.x, g.y, 2.2, smoke, 0.4));
            tube(&mut front, &p, 0.0, 1.2);
            blob(&mut front, g.x, g.y, 3.9, 3.9, 0.0, [10.0, 9.0, 10.0], 0.5, 1.8);
            // the colour it will go off in, once there is any colour about
            let l = self.lively(); let c = blend(c, fire(g.hue, 0.36), 0.75 * l);
            glow(&mut front, g.x, g.y, 13.0, c, 0.2 * l);
            blob(&mut front, g.x, g.y, 3.6, 3.6, 0.0, c, 1.0, 1.1);
            blob(&mut front, g.x - 0.8, g.y - 1.0, 0.9, 0.7, 0.0, blend(c, [250.0; 3], 0.55), 0.9, 0.9);
        }
        // what burns goes over everything: flames, sparks, then the light of it
        for b in &self.bits {
            let u = clamp(b.age / b.life, 0.0, 1.0);
            match b.kind {
                Kind::Fire => haze(&mut front, b.x, b.y, b.r, fire(b.hue, u.powf(0.7)), b.a * (1.0 - u * u)),
                Kind::Spark => { let c = fire(b.hue, 0.2 + u * 0.7); tube(&mut front, &[(b.x - b.vx * 0.03, b.y - b.vy * 0.03, 0.2, c, 0.0), (b.x, b.y, b.r, c, b.a * (1.0 - u * u))], 0.0, 1.1) }
                Kind::Ring => { let q = 1.0 - (1.0 - u) * (1.0 - u); hoop(&mut front, b.x, b.y, b.r * mix(0.5, 1.9, q), 0.4 + 1.6 * (1.0 - u), b.tone, b.a * (1.0 - u)) }
                _ => {}
            }
        }
        for b in &self.bits { if b.kind == Kind::Glow { let u = clamp(b.age / b.life, 0.0, 1.0); glow(&mut front, b.x, b.y, b.r, b.tone, b.a * (1.0 - u)) } }
        self.draw_health(&mut front);
        self.draw_sight(&mut front);
        for g in self.shots.iter_mut() { for k in 0..6 { g.past[k] = g.past[k + 1] } g.past[6] = (g.x, g.y) }
        self.layers = [back, front];
    }

    fn draw_hole(&self, v: &mut Vec<Vertex>, x: f32, y: f32) {
        let g = self.ground(x, y + 12.0);
        let k = smooth(0.0, 1.0, self.dir.open_t) * smooth(2.5, 0.0, self.dir.shut_t);
        blob(v, x, y - 1.0, 7.2 * k, 5.4 * k, 0.0, blend(shade(g, 0.35), [10.0, 9.0, 10.0], 0.5), 0.92 * k, 2.2);
        let e = self.dir.eyes; if e < 0.02 { return }
        // looking one way, then the other, with a blink between
        let t = self.dir.open_t; let s = (t * 1.1).sin(); let look = (smooth(-0.3, 0.3, s) * 2.0 - 1.0, 0.25);
        let lid = if (t * 0.9).fract() > 0.93 { 0.12 } else { 1.0 };
        // now and then it squints at its own nose, or winks
        let odd = (t * 0.19).fract();
        for side in [-1.0, 1.0] {
            let look = if (0.55..0.68).contains(&odd) { (-side, 0.5) } else { look };
            let lid = if (0.86..0.89).contains(&odd) && side > 0.0 { 0.12 } else { lid };
            eye(v, x + side * 2.5 + look.0 * 0.5, y + 1.8 * (1.0 - e), 2.0, e * lid, look, e.min(1.0));
        }
    }

    /// What is left of whoever was hit a moment ago, and the player's loading.
    fn draw_health(&self, v: &mut Vec<Vertex>) {
        let bar = |v: &mut Vec<Vertex>, x: f32, y: f32, w: f32, u: f32, c: Tone, a: f32| {
            let l = x - w; let line = |v: &mut Vec<Vertex>, to: f32, r: f32, c: Tone, a: f32| tube(v, &[(l, y, r, c, a), (to, y, r, c, a)], 0.0, 1.0);
            line(v, x + w, 1.7, [8.0, 8.0, 9.0], 0.6 * a); if u > 0.02 { line(v, l + 2.0 * w * u, 1.0, c, a) }
        };
        for w in &self.worms {
            if !w.alive() || !self.joined { continue }
            let a = (w.shown / 0.5).min(1.0);
            if a > 0.0 { let q = w.health / 100.0; bar(v, w.x, w.y - w.r() - 9.0, 9.0, q, if q > 0.35 { [98.0, 210.0, 111.0] } else { [255.0, 93.0, 93.0] }, a) }
            let g = w.gun as usize;
            if w.player && w.load[g] > 0.0 { bar(v, w.x, w.y + w.r() + 7.0, 11.0, 1.0 - w.load[g] / reload_time(w.gun), [255.0, 185.0, 56.0], 0.9) }
        }
    }
    /// Where a shot would go, for whoever aims with the arrow keys.
    fn draw_sight(&self, v: &mut Vec<Vertex>) {
        let (q, w) = (&self.players[0], &self.worms[0]);
        if !q.arrows || !w.player || !w.alive() { return }
        let (f, g) = (speed(q.gun), fall(q.gun));
        let (mut x, mut y, vx, mut vy) = (w.x + w.aim.0 * 7.0 * K, w.y + w.aim.1 * 7.0 * K, w.aim.0 * f, w.aim.1 * f);
        let h = 1.0 / TICK; let mut gone = 0.0;
        for _ in 0..80 {
            vy += g * h; let l = hyp(vx, vy); let n = (l * h / 4.0).ceil().max(1.0);
            for _ in 0..n as i32 {
                x += vx * h / n; y += vy * h / n; gone += l * h / n;
                if self.terr.solid(x, y) { hoop(v, x, y, 4.0, 0.5, [255.0; 3], 0.7); return }
                if gone > 16.0 { gone = 0.0; blob(v, x, y, 1.1, 1.1, 0.0, [255.0; 3], 0.6, 1.0) }
            }
        }
    }
    fn draw_rope(&self, v: &mut Vec<Vertex>, w: &Worm) {
        let r = &w.rope; if !r.on() { return }
        let (dx, dy) = (r.x - w.x, r.y - w.y); let d = hyp(dx, dy); if d < 2.0 { return }
        let (nx, ny) = (-dy / d, dx / d);
        // slack hangs; a thrown strand snakes, and rings a moment after it bites
        let slack = if r.held() { ((r.len * r.len - d * d).max(0.0)).sqrt().min(60.0) * 0.35 } else { 0.0 };
        let wave = if r.hook == Hook::Fly { clamp(d * 0.03, 0.0, 8.0) } else { 5.0 * (-r.age * 7.0).exp() };
        let c = blend(w.tone, [228.0, 220.0, 205.0], 0.45); let n = 16;
        let p: Vec<_> = (0..=n).map(|k| { let u = k as f32 / n as f32; let s = (u * 3.1416).sin(); let q = (u * 13.0 - r.age * 34.0).sin() * wave * s;
            (w.x + dx * u + nx * q, w.y + dy * u + ny * q + slack * s, 0.75, c, 0.88) }).collect();
        let under: Vec<_> = p.iter().map(|q| (q.0, q.1 + 0.6, 1.5, [8.0, 8.0, 9.0], 0.28)).collect();
        tube(v, &under, 0.0, 1.4); tube(v, &p, 0.0, 1.0);
        blob(v, r.x, r.y, 2.0, 2.0, 0.0, shade(c, 0.8), 1.0, 1.1);
    }

    fn draw_worm(&self, back: &mut Vec<Vertex>, v: &mut Vec<Vertex>, i: usize) {
        let w = &self.worms[i]; let r = w.r() * mix(0.55, 1.0, w.size);
        // on its way out of soil it can hardly be seen. Once out it is in front of everything:
        // half hidden by dirt it looked as if it went behind something that is not there
        let cover = |x: f32, y: f32| { if w.size >= 1.0 && w.life == Life::Alive { return 1.0 } let q = self.terr.idx(x, y); if self.terr.firm(q) && self.terr.px[q * 4 + 1] >= 128 { 0.35 } else { 1.0 } };
        let show = smooth(0.0, 0.5, w.size);
        let low = 0.94 + 0.06 * w.health / 100.0;
        let tone = blend(shade(w.tone, low), blend(w.tone, [232.0, 226.0, 220.0], 0.5), w.hurt * 0.5);
        let mut p: Vec<(f32, f32, f32, Tone, f32)> = Vec::with_capacity(NODES * 2);
        for k in 0..NODES {
            let u = k as f32 / (NODES - 1) as f32;
            // narrow behind the head, a plump middle, a blunt tail; a ripple as it goes
            let fat = (0.80 + 0.10 * (u * 3.1).sin() - 0.42 * u * u * u) * (1.0 + 0.09 * (w.walk - k as f32 * 0.85).sin());
            let (x, y) = w.drawn[k]; let a = show * cover(x, y);
            let ring = if k % 2 == 1 { 0.77 } else { 1.0 };
            p.push((x, y, r * fat, shade(tone, ring), a));
            if k + 1 < NODES { let q = w.drawn[k + 1]; p.push(((x + q.0) * 0.5, (y + q.1) * 0.5, r * fat * 1.03, tone, a)) }
        }
        haze(back, w.x, w.y + 2.0, r * 2.2, [5.0, 5.0, 6.0], 0.2 * show);
        // Round pieces laid over each other from the tail up, each lit from above. A band along
        // the body would fold over itself in a tight bend, and flicker in dark slivers.
        for q in p.iter().step_by(2) { blob(v, q.0, q.1 + 0.5, q.2 + 1.4, q.2 + 1.4, 0.0, [6.0, 6.0, 7.0], q.4 * 0.13, 2.8) }
        // half dug out it is see-through: then only every other one, or they add up
        let all = if show >= 1.0 { 1 } else { 2 };
        for q in p.iter().rev().step_by(all) { blob(v, q.0, q.1, q.2, q.2, 0.0, shade(q.3, 0.80), q.4, 1.2) }
        for q in p.iter().rev().step_by(all) { blob(v, q.0, q.1 - q.2 * 0.14, q.2 * 0.80, q.2 * 0.76, 0.0, shade(q.3, 1.02), q.4, q.2 * 0.42) }
        for q in p.iter().rev().skip(3) { blob(v, q.0, q.1 - q.2 * 0.44, q.2 * 0.30, q.2 * 0.24, 0.0, blend(tone, [255.0, 250.0, 240.0], 0.4), q.4 * 0.16, 1.8) }
        // a player's scarf
        if i < 1 && self.players[i].joined {
            let (a, b) = (w.drawn[1], w.drawn[2]); let (dx, dy) = unit(b.0 - a.0, b.1 - a.1);
            let long = 3.0 + 4.0 * self.players[i].fresh.min(1.0);
            let scarf = [(a.0, a.1, r * 0.98, CAPS[i], show), (a.0 + dx * long, a.1 + dy * long, r * 0.98, CAPS[i], show)];
            tube(v, &scarf, 0.25, 1.2);
        }
        // head: a little bigger than the neck, leaning where it looks
        let a = show * cover(w.x, w.y).max(0.6);
        let (lx, ly) = w.look; let munch = w.biting * (self.now as f32 * 30.0).sin() * 0.7;
        let (hx, hy) = (w.x + lx * 0.9, w.y + ly * 0.7 - 0.4);
        let f = if lx < 0.0 { -1.0 } else { 1.0 };
        // the launcher, held out only while it is wanted
        if w.aimed > 0.0 {
            let (ax, ay) = w.aim; let u = w.aimed.min(0.3) / 0.3; let kick = clamp(w.reload / 0.3, 0.0, 1.0) * if w.gun == Gun::M79 { 3.0 } else { 1.2 };
            let (bx, by) = (hx + ax * (2.0 - kick), hy + ay * (2.0 - kick) + 2.4);
            barrel(v, bx, by, ax, ay, w.gun, r / 7.0, a * u);
        }
        blob(v, hx, hy + 0.5, r * 0.98 + 1.1, r * 0.94 + 1.1, 0.0, [6.0, 6.0, 7.0], a * 0.3, 2.2);
        blob(v, hx, hy, r * 0.97, r * (0.93 + munch * 0.05), 0.0, shade(tone, 0.93), a, 1.2);
        blob(v, hx, hy - r * 0.16, r * 0.78, r * 0.68, 0.0, shade(tone, 1.08), a, r * 0.5);
        // a small mouth, and two eyes that touch
        blob(v, hx + f * r * 0.42 + lx, hy + r * 0.52 + munch * 0.5, r * 0.20, 0.5 + 0.6 * w.biting, 0.15 * f, shade(tone, 0.42), a * 0.85, 0.8);
        let lid = if w.blink < 0.0 { 0.1 } else if w.hurt > 0.3 { 0.4 } else if w.ai.mood == crate::ai::Mood::Duel && !w.player { 0.78 } else { 1.0 };
        let er = r * 0.37;
        for (side, z) in [(-1.0, 0.94), (1.0, 1.0)] { eye(v, hx + f * r * 0.24 + side * er * 0.92 + lx * r * 0.18, hy - r * 0.30 + ly * r * 0.16, er * z, lid, w.look, a) }
    }
}
fn eye(v: &mut Vec<Vertex>, x: f32, y: f32, r: f32, open: f32, look: (f32, f32), a: f32) {
    let (lx, ly) = unit(look.0, look.1);
    blob(v, x, y, r + 0.45, (r + 0.45) * open.max(0.12), 0.0, [20.0, 18.0, 20.0], a * 0.55, 0.9);
    blob(v, x, y, r, r * 1.08 * open, 0.0, [240.0, 237.0, 228.0], a, 0.8);
    if open > 0.3 { blob(v, x + lx * r * 0.4, y + ly * r * 0.4, r * 0.52, r * 0.56 * open, 0.0, [22.0, 19.0, 22.0], a, 0.7) }
}
/// A gun from its grip at x, y along a direction; the earlier game's lengths and colours, a little duller.
fn barrel(v: &mut Vec<Vertex>, x: f32, y: f32, ax: f32, ay: f32, g: Gun, s: f32, a: f32) {
    // length, half width at the grip and at the mouth, colour
    let (l, r0, r1, c) = match g {
        Gun::Chain => (16.0, 1.9, 1.3, [140.0, 149.0, 158.0]), Gun::M79 => (13.5, 1.9, 2.7, [82.0, 108.0, 74.0]),
        Gun::Dirt => (12.0, 2.3, 3.6, [156.0, 118.0, 70.0f32]) };
    let p = |k: f32, r: f32, c: Tone, a: f32| (x + ax * l * k * s, y + ay * l * k * s, r * s, c, a);
    tube(v, &[p(-0.1, r0 + 1.0, [10.0, 9.0, 10.0], 0.6 * a), p(1.06, r1 + 1.0, [10.0, 9.0, 10.0], 0.6 * a)], 0.0, 1.4);
    tube(v, &[p(0.0, r0, shade(c, 0.75), a), p(0.55, r0, shade(c, 0.95), a), p(0.7, r1, c, a), p(1.0, r1, shade(c, 1.2), a)], 0.35, 1.0);
}
/// A lump of worm: two or three overlapping blobs and a wet spot.
#[allow(clippy::too_many_arguments)]
fn meat(v: &mut Vec<Vertex>, x: f32, y: f32, r: f32, turn: f32, form: u8, c: Tone, a: f32) {
    let (s, k) = turn.sin_cos(); let at = |p: f32, q: f32| (x + (p * k - q * s) * r, y + (p * s + q * k) * r);
    let f = form as f32; let (w, h) = (0.78 + 0.2 * (f * 2.1).sin(), 0.62 + 0.14 * (f * 3.7).cos());
    blob(v, x, y + 0.4, r * 1.05 + 0.9, r * 0.9 + 0.9, turn, [12.0, 3.0, 5.0], 0.55 * a, 1.6);
    let (p, q) = at(-0.34, 0.08); blob(v, p, q, r * w, r * h, turn + 0.4, shade(c, 0.85), a, 1.0);
    let (p, q) = at(0.40, -0.12); blob(v, p, q, r * h, r * (w - 0.2), turn - 0.7, c, a, 1.0);
    if form % 3 != 0 { let (p, q) = at(0.02, 0.46); blob(v, p, q, r * 0.46, r * 0.4, turn, shade(c, 1.2), a, 0.9) }
    // the light does not turn with it
    blob(v, x - r * 0.18, y - r * 0.34, r * 0.24, r * 0.13, -0.4, shade(c, 1.7), 0.6 * a, 0.8);
}

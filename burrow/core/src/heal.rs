//! What brings the world back. Every tile gets a pass a few times a second:
//!   earth    is only what worms throw; the last scraps of desktop between it close over
//!   healing  soil creeps in from the walls of anything long untouched, in
//!            patches that wander. Mostly tunnels: big holes are for the worms'
//!            dirt guns (ai.rs), and only close by themselves if it gets far too open
//!   stone    grows back slowly in healed soil, toward the desktop's own
//!            contrast map seen through a slow drift
//! Below the wanted share of open space nothing heals and hollows slump open instead.
use crate::{terrain::*, util::*};

pub const LOW: f32 = 0.235;
pub const HIGH: f32 = 0.39;
const WIDE: f32 = 0.32;      // from here on big holes heal too
const PASS: f32 = 0.4;
const WEAR: u8 = 6;          // every eighth pass
const LAST: f32 = 0.06;      // the desktop: the crumbs of it that nobody needs to come for

pub struct Heal {
    next: usize, owed: f32, round: u32,
    slump: Vec<(f32, f32, f32, f32)>, slump_at: f64,
}
/// Something soil must not grow onto: x, y, radius in cells.
pub type Keep = (f32, f32, f32);

impl Heal {
    pub fn new() -> Self { Heal { next: 0, owed: 0.0, round: 0, slump: vec![], slump_at: 0.0 } }

    pub fn step(&mut self, t: &mut Terrain, noise: &Noise, rng: &mut Rng, now: f64, dt: f32, keep: &[Keep], folk: &[(f32, f32)], crumbs: &mut Vec<(f32, f32)>) {
        // how open it is, plain desktop and all, and how open the earth is
        let (open, dug) = (t.open(), t.dug());
        let last = t.bare() < LAST;
        // share of the world that is closing in, and how fast
        let press = clamp((dug - LOW) / (HIGH - LOW), 0.0, 1.0);
        self.owed += dt / PASS * t.dirty.len() as f32;
        while self.owed >= 1.0 {
            self.owed -= 1.0;
            self.pass(t, self.next, noise, rng, now, last, press, dug, keep);
            self.next += 1;
            if self.next == t.dirty.len() { self.next = 0; self.round = self.round.wrapping_add(1) }
        }
        // too closed: soft ground gives way beside a tunnel somebody is in, or was
        let enough = LOW + 0.055;
        if open < enough && now > self.slump_at && self.slump.len() < 24 {
            let lack = clamp((enough - open) / 0.09, 0.08, 1.0);
            self.slump_at = now + (3.6 / lack / (t.cells / 1.2e6) * rng.r(0.6, 1.4)) as f64;
            for k in 0..30 {
                let (x, y) = if folk.is_empty() || k > 20 { (rng.f() * t.w as f32 * CELL, rng.f() * t.h as f32 * CELL) }
                    else { let q = folk[rng.n(folk.len())]; let a = rng.f() * 6.283; let d = rng.r(45.0, 210.0); (q.0 + a.cos() * d, q.1 + a.sin() * d) };
                let r = rng.r(32.0, 80.0);
                if t.solid(x, y) && t.earth(x, y) >= 128 && t.stony(x, y) < 0.3 && !t.hard(x, y) && (!t.solid(x, y + r + 6.0) || !t.solid(x + r + 6.0, y) || !t.solid(x - r - 6.0, y)) { self.slump.push((x, y, r, 0.0)); break }
            }
        }
        let mut k = 0;
        while k < self.slump.len() {
            let s = &mut self.slump[k];
            s.3 += dt / 6.0;
            let (x, y, r, u) = *s;
            // a bite every tenth of a second or so is as smooth as every frame
            if (u * 50.0) as i32 != ((u - dt / 6.0) * 50.0) as i32 {
                let n = t.hollow(x, y, r, 1.0 - (1.0 - u.min(1.0)).powi(2), noise);
                for _ in 0..(n / 60).min(3) { crumbs.push((x + rng.r(-0.9, 0.9) * r, y - r * 0.4)) }
            }
            if u >= 1.0 { self.slump.swap_remove(k); } else { k += 1 }
        }
    }

    #[allow(clippy::too_many_arguments)]
    fn pass(&mut self, t: &mut Terrain, tile: usize, noise: &Noise, rng: &mut Rng, now: f64, last: bool, press: f32, open: f32, keep: &[Keep]) {
        let (w, h) = (t.w, t.h);
        let (x0, y0) = (tile % t.tw * TILE, tile / t.tw * TILE);
        let (x1, y1) = ((x0 + TILE).min(w), (y0 + TILE).min(h));
        let regrow = t.pend[tile] && (self.round as usize + tile) % 8 == 0;
        if !regrow && !t.woke[tile] && !t.marked[tile] && t.air[tile] == 0 && !(last && t.bare[tile] > 0) { return }
        t.woke[tile] = false;
        let mut hit = (usize::MAX, 0usize, usize::MAX, 0usize);   // what changed
        macro_rules! touch { ($x:expr, $y:expr) => { hit = (hit.0.min($x), hit.1.max($x), hit.2.min($y), hit.3.max($y)) } }
        let (mut air, mut pit, mut bare, mut left, mut pend) = (0u32, 0u32, 0u32, 0u32, false);
        let drift = ((now * 0.0006) % 32.0) as f32;
        // tunnel marks in the earth wear off in a couple of minutes, oldest first; on the desktop they stay
        let wear = t.marked[tile] && (self.round as usize + tile) % 8 == 3; let mut marked = false;
        let creep = (now * 0.012 % 32.0) as f32;
        let thin = t.air[tile] > 0 && (self.round as usize + tile) % 3 == 0;
        let rate = 255.0 * PASS * mix(1.2, 3.2, press);
        let old = mix(1.0, 0.7, press);
        for y in y0..y1 {
            for x in x0..x1 {
                let i = y * w + x; let p = i * 4;
                let r = t.px[p]; let f = t.flags[i];
                if f & BLOCK != 0 { continue }
                let g = t.px[p + 1];
                if g < 255 {
                    // still the desktop: only worms change it, until there is next to nothing left of it
                    bare += 1; marked |= t.px[p + 3] < 255;
                    if r >= 128 && f & SHAPE != 0 { left += 1 }
                    if !t.firm(i) { air += 1 }
                    let by = |x: usize, y: usize| t.px[(y * w + x) * 4 + 1] >= 200;
                    if last && (g > 0 || x > 0 && by(x - 1, y) || x + 1 < w && by(x + 1, y) || y > 0 && by(x, y - 1) || y + 1 < h && by(x, y + 1)) { t.px[p + 1] = g.saturating_add(30); touch!(x, y) }
                    continue
                }
                let m = t.px[p + 3]; if m < 255 { marked = true; if wear { t.px[p + 3] = m.saturating_add(WEAR); touch!(x, y) } }
                if r < 255 {
                    if r < 128 { air += 1; pit += 1 }
                    if thin && r > 24 && t.sliver(x, y) { t.px[p] = r.saturating_sub(110); touch!(x, y); continue }
                    if r < 128 && r > 0 && f & PEND != 0 && t.around(x, y) < 0.34 { t.px[p] = r.saturating_sub(60); touch!(x, y); continue }
                    let age = t.now.wrapping_sub(t.stamp[i]);
                    if age > 20_000 { t.stamp[i] = t.now.wrapping_sub(20_000) }
                    if open < 0.16 || age < 14 { continue }
                    let at = |xx: usize, yy: usize| t.px[(yy * w + xx) * 4] >= 160;
                    let l = x == 0 || at(x - 1, y); let rr = x + 1 == w || at(x + 1, y);
                    let u = y == 0 || at(x, y - 1); let d = y + 1 == h || at(x, y + 1);
                    if !(l || rr || u || d) { continue }
                    let (fx, fy) = (x as f32, y as f32);
                    // walls hold it up: narrow tunnels and pits close first, spikes never form
                    let s = t.around(x, y);
                    if s < 0.36 { continue }
                    // a tunnel: another wall straight across from this one, a worm's width or so away
                    let (ax, ay) = t.away(x, y);
                    let wide = 9.0 + 8.0 * noise.at(fx / 16.0, fy / 16.0);
                    let mut k = 3.0;
                    while k < wide { let (a, b) = ((fx + ax * k) as i32, (fy + ay * k) as i32); if a < 0 || b < 0 || a >= w as i32 || b >= h as i32 || t.px[(b as usize * w + a as usize) * 4] >= 160 { break } k += 1.0 }
                    let narrow = if k < wide { 1.0 } else { smooth(0.55, 0.75, s) };
                    if open < WIDE && narrow < 0.5 { continue }
                    let own = noise.at(fx / 40.0, fy / 40.0 + creep) * (1.0 - narrow);
                    if (age as f32) < (20.0 + 20.0 * own) * old { continue }
                    if noise.at(fx / 70.0 + creep, fy / 70.0 - creep * 0.6) > press * 1.05 + narrow { continue }
                    if keep.iter().any(|q| { let (a, b) = (fx - q.0, fy - q.1); a * a + b * b < q.2 * q.2 }) { continue }
                    let add = rate * rng.f() * smooth(0.34, 0.8, s) * 1.9 * (0.5 + noise.at(fx / 7.0, fy / 7.0)) * (1.0 + narrow * 0.6);
                    let v = (r as f32 + add).min(255.0) as u8;
                    if r < 128 { t.px[p + 2] = t.px[p + 2].min(30); if v >= 128 { t.healed += 1; t.px[p + 3] = 255 } }
                    t.px[p] = v; t.flags[i] |= PEND; pend = true; touch!(x, y);
                    // the ground beside it grows back along with it, so no seam shows
                    for yy in y.saturating_sub(4).max(y0)..(y + 5).min(y1) { for q in yy * w + x.saturating_sub(4).max(x0)..yy * w + (x + 5).min(x1) { let (a, b) = (q as i32 - (yy * w + x) as i32, yy as i32 - y as i32); if a * a + b * b < 18 && t.flags[q] & BLOCK == 0 { t.flags[q] |= PEND } } }
                    continue;
                }
                // thin blades and needles wear away
                if thin && (y > 0 && t.px[p - w * 4] < 128 || y + 1 < h && t.px[p + w * 4] < 128 || x > 0 && t.px[p - 4] < 128 || x + 1 < w && t.px[p + 4] < 128) && (t.around(x, y) < 0.33 || t.sliver(x, y)) {
                    t.px[p] = 90; t.stamp[i] = t.now; touch!(x, y); continue;
                }
                if f & PEND != 0 {
                    // loose heaps wear smooth
                    if x > 0 && y > 0 && x + 1 < w && y + 1 < h && [p - 4, p + 4, p - w * 4, p + w * 4].iter().any(|q| t.px[*q] < 128) && t.around(x, y) < 0.42 {
                        t.px[p] = 110; t.stamp[i] = t.now; touch!(x, y); continue;
                    }
                    pend = true;
                    if regrow {
                        let (fx, fy) = (x as f32, y as f32);
                        let sx = fx + (noise.at(fx / 90.0 + drift, fy / 90.0) - 0.5) * 56.0;
                        let sy = fy + (noise.at(fx / 90.0, fy / 90.0 - drift) - 0.5) * 40.0;
                        let q = sy.clamp(0.0, (h - 1) as f32) as usize * w + sx.clamp(0.0, (w - 1) as f32) as usize;
                        let want = clamp(t.stone[q] as f32 + (noise.at(fx / 26.0 - drift, fy / 17.0 + drift) - 0.5) * 150.0, 0.0, 255.0) as i32;
                        let b = t.px[p + 2] as i32;
                        let far = |dx: i32, dy: i32| t.px[((y as i32 + dy).clamp(0, h as i32 - 1) as usize * w + (x as i32 + dx).clamp(0, w as i32 - 1) as usize) * 4 + 2] as i32;
                        let want = (want * 8 + far(3, 0) + far(-3, 0) + far(0, 3) + far(0, -3)) / 12;
                        let v = b + (want - b).clamp(-8, 8);
                        t.px[p + 2] = v as u8; touch!(x, y);
                        if (v - want).abs() < 3 && rng.u() % 24 == 0 { t.flags[i] &= !PEND }
                    }
                }
            }
        }
        t.air[tile] = air; t.pit[tile] = pit; t.bare[tile] = bare; t.left[tile] = left; t.pend[tile] = pend; t.marked[tile] = marked;
        if hit.0 != usize::MAX { t.mark(hit.0, hit.2, hit.1 + 1, hit.3 + 1) }
    }
}

//! The slow start. When each part begins goes by the takeover's clock (seconds at
//! speed 4, below); how anything moves within it goes by real time.
//!   0-15    now and then a crumb drops off a contrasty edge
//!   15-45   one low bulge creeps along under an edge
//!   45-90   it breaks through: two eyes, gone again, then a small worm nibbling
//!   90-120  two to four of them along the undersides, a chunk comes loose, the
//!           first rope and one slow swing
//!   120+    worms go their own way, and the rest dig out one by one
use crate::{ai::Ai, util::*, worms::*, World};

#[derive(Default)]
pub struct Director {
    crumb_at: f64, path: Option<usize>, s: f32, dir: f32, bulge_t: f32,
    pub hole: Option<(f32, f32)>, pub eyes: f32,
    /// Real seconds since it broke through, and since the worm came out of there.
    pub open_t: f32, pub shut_t: f32,
    broke: bool, chunk: bool, roped: bool, next: f64, done: bool,
    pub used: Vec<usize>,
}
/// A worm being led along an edge.
#[derive(Clone, Copy, Default)]
pub struct Lead { path: usize, s: f32, dir: f32, rest: f32, bites: u32, tug: f32 }

impl World {
    /// A place on some edge, low and off to a side, away from what is already in use.
    fn pick_edge(&mut self, under: bool, least: f32, apart: bool) -> Option<(usize, f32)> {
        let mut best = (-1e9, None);
        if self.edges.is_empty() { return None }
        for _ in 0..240 {
            let k = self.rng.n(self.edges.len());
            let e = &self.edges[k];
            if e.under != under || e.len() < least { continue }
            let s = self.rng.r(0.15, 0.85) * e.len();
            let (x, y) = ((e.x0 as f32 + s) * CELL_PX, e.y(s) * CELL_PX);
            if self.terr.hard(x, y) || self.terr.hard(x, y + 14.0) || y > self.h - 24.0 || y < self.top + 20.0 { continue }
            let side = (x / self.w - 0.5).abs();
            let mut v = self.rng.r(0.0, 0.35) + smooth(0.35, 0.6, y / self.h) * 1.2 + smooth(0.1, 0.25, side) * 0.8;
            if self.terr.solid(x, y + 9.0) { v -= 0.7 } if self.terr.solid(x, y + 16.0) { v -= 0.3 }
            if apart { for w in &self.worms { if w.shown() && hyp(w.x - x, w.y - y) < 260.0 { v -= 2.0 } } }
            if v > best.0 { best = (v, Some((k, s))) }
        }
        best.1
    }
    fn on_edge(&self, k: usize, s: f32) -> (f32, f32) { let e = &self.edges[k]; let s = clamp(s, 0.0, e.len() - 1.0); ((e.x0 as f32 + s + 0.5) * CELL_PX, (e.y(s) + 1.0) * CELL_PX) }

    pub fn direct(&mut self, dt: f32) {
        let t = self.t_scene;
        self.bulges = [0.0; 16];
        if self.dir.done { return }
        // crumbs
        if t < 45.0 || (75.0..95.0).contains(&t) {
            if self.now > self.dir.crumb_at {
                let first = self.dir.crumb_at == 0.0;
                self.dir.crumb_at = self.now + self.rng.r(2.6, 4.6) as f64 * if t > 15.0 { 2.4 } else { 1.0 };
                if !first && !(self.dir.bulge_t > 0.0 && t > 40.0) { if let Some((k, s)) = self.pick_edge(true, 24.0, false) {
                    let (x, y) = self.on_edge(k, s);
                    let r = self.rng.r(1.7, 2.7); let tone = self.bit_tone(x, y - 4.0);
                    let v = self.rng.r(-7.0, 7.0); self.loose(x, y + 1.5, v, 0.0, r, tone);
                } }
            }
        }
        if (15.0..46.5).contains(&t) { self.bulge(t, dt) }
        if t >= 45.0 && !self.dir.broke { self.break_through() }
        if t >= 45.0 { self.peep(dt) }
        if (60.0..120.0).contains(&t) { self.crawlers(t, dt) }
        if t >= 120.0 {
            self.dir.eyes = 0.0; self.dir.hole = None;
            for w in self.worms.iter_mut() { if w.life == Life::Crawl { w.life = Life::Alive; w.stick = 0.0; w.ai = Ai::default() } }
            // the rest turn up one at a time
            if self.now > self.dir.next {
                self.dir.next = self.now + self.rng.r(4.0, 9.0) as f64;
                match (0..self.worms.len()).rev().find(|k| self.worms[*k].life == Life::Out) {
                    Some(k) => { let (x, y) = self.den(k); self.dig_out(k, x, y, 0.75) }
                    None => self.dir.done = t >= 170.0,
                }
            }
        }
        // small at first, grown by the time the earth has come in
        let full = mix(0.7, 1.0, smooth(100.0, 200.0, t));
        for k in 0..self.worms.len() { if !(k < 1 && self.players[k].joined) { self.worms[k].grown = self.worms[k].grown.max(full) } }
        if self.dir.done { for w in self.worms.iter_mut() { w.grown = 1.0 } self.edges = vec![] }
    }

    fn bulge(&mut self, t: f32, dt: f32) {
        if self.dir.path.is_none() {
            let Some((k, s)) = self.pick_edge(true, 60.0, false).or_else(|| self.pick_edge(true, 24.0, false)) else { return };
            self.dir.path = Some(k); self.dir.s = s; self.dir.dir = self.rng.sign();
        }
        let k = self.dir.path.unwrap(); let n = self.edges[k].len();
        self.dir.bulge_t += dt;
        // it creeps, stops, thinks, creeps on
        let go = smooth(-0.35, 0.25, (self.dir.bulge_t * 0.9).sin() + 0.4 * (self.dir.bulge_t * 0.37).sin());
        self.dir.s += self.dir.dir * go * 9.0 * dt;
        if self.dir.s < 7.0 { self.dir.dir = 1.0 } else if self.dir.s > n - 8.0 { self.dir.dir = -1.0 }
        let (x, y) = self.on_edge(k, self.dir.s);
        let up = smooth(15.0, 20.0, t) * smooth(46.5, 45.0, t);
        self.bulges[0] = x; self.bulges[1] = y - 3.0; self.bulges[2] = 22.0; self.bulges[3] = up * (1.4 + 0.5 * go);
    }
    fn break_through(&mut self) {
        self.dir.broke = true;
        let at = match self.dir.path { Some(k) => Some((k, self.dir.s)), None => self.pick_edge(true, 24.0, false) };
        let (x, y) = match at { Some((k, s)) => { self.dir.path = Some(k); self.dir.s = s; self.on_edge(k, s) } None => (self.w * 0.78, self.h - 8.0) };
        self.dir.hole = Some((x, y - 1.0));
        for _ in 0..5 { let v = self.rng.r(-26.0, 26.0); self.crumble(x, y - 2.0, v, -14.0, 0.4) }
        self.terr.dig(x, y - 1.0, 7.0, 255.0 * 2.0);
    }
    /// Eyes in the hole: out, about, gone; again and again, until the worm comes.
    fn peep(&mut self, dt: f32) {
        if self.dir.hole.is_none() { return }
        self.dir.open_t += dt;
        let out = (0..self.worms.len()).any(|k| self.worms[k].shown() && !(k < 1 && self.players[k].joined));
        if out || self.dir.shut_t > 0.0 {
            self.dir.shut_t += dt;
            self.dir.eyes = (self.dir.eyes - dt * 5.5).max(0.0);
            if self.dir.shut_t > 2.5 { self.dir.eyes = 0.0; self.dir.hole = None }
            return
        }
        let u = self.dir.open_t % 24.0;
        let on = |a: f32, b: f32| smooth(a, a + 0.5, u) * smooth(b, b - 0.18, u);
        self.dir.eyes = on(1.5, 5.5).max(on(8.0, 13.5)).max(on(15.0, 16.6));
    }

    fn crawlers(&mut self, t: f32, dt: f32) {
        let want = if t < 61.5 { 0 } else if t < 91.0 { 1 } else if t < 98.0 { 2 } else if t < 106.0 { 3 } else { 4 }.min(self.worms.len());
        let n = self.worms.len();
        let here = (0..n).filter(|k| self.worms[*k].shown() && !(*k < 1 && self.players[*k].joined)).count();
        if here < want && self.now > self.dir.next {
            self.dir.next = self.now + 2.5;
            let at = if here == 0 { self.dir.path.map(|k| (k, self.dir.s)) } else { self.pick_edge(true, 40.0, true) };
            let slot = (0..n).rev().find(|k| self.worms[*k].life == Life::Out);
            if let (Some((k, s)), Some(i)) = (at, slot) {
                let (x, y) = self.on_edge(k, s);
                self.dig_out(i, x, y + 4.0, 0.7);
                let d = self.rng.sign();
                let w = &mut self.worms[i]; w.life = Life::Crawl; w.stick = 1.0; w.face = d; w.body = [(x, y - 1.0); NODES];
                self.leads[i] = Lead { path: k, s, dir: d, rest: 0.6, bites: 0, tug: 0.0 };
            } else if at.is_none() && slot.is_some() && here == 0 {
                // nothing on screen to hold on to: along the bottom then
                let i = slot.unwrap(); let (x, y) = self.dir.hole.unwrap_or((self.w * 0.78, self.h - 9.0));
                self.dig_out(i, x, y, 0.7);
            }
        }
        for i in 0..n { if self.worms[i].life == Life::Crawl { self.crawl(i, t, dt) } }
    }
    fn crawl(&mut self, i: usize, t: f32, dt: f32) {
        let mut l = self.leads[i];
        let len = self.edges[l.path].len();
        l.rest -= dt;
        let r = self.worms[i].r();
        let mut speed = 0.0;
        if l.tug > 0.0 {
            // worrying at something: back and forth, then it gives
            l.tug -= dt;
            let (x, y) = self.on_edge(l.path, l.s);
            speed = (l.tug * 11.0).sin() * 26.0;
            if l.tug <= 0.0 {
                let tone = self.bit_tone(x + l.dir * 5.0, y - 4.0);
                self.terr.dig(x + l.dir * 6.0, y - 3.0, 8.0, 510.0);
                self.loose(x + l.dir * 6.0, y + 2.0, l.dir * 6.0, 0.0, 5.5, tone);
                for _ in 0..4 { let v = self.rng.r(-30.0, 30.0); self.crumble(x + l.dir * 6.0, y, v, 0.0, 0.3) }
                l.rest = 1.2;
            }
        } else if l.rest > 0.0 {
            // nibbling where it stands
            if self.rng.f() < dt * 2.6 && l.bites > 0 {
                l.bites -= 1;
                let (x, y) = self.on_edge(l.path, l.s + l.dir * 2.0);
                let up = self.rng.r(0.0, 4.0); let q = self.rng.r(3.0, 4.6);
                self.worms[i].biting = 1.0;
                self.crumble(x, y, 0.0, 0.0, 0.0);
                self.terr.dig(x, y - up, q, 400.0);
            }
        } else {
            speed = 19.0;
            if self.rng.f() < dt * 0.55 { l.rest = self.rng.r(1.0, 3.2); l.bites = 2 + self.rng.n(4) as u32; if self.rng.f() < 0.25 { l.dir = -l.dir } }
            if t > 96.0 && !self.dir.chunk { self.dir.chunk = true; l.tug = 1.5 }
        }
        l.s += l.dir * speed * dt / CELL_PX;
        if l.s < 4.0 { l.dir = 1.0; l.s = 4.0 } else if l.s > len - 5.0 { l.dir = -1.0; l.s = len - 5.0 }
        let (x, y) = self.on_edge(l.path, l.s);
        // clinging: tight under the edge, into whatever it has eaten out
        let mut gy = y + r - 1.0;
        for _ in 0..4 { if !self.terr.solid(x, gy - r - 1.0) && gy > y + r - 7.0 { gy -= 1.5 } }
        let w = &mut self.worms[i];
        let k = (dt * 9.0).min(1.0);
        let (ox, oy) = (w.x, w.y);
        w.x = mix(w.x, x, k); w.y = mix(w.y, gy, k);
        w.vx = (w.x - ox) / dt.max(0.001); w.vy = (w.y - oy) / dt.max(0.001);
        w.size = (w.size + dt * 0.9).min(1.0); w.biting = (w.biting - dt * 4.0).max(0.0); w.face = l.dir;
        self.leads[i] = l;
        // the first rope: hook on a little way along, let go, and hang there swinging
        if t > 107.0 && !self.dir.roped && l.tug <= 0.0 && self.dir.chunk {
            let tries = [(l.dir, 95.0), (-l.dir, 95.0), (l.dir, 60.0), (-l.dir, 60.0)];
            for (d, far) in tries {
                let ax = x + d * far;
                if ax < 30.0 || ax > self.w - 30.0 { continue }
                if let Some(q) = self.terr.ray(ax, y + 14.0, 0.0, -1.0, 60.0) {
                    if q < 4.0 { continue }
                    self.dir.roped = true;
                    let w = &mut self.worms[i];
                    w.life = Life::Alive; w.stick = 0.0; w.vx = 0.0; w.vy = 0.0; w.ai = Ai::hang(d);
                    let to = (ax - w.x, y + 12.0 - q - w.y);
                    w.rope.throw(w.x, w.y, to, 0.0, 0.0);
                    self.ropes += 1;
                    break;
                }
            }
        }
    }
}
const CELL_PX: f32 = crate::terrain::CELL;

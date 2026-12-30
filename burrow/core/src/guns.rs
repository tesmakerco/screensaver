//! The guns, and what leaves them: three that nobody can mix up.
//! Numbers are an earlier worms game's (a separate one,
//! src/sim.rs and src/room.rs), turned from its pixels and ticks into px and seconds:
//! a worm here is K times as big, so everything it does is K times as far.
use crate::{bits::FIRE, util::*, worms::Worm, World};

pub const K: f32 = 1.7;              // px here for one of the earlier game's
pub const TICK: f32 = 45.0;          // its ticks a second
pub const V: f32 = K * TICK;         // its speeds
pub const A: f32 = K * TICK * TICK;  // its accelerations

/// What a worm can have in hand.
#[derive(Clone, Copy, PartialEq, Eq, Default, Debug)]
pub enum Gun { Chain, #[default] M79, Dirt }
pub const GUNS: usize = 3;
pub const ALL: [Gun; GUNS] = [Gun::Chain, Gun::M79, Gun::Dirt];
pub const MAG: [u16; GUNS] = [40, 1, 8];
const COOL: [f32; GUNS] = [5.0, 20.0, 16.0];
const RELOAD: [f32; GUNS] = [120.0, 90.0, 110.0];
const KICK: [f32; GUNS] = [0.05, 0.9, 0.2];
/// Speed and fall of what comes out.
const FLIGHT: [(f32, f32); GUNS] = [(8.0, 0.005), (7.0, 0.075), (5.6, 0.06)];
pub fn speed(g: Gun) -> f32 { FLIGHT[g as usize].0 * V }
pub fn fall(g: Gun) -> f32 { FLIGHT[g as usize].1 * A }
pub fn reload_time(g: Gun) -> f32 { RELOAD[g as usize] / TICK }

pub const BLAST: f32 = 35.0 * K;
pub const CLOD: f32 = 14.0 * K;
const MAX_SHOTS: usize = 260;

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Shell { Bullet, Round, Clod }
pub struct Shot { pub k: Shell, pub hue: u8, pub tone: [f32; 3], pub x: f32, pub y: f32, pub vx: f32, pub vy: f32, pub left: f32, pub r: f32, pub by: usize, pub age: f32, pub past: [(f32, f32); 7] }

impl Worm {
    /// Loaded, and done with the last shot.
    pub fn ready(&self, g: Gun) -> bool { let i = g as usize; self.reload <= 0.0 && self.load[i] <= 0.0 && self.ammo[i] > 0 && self.size > 0.9 }
    pub fn tick_guns(&mut self, h: f32) {
        self.reload -= h;
        for i in 0..GUNS { if self.load[i] > 0.0 { self.load[i] -= h; if self.load[i] <= 0.0 { self.ammo[i] = MAG[i] } } }
    }
    pub fn refill(&mut self, g: Gun) { let i = g as usize; if self.load[i] <= 0.0 && self.ammo[i] < MAG[i] { self.load[i] = reload_time(g) } }
}

impl World {
    pub fn launch(&mut self, i: usize, w: &mut Worm) {
        let g = w.gun; let q = g as usize;
        if self.shots.len() > MAX_SHOTS - 10 { return }
        let (dx, dy) = w.aim;
        w.ammo[q] = w.ammo[q].saturating_sub(1); w.reload = COOL[q] / TICK;
        if w.ammo[q] == 0 { w.load[q] = reload_time(g) }
        if w.player { w.spare = 0.0 }   // whoever shoots can be shot
        // the muzzle, but never on the far side of a wall
        let (mut x, mut y) = (w.x, w.y);
        for _ in 0..7 { let (a, b) = (x + dx * K, y + dy * K); if self.terr.solid(a, b) { break } x = a; y = b }
        let (k, spread, life) = match g { Gun::Chain => (Shell::Bullet, 0.045, 110.0), Gun::M79 => (Shell::Round, 0.0, 500.0), Gun::Dirt => (Shell::Clod, 0.02, 400.0) };
        let tone = self.pixel(&self.fog, x, y);
        // the computer's lumps are bigger: they have a world to keep up
        let r = match k { Shell::Round => if self.thrown == 0 { 24.0 } else { BLAST }, Shell::Clod => if w.player { CLOD } else { self.rng.r(CLOD, CLOD * 1.7) * if self.shot.is_empty() { 1.0 } else { mix(0.6, 1.3, self.eager()) } }, _ => 0.0 };
        if k == Shell::Clod { self.clods += 1 } else { self.thrown += 1 }
        let give = if k == Shell::Bullet { 0.0 } else { 0.4 };
        // every round has a colour of its own
        let hue = if k == Shell::Round { self.rng.n(FIRE.len()) as u8 } else { 0 };
        let e = self.rng.r(-spread, spread); let s = speed(g);
        let (a, b) = (dx * e.cos() - dy * e.sin(), dx * e.sin() + dy * e.cos());
        self.shots.push(Shot { k, hue, tone, x, y, vx: a * s + w.vx * give, vy: b * s + w.vy * give, left: life / TICK, r, by: i, age: 0.0, past: [(x, y); 7] });
        w.vx -= dx * KICK[q] * V; w.vy -= dy * KICK[q] * V;
        match g {
            Gun::Chain | Gun::M79 => self.muzzle(x, y, dx, dy, if g == Gun::Chain { 27.0 } else { 46.0 } * K * 0.6),
            Gun::Dirt => for _ in 0..2 { let q = self.rng.r(1.2, 2.0); let (a, b) = (self.rng.r(-20.0, 20.0), self.rng.r(-30.0, 0.0)); self.loose(x, y, dx * 60.0 + a, dy * 60.0 + b, q, tone) },
        }
    }

    pub fn move_shots(&mut self, h: f32) {
        let mut k = 0;
        while k < self.shots.len() {
            let mut g = self.shots.swap_remove(k);
            if self.fly(&mut g, h) && g.x.is_finite() && g.y.is_finite() {
                self.shots.push(g);
                let last = self.shots.len() - 1; self.shots.swap(k, last);
                k += 1;
            }
        }
    }
    /// False when it is spent.
    fn fly(&mut self, g: &mut Shot, h: f32) -> bool {
        g.age += h; g.left -= h;
        g.vy += h * A * match g.k { Shell::Bullet => 0.005, Shell::Round => 0.075, Shell::Clod => 0.06 };
        if g.left <= 0.0 { if g.k == Shell::Round { self.blast(g.x, g.y, g.r, g.by, g.hue) } return false }
        let n = (hyp(g.vx, g.vy) * h / 3.0).ceil().max(1.0);
        let (slim, wait) = match g.k { Shell::Bullet => (3.0, 1e9), Shell::Round => (4.5, 0.4), Shell::Clod => (4.5, 0.33) };
        for _ in 0..n as i32 {
            let (ox, oy) = (g.x, g.y);
            g.x += g.vx * h / n; g.y += g.vy * h / n;
            let hit = self.worms.iter().enumerate().position(|(j, w)| w.alive() && w.size > 0.8 && (j != g.by || g.age > wait) && hyp(w.x - g.x, w.y - g.y) < w.r() + slim);
            if let Some(j) = hit {
                let (px, py) = (g.vx, g.vy);
                match g.k {
                    Shell::Bullet => self.hurt(j, 8.0, px * 0.045, py * 0.045, g.by),
                    Shell::Clod => { self.hurt(j, 4.0, px * 0.3, py * 0.3 - 0.5 * V, g.by); g.x = ox; g.y = oy; self.splat(g) }
                    Shell::Round => { g.x = ox; g.y = oy; self.blast(ox, oy, g.r, g.by, g.hue) }
                }
                return false;
            }
            // over the top of the screen it comes down again
            let out = g.y <= 0.0 && !(0.0..self.w).contains(&g.x);
            if !out && !(g.y > 0.0 && self.terr.solid(g.x, g.y)) { continue }
            match g.k {
                Shell::Bullet => {
                    if !out { let salt = g.age * 91.0; self.terr.crater(g.x, g.y, 3.0 * K, &self.noise, salt); let (x, y) = (g.x, g.y); self.chip(x, y, ox, oy) }
                    return false;
                }
                Shell::Round => { g.x = ox; g.y = oy; self.blast(ox, oy, g.r, g.by, g.hue); return false }
                Shell::Clod => { g.x = ox; g.y = oy; self.splat(g); return false }
            }
        }
        true
    }
    /// A clod landing: a lump of earth, but never right on top of a worm.
    fn splat(&mut self, g: &Shot) {
        let keep: Vec<(f32, f32, f32)> = self.worms.iter().filter(|w| w.shown()).map(|w| (w.x, w.y, w.r() + 4.0)).collect();
        let salt = self.rng.f() * 50.0;
        // it sits on what it hit, sunk in a little
        let (dx, dy) = unit(g.vx, g.vy);
        let n = self.terr.lump(g.x - dx * g.r * 0.35, g.y - dy * g.r * 0.35, g.r, &self.noise, salt, &keep);
        self.piled += n as u64;
        for _ in 0..5 { let (a, b) = (self.rng.r(-90.0, 90.0), self.rng.r(-130.0, -20.0)); let q = self.rng.r(1.4, 3.0); self.loose(g.x - dx * g.r, g.y - dy * g.r, a, b, q, g.tone) }
        for _ in 0..3 { let (a, b) = (self.rng.r(-26.0, 26.0), self.rng.r(-20.0, 4.0)); self.dust(g.x, g.y, a, b, g.r * 0.4, 0.8, 0.25, g.tone) }
    }
    /// `r` is how far it hurts; the hole is a bit smaller. `hue` picks the colours (bits.rs).
    pub fn blast(&mut self, x: f32, y: f32, r: f32, by: usize, hue: u8) {
        self.blasts += 1; let damage = 80.0 * r / BLAST;
        let hole = r * 0.8;
        let tones: Vec<(f32, f32, [f32; 3])> = (0..14).map(|_| { let a = self.rng.f() * 6.283; let d = hole * self.rng.f().sqrt(); let (px, py) = (x + a.cos() * d, y + a.sin() * d); (px, py, self.bit_tone(px, py)) }).collect();
        let salt = self.rng.f() * 50.0;
        let n = self.terr.crater(x, y, hole, &self.noise, salt);
        for k in 0..(n as f32 / 20.0).min(34.0) as usize {
            let (px, py, tone) = tones[k % tones.len()];
            let (dx, dy) = unit(px - x, py - y - 8.0); let v = self.rng.r(60.0, 300.0);
            let q = self.rng.r(1.5, 3.4);
            self.loose(px, py, dx * v, dy * v - 60.0, q, tone);
        }
        self.fireball(x, y, r, hue);
        for i in 0..self.worms.len() {
            let w = &self.worms[i];
            if !w.alive() { continue }
            let (dx, dy) = (w.x - x, w.y - y); let d = hyp(dx, dy); let far = r + 7.0 * K;
            if d > far { continue }
            let q = (1.0 - d / far).powf(0.7); let l = d.max(1.0);
            // its own moves a worm more than it hurts
            let own = if i == by { 0.45 } else { 1.0 };
            let push = q * r / K * 0.13 * V;
            self.hurt(i, damage * q * own, dx / l * push, (dy / l - 0.4) * push, by);
        }
    }
    /// The way to throw something so it lands on a spot; None when out of reach.
    pub fn lob(&self, x: f32, y: f32, tx: f32, ty: f32, high: bool, g: Gun) -> Option<(f32, f32)> {
        let (dx, dy) = (tx - x, y - ty); let (v2, g) = (speed(g).powi(2), fall(g));
        if dx.abs() < 12.0 { return Some((0.02, if dy > 0.0 { -1.0 } else { 1.0 })) }
        let q = v2 * v2 - g * (g * dx * dx + 2.0 * dy * v2);
        if q < 0.0 { return None }
        let a = ((v2 + if high { q.sqrt() } else { -q.sqrt() }) / (g * dx.abs())).atan();
        Some((a.cos() * dx.signum(), -a.sin()))
    }
}

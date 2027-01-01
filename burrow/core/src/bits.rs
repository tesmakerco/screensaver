//! Everything loose: crumbs that fall and pile up, soft dust, bits resting on the
//! untouched desktop, fire and sparks, and what is left of a worm. The colours of
//! blasts and of blood are the ones the earlier game has.
use crate::{guns::K, util::*, World};

const MAX_BITS: usize = 900;
type Tone = [f32; 3];

#[derive(Clone, Copy, PartialEq)]
pub enum Kind { Crumb, Dust, Rest, Fire, Spark, Glow, Ring, Meat, Eye, Drop, Stain }
/// `hue` is the row of FIRE for what burns, a shape number for meat, and an eye's own
/// character. An eye has no use for a tone: there it is where it looks and how open it
/// is, and `a` is how startled it is.
#[derive(Clone, Copy)]
pub struct Bit { pub kind: Kind, pub hue: u8, pub x: f32, pub y: f32, pub vx: f32, pub vy: f32, pub r: f32, pub age: f32, pub life: f32, pub tone: Tone, pub turn: f32, pub a: f32 }

/// From white-hot to nearly out: one of these for each round of the M79, by chance.
pub const FIRE: [[Tone; 4]; 6] = [
    [[255.0, 243.0, 196.0], [255.0, 200.0, 61.0], [255.0, 122.0, 42.0], [255.0, 61.0, 110.0]],
    [[250.0, 242.0, 255.0], [181.0, 107.0, 255.0], [150.0, 72.0, 236.0], [96.0, 44.0, 170.0]],
    [[240.0, 252.0, 255.0], [63.0, 216.0, 255.0], [36.0, 160.0, 236.0], [30.0, 90.0, 170.0]],
    [[248.0, 255.0, 238.0], [157.0, 255.0, 90.0], [96.0, 214.0, 60.0], [44.0, 130.0, 50.0]],
    [[255.0, 242.0, 250.0], [255.0, 90.0, 200.0], [236.0, 50.0, 150.0], [150.0, 34.0, 110.0]],
    [[255.0, 248.0, 226.0], [255.0, 200.0, 61.0], [255.0, 150.0, 40.0], [190.0, 84.0, 30.0]],
];
/// Fire here is an old print of the earlier game's: the same colours, faded, so that they sit in the ground's.
fn mute(c: Tone) -> Tone { let l = 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]; [0, 1, 2].map(|j| mix(l, c[j], 0.44) * 0.84) }
pub fn fire(hue: u8, u: f32) -> Tone {
    let f = &FIRE[(hue as usize).min(FIRE.len() - 1)]; let u = clamp(u, 0.0, 0.999) * 3.0; let k = u as usize; let t = u - k as f32;
    mute([mix(f[k][0], f[k + 1][0], t), mix(f[k][1], f[k + 1][1], t), mix(f[k][2], f[k + 1][2], t)])
}
const MEAT: [Tone; 3] = [[74.0, 6.0, 11.0], [110.0, 10.0, 18.0], [143.0, 16.0, 25.0]];
const STAIN: Tone = [90.0, 8.0, 16.0];

impl World {
    /// How bright and bloody it gets. While nobody plays, the desktop is taken over
    /// quietly: full colour only once most of it is earth.
    pub fn lively(&self) -> f32 { if self.joined { 1.0 } else { smooth(0.70, 0.30, self.terr.bare()) } }
    #[allow(clippy::too_many_arguments)]
    fn fx(&mut self, kind: Kind, hue: u8, x: f32, y: f32, vx: f32, vy: f32, r: f32, life: f32, a: f32, tone: Tone) {
        if !self.room() { return }
        let turn = self.rng.f() * 6.283;
        self.bits.push(Bit { kind, hue, x, y, vx, vy, r, age: 0.0, life, tone, turn, a });
    }
    pub fn muzzle(&mut self, x: f32, y: f32, dx: f32, dy: f32, r: f32) {
        let l = self.lively();
        self.fx(Kind::Glow, 6, x, y, 0.0, 0.0, r, 0.09, 0.4 * l, mute([255.0, 214.0, 130.0]));
        self.fx(Kind::Fire, 6, x + dx * 3.0, y + dy * 3.0, dx * 40.0, dy * 40.0, r * 0.13, 0.09, 0.9 * l, [0.0; 3]);
        self.bit(Kind::Dust, x + dx * 5.0, y + dy * 5.0, dx * 26.0, dy * 26.0 - 6.0, 2.4, 0.5, 0.22);
    }
    /// A bullet in the wall.
    pub fn chip(&mut self, x: f32, y: f32, ox: f32, oy: f32) {
        let tone = self.bit_tone(x, y); let (a, b) = (self.rng.r(-50.0, 50.0), self.rng.r(-80.0, -10.0));
        self.loose(ox, oy, a, b, 1.6, tone);
        let l = self.lively(); let (a, b) = (self.rng.r(-60.0, 60.0), self.rng.r(-76.0, 0.0));
        self.fx(Kind::Spark, 6, ox, oy, a, b, 0.8, 0.2, l, [0.0; 3]);
    }
    /// Light, flames, sparks, a ring, then smoke in the ground's own dark colour.
    pub fn fireball(&mut self, x: f32, y: f32, r: f32, hue: u8) {
        let l = self.lively(); let f = FIRE[(hue as usize).min(FIRE.len() - 1)].map(mute);
        if l > 0.02 {
            self.fx(Kind::Glow, hue, x, y, 0.0, 0.0, r * 3.4, 0.58, 0.20 * l, f[2]);
            self.fx(Kind::Glow, hue, x, y, 0.0, 0.0, r * 1.9, 0.27, 0.30 * l, f[1]);
            self.fx(Kind::Glow, hue, x, y, 0.0, 0.0, r * 1.2, 0.12, 0.45 * l, f[0]);
            self.fx(Kind::Ring, hue, x, y, 0.0, 0.0, r, 0.44, 0.55 * l, f[1]);
            for _ in 0..(8.0 + r * 0.3 * l) as usize {
                let a = self.rng.f() * 6.283; let v = self.rng.f() * r * 3.6; let q = r * self.rng.r(0.16, 0.42); let life = self.rng.r(0.26, 0.8);
                self.fx(Kind::Fire, hue, x + a.cos() * r * 0.12, y + a.sin() * r * 0.12, a.cos() * v, a.sin() * v - 14.0, q, life, 0.95 * l, [0.0; 3]);
            }
            for _ in 0..(r * 0.42 * l) as usize {
                let a = self.rng.f() * 6.283; let v = self.rng.r(2.0, r / K / 5.0) * 76.0; let life = self.rng.r(0.7, 1.9);
                self.fx(Kind::Spark, hue, x, y, a.cos() * v, a.sin() * v - 60.0, 0.9, life, l, [0.0; 3]);
            }
        }
        let g = self.ground(x, y); let smoke = [g[0] * 0.4, g[1] * 0.4, g[2] * 0.42];
        for _ in 0..9 { let a = self.rng.f() * 6.283; let v = self.rng.r(8.0, 60.0); let q = r * self.rng.r(0.2, 0.42); let life = self.rng.r(1.0, 2.6); self.dust(x + a.cos() * r * 0.35, y + a.sin() * r * 0.35, a.cos() * v, a.sin() * v - 16.0, q, life, 0.42, smoke) }
    }
    /// A red kept close to the ground at (x, y), so that blood is only noticed on a second
    /// look: as dark as the ground's own shade, and nearer to it while nobody plays.
    fn red(&self, x: f32, y: f32, c: Tone, dark: f32) -> Tone {
        let g = self.ground(x, y); let k = if self.steered(0) || self.tune.gore > 1.5 { 0.62 } else { 0.35 };
        let l = (0.3 * g[0] + 0.59 * g[1] + 0.11 * g[2]) * dark; let m = (0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]).max(1.0);
        let mut t = [0.0; 3]; for j in 0..3 { t[j] = mix(g[j] * dark, (c[j] * l / m).min(c[j] * 1.1), k) } t
    }
    /// A hit that does not kill: a few drops.
    pub fn bleed(&mut self, x: f32, y: f32, kx: f32, ky: f32, by: f32) {
        for _ in 0..((2.0 + by / 4.0).min(12.0) * self.lively() * self.tune.gore) as usize { self.drip(x, y, 1.5, kx * 0.4, ky * 0.4) }
    }
    fn drip(&mut self, x: f32, y: f32, most: f32, vx: f32, vy: f32) {
        let a = self.rng.f() * 6.283; let v = self.rng.r(0.2, most) * 76.0; let r = self.rng.r(0.8, 1.9); let life = self.rng.r(1.2, 3.0);
        let q = self.rng.n(2); let tone = self.red(x, y, MEAT[1 + q], 0.62);
        self.fx(Kind::Drop, 0, x, y, a.cos() * v + vx, a.sin() * v - 38.0 + vy, r, life, 1.0, tone);
    }
    /// A worm blown to pieces, thrown the way it was going.
    pub fn burst(&mut self, x: f32, y: f32, vx: f32, vy: f32, head: f32, tone: Tone) {
        let l = self.lively(); let s = clamp(260.0 / hyp(vx, vy).max(1.0), 0.0, 1.0) * 0.55; let (vx, vy) = (vx * s, vy * s);
        let gore = self.tune.gore;
        for k in 0..((14 + self.rng.n(5)) as f32 * l * gore).round() as usize {
            let a = self.rng.f() * 6.283; let v = self.rng.r(40.0, 210.0); let r = head * mix(0.33, 0.8, self.rng.f().powf(1.4));
            let t = self.red(x, y, MEAT[k % 3], [0.45, 0.58, 0.72][k % 3]); let life = self.rng.r(6.0, 8.0);
            self.fx(Kind::Meat, k as u8, x + a.cos() * 4.0, y + a.sin() * 4.0, a.cos() * v + vx, a.sin() * v - 90.0 + vy, r, life, 1.0, t);
        }
        for _ in 0..if l > 0.5 && self.tune.eyes { 2 } else { 0 } { let (a, b) = (self.rng.r(-120.0, 120.0), self.rng.r(-210.0, -80.0)); let (n, life) = (self.rng.n(200) as u8, self.rng.r(26.0, 48.0)); self.fx(Kind::Eye, n, x, y - 3.0, a + vx, b + vy, head * 0.45, life, 0.0, [0.0, 0.0, 1.0]) }
        // a dozen at most: the oldest nod off
        let eyes: Vec<usize> = (0..self.bits.len()).filter(|k| self.bits[*k].kind == Kind::Eye).collect();
        if eyes.len() > 12 { let mut by = eyes.clone(); by.sort_by(|a, b| self.bits[*b].age.total_cmp(&self.bits[*a].age)); for k in &by[..eyes.len() - 12] { let b = &mut self.bits[*k]; b.age = b.age.max(b.life - 4.0) } }
        for _ in 0..(26.0 * l * gore) as usize { self.drip(x, y, 3.0, vx, vy) }
        // and a little of its own skin; only that while the desktop is still there
        for _ in 0..mix(22.0, 6.0, l * gore.min(1.0)) as usize { let a = self.rng.f() * 6.283; let v = self.rng.r(30.0, 170.0); let q = self.rng.r(1.4, 2.6); self.loose(x, y, a.cos() * v + vx, a.sin() * v - 70.0 + vy, q, tone) }
        let haze = self.red(x, y, MEAT[1], 0.7);
        if gore > 0.0 { for _ in 0..4 { let (a, b) = (self.rng.r(-26.0, 26.0), self.rng.r(-34.0, 8.0)); let q = self.rng.r(6.0, 11.0); self.dust(x, y, a, b, q, 0.7, 0.25 * l, haze) } }
    }

    fn room(&mut self) -> bool {
        if self.bits.len() < MAX_BITS { return true }
        if let Some(k) = self.bits.iter().position(|b| matches!(b.kind, Kind::Dust | Kind::Stain | Kind::Spark)) { self.bits.swap_remove(k); return true }
        false
    }
    pub fn dust(&mut self, x: f32, y: f32, vx: f32, vy: f32, r: f32, life: f32, a: f32, tone: [f32; 3]) {
        if !self.room() { return }
        self.bits.push(Bit { kind: Kind::Dust, hue: 0, x, y, vx, vy, r, age: 0.0, life, tone, turn: 0.0, a });
    }
    fn bit(&mut self, kind: Kind, x: f32, y: f32, vx: f32, vy: f32, r: f32, life: f32, a: f32) {
        let tone = self.ground(x, y);
        if self.room() { self.bits.push(Bit { kind, hue: 0, x, y, vx, vy, r, age: 0.0, life, tone, turn: 0.0, a }) }
    }
    pub fn puff(&mut self, x: f32, y: f32, r: f32, a: f32) { for _ in 0..3 { let (p, q) = (self.rng.r(-16.0, 16.0), self.rng.r(-20.0, 4.0)); self.bit(Kind::Dust, x, y, p, q, r, 0.9, a) } }
    /// A falling crumb of a given colour.
    pub fn loose(&mut self, x: f32, y: f32, vx: f32, vy: f32, r: f32, tone: [f32; 3]) {
        if !self.room() { return }
        let turn = self.rng.f() * 6.283;
        self.bits.push(Bit { kind: Kind::Crumb, hue: 0, x, y, vx, vy, r, age: 0.0, life: 9.0, tone, turn, a: 1.0 });
    }
    /// A crumb of whatever is at that spot.
    pub fn crumble(&mut self, x: f32, y: f32, vx: f32, vy: f32, size: f32) {
        let tone = self.bit_tone(x, y); let r = self.rng.r(1.7, 3.6) * mix(0.6, 1.0, size);
        let vx = vx + self.rng.r(-14.0, 14.0);
        self.loose(x, y, vx, vy, r, tone);
    }
    /// An eye left behind carries on: it stares after whoever goes by, looks for its
    /// other half and hops over to it, winks, jumps when trodden near, and nods off.
    fn gaze(&mut self, b: &mut Bit, k: usize, rests: bool, dt: f32) {
        let (n, t) = (b.hue as f32, b.age);
        let near = |all: &mut dyn Iterator<Item = (f32, f32)>| all.map(|q| (q.0 - b.x, q.1 - b.y)).min_by(|p, q| hyp(p.0, p.1).total_cmp(&hyp(q.0, q.1)));
        let worm = near(&mut self.worms.iter().filter(|w| w.shown()).map(|w| (w.x, w.y)));
        let twin = near(&mut self.bits.iter().enumerate().filter(|(j, o)| *j != k && o.kind == Kind::Eye).map(|(_, o)| (o.x, o.y)));
        // what it looks at: a worm close by, now and then its twin, else here and there
        let mood = ((t * 0.23 + n * 0.37).fract() * 4.0) as i32;
        let idle = ((t * 0.7 + n).sin() * 1.3, (t * 0.43 + n * 2.0).sin() * 0.6 - 0.15);
        let to = match (worm, twin) {
            (Some(w), _) if hyp(w.0, w.1) < 170.0 && mood != 3 => unit(w.0, w.1),
            (_, Some(q)) if hyp(q.0, q.1) < 150.0 && mood < 2 => unit(q.0, q.1),
            _ => idle };
        let s = (dt * 9.0).min(1.0); b.tone[0] = mix(b.tone[0], to.0, s); b.tone[1] = mix(b.tone[1], to.1, s);
        b.a = (b.a - dt * 0.8).max(0.0);
        // blinks, never in step with the other one; sometimes twice, sometimes half asleep
        let beat = (t / (2.3 + (n * 0.61).fract() * 2.2) + n * 0.17).fract() * 3.0;
        let shut = (0.0..0.09).contains(&beat) || n as i32 % 3 == 0 && (0.16..0.24).contains(&beat);
        let tired = smooth(b.life - 7.0, b.life - 1.2, t);
        let want = if shut && b.a < 0.5 { 0.08 } else { (if mood == 2 && n as i32 % 2 == 0 { 0.55 } else { 1.0 }) + 0.25 * b.a - 1.0 * tired + 0.12 * tired * (t * 2.1).sin() };
        b.tone[2] = mix(b.tone[2], want.max(0.08), (dt * 24.0).min(1.0));
        if !rests || b.vy != 0.0 || tired > 0.3 { return }
        if let Some(w) = worm { if hyp(w.0, w.1) < 30.0 && b.a < 0.2 { b.a = 1.0; b.vy = -self.rng.r(120.0, 175.0); b.vx = -w.0.signum() * self.rng.r(30.0, 80.0); return } }
        if let Some(q) = twin { let d = hyp(q.0, q.1); if d > b.r * 2.6 && d < 150.0 && self.rng.f() < dt * 0.5 { b.vy = -self.rng.r(60.0, 105.0); b.vx = q.0.signum() * q.0.abs().min(self.rng.r(22.0, 46.0)) } }
    }
    pub fn move_bits(&mut self, dt: f32) {
        let mut k = 0; let (mut rests, mut stains) = (0, 0);
        while k < self.bits.len() {
            let mut b = self.bits[k];
            b.age += dt;
            match b.kind {
                Kind::Dust => { b.x += b.vx * dt; b.y += b.vy * dt; let s = 1.0 - (dt * 2.2).min(1.0); b.vx *= s; b.vy = b.vy * s + 5.0 * dt; b.r += dt * 5.0 }
                Kind::Glow | Kind::Ring => {}
                Kind::Fire => { b.x += b.vx * dt; b.y += b.vy * dt; let s = (-4.5 * dt).exp(); b.vx *= s; b.vy = b.vy * s - 26.0 * dt; b.r += dt * b.r * 1.1 }
                Kind::Spark => {
                    b.vy += 240.0 * dt;
                    let (nx, ny) = (b.x + b.vx * dt, b.y + b.vy * dt);
                    if self.terr.solid(nx, ny) { if self.terr.solid(nx, b.y) { b.vx *= -0.3 } else { b.vy *= -0.25; b.vx *= 0.6 } } else { b.x = nx; b.y = ny }
                }
                Kind::Drop => {
                    b.vy += 240.0 * dt;
                    let n = (hyp(b.vx, b.vy) * dt / 2.5).ceil().max(1.0);
                    for _ in 0..n as i32 {
                        b.x += b.vx * dt / n; b.y += b.vy * dt / n;
                        if b.age > 0.04 && self.terr.solid(b.x, b.y) { b.kind = Kind::Stain; b.age = 0.0; b.life = 11.0; b.r *= 1.25; b.tone = self.red(b.x, b.y, STAIN, 0.6); b.a = 0.6; break }
                    }
                }
                // soaked in: gone with the earth it is in, or in time
                Kind::Stain => { stains += 1; if (!self.terr.solid(b.x, b.y) || stains > 260) && b.age < b.life - 0.3 { b.age = b.life - 0.3 } }
                Kind::Meat | Kind::Eye => {
                    b.vy = (b.vy + 300.0 * dt).min(520.0);
                    let low = b.r * 0.7; let mut on = false;
                    let n = (hyp(b.vx, b.vy) * dt / 2.5).ceil().max(1.0);
                    for _ in 0..n as i32 {
                        let (nx, ny) = (b.x + b.vx * dt / n, b.y + b.vy * dt / n);
                        if !self.terr.solid(nx, ny + low) && !self.terr.solid(nx, ny) { b.x = nx; b.y = ny; continue }
                        if self.terr.solid(b.x, ny + low) || self.terr.solid(b.x, ny) {
                            // wet things do not bounce far, and leave a mark where they land
                            if b.kind == Kind::Meat && b.vy > 90.0 && self.bits.len() < MAX_BITS { let (x, y, r) = (b.x, ny + low + 1.0, b.r * 0.45); let t = self.red(x, y, STAIN, 0.6); self.fx(Kind::Stain, 0, x, y, 0.0, 0.0, r, 11.0, 0.55, t) }
                            b.vy = if b.vy.abs() > 46.0 { b.vy * -0.34 } else { 0.0 }; b.vx *= if b.kind == Kind::Eye { 0.86 } else { 0.62 }; on = true;
                        } else { b.vx *= -0.4 }
                        break;
                    }
                    if on && b.vy == 0.0 { let s = (-5.0 * dt).exp(); b.vx *= s }
                    if self.terr.solid(b.x, b.y) && self.terr.solid(b.x, b.y - b.r) { b.age = b.age.max(b.life - 0.5) }   // buried
                    b.turn += b.vx * dt / b.r.max(1.5);
                    if b.kind == Kind::Eye { self.gaze(&mut b, k, on, dt) }
                }
                Kind::Crumb => {
                    b.vy = (b.vy + 620.0 * dt).min(520.0);
                    b.turn += b.vx * dt * 0.12;
                    let n = (hyp(b.vx, b.vy) * dt / 2.5).ceil().max(1.0);
                    for _ in 0..n as i32 {
                        let (nx, ny) = (b.x + b.vx * dt / n, b.y + b.vy * dt / n);
                        if b.age > 0.06 && self.terr.solid(nx, ny + b.r * 0.6) {
                            if self.terr.solid(b.x, ny + b.r * 0.6) {
                                if b.vy > 130.0 { b.vy *= -0.22; b.vx *= 0.5; break }
                                // roll off a slope, or settle
                                let s = if b.turn.sin() > 0.0 { 1.0 } else { -1.0 };
                                let slope = [s, -s].into_iter().find(|s| !self.terr.solid(b.x + s * 4.0, b.y + b.r * 0.6 + 3.0) && !self.terr.solid(b.x + s * 3.0, b.y));
                                if let (Some(s), true) = (slope, b.age < 6.0) { b.vx = s * 45.0; b.vy = 20.0; b.x += s * 1.2; break }
                                b.kind = Kind::Rest; b.age = 0.0; b.vx = 0.0; b.vy = 0.0;
                                if self.terr.earth(b.x, b.y) >= 200 {
                                    let close = self.worms.iter().any(|w| w.shown() && hyp(w.x - b.x, w.y - b.y) < w.r() + 9.0);
                                    if !close { self.terr.heap(b.x, b.y + b.r * 0.5, b.r * 2.4) }
                                    b.life = 0.5;
                                } else { b.life = 600.0 }
                            } else { b.vx *= -0.3 }
                            break;
                        }
                        b.x = nx; b.y = ny;
                    }
                }
                Kind::Rest => {
                    rests += 1;
                    if b.life > 5.0 {
                        // taken in when the earth arrives; falls on if what held it is gone
                        if self.terr.earth(b.x, b.y) > 100 || rests > 70 { b.life = 1.2; b.age = 0.0 }
                        else if !self.terr.solid(b.x, b.y + b.r * 0.6 + 2.5) && b.y < self.h - 6.0 { b.kind = Kind::Crumb; b.age = 0.0; b.life = 9.0 }
                    }
                }
            }
            if b.age > b.life || !(b.x.is_finite() && b.y.is_finite()) { self.bits.swap_remove(k); continue }
            self.bits[k] = b; k += 1;
        }
    }
}

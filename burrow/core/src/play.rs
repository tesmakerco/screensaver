//! The player. One worm, moved with the keys and aimed with the pointer, the same
//! hands as in the earlier game:
//!   A D                walk, dig into what is in the way, swing on the rope
//!   W S                up: jump, dig up, reel in; down: dig that way, let out
//!   Space              jump; on the rope let go with a hop
//!   left button        what is in hand
//!   right button       the rope, for as long as it is down; Shift does too
//!   E, or one way held and the other pressed: dig where the pointer is
//!   wheel, Q, 1 to 3   what is in hand; R loads it
//! Without a mouse: the arrows walk and tilt the aim, X shoots, Z jumps, C is the
//! rope. Shots go straight at the pointer: lobbed ones have to be aimed high.
//! Left alone for a while the worm plays by itself.
use crate::{ai::Ai, draw::CAPS, guns::*, rope::REEL, util::*, worms::*, World};

pub const ALONE: f32 = 8.0;
/// Away this long, a player is shown again which worm is theirs.
const AWAY: f32 = 20.0;
/// A shot asked for this much too early still comes.
const EARLY: f32 = 18.0 / TICK;
/// Actions of `key`.
pub const LEFT: u8 = 0; pub const RIGHT: u8 = 1; pub const UP: u8 = 2; pub const DOWN: u8 = 3; pub const JUMP: u8 = 4;
pub const PICK: u8 = 5;      // 5 to 7: straight to one
pub const NEXT: u8 = 8; pub const BACK: u8 = 9;
pub const DIG: u8 = 10; pub const RELOAD: u8 = 11; pub const ROPE: u8 = 12; pub const FIRE: u8 = 13;
pub const TILT_UP: u8 = 14; pub const TILT_DOWN: u8 = 15; pub const ARROW_LEFT: u8 = 16; pub const ARROW_RIGHT: u8 = 17;
const KEYS: usize = 18;
/// Nothing touched this long, and the panel at the bottom fades.
pub const QUIET: f32 = 3.0;

#[derive(Clone, Copy, Default)]
pub struct Player {
    pub joined: bool, pub idle: f32, pub fresh: f32,   // fresh: seconds the scarf still shows large
    pub px: f32, pub py: f32, pub seen: bool, pub left: bool, pub right: bool,
    pub keys: [bool; KEYS], pub gun: Gun,
    pub arrows: bool,                                       // aiming with the arrow keys
    tilt: f32, tilt_for: f32, face: f32, first: f32, dig_for: f32,
    // a jump or shot asked for a moment too early still counts
    jump: f32, fire: f32, up_for: f32, throw: bool, drop: bool, hop: bool, refill: bool,
}
impl Player {
    fn side(&self, s: f32) -> bool { let k = if s < 0.0 { [LEFT, ARROW_LEFT] } else { [RIGHT, ARROW_RIGHT] }; self.keys[k[0] as usize] || self.keys[k[1] as usize] }
    fn roping(&self) -> bool { self.right || self.keys[ROPE as usize] }
    fn shooting(&self) -> bool { self.left || self.keys[FIRE as usize] }
}

impl World {
    /// Any sign of life. The first one brings in the player's worm.
    fn wake(&mut self) {
        // what the computer was doing with it, rope and all, is not the player's
        if !self.steered(0) && self.worms[0].alive() { self.worms[0].rope.drop(); self.worms[0].ai = Ai::default() }
        let q = &mut self.players[0];
        let away = q.idle > AWAY;
        q.idle = 0.0;
        if q.joined && !away || !(self.play || self.interactive) { return }
        q.joined = true; q.fresh = 3.0; self.joined = true;
        let (px, py, seen) = (q.px, q.py, q.seen);
        let lost = seen && hyp(self.worms[0].x - px, self.worms[0].y - py) > 300.0;
        if self.worms[0].alive() && lost { let (x, y) = (self.worms[0].x, self.worms[0].y); self.puff(x, y, 10.0, 0.35) }
        if !self.worms[0].alive() || lost {
            let (mut x, mut y) = self.den(0);
            if seen { for _ in 0..30 { let (a, b) = (px + self.rng.r(-90.0, 90.0), py + self.rng.r(-60.0, 90.0)); if a > 20.0 && b > self.top + 20.0 && a < self.w - 20.0 && b < self.h - 16.0 && !self.terr.hard(a, b) && !self.terr.hard(a, b + 12.0) { x = a; y = b; break } } }
            self.dig_out(0, x, y, 1.0);
        }
        self.worms[0].spare = 3.0;
        let (x, y) = (self.worms[0].x, self.worms[0].y);
        for k in 0..6 { let (a, b) = unit((k as f32 * 1.05).cos(), (k as f32 * 1.05).sin()); self.dust(x + a * 6.0, y + b * 6.0, a * 26.0, b * 26.0 - 8.0, 9.0, 1.6, 0.4, CAPS[0]) }
    }
    pub fn pointer(&mut self, x: f32, y: f32) {
        if !(x.is_finite() && y.is_finite()) { return }
        let q = &mut self.players[0];
        let d = hyp(x - q.px, y - q.py);
        let first = !q.seen;
        // a nudge of the table does not take the aim off the arrow keys
        if q.arrows && !first && d < 6.0 { return }
        if d > 6.0 && !first { q.arrows = false }
        q.px = clamp(x, 0.0, self.w); q.py = clamp(y, 0.0, self.h); q.seen = true;
        // where the pointer happened to be is not somebody playing
        if d > 1.5 && !first { self.wake() }
    }
    pub fn pointer_gone(&mut self) { let q = &mut self.players[0]; q.seen = false; let r = q.roping(); q.left = false; q.right = false; if r && !q.roping() { q.drop = true } }
    /// Something that shoots or holds the rope went down or up.
    fn trigger(&mut self, set: impl FnOnce(&mut Player)) {
        let q = &mut self.players[0];
        let (r, s) = (q.roping(), q.shooting());
        set(q);
        if q.roping() && !r { q.throw = true; q.drop = false } else if r && !q.roping() { q.drop = true; q.throw = false }
        if q.shooting() && !s { q.fire = EARLY }
    }
    pub fn button(&mut self, b: u8, down: bool, x: f32, y: f32) {
        if b > 1 { return }
        self.pointer(x, y); self.wake();
        self.trigger(|q| if b == 0 { q.left = down } else { q.right = down });
    }
    pub fn pick(&mut self, g: Gun) { if !self.has(g) { return } self.players[0].gun = g; self.players[0].fire = 0.0 }
    pub fn key(&mut self, a: u8, down: bool) {
        if a as usize >= KEYS { return }
        self.wake();
        if (PICK..=BACK).contains(&a) {
            if !down { return }
            let (now, n) = (self.players[0].gun as usize, ALL.len());
            let to = match a { NEXT | BACK => { let by = if a == NEXT { 1 } else { n - 1 }; (1..=n).map(|k| now + k * by).find(|k| self.has(ALL[k % n])).unwrap_or(now) } _ => (a - PICK) as usize };
            self.pick(ALL[to % n]);
            return;
        }
        if a == RELOAD { if down { self.players[0].refill = true } return }
        let (roped, now) = (self.worms[0].rope.on(), self.worms[0].aim);
        if self.players[0].keys[a as usize] == down { return }
        if matches!(a, TILT_UP | TILT_DOWN | ARROW_LEFT | ARROW_RIGHT) && down && !self.players[0].arrows {
            let q = &mut self.players[0];
            q.arrows = true; q.face = if now.0 < 0.0 { -1.0 } else { 1.0 }; q.tilt = now.1.atan2(now.0.abs());
        }
        let q = &mut self.players[0];
        let side = match a { LEFT | ARROW_LEFT => -1.0, RIGHT | ARROW_RIGHT => 1.0, _ => 0.0 };
        // hold one way and press the other: dig
        if side != 0.0 && down { if q.side(-side) { q.dig_for = 0.2 } else { q.first = side } }
        self.trigger(|q| q.keys[a as usize] = down);
        let q = &mut self.players[0];
        if side != 0.0 && !q.side(side) { q.first = -side }
        match (a, down) {
            (JUMP, true) if roped => q.hop = true,
            (JUMP, true) => q.jump = 0.13,
            (UP, true) => { q.up_for = 0.0; if !roped { q.jump = 0.13 } }
            _ => {}
        }
    }
    pub fn panel(&self) -> [f32; 8] {
        let (q, w) = (&self.players[0], &self.worms[0]);
        let full = |g: Gun| { let k = g as usize; if w.load[k] > 0.0 { (w.load[k] / reload_time(g) - 1.0).min(-0.001) } else { w.ammo[k] as f32 / MAG[k] as f32 } };
        let at = if w.shown() { (w.x, w.y) } else { (-1e4, -1e4) };
        [(q.joined && q.idle < QUIET) as u8 as f32, q.gun as u8 as f32, full(Gun::Chain), full(Gun::M79), full(Gun::Dirt), at.0, at.1, q.arrows as u8 as f32]
    }
    /// Is a person steering worm p right now?
    pub fn steered(&self, p: usize) -> bool { p == 0 && self.players[0].joined && self.players[0].idle < ALONE }
    pub fn tick_players(&mut self, dt: f32) {
        let q = &mut self.players[0];
        for v in [&mut q.fresh, &mut q.jump, &mut q.fire, &mut q.dig_for] { *v = (*v - dt).max(0.0) }
        if q.keys.iter().any(|k| *k) || q.left || q.right { q.idle = 0.0 } else { q.idle += dt }
        if q.keys[UP as usize] { q.up_for += dt }
        if q.arrows {
            let t = q.keys[TILT_DOWN as usize] as i32 as f32 - q.keys[TILT_UP as usize] as i32 as f32;
            q.tilt_for = if t != 0.0 { q.tilt_for + dt } else { 0.0 };
            // slow at first, for a fine touch
            q.tilt = clamp(q.tilt + t * (0.8 + q.tilt_for * 7.0).min(3.7) * dt, -1.5, 1.5);
        }
    }
    pub fn orders(&mut self) -> Wish {
        let mut q = self.players[0];
        let (x, y, vy, ground, face, on, held, r) = { let w = &self.worms[0]; (w.x, w.y, w.vy, w.grounded < COYOTE, w.face, w.rope.on(), w.rope.held(), w.r()) };
        let mut o = Wish { gun: Some(q.gun), drop: q.drop, hop: q.hop, refill: q.refill, ..Default::default() };
        let (left, right) = (q.side(-1.0), q.side(1.0));
        let (up, down, jump) = (q.keys[UP as usize], q.keys[DOWN as usize], q.keys[JUMP as usize]);
        o.mx = if left && right { q.first } else { right as i32 as f32 - left as i32 as f32 };
        if q.arrows && o.mx != 0.0 { q.face = o.mx }
        // aiming: the pointer, the arrows, or straight ahead for whoever has touched neither
        let (dx, dy) = if q.arrows { (q.face * q.tilt.cos() * 200.0, q.tilt.sin() * 200.0) } else if q.seen { (q.px - x, q.py - y) } else { (face * 200.0, -60.0) };
        let aim = if hyp(dx, dy) > 4.0 { unit(dx, dy) } else { self.worms[0].aim };
        o.aim = Some(aim);
        if q.throw && !q.hop { o.throw = Some(aim) }
        if held && !q.drop {
            if up { o.reel -= REEL }
            if down { o.reel += REEL }
        }
        // the key held down goes on jumping
        if !held && !q.hop && ground && vy > -0.5 * V && (q.jump > 0.0 || jump || up) { o.jump = true; q.jump = 0.0 }
        if left && right || q.dig_for > 0.0 || q.keys[DIG as usize] { o.dig = Some(aim) }
        else if down && !on { o.dig = Some(if q.arrows || !q.seen { unit(o.mx * 0.9, 1.0) } else { aim }) }
        else if up && !on && q.up_for > 0.12 && self.terr.solid(x + o.mx * 4.0, y - r - 4.0) { o.dig = Some(unit(o.mx * 0.9, -1.0)) }
        if q.shooting() || q.fire > 0.0 { o.fire = true; if self.worms[0].ready(q.gun) { q.fire = 0.0 } }
        q.throw = false; q.hop = false; q.drop = false; q.refill = false;
        self.players[0] = q;
        o
    }
}

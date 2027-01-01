//! The worms: bodies, digging, walking, and how a player's or a computer's
//! wishes turn into movement. How they run, jump, fall and swing is the earlier game's
//! (guns.rs has the scale); digging a way through whatever they walk into is Burrow's.
use crate::{ai::Ai, guns::*, rope::Rope, terrain::*, util::*, World};

pub const GRAV: f32 = 0.09 * A;
const WALK: f32 = 1.55 * V;
const JUMP: f32 = 2.55 * V;
pub const NODES: usize = 8;
/// How far a body bends at each joint: cosine and sine.
const BEND: (f32, f32) = (0.707, 0.707);
/// How long a tail takes to swing after the rest, seconds.
const EASE: f32 = 0.035;
/// This long after stepping off an edge a player can still jump.
pub const COYOTE: f32 = 6.0 / TICK;

/// What a worm wants this frame.
#[derive(Clone, Copy, Default)]
pub struct Wish {
    pub mx: f32,                 // walk -1..1, digging into what is in the way
    pub dig: Option<(f32, f32)>, // dig this way, climbing through soil
    pub jump: bool,
    pub aim: Option<(f32, f32)>,
    pub fire: bool,
    pub throw: Option<(f32, f32)>,
    pub drop: bool, pub hop: bool,
    pub gun: Option<Gun>, pub refill: bool,
    pub reel: f32,               // px a second, negative is shorter
    pub pump: f32,               // -1..1 along the swing
}
#[derive(Clone, Copy, PartialEq)]
pub enum Life { Out, Alive, Down(f32), Crawl }   // Down: seconds until it digs out again; Crawl: led by the director

pub struct Worm {
    pub life: Life,
    pub x: f32, pub y: f32, pub vx: f32, pub vy: f32,
    pub size: f32, pub grown: f32,       // 0..1 dug out, 0.7 small .. 1 grown
    pub face: f32, pub aim: (f32, f32), pub aimed: f32,
    pub health: f32, pub reload: f32, pub grounded: f32, pub hurt: f32, pub shown: f32,   // shown: seconds its health still shows
    pub rope: Rope, pub wish: Wish,
    pub body: [(f32, f32); NODES],
    /// The body as it is drawn: the same, but it swings round rather than snapping over.
    pub drawn: [(f32, f32); NODES], pub stick: f32,  // 1 while crawling upside down
    pub shove: f32, was: f32,            // pushing without getting on, and a slow follower of x
    pub walk: f32, pace: f32, pub blink: f32, pub look: (f32, f32),
    pub tone: [f32; 3], pub biting: f32,
    pub gun: Gun, pub ammo: [u16; GUNS], pub load: [f32; GUNS],   // load: seconds until the magazine is in
    pub ai: Ai, pub player: bool, pub spare: f32,                // spare: seconds nothing hurts it
    pub from: (f32, f32),                // where it was one fixed step ago, to draw it in between
    pub still: (f32, f32, f32),          // where it last got anywhere, and for how long
}
impl Worm {
    pub fn new() -> Self {
        Worm { life: Life::Out, x: 0.0, y: 0.0, vx: 0.0, vy: 0.0, size: 0.0, grown: 0.7, face: 1.0, aim: (1.0, 0.0), aimed: 0.0, health: 100.0, reload: 0.0,
            grounded: 9.0, hurt: 0.0, shown: 0.0, rope: Rope::default(), wish: Wish::default(), body: [(0.0, 0.0); NODES], drawn: [(0.0, 0.0); NODES], stick: 0.0, shove: 0.0, was: 0.0, walk: 0.0, pace: 0.0, blink: 1.0, look: (1.0, 0.0),
            tone: [120.0; 3], biting: 0.0, gun: Default::default(), ammo: MAG, load: [0.0; GUNS], ai: Ai::default(), player: false, spare: 0.0, from: (0.0, 0.0), still: (0.0, 0.0, 0.0) }
    }
    pub fn alive(&self) -> bool { self.life == Life::Alive }
    pub fn shown(&self) -> bool { matches!(self.life, Life::Alive | Life::Crawl) }
    pub fn r(&self) -> f32 { 7.0 * self.grown }
    pub fn place(&mut self, x: f32, y: f32) {
        self.x = x; self.y = y; self.vx = 0.0; self.vy = 0.0; self.body = [(x, y); NODES]; self.drawn = self.body; self.from = (x, y); self.still = (x, y, 0.0); self.rope = Rope::default();
    }
    pub fn emerge(&mut self, x: f32, y: f32) { self.place(x, y); self.life = Life::Alive; self.size = 0.0; self.health = 100.0; self.reload = 0.5; self.ammo = MAG; self.load = [0.0; GUNS]; self.hurt = 0.0; self.stick = 0.0; self.ai = Ai::default() }
}

const RING: [(f32, f32); 12] = [(1.0, 0.0), (0.866, 0.5), (0.5, 0.866), (0.0, 1.0), (-0.5, 0.866), (-0.866, 0.5), (-1.0, 0.0), (-0.866, -0.5), (-0.5, -0.866), (0.0, -1.0), (0.5, -0.866), (0.866, -0.5)];
/// Which way is out of the ground touching a circle, and how many of 12 rim points are in it.
pub fn touch(t: &Terrain, x: f32, y: f32, r: f32) -> (f32, f32, u32) {
    let (mut nx, mut ny, mut n) = (0.0, 0.0, 0);
    for (a, b) in RING { if t.solid(x + a * r, y + b * r) { nx -= a; ny -= b; n += 1 } }
    (nx, ny, n)
}

impl World {
    /// One fixed step of worm i.
    pub fn move_worm(&mut self, i: usize, h: f32) {
        let mut w = std::mem::replace(&mut self.worms[i], Worm::new());
        self.move_one(i, &mut w, h);
        if !(w.x.is_finite() && w.y.is_finite() && w.vx.is_finite() && w.vy.is_finite()) { w.place(self.w * 0.5, self.h * 0.5); w.life = Life::Down(1.0) }
        self.worms[i] = w;
    }
    fn move_one(&mut self, i: usize, w: &mut Worm, h: f32) {
        let r = w.r(); let wish = w.wish;
        if let Some(g) = wish.gun { w.gun = g }
        if wish.refill { w.refill(w.gun) }
        w.size = (w.size + h * 1.6).min(1.0);
        w.grounded += h; w.tick_guns(h); w.biting = (w.biting - h * 4.0).max(0.0); w.aimed = (w.aimed - h).max(0.0);
        if let Some(a) = wish.aim { w.aim = a; if a.0.abs() > 0.25 { w.face = a.0.signum() } }
        else { let to = unit(w.face, -0.15); w.aim = unit(mix(w.aim.0, to.0, h * 5.0), mix(w.aim.1, to.1, h * 5.0)) }
        // buried by healing, a heap or arriving earth: it just wriggles free
        let (_, _, buried) = touch(&self.terr, w.x, w.y, r * 0.55);
        if buried >= 9 {
            self.terr.dig(w.x, w.y, r + 3.0, 5000.0 * h);
            if self.terr.hard(w.x, w.y) { let (a, b) = self.way_out(w.x, w.y); w.x += a * 3.0; w.y += b * 3.0 }
        }
        // rope
        if wish.hop && w.rope.on() { w.rope.drop(); w.vy -= 1.3 * V }
        if wish.drop { w.rope.drop() }
        if let Some(d) = wish.throw { w.rope.throw(w.x, w.y, d, w.vx, w.vy); self.ropes += 1 }
        self.pull(i, w, h);
        let roped = w.rope.held();
        // legs, such as they are
        let ground = w.grounded < 0.09;
        let (near_x, near_y, near) = touch(&self.terr, w.x, w.y, r + 4.0);
        let mut dig = wish.dig;
        if roped {
            let (tx, ty) = w.rope.across(w.x, w.y);
            let s = if tx < 0.0 { -1.0 } else { 1.0 };
            let push = clamp(wish.pump + wish.mx, -1.0, 1.0) * 0.09 * A * h;
            w.vx += tx * s * push; w.vy += ty * s * push;
        } else {
            let s = wish.mx.signum(); let top = if ground { WALK } else { 1.7 * V } * w.grown * wish.mx.abs();
            let acc = if ground { 0.28 } else { 0.09 } * A * h;
            if wish.mx != 0.0 && w.vx * s < top { w.vx = s * (w.vx * s + acc).min(top) }
            if ground { if wish.mx == 0.0 { w.vx *= (-12.35 * h).exp() } else if w.vx.abs() > top { w.vx *= (-3.27 * h).exp() } }
        }
        if wish.mx != 0.0 && !roped {
            if wish.aim.is_none() { w.face = wish.mx.signum() }
            // a wall: step over it if it is low, else dig
            let s = wish.mx.signum();
            if self.terr.solid(w.x + s * (r + 2.0), w.y) || self.terr.solid(w.x + s * (r + 1.0), w.y - r * 0.6) || self.terr.solid(w.x + s * (r + 1.0), w.y + r * 0.6) {
                let (_, _, up) = touch(&self.terr, w.x + s * 9.0, w.y - 7.0, r * 0.95);
                let (_, _, over) = touch(&self.terr, w.x, w.y - 4.0, r * 0.95);
                let lip = self.terr.solid(w.x + s * (r + 1.0), w.y - r * 0.6) || self.terr.solid(w.x + s * r * 0.7, w.y - r - 1.0);
                if up == 0 && over == 0 && !lip { if ground { w.y -= 170.0 * h; w.vy = w.vy.min(0.0) } }
                else if dig.is_none() { dig = Some((s, 0.0)) }
            }
        }
        // wedged in a slot just its own height: bite anyway
        if wish.mx != 0.0 && !roped && (w.x - w.was) * wish.mx.signum() < 3.0 { w.shove += h } else { w.shove = (w.shove - h * 0.5).max(0.0) }
        w.was += (w.x - w.was) * (h * 5.0);
        let wedged = w.shove > 0.15;
        if wedged { w.shove = w.shove.min(0.6); if dig.is_none() { dig = Some((wish.mx.signum(), 0.0)) } }
        if wish.jump && w.grounded < COYOTE && w.vy > -0.5 * V { w.vy = -JUMP; w.grounded = 9.0 }
        // digging: teeth just ahead, and a grip on the soil that carries it any way it digs
        let mut grip = false;
        if let Some((dx, dy)) = dig {
            let ahead = wedged || self.terr.solid(w.x + dx * (r + 4.0), w.y + dy * (r + 4.0)) || [0.7f32, -0.7, 0.98, -0.98].iter().any(|k| {
                let on = if k.abs() < 0.8 { r } else { r * 0.6 }; self.terr.solid(w.x + dx * on - dy * r * k, w.y + dy * on + dx * r * k) });
            if ahead {
                // teeth sit high when it goes level, so the floor behind it stays flat
                let n = self.terr.dig(w.x + dx * 5.0, w.y + dy * 5.0 - 1.4 * (1.0 - dy.abs()), r + 3.4, 4300.0 * h)
                    + self.terr.dig(w.x + dx * 2.0, w.y + dy * 2.0, r + 2.2, 3000.0 * h);   // and a snug fit for the body
                if n > 0 { w.biting = 1.0; self.dug += n; if self.rng.f() < 0.025 * n as f32 { self.crumble(w.x + dx * (r + 2.0), w.y + dy * (r + 2.0), -dx * 60.0, -dy * 40.0 - 30.0, 0.55) } }
                if dx.abs() > 0.3 && wish.aim.is_none() { w.face = dx.signum() }
            }
            // it leaves a track, also over the small gaps between letters
            if w.biting > 0.3 { self.terr.track(w.x + dx * 2.0, w.y + dy * 2.0, r + 9.0) }
            // up only with something to climb, or a roof within a stretch
            let roof = dy < -0.3 && self.terr.solid(w.x + dx * (r + 13.0), w.y + dy * (r + 13.0));
            if !roped && (roof || near > 0) {
                // or in a tunnel, with a wall on either side to brace against
                let snug = self.terr.solid(w.x - r - 5.0, w.y) && self.terr.solid(w.x + r + 5.0, w.y);
                grip = roof || dy > -0.3 || ahead || near_x.abs() > 1.2 || snug;
                let v = if w.player { WALK } else { 100.0 } * w.grown; let k = (h * 14.0).min(1.0);
                if grip { w.vx += (dx * v - w.vx) * k; w.vy += (dy * v - w.vy) * k; w.vx += near_x * -2.0 * h; w.vy += near_y * -2.0 * h }
            }
        }
        if !grip { w.vy += GRAV * h }
        let drag = (-0.135 * h).exp(); w.vx *= drag; w.vy *= drag;
        w.vx = clamp(w.vx, -9.0 * V, 9.0 * V); w.vy = clamp(w.vy, -9.0 * V, 9.0 * V);
        let sp = hyp(w.vx, w.vy);
        // on the very first rope it hangs in front of the picture, not among the letters
        let n = (sp * h / 3.0).ceil().max(1.0);
        if w.ai.mood == crate::ai::Mood::Hang && roped { w.x += w.vx * h; w.y += w.vy * h; w.grounded = 9.0 }
        // move in short hops and slide along whatever is there
        else { for _ in 0..n as i32 {
            w.x += w.vx * h / n; w.y += w.vy * h / n;
            for _ in 0..6 {
                let (nx, ny, c) = touch(&self.terr, w.x, w.y, r);
                if c == 0 || c == 12 { break }
                let (nx, ny) = unit(nx, ny);
                w.x += nx * 0.4; w.y += ny * 0.4;
                if ny < -0.45 { w.grounded = 0.0 }
                let into = w.vx * nx + w.vy * ny;
                if into < 0.0 { let b = if roped && into < -60.0 { 1.3 } else { 1.0 }; w.vx -= nx * into * b; w.vy -= ny * into * b }
            }
        } }
        w.x = clamp(w.x, r, self.w - r); w.y = clamp(w.y, r, self.h - r);
        if w.health < 100.0 { w.health = (w.health + 2.0 * h).min(100.0) }
        w.hurt = (w.hurt - h * 1.5).max(0.0); w.shown = (w.shown - h).max(0.0);
        if wish.fire && w.ready(w.gun) { w.aimed = 1.2; self.launch(i, w) }
        if wish.aim.is_some() { w.aimed = w.aimed.max(0.3) }
    }
    /// Toward the nearest edge of a video hole.
    fn way_out(&self, x: f32, y: f32) -> (f32, f32) {
        let mut best = (1e9, (0.0, -1.0));
        for (a, b) in [(0.0, -1.0), (1.0, 0.0), (-1.0, 0.0), (0.0, 1.0)] {
            let mut d = 0.0;
            while d < 4000.0 && self.terr.hard(x + a * d, y + b * d) { d += 6.0 }
            if d < best.0 && x + a * d > 0.0 && y + b * d > 0.0 && x + a * d < self.w && y + b * d < self.h { best = (d, (a, b)) }
        }
        best.1
    }

    /// The body trails after the head: it hangs, lies on the ground, bunches and stretches.
    pub fn trail(&mut self, i: usize, dt: f32) {
        let t = &self.terr; let w = &mut self.worms[i];
        let r = w.r(); let gap = 2.9 * w.grown * mix(0.3, 1.0, w.size);
        // evened out: against a wall the speed itself flutters, and the whole body with it
        w.pace += (hyp(w.vx, w.vy) - w.pace) * (dt * 12.0).min(1.0); let speed = w.pace;
        w.walk += dt * (2.0 + speed * 0.13).min(17.0) * if speed > 8.0 || w.stick > 0.5 { 1.0 } else { 0.0 };
        if w.walk > 6283.1853 { w.walk -= 6283.1853 }   // whole turns, before the steps get lost in rounding
        w.body[0] = (w.x, w.y);
        for k in 1..NODES {
            let nr = r * (1.0 - 0.055 * k as f32);
            let (mut x, mut y) = w.body[k];
            // lie behind when standing still rather than fold under the head
            let ground = w.grounded < 0.1;
            if w.stick < 0.5 { if ground && speed < 30.0 { x -= w.face * 10.0 * dt }
                let fall = if ground { 90.0 } else { 150.0 } * dt;
                // falling stops well above where lifting begins: with no gap between, it does both by turns
                if !t.solid(x, y + nr * 0.9 + fall + 0.6) { y += fall } else if t.solid(x, y + nr * 0.7) && !t.solid(x, y - nr) { y -= (60.0 * dt).min(nr * 0.2) } }
            let (px, py) = w.body[k - 1];
            let (mut dx, mut dy) = (x - px, y - py);
            let d = hyp(dx, dy);
            let g = gap * (1.0 + 0.24 * (w.walk - k as f32 * 0.85).sin() * (speed / 60.0).min(1.0));
            if d < 0.01 { dx = -w.face; dy = 0.2 } else { dx /= d; dy /= d }
            // no sharp folds: at most this far off the line of the two before, and no jump on the way there
            if k > 1 { let (qx, qy) = w.body[k - 2]; let (lx, ly) = unit(px - qx, py - qy);
                if lx * dx + ly * dy < BEND.0 { let s = if lx * dy - ly * dx < 0.0 { -BEND.1 } else { BEND.1 }; dx = lx * BEND.0 - ly * s; dy = ly * BEND.0 + lx * s } }
            let (x, mut y) = (px + dx * g, py + dy * g);
            if w.stick < 0.5 { y = y.min(self.h - nr) }   // never below the screen
            w.body[k] = (x, y);
        }
        // eased about the head, so a body in a hurry keeps up with it
        let k = 1.0 - (-dt / EASE).exp(); let (ox, oy) = w.drawn[0]; w.drawn[0] = w.body[0];
        for q in 1..NODES {
            let ((dx, dy), (bx, by)) = (w.drawn[q], w.body[q]);
            w.drawn[q] = (w.x + mix(dx - ox, bx - w.x, k), (w.y + mix(dy - oy, by - w.y, k)).min(self.h - r * (1.0 - 0.055 * q as f32)));
        }
        w.blink -= dt;
        if w.blink < -0.13 { w.blink = self.rng.r(1.2, 5.0) }
        let to = if w.aimed > 0.0 { w.aim } else { unit(w.face + w.ai.glance.0, w.ai.glance.1) };
        let k = (dt * 9.0).min(1.0);
        w.look = (mix(w.look.0, to.0, k), mix(w.look.1, to.1, k));
    }

    pub fn hurt(&mut self, i: usize, by: f32, kx: f32, ky: f32, from: usize) {
        let w = &mut self.worms[i];
        if !w.alive() || w.spare > 0.0 { return }
        w.vx += kx; w.vy += ky; if ky < -20.0 { w.grounded = 9.0 }
        w.health -= by; w.hurt = 1.0; w.shown = 2.5;
        let (x, y, vx, vy, tone, r) = (w.x, w.y, w.vx, w.vy, w.tone, w.r());
        if w.health > 0.0 { self.bleed(x, y, kx, ky, by); return }
        w.life = Life::Down(110.0 / TICK); w.rope.drop();
        self.kills += 1;
        if from != i { self.worms[from].ai.pleased() }
        self.burst(x, y, vx, vy, r, tone);
    }
    /// Where to dig out: soft ground beside an opening, away from everyone and the last spot.
    pub fn den(&mut self, i: usize) -> (f32, f32) {
        let mut best = (-1e9, (self.w * 0.5, self.h * 0.8));
        for _ in 0..60 {
            let (x, y) = (self.rng.r(20.0, self.w - 20.0), self.rng.r(self.top + 24.0, self.h - 14.0));
            if self.terr.hard(x, y) || self.terr.hard(x + 9.0, y) || self.terr.hard(x - 9.0, y) || self.terr.hard(x, y + 9.0) || self.terr.hard(x, y - 9.0) { continue }
            let mut s = self.rng.r(0.0, 90.0);
            if self.terr.solid(x, y) { s += 60.0 } if self.terr.stony(x, y) > 0.5 { s -= 200.0 }
            if (0..8).any(|k| { let a = k as f32 * 0.785; !self.terr.solid(x + a.cos() * 22.0, y + a.sin() * 22.0) }) { s += 130.0 }
            for (k, o) in self.worms.iter().enumerate() { if k != i && o.shown() { s -= (300.0 - hyp(o.x - x, o.y - y)).max(0.0) } }
            s -= (220.0 - hyp(self.worms[i].x - x, self.worms[i].y - y)).max(0.0);
            if s > best.0 { best = (s, (x, y)) }
        }
        best.1
    }
    pub fn dig_out(&mut self, i: usize, x: f32, y: f32, grown: f32) {
        let w = &mut self.worms[i];
        w.emerge(x, y); w.spare = w.spare.max(2.0); w.grown = grown; w.face = if x > self.w * 0.5 { -1.0 } else { 1.0 };
        self.worms[i].tone = self.skin(i, x, y);
        for _ in 0..7 { let (a, b) = (self.rng.r(-70.0, 70.0), self.rng.r(-120.0, -30.0)); self.crumble(x, y, a, b, 0.5) }
        self.puff(x, y, 10.0, 0.3);
    }
}

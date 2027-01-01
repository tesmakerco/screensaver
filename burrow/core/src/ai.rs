//! Computer worms. Not good at winning, good to watch: they dig, wander, look
//! out of holes, swing across open space, and now and then two of them fall out.
//! While there is still a desktop they hunt it: they go for writing and whatever
//! else stands out, eat through it, and lob rounds and dirt at it. Later they keep
//! the world going: the more has been blown and dug away, the more dirt they shoot
//! back into it, and when it closes up they go back to blasting. When somebody
//! plays they fight, with everything they have (duel).
use crate::{guns::*, rope::*, terrain, util::*, worms::*, World};

#[derive(Clone, Copy, PartialEq, Default)]
pub enum Mood { #[default] Idle, Dig, Walk, Peek, Swing, Duel, Hang }
#[derive(Clone, Copy, Default)]
pub struct Ai {
    pub mood: Mood, pub left: f32,
    dir: f32, tx: f32, ty: f32, hops: i32, turn: f32, fire: f32, foe: usize, wait: f32,
    pub glance: (f32, f32), glance_at: f32, pub fled: u32,
    seen: f32, blind: f32, err: f32, err_t: f32, gun: Gun, gun_t: f32, hold: f32, look: f32,   // taking aim at somebody
    home: (f32, f32), home_for: f32,   // the part of the screen it is drawn to for now
}
impl Ai {
    pub fn pleased(&mut self) { self.mood = Mood::Peek; self.left = 2.5 }
    pub fn hang(dir: f32) -> Self { Ai { mood: Mood::Hang, left: 14.0, dir, ..Default::default() } }
}

impl World {
    pub fn think(&mut self, i: usize, dt: f32) -> Wish {
        let mut a = self.worms[i].ai;
        let mut wish = Wish::default();
        let (x, y, vx, vy, rope, ground, face) = { let w = &self.worms[i]; (w.x, w.y, w.vx, w.vy, w.rope, w.grounded < 0.09, w.face) };
        a.left -= dt; a.fire -= dt; a.wait -= dt; a.glance_at -= dt; a.home_for -= dt;
        if a.glance_at < 0.0 { a.glance_at = self.rng.r(0.5, 2.4); a.glance = (self.rng.r(-1.4, 0.4) * face, self.rng.r(-0.7, 0.5)) }

        // getting nowhere: go somewhere else, then vanish into the soil as a last resort
        let still = self.worms[i].still.2;
        if still > 4.5 && a.mood != Mood::Hang && a.fled == 0 || still > 8.0 && a.fled == 1 || still > 11.5 && a.fled == 2 {
            a.fled += 1; self.flee(&mut a, x, y); wish.drop = true; wish.jump = true;
        }
        if still < 1.0 { a.fled = 0 }
        if still > 15.0 {
            self.puff(x, y, 9.0, 0.3);
            let w = &mut self.worms[i]; w.life = Life::Down(1.0); w.rope.drop(); w.still.2 = 0.0; w.ai = Ai::default();
            return Wish::default();
        }

        a.look -= dt;
        if a.look < 0.0 && self.brawl() && !matches!(a.mood, Mood::Duel | Mood::Hang) {
            a.look = 0.27;
            match self.nearest(i, x, y) {
                Some((k, true)) => { a.mood = Mood::Duel; a.foe = k; a.left = 6.0; a.seen = 0.0; a.blind = 0.0; a.wait = 0.0 }
                Some((k, _)) => { a.home = (self.worms[k].x, self.worms[k].y); a.home_for = 3.0; if a.mood == Mood::Peek || a.mood == Mood::Dig && a.left > 3.0 { a.left = 0.0 } }
                None => {}
            }
        }
        if a.left <= 0.0 || a.mood == Mood::Idle { self.choose(i, &mut a); if rope.on() { wish.drop = true } }
        match a.mood {
            Mood::Idle => {}
            Mood::Peek => { if rope.on() { wish.drop = true } }
            Mood::Walk => {
                wish.mx = a.dir;
                if a.wait < 0.0 { a.wait = self.rng.r(0.6, 2.2); if ground && self.rng.f() < 0.4 { wish.jump = true } }
                // a wide gap ahead is worth a swing
                let gap = !self.terr.solid(x + a.dir * 16.0, y + 14.0) && !self.terr.solid(x + a.dir * 20.0, y + 50.0) && !self.terr.solid(x + a.dir * 40.0, y + 20.0);
                if gap && self.rng.f() < dt * 6.0 { a.mood = Mood::Swing; a.hops = 1 + self.rng.n(4) as i32; a.left = 9.0; a.wait = 0.0; wish.jump = true }
                if x < 24.0 { a.dir = 1.0 } else if x > self.w - 24.0 { a.dir = -1.0 }
            }
            Mood::Dig => {
                let (dx, dy) = (a.tx - x, a.ty - y);
                if hyp(dx, dy) < 18.0 { a.left = 0.0 }
                let (dx, dy) = unit(dx, dy);
                a.turn += dt * 1.7;
                let b = (a.turn.sin() + (a.turn * 0.43 + i as f32).sin()) * 0.45;
                let d = (dx * b.cos() - dy * b.sin(), dx * b.sin() + dy * b.cos());
                // somebody has dug here before: along there as far as it goes the right way, then on through the ground
                let d = match self.tunnel_way(x, y, dx, dy) { Some(q) => { self.along += dt; q } None => d };
                wish.dig = Some(d);
                if d.0.abs() > 0.3 { wish.mx = d.0.signum() * 0.8 }
                // open air between here and there
                if d.1 < -0.3 && ground && !self.terr.solid(x + d.0 * 14.0, y + d.1 * 14.0) {
                    if a.wait < 0.0 { a.wait = 1.4; wish.jump = true }
                } else if d.1 < -0.3 && !ground && !rope.on() && a.wait < 0.9 && a.wait > 0.0 && self.terr.ray(x, y, d.0, d.1, REACH - 40.0).is_some() { wish.throw = Some(d); a.wait = 0.0 }
                if rope.held() { wish.reel = -190.0; if hyp(rope.x - x, rope.y - y) < 34.0 || rope.age > 3.5 { wish.drop = true } }
            }
            Mood::Swing => self.swing(&mut a, &mut wish, (x, y, vx, vy), &rope, ground),
            Mood::Hang => {
                // the first rope: long, slow, no hurry
                if rope.held() {
                    wish.pump = if vx.abs() > 25.0 { vx.signum() * 0.10 } else { 0.0 };
                    if rope.len < 95.0 { wish.reel = 34.0 }
                    if a.left < 2.5 { wish.drop = true; a.left = 0.0 }
                }
            }
            Mood::Duel => self.duel(i, &mut a, &mut wish, (x, y), &rope, dt),
        }
        if !matches!(a.mood, Mood::Duel | Mood::Hang) && a.fire < 0.0 { self.shoot(i, &mut a, &mut wish, x, y) }
        self.worms[i].ai = a;
        wish
    }

    /// How keen they are on the desktop: a shot now and then at first, then more and more.
    pub fn eager(&self) -> f32 { smooth(124.0, 560.0, self.t_scene) }
    /// Something on the desktop worth going for.
    fn prey(&mut self, x: f32, y: f32, near: f32, far: f32) -> Option<(f32, f32)> {
        let mut best = (1e9, None);
        for _ in 0..60 {
            let k = self.rng.f() * 6.283; let d = self.rng.r(near, far);
            let (tx, ty) = (x + k.cos() * d, y + k.sin() * d);
            if tx < 10.0 || ty < self.top + 8.0 || tx > self.w - 10.0 || ty > self.h - 10.0 || !self.terr.written(tx, ty) { continue }
            let s = d * self.rng.r(0.7, 1.3); if s < best.0 { best = (s, Some((tx, ty))) }
        }
        if best.1.is_some() { return best.1 }
        // hardly any left: whichever patch still has some, the near ones first
        let q = terrain::TILE as f32 * terrain::CELL; let mut tile = (1e9, None);
        for k in 0..self.terr.left.len() {
            if self.terr.left[k] == 0 { continue }
            let (cx, cy) = ((k % self.terr.tw) as f32 * q, (k / self.terr.tw) as f32 * q);
            let s = hyp(cx + q * 0.5 - x, cy + q * 0.5 - y) * self.rng.r(0.6, 1.4) + 80.0; if s < tile.0 { tile = (s, Some((cx, cy))) }
        }
        let (cx, cy) = tile.1?;
        for _ in 0..400 { let (tx, ty) = (cx + self.rng.f() * q, cy + self.rng.f() * q); if tx < self.w && ty < self.h && self.terr.written(tx, ty) { return Some((tx, ty)) } }
        None
    }
    /// Rounds and dirt that are not meant for anybody.
    fn shoot(&mut self, i: usize, a: &mut Ai, wish: &mut Wish, x: f32, y: f32) {
        a.fire = 0.6;
        let desk = !self.shot.is_empty(); let calm = self.video && !self.joined;   // beside a video only dirt, and only at the desktop
        if self.t_scene < 124.0 || calm && !desk || self.worms[i].size < 0.9 { return }
        let e = if desk { self.eager() } else { 1.0 };
        let open = self.terr.open(); let need = smooth(0.24, 0.31, open);
        let mut at = None;
        if desk && self.rng.f() < mix(0.8, 0.45, e) {
            let g = if calm || self.rng.f() < 0.5 { Gun::Dirt } else { Gun::M79 };
            let g = if self.has(g) { g } else if calm { return } else if g == Gun::Dirt { Gun::M79 } else { Gun::Dirt };
            if !self.has(g) { return }
            at = self.prey(x, y, 110.0, 430.0);
            wish.gun = Some(g);
            if at.is_some() { a.fire = self.rng.r(4.0, 11.0) * mix(1.0, 0.25, e) }
        } else if need > 0.02 && self.has(Gun::Dirt) {
            // somewhere roomy, against whatever is behind it
            wish.gun = Some(Gun::Dirt);
            let mut best = 0.25;
            for _ in 0..9 {
                let k = self.rng.f() * 6.283; let (dx, dy) = (k.cos(), k.sin());
                let Some(d) = self.terr.ray(x, y, dx, dy, 460.0) else { continue };
                if d < 70.0 { continue }
                let (cx, cy) = (x + dx * (d - 30.0), y + dy * (d - 30.0));
                let room = (0..8).filter(|k| { let g = *k as f32 * 0.785; !self.terr.solid(cx + g.cos() * 26.0, cy + g.sin() * 26.0) }).count() as f32 / 8.0;
                let taken = self.worms.iter().enumerate().any(|(k, o)| k != i && o.player && hyp(o.x - cx, o.y - cy) < 60.0);
                if room > best && !taken { best = room; at = Some((x + dx * d, y + dy * d)) }
            }
            // a few in a row, then a rest; hardly any rest when half the world is gone
            if at.is_some() { a.fire = if self.rng.f() < 0.65 * e { self.rng.r(0.45, 0.7) } else { mix(9.0, 1.0, need) * mix(5.0, 1.0, e) * self.rng.r(0.7, 1.3) } }
        } else {
            if calm || !self.has(Gun::M79) { return }
            wish.gun = Some(Gun::M79);
            let k = self.rng.r(-1.0, 1.0) * 1.3; let s = self.rng.sign();
            if let Some(d) = self.terr.ray(x, y, s * k.cos(), k.sin(), 420.0) { if d > 95.0 { at = Some((x + s * k.cos() * d, y + k.sin() * d)); a.fire = self.rng.r(5.0, 12.0) } }
        }
        let Some((tx, ty)) = at else { return };
        let g = wish.gun.unwrap_or_default();
        if !self.worms[i].ready(g) { a.fire = 0.3; return }
        let Some(q) = self.lob(x, y, tx, ty, false, g) else { return };
        if self.terr.ray(x, y, q.0, q.1, 30.0).is_some() { return }
        wish.aim = Some(q); wish.fire = true;
    }

    /// Sets a worm digging toward a place (for tests).
    pub fn send(&mut self, i: usize, x: f32, y: f32) { let a = &mut self.worms[i].ai; a.mood = Mood::Dig; a.tx = x; a.ty = y; a.left = 1.0; a.fire = 9.0 }
    /// The way along a tunnel that leads nearest to a direction, if there is one within reach.
    fn tunnel_way(&self, x: f32, y: f32, dx: f32, dy: f32) -> Option<(f32, f32)> {
        let mut best = (0.75, None);
        for k in -5..=5 {
            let (s, c) = (k as f32 * 0.24).sin_cos(); let q = (dx * c - dy * s, dx * s + dy * c);
            let mut seen = 1.0f32; for d in [15.0, 24.0, 33.0] { seen = seen.min(self.terr.tunnel(x + q.0 * d, y + q.1 * d)) }
            if seen < 0.12 { continue }
            let v = c + 0.5 + 0.25 * seen; if v > best.0 { best = (v, Some(q)) }
        }
        best.1
    }
    fn flee(&mut self, a: &mut Ai, x: f32, y: f32) {
        a.mood = Mood::Dig; a.left = 6.0; a.wait = 0.0;
        for _ in 0..12 {
            let k = self.rng.f() * 6.283; let d = self.rng.r(120.0, 320.0);
            a.tx = x + k.cos() * d; a.ty = y + k.sin() * d;
            if a.tx > 20.0 && a.ty > self.top + 20.0 && a.tx < self.w - 20.0 && a.ty < self.h - 20.0 && !self.terr.hard(x + k.cos() * 14.0, y + k.sin() * 14.0) { break }
        }
    }

    fn choose(&mut self, i: usize, a: &mut Ai) {
        let (x, y) = (self.worms[i].x, self.worms[i].y);
        // a quarrel is on, and this worm is part of it
        if let Some((p, q, _)) = self.quarrel { if p == i || q == i {
            let foe = if p == i { q } else { p };
            if self.worms[foe].alive() { a.mood = Mood::Duel; a.foe = foe; a.left = self.rng.r(5.0, 9.0); a.seen = 0.0; a.blind = 0.0; a.wait = 0.0; a.gun_t = 0.0; a.dir = (self.worms[foe].x - x).signum(); return }
        } }
        let before = a.mood;
        // somebody plays: mostly straight through the soil to whoever is nearest
        if self.brawl() && self.rng.f() < 0.65 { if let Some((k, _)) = self.nearest(i, x, y) {
            a.mood = Mood::Dig; a.tx = self.worms[k].x; a.ty = self.worms[k].y; a.left = self.rng.r(1.2, 2.6); a.wait = 0.0; return
        } }
        let quiet = self.t_scene < 150.0;
        // a closed world needs diggers, an open one has room to swing
        let open = self.terr.open();
        let need = if quiet { 0.5 } else { clamp((0.24 - open) / 0.09, 0.0, 1.0) };
        let air = self.terr.ray(x, y, 0.0, -1.0, 300.0).map_or(300.0, |d| d);
        if a.home_for <= 0.0 || hyp(a.home.0 - x, a.home.1 - y) < 90.0 {
            a.home_for = self.rng.r(25.0, 60.0);
            // away from where the others are, or are going
            let mut best = -1e9;
            for _ in 0..12 {
                let q = (self.rng.r(0.05, 0.95) * self.w, mix(self.top + 40.0, self.h - 60.0, self.rng.f()));
                let s = self.worms.iter().enumerate().filter(|(k, o)| *k != i && o.shown()).map(|(_, o)| hyp(o.x - q.0, o.y - q.1).min(hyp(o.ai.home.0 - q.0, o.ai.home.1 - q.1))).fold(1200.0, f32::min) - hyp(q.0 - x, q.1 - y) * 0.35 + self.rng.r(0.0, 200.0) + if self.terr.left_at(q.0, q.1) { 400.0 } else { 0.0 };
                if s > best { best = s; a.home = q }
            }
        }
        // there is a desktop left to eat
        if !self.shot.is_empty() && self.t_scene > 90.0 && self.rng.f() < 0.7 {
            let found = self.prey(x, y, 40.0, 420.0).or_else(|| self.prey(x, y, 300.0, self.w * 0.6));
            if let Some((tx, ty)) = found { a.home = (tx, ty); a.home_for = 20.0;
                // over there on the rope, if there is room for it
                if air > 45.0 && (tx - x).abs() > 90.0 && self.rng.f() < 0.5 { a.mood = Mood::Swing; a.dir = (tx - x).signum(); a.left = self.rng.r(4.0, 9.0); a.hops = 2 + self.rng.n(4) as i32; a.wait = 0.0; return }
                a.mood = Mood::Dig; a.tx = tx; a.ty = ty; a.left = self.rng.r(3.5, 8.0); a.wait = 0.0; return }
        }
        // nothing but digging and the rope takes a worm up
        let up = smooth(80.0, 320.0, y - a.home.1);
        a.dir = if x < self.w * 0.06 { 1.0 } else if x > self.w * 0.94 { -1.0 } else if self.rng.f() < 0.75 { (a.home.0 - x).signum() } else { self.rng.sign() };
        let roll = self.rng.f();
        a.wait = self.rng.r(0.0, 0.6);
        let roll = if self.brawl() { 0.16 + roll * 0.84 } else { roll };   // no time to look about
        a.mood = if before != Mood::Peek && roll < 0.16 { Mood::Peek }
            else if roll < 0.16 + 0.26 * (1.0 - need * 0.5) * (1.0 - 0.7 * up) { Mood::Walk }
            else if air > 45.0 && roll < 0.86 - 0.2 * need { Mood::Swing }
            else { Mood::Dig };
        match a.mood {
            Mood::Peek => a.left = self.rng.r(1.2, 3.8),
            Mood::Walk => a.left = self.rng.r(2.0, 5.5),
            Mood::Swing => { a.left = self.rng.r(5.0, 11.0); a.hops = 2 + self.rng.n(4) as i32 }
            _ => {
                a.left = self.rng.r(3.0, 7.0) * mix(0.8, 1.8, need);
                // somewhere soft and closed, not too far, or beside a stone
                let mut best = -1e9;
                for _ in 0..14 {
                    let k = self.rng.f() * 6.283; let d = self.rng.r(110.0, 520.0);
                    let (tx, ty) = (clamp(x + k.cos() * d, 24.0, self.w - 24.0), clamp(y + k.sin() * d * 0.6, self.top + 24.0, self.h - 18.0));
                    if self.terr.hard(tx, ty) { continue }
                    let s = self.rng.f() * 0.8 + if self.terr.solid(tx, ty) { 1.0 } else if self.terr.tunnel(tx, ty) > 0.2 { 1.25 } else { 0.0 } - self.terr.stony(tx, ty) * 0.7 - if self.terr.hard((x + tx) * 0.5, (y + ty) * 0.5) { 2.0 } else { 0.0 }
                        + (hyp(a.home.0 - x, a.home.1 - y) - hyp(a.home.0 - tx, a.home.1 - ty)) / 260.0;
                    if s > best { best = s; a.tx = tx; a.ty = ty }
                }
                a.mood = Mood::Dig;
            }
        }
    }

    /// Hook on up ahead, ride the arc, let go on the way up, hook on again.
    fn swing(&mut self, a: &mut Ai, wish: &mut Wish, (x, y, vx, vy): (f32, f32, f32, f32), rope: &Rope, ground: bool) {
        if rope.held() {
            wish.pump = if vx.abs() > 30.0 { vx.signum() } else { a.dir };
            let d = hyp(rope.x - x, rope.y - y).max(1.0);
            let lean = (x - rope.x) / d * a.dir;   // -1 behind the hook .. 1 past it
            if ground || !self.terr.solid(x, y + 6.0) && self.terr.solid(x, y + 22.0) { wish.reel = -210.0 } else if rope.len > 230.0 { wish.reel = -90.0 }
            if lean > 0.55 && vy < 0.0 && vx * a.dir > 40.0 || rope.age > 4.0 || lean > 0.9 {
                wish.drop = true; a.hops -= 1; a.wait = self.rng.r(0.14, 0.34);
                if a.hops <= 0 { a.left = 0.4 }
            }
            return;
        }
        if rope.on() { return }
        wish.mx = a.dir;
        if x < 50.0 { a.dir = 1.0 } else if x > self.w - 50.0 { a.dir = -1.0 }
        if a.wait > 0.0 || a.hops <= 0 { return }
        // the best hold: well ahead, well above, some way off
        let mut best: (f32, (f32, f32)) = (0.0, (0.0, 0.0));
        for k in 0..7 {
            let ang = 0.45 + k as f32 * 0.15 + self.rng.r(-0.05, 0.05);
            let d = (ang.cos() * a.dir, -ang.sin());
            if let Some(l) = self.terr.ray(x, y, d.0, d.1, REACH - 25.0) { if l > 55.0 { let s = l.min(260.0) * (1.0 - (ang - 0.85).abs() * 0.5); if s > best.0 { best = (s, d) } } }
        }
        if best.0 > 0.0 { wish.throw = Some(best.1) }
        else if ground { wish.jump = true; a.wait = 0.5; if self.rng.f() < 0.35 { a.dir = -a.dir; a.hops -= 1; if a.hops <= 0 { a.left = 0.0 } } }
        else { a.wait = 0.12 }
    }

    /// Somebody plays, so they fight: everyone goes for whoever is nearest, as in the earlier game.
    fn brawl(&self) -> bool { self.steered(0) && self.t_scene >= 124.0 }
    fn sees(&self, x: f32, y: f32, o: &Worm) -> bool {
        let (dx, dy) = (o.x - x, o.y - y); let d = hyp(dx, dy);
        d < 420.0 * K && { let (a, b) = unit(dx, dy); self.terr.ray(x, y, a, b, d - o.r()).is_none() }
    }
    /// The nearest to go for, one in sight before the others; and whether it is in sight.
    fn nearest(&self, i: usize, x: f32, y: f32) -> Option<(usize, bool)> {
        let mut best = (1e9, None);
        for (k, o) in self.worms.iter().enumerate() {
            if k == i || !o.alive() || o.spare > 0.0 { continue }
            let clear = self.sees(x, y, o); let d = hyp(o.x - x, o.y - y) + if clear { 0.0 } else { 400.0 * K };
            if d < best.0 { best = (d, Some((k, clear))) }
        }
        best.1
    }

    /// Face somebody: the right gun for how far off they are, a moment to take aim,
    /// a hand that is not quite steady, and never standing still.
    #[allow(clippy::too_many_arguments)]
    fn duel(&mut self, i: usize, a: &mut Ai, wish: &mut Wish, (x, y): (f32, f32), rope: &Rope, dt: f32) {
        let brawl = self.brawl();
        let f = &self.worms[a.foe];
        if !f.alive() || !brawl && self.quarrel.is_none() { a.left = 0.0; return }
        let (dx, dy, fvx, fvy) = (f.x - x, f.y - y, f.vx, f.vy); let d = hyp(dx, dy);
        let clear = self.sees(x, y, f);
        if clear { a.seen += dt; a.blind = 0.0 } else { a.seen = 0.0; a.blind += dt; if a.blind > 2.2 && brawl { a.left = a.left.min(0.0); return } }
        a.err_t -= dt; a.gun_t -= dt; a.hold -= dt;
        if a.err_t < 0.0 { a.err_t = 0.55; a.err = self.rng.r(-0.09, 0.09) }
        let me = &self.worms[i];
        if a.gun_t < 0.0 || me.load[a.gun as usize] > 0.0 && a.gun_t < 1.3 {
            a.gun_t = self.rng.r(2.2, 4.9);
            // before the earth is in, with nobody playing, only the one it began with
            let pick: &[Gun] = if !self.joined && !self.shot.is_empty() { &[Gun::M79] }
                else if d < 60.0 * K { &[Gun::Chain] } else { &[Gun::Chain, Gun::M79] };
            let on: Vec<Gun> = pick.iter().copied().filter(|g| self.has(*g)).collect();
            let pick = if on.is_empty() { vec![self.arm(Gun::M79)] } else { on };
            let k = self.rng.n(pick.len());
            a.gun = (0..pick.len()).map(|n| pick[(k + n) % pick.len()]).find(|g| self.worms[i].load[*g as usize] <= 0.0).unwrap_or(pick[k]);
        }
        wish.gun = Some(a.gun);
        let t = d / speed(a.gun);
        let want = (dy + fvy * t * 0.35 - 0.5 * fall(a.gun) * t * t).atan2(dx + fvx * t * 0.7) + a.err;
        let now = self.worms[i].aim; let now = now.1.atan2(now.0);
        let off = (want - now + 9.4248).rem_euclid(6.2832) - 3.1416;
        let turn = now + clamp(off, -5.4 * dt, 5.4 * dt);
        wish.aim = Some((turn.cos(), turn.sin()));
        // not into the wall in front of its own nose
        let near = a.gun == Gun::M79 && (d < 45.0 * K || self.terr.ray(x, y, turn.cos(), turn.sin(), 40.0 * K).is_some());
        wish.fire = a.seen > 0.4 && off.abs() < 0.16 && !near && self.may_throw(i, a.foe);
        // dance about
        if a.wait < 0.0 {
            a.wait = self.rng.r(0.4, 1.3);
            a.dir = if d > 130.0 * K { dx.signum() } else if d < 45.0 * K { -dx.signum() } else { self.rng.n(3) as f32 - 1.0 };
            if self.rng.f() < 0.45 { a.hold = 0.13 }
            if d > 90.0 * K && !rope.on() && self.rng.f() < 0.25 { let s = if a.dir == 0.0 { dx.signum() } else { a.dir }; if self.terr.ray(x, y, s * 0.6, -0.8, REACH - 30.0).is_some_and(|l| l > 60.0) { wish.throw = Some((s * 0.6, -0.8)) } }
        }
        wish.mx = a.dir;
        if a.hold > 0.0 { wish.jump = true }
        if !clear { wish.dig = Some(unit(dx, dy)); if wish.mx == 0.0 { wish.mx = dx.signum() } }
        if rope.held() { wish.reel = -REEL; if rope.age > 0.9 { wish.drop = true } }
    }
    /// Computer guns: not before the arena opens, not over a video unless someone plays, not at a newcomer.
    fn may_throw(&self, i: usize, foe: usize) -> bool {
        self.t_scene >= 124.0 && (!self.video || self.joined) && self.worms[foe].spare <= 0.0 && self.worms[i].size > 0.9
    }
    /// Quiet stretches, then two worms near each other fall out for a while.
    pub fn quarrels(&mut self, dt: f32) {
        if let Some((p, q, left)) = &mut self.quarrel {
            *left -= dt;
            if *left > 0.0 && self.worms[*p].alive() && self.worms[*q].alive() { return }
            self.quarrel = None; self.calm = self.rng.r(5.0, 18.0);
            return;
        }
        if self.brawl() { self.calm = self.calm.max(4.0); return }
        self.calm -= dt;
        if self.calm > 0.0 || !self.tune.fights || self.t_scene < 124.0 || (self.video && !self.joined) { return }
        self.calm = 2.0;
        let mut best = (900.0, 0, 0);
        for i in 0..self.worms.len() { for j in 0..self.worms.len() {
            let (a, b) = (&self.worms[i], &self.worms[j]);
            if i == j || !a.alive() || !b.alive() || a.player || b.spare > 0.0 { continue }
            let d = hyp(a.x - b.x, a.y - b.y) * self.rng.r(0.7, 1.3);
            if d < best.0 { best = (d, i, j) }
        } }
        if best.0 < 900.0 {
            self.quarrel = Some((best.1, best.2, self.rng.r(9.0, 20.0)));
            for k in [best.1, best.2] { if !self.worms[k].player { self.worms[k].ai.left = 0.0 } }
        }
    }
}

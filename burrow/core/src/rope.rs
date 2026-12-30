//! The swing rope: a thrown hook that sticks to soil, stone, worms, video
//! holes and the rim of the screen; then, as in the earlier game, a soft spring a good deal
//! shorter than the throw, so it hauls you up as it bites. It only pulls, and it
//! does not slow the swing.
use crate::{guns::{A, K, V}, terrain::Terrain, util::*, worms::Worm, World};

pub const REACH: f32 = 250.0 * K;
const THROW: f32 = 11.0 * V;
pub const REEL: f32 = 2.4 * V;
pub const STIFF: f32 = 0.012 * A / K;
const DAMP: f32 = 0.12 * A / V;    // along the rope only, and only against stretching
const PULL: f32 = 0.55 * A;
pub const SHORT: f32 = 12.0 * K;
const TAUT: f32 = 0.65;

#[derive(Clone, Copy, Default, PartialEq)]
pub enum Hook { #[default] None, Fly, Held }
#[derive(Clone, Copy, Default)]
pub struct Rope { pub hook: Hook, pub x: f32, pub y: f32, pub vx: f32, pub vy: f32, pub len: f32, pub on: Option<usize>, pub age: f32 }
impl Rope {
    pub fn on(&self) -> bool { self.hook != Hook::None }
    pub fn held(&self) -> bool { self.hook == Hook::Held }
    pub fn drop(&mut self) { self.hook = Hook::None; self.on = None }
    pub fn throw(&mut self, x: f32, y: f32, d: (f32, f32), vx: f32, vy: f32) {
        let (dx, dy) = unit(d.0, d.1);
        *self = Rope { hook: Hook::Fly, x, y, vx: dx * THROW + vx * 0.5, vy: dy * THROW + vy * 0.5, len: 0.0, on: None, age: 0.0 };
    }
    /// Unit vector along the swing, square to the rope.
    pub fn across(&self, x: f32, y: f32) -> (f32, f32) { let (dx, dy) = unit(self.x - x, self.y - y); (-dy, dx) }
    pub fn gone(&self, t: &Terrain) -> bool {
        self.on.is_none() && ![(0.0, 0.0), (3.0, 0.0), (-3.0, 0.0), (0.0, 3.0), (0.0, -3.0)].iter().any(|(a, b)| t.solid(self.x + a, self.y + b))
    }
}
impl World {
    pub fn pull(&mut self, i: usize, w: &mut Worm, h: f32) {
        let r = &mut w.rope;
        r.age += h;
        match r.hook {
            Hook::None => {}
            Hook::Fly => {
                let n = (hyp(r.vx, r.vy) * h / 3.0).ceil().max(1.0);
                for _ in 0..n as i32 {
                    r.x += r.vx * h / n; r.y += r.vy * h / n;
                    let worm = self.worms.iter().enumerate().position(|(k, o)| k != i && o.alive() && o.size > 0.9 && hyp(o.x - r.x, o.y - r.y) < o.r() + 3.0);
                    if worm.is_some() || self.terr.solid(r.x, r.y) {
                        r.hook = Hook::Held; r.on = worm; r.age = 0.0;
                        // the first one ever just hangs there
                        let taut = if w.ai.mood == crate::ai::Mood::Hang { 0.94 } else { TAUT };
                        r.len = (hyp(r.x - w.x, r.y - w.y) * taut).max(14.0 * K);
                        break;
                    }
                }
                if r.hook == Hook::Fly && hyp(r.x - w.x, r.y - w.y) > REACH { r.drop() }
            }
            Hook::Held => {
                if let Some(k) = r.on { let o = &self.worms[k]; if !o.alive() { r.drop(); return } r.x = o.x; r.y = o.y }
                if r.gone(&self.terr) { r.drop(); return }
                r.len = clamp(r.len + w.wish.reel * h, SHORT, REACH);
                let (dx, dy) = (r.x - w.x, r.y - w.y);
                let d = hyp(dx, dy);
                if d > REACH * 1.35 { r.drop(); return }
                if d <= r.len || d < 1.0 { return }
                let (dx, dy) = (dx / d, dy / d);
                let out = -(w.vx * dx + w.vy * dy);
                let f = ((d - r.len) * STIFF + out.max(0.0) * DAMP).min(PULL) * h;
                w.vx += dx * f; w.vy += dy * f;
                if let Some(k) = r.on { let o = &mut self.worms[k]; o.vx -= dx * f * 0.6; o.vy -= dy * f * 0.6 }
            }
        }
    }
}

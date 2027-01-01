//! Burrow: worms take over the desktop, slowly, and then go on forever.
//! All rules live here; the C ABI at the end is what the QML module calls.
//!   contrast  reads the desktop      terrain  cells, digging, craters
//!   heal      how the world returns  director the quiet start
//!   worms rope guns ai play          bits     what is loose: crumbs, fire, blood
//!                                    draw     everything that is not dirt
// Lengths are logical px, times are seconds; a cell is 2 px.
pub mod util; pub mod contrast; pub mod terrain; pub mod heal; pub mod worms; pub mod rope; pub mod guns; pub mod bits; pub mod ai; pub mod play; pub mod director; pub mod draw;
use std::panic::{catch_unwind, AssertUnwindSafe};
use {draw::Vertex, util::*, worms::*};

const STEP: f32 = 1.0 / 120.0;

#[repr(C)] pub struct BwInit { pub cw: u32, pub ch: u32, pub w: f32, pub h: f32, pub shot: *const u8, pub plain: *const u8, pub fog: *const u8, pub holes: *const f32, pub n_holes: u32, pub top: f32, pub seed: u32, pub speed: f32 }
#[repr(C)] #[derive(Clone, Copy)] pub struct BwFrame { pub dt: f32, pub elapsed: f32, pub veil: f32, pub interactive: u8, pub play: u8, pub video: u8, pub pad: u8 }

/// What the applet sets on Burrow's page. The defaults are how it always was.
#[derive(Clone, Copy)] pub struct Tune { pub gore: f32, pub eyes: bool, pub guns: u8, pub fights: bool }
impl Default for Tune { fn default() -> Self { Tune { gore: 1.0, eyes: true, guns: 0b111, fights: true } } }

pub struct World {
    pub tune: Tune,
    pub w: f32, pub h: f32, pub top: f32, speed: f32,
    pub terr: terrain::Terrain, heal: heal::Heal, noise: Noise, rng: Rng,
    /// The desktop as it was; dropped for good once the earth has covered it.
    shot: Vec<u8>, fog: Vec<u8>,
    pub edges: Vec<contrast::Edge>,
    pub worms: Vec<Worm>, leads: Vec<director::Lead>, pub shots: Vec<guns::Shot>, pub bits: Vec<bits::Bit>, pub players: [play::Player; 1],
    pub dir: director::Director, pub bulges: [f32; 16],
    /// Own clock in real seconds, and the takeover's (seconds at speed 4).
    pub now: f64, pub t_scene: f32, owed: f32, stay_at: f64,
    pub play: bool, pub interactive: bool, pub video: bool, pub joined: bool,
    quarrel: Option<(usize, usize, f32)>, calm: f32,
    pub kills: u32, pub thrown: u32, pub clods: u32, pub piled: u64, pub blasts: u32, pub ropes: u32, pub dug: u32, pub stuck: u32,
    /// Seconds worms have spent going along tunnels already there.
    pub along: f32,
    pub layers: [Vec<Vertex>; 2], failed: bool,
}

impl World {
    #[allow(clippy::too_many_arguments)]
    pub fn new(cw: usize, ch: usize, w: f32, h: f32, shot: &[u8], fog: &[u8], holes: &[[f32; 4]], top: f32, seed: u32, speed: f32) -> World {
        let mut rng = Rng::new(seed);
        let noise = Noise::new(&mut rng);
        let mut relief = contrast::read(shot, cw, ch, (top / terrain::CELL).max(0.0) as usize, &noise);
        let terr = terrain::Terrain::new(cw, ch, &mut relief, holes);
        let n = clamp((4.0 + (w * h - 1.6e6) / 3.35e6 * 2.0).round(), 3.0, 8.0) as usize;
        World { tune: Tune::default(), w, h, top, speed: if speed > 0.0 { speed } else { 4.0 }, heal: heal::Heal::new(), terr, noise, rng, shot: shot.to_vec(), fog: fog.to_vec(), edges: relief.edges,
            worms: (0..n).map(|_| Worm::new()).collect(), leads: vec![Default::default(); n], shots: vec![], bits: vec![], players: Default::default(), dir: Default::default(), bulges: [0.0; 16],
            now: 0.0, t_scene: 0.0, owed: 0.0, stay_at: 0.0, play: false, interactive: false, video: false, joined: false, quarrel: None, calm: 6.0,
            kills: 0, thrown: 0, clods: 0, piled: 0, blasts: 0, ropes: 0, dug: 0, stuck: 0, along: 0.0, layers: [vec![], vec![]], failed: false }
    }

    /// Before the first step. What: 0 how many worms (0: as many as fit the screen),
    /// 1 blood (0 none, 1 subtle, 2 plenty), 2 eyes left behind, 3 the guns (a bit each,
    /// Gun's order), 4 whether the computer's worms fight each other.
    pub fn tune(&mut self, what: u8, v: f32) {
        if !v.is_finite() { return }
        match what {
            0 => if v >= 1.0 && self.now == 0.0 { let n = (v as usize).clamp(1, 16); self.worms = (0..n).map(|_| Worm::new()).collect(); self.leads = vec![Default::default(); n] },
            1 => self.tune.gore = clamp(v, 0.0, 2.0),
            2 => self.tune.eyes = v > 0.5,
            3 => if v as u8 & 0b111 != 0 { self.tune.guns = v as u8 & 0b111; self.players[0].gun = self.arm(self.players[0].gun); },
            4 => self.tune.fights = v > 0.5,
            _ => {}
        }
    }
    pub fn has(&self, g: guns::Gun) -> bool { self.tune.guns >> g as u8 & 1 != 0 }
    /// That gun, or the first one that is switched on.
    pub fn arm(&self, g: guns::Gun) -> guns::Gun { if self.has(g) { g } else { guns::ALL.into_iter().find(|g| self.has(*g)).unwrap_or(g) } }

    pub fn step(&mut self, f: &BwFrame) {
        let real = if f.dt.is_finite() { clamp(f.dt, 0.0, 0.1) } else { 0.0 };
        // The speed setting moves only t_scene, by which worms turn up and get keener:
        // whatever walks, swings, digs or flies keeps to real time.
        let dt = real;
        if f.elapsed.is_finite() { self.t_scene = f.elapsed * self.speed / 4.0 }
        self.play = f.play != 0; self.interactive = f.interactive != 0; self.video = f.video != 0;
        self.now += dt as f64;
        self.terr.now = (self.now as u64 & 0xffff) as u16;
        self.tick_players(real);
        self.direct(dt);
        self.quarrels(dt);

        for i in 0..self.worms.len() {
            self.worms[i].player = self.steered(i);
            self.worms[i].spare = (self.worms[i].spare - real).max(0.0);
            if let Life::Down(left) = self.worms[i].life {
                if left > dt { self.worms[i].life = Life::Down(left - dt) }
                else { let (x, y) = self.den(i); let g = self.worms[i].grown; self.dig_out(i, x, y, g) }
            }
            if self.worms[i].alive() { let wish = if self.worms[i].player { self.orders() } else { self.think(i, dt) }; self.worms[i].wish = wish; self.worms[i].gun = self.arm(self.worms[i].gun) }
        }
        self.owed += dt;
        while self.owed >= STEP {
            self.owed -= STEP;
            for i in 0..self.worms.len() {
                self.worms[i].from = (self.worms[i].x, self.worms[i].y);
                if self.worms[i].alive() { self.move_worm(i, STEP) }
                // one-off wishes are spent by the first step
                let q = &mut self.worms[i].wish; q.jump = false; q.throw = None; q.drop = false; q.hop = false; q.refill = false; q.fire = false;
            }
            self.move_shots(STEP);
        }
        for i in 0..self.worms.len() { if self.worms[i].shown() { self.watch(i, dt) } }
        // Frames and steps do not fall together. Bodies trail and are drawn from where the head
        // is at this moment, between the last two steps; the rules go on from where it really is.
        let real_at: Vec<(f32, f32)> = self.worms.iter().map(|w| (w.x, w.y)).collect();
        let u = clamp(self.owed / STEP, 0.0, 1.0);
        for w in &mut self.worms { if w.alive() && hyp(w.x - w.from.0, w.y - w.from.1) < 20.0 { w.x = mix(w.from.0, w.x, u); w.y = mix(w.from.1, w.y, u) } }
        for i in 0..self.worms.len() { if self.worms[i].shown() { self.trail(i, dt) } }
        self.move_bits(dt);

        // nothing closes in around whoever is there, or along a rope
        if self.now > self.stay_at {
            self.stay_at = self.now + 0.3;
            for i in 0..self.worms.len() {
                if !self.worms[i].shown() { continue }
                let (x, y, rope) = { let w = &self.worms[i]; (w.x, w.y, w.rope) };
                let r = self.rng.r(16.0, 32.0); self.terr.stay(x, y, r);
                if rope.held() { let d = hyp(rope.x - x, rope.y - y); let n = (d / 6.0) as i32; for k in 0..=n { let u = k as f32 / n.max(1) as f32; self.terr.stay(mix(x, rope.x, u), mix(y, rope.y, u), 5.0) } }
            }
        }
        let mut keep: Vec<heal::Keep> = Vec::with_capacity(32);
        for w in &self.worms { if w.shown() { keep.push((w.x / 2.0, w.y / 2.0, 9.0)); keep.push((w.body[NODES - 1].0 / 2.0, w.body[NODES - 1].1 / 2.0, 6.0)); if w.rope.held() { keep.push((w.rope.x / 2.0, w.rope.y / 2.0, 6.0)) } } }
        for g in &self.shots { if g.k == guns::Shell::Bullet { continue } keep.push((g.x / 2.0, g.y / 2.0, 6.0)) }
        let mut crumbs = vec![];
        let folk: Vec<(f32, f32)> = self.worms.iter().filter(|w| w.shown()).map(|w| (w.x, w.y)).collect();
        self.heal.step(&mut self.terr, &self.noise, &mut self.rng, self.now, dt, &keep, &folk, &mut crumbs);
        for (x, y) in crumbs { self.crumble(x, y, 0.0, 0.0, 0.8) }
        if !self.shot.is_empty() && self.terr.bare.iter().all(|e| *e == 0) { self.shot = vec![] }
        self.tint(dt);
        self.draw();
        for (w, at) in self.worms.iter_mut().zip(real_at) { (w.x, w.y) = at }
    }
    /// Keeps track of where a worm last got anywhere.
    fn watch(&mut self, i: usize, dt: f32) {
        let w = &mut self.worms[i];
        if hyp(w.x - w.still.0, w.y - w.still.1) > 24.0 || w.player || w.life == Life::Crawl { w.still = (w.x, w.y, 0.0) } else { let was = w.still.2; w.still.2 += dt; if was < 20.0 && w.still.2 >= 20.0 { self.stuck += 1 } }
    }

    pub fn stats(&self) -> String {
        let low = if self.bulges[3] > 0.0 { Some((self.bulges[0], self.bulges[1])) } else { self.dir.hole };
        let at: Vec<String> = low.iter().map(|q| format!("({:.0},{:.0})", q.0, q.1)).chain(self.worms.iter().filter(|w| w.shown()).map(|w| format!("{:.0},{:.0}", w.x, w.y))).collect();
        format!("T={:.0} desktop={:.1}% open={:.1}% healed={} along={:.0}s worms={}/{} kills={} grenades={} clods={} piled={} ropes={} stuck={} players={} at {}", self.t_scene, self.terr.bare() * 100.0, self.terr.open() * 100.0, self.terr.healed, self.along,
            self.worms.iter().filter(|w| w.shown()).count(), self.worms.len(), self.kills, self.thrown, self.clods, self.piled, self.ropes, self.stuck, self.steered(0) as u8, at.join(" "))
    }
}

fn guard<R>(w: *mut World, d: R, f: impl FnOnce(&mut World) -> R) -> R {
    let Some(w) = (unsafe { w.as_mut() }) else { return d };
    if w.failed { return d }
    match catch_unwind(AssertUnwindSafe(|| f(w))) { Ok(r) => r, Err(_) => { w.failed = true; d } }
}
/// # Safety
/// The pointers in `q` must hold what their sizes say: cw*ch*3 bytes each, 4*n_holes floats.
#[no_mangle] pub unsafe extern "C" fn bw_new(q: *const BwInit) -> *mut World {
    let Some(q) = q.as_ref() else { return std::ptr::null_mut() };
    if q.shot.is_null() || q.fog.is_null() || q.cw < 32 || q.ch < 32 || !(q.w > 0.0 && q.h > 0.0) { return std::ptr::null_mut() }
    let (cw, ch) = (q.cw as usize, q.ch as usize);
    let (shot, fog) = (std::slice::from_raw_parts(q.shot, cw * ch * 3), std::slice::from_raw_parts(q.fog, cw * ch * 3));
    let holes: Vec<[f32; 4]> = if q.holes.is_null() { vec![] } else { std::slice::from_raw_parts(q.holes, q.n_holes as usize * 4).chunks_exact(4).map(|c| [c[0], c[1], c[2], c[3]]).collect() };
    catch_unwind(|| Box::into_raw(Box::new(World::new(cw, ch, q.w, q.h, shot, fog, &holes, q.top, q.seed, q.speed)))).unwrap_or(std::ptr::null_mut())
}
/// # Safety
/// `w` came from bw_new and is not used again.
#[no_mangle] pub unsafe extern "C" fn bw_free(w: *mut World) { if !w.is_null() { let w = Box::from_raw(w); let _ = catch_unwind(AssertUnwindSafe(|| drop(w))); } }
#[no_mangle] pub extern "C" fn bw_tune(w: *mut World, what: u8, value: f32) { guard(w, (), |w| w.tune(what, value)) }
/// # Safety
/// `f` points to a frame.
#[no_mangle] pub unsafe extern "C" fn bw_step(w: *mut World, f: *const BwFrame) { if let Some(f) = f.as_ref() { guard(w, (), |w| w.step(f)) } }
#[no_mangle] pub extern "C" fn bw_pointer(w: *mut World, x: f32, y: f32) { guard(w, (), |w| w.pointer(x, y)) }
#[no_mangle] pub extern "C" fn bw_pointer_gone(w: *mut World) { guard(w, (), |w| w.pointer_gone()) }
#[no_mangle] pub extern "C" fn bw_button(w: *mut World, button: u8, down: u8, x: f32, y: f32) { guard(w, (), |w| w.button(button, down != 0, x, y)) }
#[no_mangle] pub extern "C" fn bw_key(w: *mut World, action: u8, down: u8) { guard(w, (), |w| w.key(action, down != 0)) }
/// What the panel at the bottom shows, 8 numbers: whether anybody is at it, which gun, how
/// full each of the three is (below 0: loading, and how far), where the worm is, and
/// whether they aim with the arrow keys.
/// # Safety
/// `out` has room for 8 numbers.
#[no_mangle] pub unsafe extern "C" fn bw_panel(w: *mut World, out: *mut f32) {
    if out.is_null() { return }
    let v = guard(w, [0.0; 8], |w| w.panel()); std::ptr::copy_nonoverlapping(v.as_ptr(), out, 8)
}
/// Nothing of the desktop is left.
#[no_mangle] pub extern "C" fn bw_covered(w: *mut World) -> bool { guard(w, false, |w| w.shot.is_empty()) }
#[no_mangle] pub extern "C" fn bw_pixels(w: *mut World) -> *const u8 { guard(w, std::ptr::null(), |w| w.terr.px.as_ptr()) }
#[no_mangle] pub extern "C" fn bw_take_dirty(w: *mut World, tile: u32) -> bool { guard(w, false, |w| w.terr.dirty.get_mut(tile as usize).is_some_and(std::mem::take)) }
/// # Safety
/// `n` points to a u32.
#[no_mangle] pub unsafe extern "C" fn bw_verts(w: *mut World, layer: u32, n: *mut u32) -> *const Vertex {
    if n.is_null() { return std::ptr::null() }
    *n = 0;
    guard(w, std::ptr::null(), |w| { let v = &w.layers[(layer as usize).min(1)]; unsafe { *n = v.len() as u32 }; v.as_ptr() })
}
#[no_mangle] pub extern "C" fn bw_bulges(w: *mut World) -> *const f32 { guard(w, std::ptr::null(), |w| w.bulges.as_ptr()) }
/// # Safety
/// `buf` has room for `cap` bytes.
#[no_mangle] pub unsafe extern "C" fn bw_stats(w: *mut World, buf: *mut u8, cap: u32) -> u32 {
    if buf.is_null() || cap == 0 { return 0 }
    guard(w, 0, |w| { let s = w.stats(); let n = s.len().min(cap as usize - 1); unsafe { std::ptr::copy_nonoverlapping(s.as_ptr(), buf, n); *buf.add(n) = 0 }; n as u32 })
}
/// # Safety
/// `w` is null or came from bw_new.
#[no_mangle] pub unsafe extern "C" fn bw_failed(w: *mut World) -> bool { w.as_ref().is_none_or(|w| w.failed) }

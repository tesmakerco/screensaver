//! The ground: one RGBA cell per 2 px (solidity, earth, hardness, and
//! 255 less how plainly a worm has dug along here), kept in
//! tiles of 128 so only what changed is uploaded.
use crate::{contrast::Relief, util::*};

pub const TILE: usize = 128;
pub const CELL: f32 = 2.0;
pub const BLOCK: u8 = 1;   // part of a video hole: never dug, never drawn over
pub const SHAPE: u8 = 2;   // stands out on the untouched desktop
pub const TRACK: f32 = 220.0; // a tunnel mark at its plainest
pub const PEND: u8 = 4;    // healed soil whose stone has not grown back yet

const AROUND: [(i32, i32); 16] = [(4, 0), (4, 2), (3, 3), (2, 4), (0, 4), (-2, 4), (-3, 3), (-4, 2), (-4, 0), (-4, -2), (-3, -3), (-2, -4), (0, -4), (2, -4), (3, -3), (4, -2)];

pub struct Terrain {
    pub w: usize, pub h: usize, pub tw: usize, pub th: usize,
    pub px: Vec<u8>, pub flags: Vec<u8>,
    /// Second (wrapping) a cell was last dug or passed by.
    pub stamp: Vec<u16>, pub now: u16,
    pub stone: Vec<u8>,
    pub dirty: Vec<bool>,
    /// Per tile, at its last pass: open cells, those of them in earth, cells that are still
    /// desktop, and those of them that stand out; then touched since, and stone to come.
    pub air: Vec<u32>, pub pit: Vec<u32>, pub bare: Vec<u32>, pub left: Vec<u32>, pub woke: Vec<bool>, pub pend: Vec<bool>,
    /// Per tile: there are tunnel marks in its earth, which wear off.
    pub marked: Vec<bool>,
    pub cells: f32, pub healed: u64,
}

impl Terrain {
    pub fn new(w: usize, h: usize, relief: &mut Relief, holes: &[[f32; 4]]) -> Self {
        let (tw, th, n) = (w.div_ceil(TILE), h.div_ceil(TILE), w * h);
        let mut px = vec![255u8; n * 4];
        let mut flags = vec![0u8; n];
        let stone = std::mem::take(&mut relief.stone);
        for i in 0..n { px[i * 4 + 1] = 0; px[i * 4 + 2] = stone[i]; if relief.shape[i] { flags[i] = SHAPE } }
        for q in holes {
            let (x0, y0) = ((q[0] / CELL).floor().max(0.0) as usize, (q[1] / CELL).floor().max(0.0) as usize);
            let (x1, y1) = ((((q[0] + q[2]) / CELL).ceil().max(0.0) as usize).min(w), (((q[1] + q[3]) / CELL).ceil().max(0.0) as usize).min(h));
            for y in y0..y1 { for x in x0..x1 { flags[y * w + x] = BLOCK } }
        }
        let cells = flags.iter().filter(|f| **f & BLOCK == 0).count().max(1) as f32;
        Terrain { w, h, tw, th, px, flags, stamp: vec![0; n], now: 0, stone,
            dirty: vec![true; tw * th], air: vec![0; tw * th], pit: vec![0; tw * th], bare: vec![u32::MAX / 4096; tw * th], left: vec![0; tw * th], woke: vec![true; tw * th], pend: vec![false; tw * th], marked: vec![false; tw * th], cells, healed: 0 }
    }
    pub fn open(&self) -> f32 { self.air.iter().map(|a| *a as u64).sum::<u64>() as f32 / self.cells }
    /// Share of the screen that is still desktop, and share of the earth that is dug.
    pub fn bare(&self) -> f32 { (self.bare.iter().map(|a| *a as u64).sum::<u64>() as f32 / self.cells).min(1.0) }
    pub fn dug(&self) -> f32 { self.pit.iter().map(|a| *a as u64).sum::<u64>() as f32 / (self.cells * (1.0 - self.bare())).max(1.0) }
    /// Until earth arrives, plain desktop is open to worms and only what stands out holds them.
    #[inline] pub fn firm(&self, i: usize) -> bool { self.px[i * 4] >= 128 && (self.px[i * 4 + 1] >= 128 || self.flags[i] != 0) }
    #[inline] pub fn solid(&self, x: f32, y: f32) -> bool {
        let (cx, cy) = ((x / CELL).floor(), (y / CELL).floor());
        if !(cx >= 0.0 && cy >= 0.0 && cx < self.w as f32 && cy < self.h as f32) { return true }
        self.firm(cy as usize * self.w + cx as usize)
    }
    /// Screen rim or video hole.
    pub fn hard(&self, x: f32, y: f32) -> bool {
        let (cx, cy) = ((x / CELL).floor(), (y / CELL).floor());
        if !(cx >= 0.0 && cy >= 0.0 && cx < self.w as f32 && cy < self.h as f32) { return true }
        self.flags[cy as usize * self.w + cx as usize] & BLOCK != 0
    }
    pub fn idx(&self, x: f32, y: f32) -> usize {
        clamp(y / CELL, 0.0, (self.h - 1) as f32) as usize * self.w + clamp(x / CELL, 0.0, (self.w - 1) as f32) as usize
    }
    /// Part of the desktop that stands out and is still there.
    pub fn written(&self, x: f32, y: f32) -> bool { let i = self.idx(x, y); self.flags[i] & SHAPE != 0 && self.px[i * 4 + 1] < 128 && self.px[i * 4] >= 128 }
    /// Is anything like that left thereabouts?
    pub fn left_at(&self, x: f32, y: f32) -> bool { let q = TILE as f32 * CELL; self.left[(clamp(y / q, 0.0, (self.th - 1) as f32)) as usize * self.tw + clamp(x / q, 0.0, (self.tw - 1) as f32) as usize] > 0 }
    pub fn earth(&self, x: f32, y: f32) -> u8 { self.px[self.idx(x, y) * 4 + 1] }
    pub fn stony(&self, x: f32, y: f32) -> f32 { self.px[self.idx(x, y) * 4 + 2] as f32 / 255.0 }
    /// Distance to the first solid cell along a direction.
    pub fn ray(&self, x: f32, y: f32, dx: f32, dy: f32, max: f32) -> Option<f32> {
        let mut d = 0.0;
        while d < max { if self.solid(x + dx * d, y + dy * d) { return Some(d) } d += 3.0 }
        None
    }
    /// Unit vector away from the solid ground on that ring.
    pub fn away(&self, x: usize, y: usize) -> (f32, f32) {
        let (mut ax, mut ay) = (0.0, 0.0);
        for k in 0..16 { let (c, s) = AROUND[k]; if self.solid_at(x as i32 + c, y as i32 + s) { ax -= c as f32; ay -= s as f32 } }
        unit(ax, ay)
    }
    fn solid_at(&self, x: i32, y: i32) -> bool { x < 0 || y < 0 || x >= self.w as i32 || y >= self.h as i32 || self.px[(y as usize * self.w + x as usize) * 4] >= 128 }
    /// Share of solid ground on a ring of four cells around one.
    #[inline] pub fn around(&self, x: usize, y: usize) -> f32 {
        let mut s = 0u32;
        for (a, b) in AROUND { let (q, r) = (x as i32 + a, y as i32 + b); s += if q < 0 || r < 0 || q >= self.w as i32 || r >= self.h as i32 { 255 } else { self.px[(r as usize * self.w + q as usize) * 4] as u32 } }
        s as f32 / 4080.0
    }
    /// Part of a blade no more than three cells thick with little around it: left between two tunnels, or adrift in one.
    pub fn sliver(&self, x: usize, y: usize) -> bool {
        let on = |a: i32, b: i32| { let (q, r) = (x as i32 + a, y as i32 + b); q < 0 || r < 0 || q >= self.w as i32 || r >= self.h as i32 || self.px[(r as usize * self.w + q as usize) * 4] >= 90 };
        self.around(x, y) < 0.42 && [(1, 0), (0, 1)].iter().any(|(a, b)| { let mut n = 1; for s in [1, -1] { let mut k = 1; while k < 4 && on(a * k * s, b * k * s) { k += 1; n += 1 } } n < 4 })
    }
    fn span(&self, cx: f32, cy: f32, r: f32) -> Option<(usize, usize, usize, usize)> {
        let (x0, y0) = ((cx - r).floor().max(0.0), (cy - r).floor().max(0.0));
        let (x1, y1) = ((cx + r + 1.0).ceil().min(self.w as f32), (cy + r + 1.0).ceil().min(self.h as f32));
        if x1 > x0 && y1 > y0 { Some((x0 as usize, y0 as usize, x1 as usize, y1 as usize)) } else { None }
    }
    /// Mark a cell rectangle changed, with one cell of margin for filtering across tiles.
    pub fn mark(&mut self, x0: usize, y0: usize, x1: usize, y1: usize) {
        for ty in y0.saturating_sub(1) / TILE..=(y1.min(self.h - 1)) / TILE { for tx in x0.saturating_sub(1) / TILE..=(x1.min(self.w - 1)) / TILE {
            self.dirty[ty * self.tw + tx] = true; self.woke[ty * self.tw + tx] = true;
        } }
    }
    /// A worm has dug through here: the ground around changes colour, what is dug and what is not.
    pub fn track(&mut self, x: f32, y: f32, r: f32) {
        let (cx, cy, r) = (x / CELL - 0.5, y / CELL - 0.5, r / CELL);
        let Some((x0, y0, x1, y1)) = self.span(cx, cy, r) else { return };
        let mut any = false;
        for yy in y0..y1 { for xx in x0..x1 {
            let i = yy * self.w + xx;
            if self.flags[i] & BLOCK != 0 { continue }
            let v = 255 - (TRACK * clamp((r - hyp(xx as f32 - cx, yy as f32 - cy)) / 2.6, 0.0, 1.0)) as u8;
            if v < self.px[i * 4 + 3] { self.px[i * 4 + 3] = v; any = true }
        } }
        if any {
            self.mark(x0, y0, x1, y1);
            for ty in y0 / TILE..=(y1 - 1) / TILE { for tx in x0 / TILE..=(x1 - 1) / TILE { self.marked[ty * self.tw + tx] = true } }
        }
    }
    /// How plainly it shows that a worm has dug here and nothing has filled it since, 0..1.
    pub fn tunnel(&self, x: f32, y: f32) -> f32 { if self.solid(x, y) { return 0.0 } (255 - self.px[self.idx(x, y) * 4 + 3]) as f32 / TRACK }
    /// Take `amount` of solidity off a circle (px), less where it is stone. Returns cells opened.
    pub fn dig(&mut self, x: f32, y: f32, r: f32, amount: f32) -> u32 {
        let (cx, cy, r) = (x / CELL - 0.5, y / CELL - 0.5, r / CELL);
        let Some((x0, y0, x1, y1)) = self.span(cx, cy, r) else { return 0 };
        let (mut n, mut any) = (0, false);
        for yy in y0..y1 { for xx in x0..x1 {
            let i = yy * self.w + xx; let p = i * 4;
            if self.flags[i] & BLOCK != 0 || self.px[p] == 0 || (self.px[p + 1] < 128 && self.flags[i] & SHAPE == 0) { continue }
            let d = hyp(xx as f32 - cx, yy as f32 - cy);
            if d >= r { continue }
            let hard = if self.px[p + 1] < 128 { 0.15 } else { self.px[p + 2] as f32 / 255.0 };
            let v = (self.px[p] as f32 - amount * (1.0 - 0.86 * hard) * clamp((r - d) / 1.3, 0.0, 1.0)).max(0.0) as u8;
            if v < 128 && self.px[p] >= 128 { n += 1 }
            self.px[p] = v; self.stamp[i] = self.now; any = true;
        } }
        if any { self.mark(x0, y0, x1, y1) }
        n
    }
    /// Blow a hole: full radius in soil, about half of it in stone, ragged rim.
    pub fn crater(&mut self, x: f32, y: f32, r: f32, noise: &Noise, salt: f32) -> u32 {
        let (cx, cy, r) = (x / CELL - 0.5, y / CELL - 0.5, r / CELL);
        let Some((x0, y0, x1, y1)) = self.span(cx, cy, r + 2.0) else { return 0 };
        let mut n = 0;
        for yy in y0..y1 { for xx in x0..x1 {
            let i = yy * self.w + xx; let p = i * 4;
            if self.flags[i] & BLOCK != 0 { continue }
            let d = hyp(xx as f32 - cx, yy as f32 - cy);
            let reach = r * (1.0 - 0.5 * self.px[p + 2] as f32 / 255.0) + (noise.at(xx as f32 / 6.0 + salt, yy as f32 / 6.0) - 0.5) * r * 0.22;
            let v = (clamp((d - reach) / 1.6 + 0.5, 0.0, 1.0) * 255.0) as u8;
            if v < self.px[p] { if v < 128 && self.px[p] >= 128 { n += 1 } self.px[p] = v }
            if d < reach + 2.5 { self.px[p + 3] = 255 }
            if d < reach + 1.0 { self.stamp[i] = self.now }
        } }
        self.mark(x0, y0, x1, y1);
        n
    }
    /// A lump of earth thrown onto whatever is there, desktop or tunnel. Returns cells filled.
    pub fn lump(&mut self, x: f32, y: f32, r: f32, noise: &Noise, salt: f32, keep: &[(f32, f32, f32)]) -> u32 {
        let (cx, cy, r) = (x / CELL - 0.5, y / CELL - 0.5, r / CELL);
        let Some((x0, y0, x1, y1)) = self.span(cx, cy, r * 1.3 + 4.0) else { return 0 };
        let mut n = 0;
        for yy in y0..y1 { for xx in x0..x1 {
            let i = yy * self.w + xx; let p = i * 4; let (fx, fy) = (xx as f32, yy as f32);
            if self.flags[i] & BLOCK != 0 { continue }
            let reach = r * (0.72 + 0.5 * noise.at(fx / 9.0 + salt, fy / 9.0));
            let v = (clamp((reach - hyp(fx - cx, fy - cy)) / 1.6 + 0.5, 0.0, 1.0) * 255.0) as u8;
            let sky = self.px[p + 1] < 128 && self.flags[i] & SHAPE == 0;
            if v == 0 { continue }
            if keep.iter().any(|k| hyp(fx * CELL - k.0, fy * CELL - k.1) < k.2) { continue }
            if v > 100 || self.px[p + 1] >= 128 { if sky { self.px[p] = 0 } self.px[p + 1] = 255 } else { continue }
            if v > self.px[p] {
                if self.px[p] < 128 { self.px[p + 2] = self.px[p + 2].min(30); if v >= 128 { n += 1 } }
                self.px[p] = v; self.flags[i] |= PEND;
            }
            if v >= 128 { self.px[p + 3] = 255 }
            self.stamp[i] = self.now;
        } }
        // Plain desktop right beside it is air from now on, so that the lump has an edge. Two
        // cells and no more: there the painted-out copy shows, which is coarser.
        for yy in y0..y1 { for xx in x0..x1 {
            let i = yy * self.w + xx;
            if self.px[i * 4] == 0 || self.px[i * 4 + 1] >= 128 || self.flags[i] & (SHAPE | BLOCK) != 0 { continue }
            if (yy.saturating_sub(2)..(yy + 3).min(self.h)).any(|b| (xx.saturating_sub(2)..(xx + 3).min(self.w)).any(|a| self.px[(b * self.w + a) * 4 + 1] >= 128)) { self.px[i * 4] = 0 }
        } }
        self.mark(x0, y0, x1, y1);
        let t = (cy.max(0.0) as usize).min(self.h - 1) / TILE * self.tw + (cx.max(0.0) as usize).min(self.w - 1) / TILE; self.pend[t] = true;
        n
    }
    /// A hollow slumping open: wide, uneven, soft ground only. `u` 0..1 is how far along it is.
    pub fn hollow(&mut self, x: f32, y: f32, r: f32, u: f32, noise: &Noise) -> u32 {
        let (cx, cy, r) = (x / CELL, y / CELL, r / CELL);
        let Some((x0, y0, x1, y1)) = self.span(cx, cy, r * 1.9) else { return 0 };
        let mut n = 0;
        for yy in y0..y1 { for xx in x0..x1 {
            let i = yy * self.w + xx; let p = i * 4;
            if self.px[p] == 0 || self.flags[i] & BLOCK != 0 || self.px[p + 1] < 128 { continue }
            let (fx, fy) = (xx as f32, yy as f32);
            let d = hyp((fx - cx) / 1.7, (fy - cy) * 1.15) / r;
            let edge = u * (0.45 + 0.85 * noise.at(fx / 30.0 + cx, fy / 22.0) + 0.1 * noise.at(fx / 8.0, fy / 8.0)) * (1.0 - 0.8 * self.px[p + 2] as f32 / 255.0);
            let v = (clamp((d - edge) * r / 1.5, 0.0, 1.0) * 255.0) as u8;
            if v < self.px[p] { if v < 128 && self.px[p] >= 128 { n += 1 } self.px[p] = v; self.stamp[i] = self.now }
        } }
        if n > 0 { self.mark(x0, y0, x1, y1) }
        n
    }
    /// A crumb settling: a little soft soil, only where earth has arrived. It
    /// fills dips rather than standing up as a bump.
    pub fn heap(&mut self, x: f32, y: f32, r: f32) {
        let (cx, cy, r) = (x / CELL - 0.5, y / CELL - 0.5, r / CELL);
        let Some((x0, y0, x1, y1)) = self.span(cx, cy, r + 1.0) else { return };
        let mut any = false;
        for yy in y0..y1 { for xx in x0..x1 {
            let i = yy * self.w + xx; let p = i * 4;
            if self.flags[i] & BLOCK != 0 || self.px[p + 1] < 200 || self.px[p] == 255 { continue }
            let dip = self.around(xx, yy); if dip < 0.44 { continue }
            let v = (clamp(r - hyp(xx as f32 - cx, yy as f32 - cy) + 0.5, 0.0, 1.0) * 255.0) as u8;
            if v > self.px[p] { if self.px[p] < 128 { self.px[p + 2] = self.px[p + 2].min(30) } self.px[p] = v; self.flags[i] |= PEND; self.stamp[i] = self.now; any = true }
        } }
        if any { self.mark(x0, y0, x1, y1); let t = (cy.max(0.0) as usize).min(self.h - 1) / TILE * self.tw + (cx.max(0.0) as usize).min(self.w - 1) / TILE; self.pend[t] = true }
    }
    /// Someone is here: nothing closes in for a while.
    pub fn stay(&mut self, x: f32, y: f32, r: f32) {
        let (cx, cy, r) = (x / CELL, y / CELL, r / CELL);
        let Some((x0, y0, x1, y1)) = self.span(cx, cy, r) else { return };
        for yy in y0..y1 { for xx in x0..x1 { if hyp(xx as f32 - cx, yy as f32 - cy) < r { self.stamp[yy * self.w + xx] = self.now } } }
    }
}

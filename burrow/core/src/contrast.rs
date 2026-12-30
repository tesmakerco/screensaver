//! Reads the desktop once. Whatever stands out (wallpaper, photos, window
//! edges, icons, text) becomes:
//!   shape   what worms can stand on while the desktop is still itself
//!   edges   undersides and tops of those shapes, for the quiet start
//!   stone   hardness: lumps bigger than letters, noisy outlines, plus seams
//!           along long straight edges
use crate::util::*;

/// A run along the underside (or top) of a shape: one row per column from x0.
pub struct Edge { pub x0: usize, pub ys: Vec<u16>, pub under: bool }
impl Edge {
    pub fn len(&self) -> f32 { self.ys.len() as f32 }
    /// Row at s cells along, evened out over a few columns.
    pub fn y(&self, s: f32) -> f32 {
        let n = self.ys.len() as i32; let c = s as i32; let (mut a, mut k) = (0.0, 0.0);
        for d in -4..=4 { a += self.ys[(c + d).clamp(0, n - 1) as usize] as f32; k += 1.0 }
        a / k
    }
}
pub struct Relief { pub shape: Vec<bool>, pub stone: Vec<u8>, pub edges: Vec<Edge> }

/// Running box mean along rows (step 1) or columns (step w).
fn box1(src: &[f32], w: usize, h: usize, r: usize, vertical: bool) -> Vec<f32> {
    let mut out = vec![0f32; w * h];
    let k = 1.0 / (2 * r + 1) as f32;
    if vertical {
        let mut sum = vec![0f64; w];
        for y in 0..=r.min(h - 1) { for x in 0..w { sum[x] += src[y * w + x] as f64 } }
        for y in 0..h {
            for x in 0..w { out[y * w + x] = sum[x] as f32 * k }
            for x in 0..w {
                if y + r + 1 < h { sum[x] += src[(y + r + 1) * w + x] as f64 }
                if y >= r { sum[x] -= src[(y - r) * w + x] as f64 }
            }
        }
    } else {
        for y in 0..h {
            let row = &src[y * w..(y + 1) * w];
            let mut sum: f64 = row[..=r.min(w - 1)].iter().map(|v| *v as f64).sum();
            for x in 0..w {
                out[y * w + x] = sum as f32 * k;
                if x + r + 1 < w { sum += row[x + r + 1] as f64 }
                if x >= r { sum -= row[x - r] as f64 }
            }
        }
    }
    out
}
fn blur(src: &[f32], w: usize, h: usize, rx: usize, ry: usize) -> Vec<f32> {
    let mut v = src.to_vec();
    for _ in 0..3 { v = box1(&v, w, h, rx, false); v = box1(&v, w, h, ry, true) }
    v
}
/// The value a share p of the samples is below.
fn quantile(v: &[f32], p: f32) -> f32 {
    let mut s: Vec<f32> = v.iter().step_by((v.len() / 60_000).max(1)).copied().collect();
    s.sort_by(f32::total_cmp);
    s[((s.len() - 1) as f32 * clamp(p, 0.0, 1.0)) as usize]
}
/// Fill gaps of up to `gap` cells between set cells, so the letters of a word join.
fn close(m: &mut [bool], w: usize, h: usize, gap: usize, vertical: bool) {
    let (lines, n, step) = if vertical { (w, h, w) } else { (h, w, 1) };
    for l in 0..lines {
        let base = if vertical { l } else { l * w };
        let mut last: Option<usize> = None;
        for k in 0..n {
            if !m[base + k * step] { continue }
            if let Some(p) = last { if k - p > 1 && k - p <= gap + 1 { for q in p + 1..k { m[base + q * step] = true } } }
            last = Some(k);
        }
    }
}

/// Drops what is set (or, with `open` false, gaps in it) of fewer than `least` cells.
fn sieve(cave: &mut [u8], w: usize, h: usize, open: bool, least: usize) {
    let mut seen = vec![false; w * h]; let mut group: Vec<usize> = vec![];
    for i in 0..w * h {
        if seen[i] || (cave[i] > 0) != open { continue }
        group.clear(); group.push(i); seen[i] = true;
        let mut k = 0;
        while k < group.len() {
            let q = group[k]; k += 1; let x = q % w;
            for (ok, n) in [(x > 0, q.wrapping_sub(1)), (x + 1 < w, q + 1), (q >= w, q.wrapping_sub(w)), (q + w < w * h, q + w)] {
                if ok && !seen[n] && (cave[n] > 0) == open { seen[n] = true; group.push(n) }
            }
        }
        if group.len() < least { for q in &group { cave[*q] = if open { 0 } else { 255 } } }
    }
}

fn trace(shape: &[bool], w: usize, h: usize, under: bool) -> Vec<Edge> {
    let (mut done, mut live): (Vec<Edge>, Vec<Edge>) = (vec![], vec![]);
    for x in 0..w {
        let mut next: Vec<Edge> = vec![];
        let k = 0;
        for y in 4..h - 6 {
            let on = shape[y * w + x];
            let free = |a: usize| !shape[a * w + x];
            if !(on && if under { free(y + 1) && free(y + 2) && free(y + 4) } else { free(y - 1) && free(y - 2) && free(y - 4) }) { continue }
            while k < live.len() && (*live[k].ys.last().unwrap() as usize) + 2 < y { done.push(live.remove(k)) }
            if k < live.len() && (*live[k].ys.last().unwrap() as usize) <= y + 2 { let mut e = live.remove(k); e.ys.push(y as u16); next.push(e) }
            else { next.push(Edge { x0: x, ys: vec![y as u16], under }) }
        }
        done.append(&mut live);
        live = next;
        if x % 64 == 0 { done.retain(|e| e.ys.len() >= 24) }
    }
    done.append(&mut live);
    done.retain(|e| e.ys.len() >= 24);
    done
}

pub fn read(shot: &[u8], w: usize, h: usize, top: usize, noise: &Noise) -> Relief {
    let n = w * h;
    // local contrast: against the next cell and against the neighbourhood
    let mut con = vec![0f32; n];
    for c in 0..3 {
        let ch: Vec<f32> = shot.iter().skip(c).step_by(3).map(|v| *v as f32).collect();
        let mean = box1(&box1(&ch, w, h, 6, false), w, h, 6, true);
        // the box mean is dark at the rim of the screen, so leave the rim out
        for y in 0..h { for x in 0..w {
            let i = y * w + x; let v = ch[i];
            let gx = if x + 1 < w { (ch[i + 1] - v).abs() } else { 0.0 };
            let gy = if y + 1 < h { (ch[i + w] - v).abs() } else { 0.0 };
            let lo = if x > 6 && y > 6 && x + 7 < w && y + 7 < h { (v - mean[i]).abs() } else { 0.0 };
            con[i] = con[i].max(gx).max(gy).max(lo);
        } }
    }
    // a busy photo is contrasty everywhere: only its strongest third counts
    let th = quantile(&con, 0.72).max(20.0);
    let mut shape: Vec<bool> = con.iter().map(|c| *c > th).collect();
    let dens = blur(&shape.iter().map(|b| *b as u8 as f32).collect::<Vec<_>>(), w, h, 2, 1);
    for i in 0..n { shape[i] = shape[i] && dens[i] > 0.16 }
    close(&mut shape, w, h, 5, false);
    close(&mut shape, w, h, 3, true);
    for y in 0..top.min(h) { for x in 0..w { shape[y * w + x] = false } }
    let mut edges = trace(&shape, w, h, true);
    edges.extend(trace(&shape, w, h, false));

    // hardness: a round blur that melts letters into lumps, a flat one that
    // keeps the layering of lines, and seams from long straight edges
    let soft: Vec<f32> = con.iter().map(|c| smooth(6.0, 52.0, *c)).collect();
    let mut seam = vec![0f32; n];
    const RUN: usize = 110;
    for vertical in [false, true] {
        let (lines, len, step, side) = if vertical { (w - 1, h, w, 1) } else { (h - 1, w, 1, w) };
        for l in 0..lines {
            let base = if vertical { l } else { l * w };
            let mut from = 0;
            for k in 0..=len {
                let on = k < len && { let i = base + k * step; (0..3).any(|c| (shot[i * 3 + c] as i32 - shot[(i + side) * 3 + c] as i32).abs() > 18) };
                if on { continue }
                if k - from >= RUN { for q in from..k { seam[base + q * step] = 1.0 } }
                from = k + 1;
            }
        }
    }
    let seam = blur(&seam, w, h, 3, 3);
    let round = blur(&soft, w, h, 13, 13);
    let flat = blur(&soft, w, h, 22, 5);
    let mut field = vec![0f32; n];
    for i in 0..n { let v = 0.6 * round[i] + 0.4 * flat[i]; field[i] = v / (v + 0.14) + (seam[i] * 5.0).min(0.55) }
    // where everything is busy, only the busiest half of it is stone
    let wide = box1(&box1(&field, w, h, 55, false), w, h, 55, true);
    for i in 0..n { field[i] -= 0.55 * wide[i] }
    let mut hard = vec![0f32; n];
    for y in 0..h { for x in 0..w {
        let (fx, fy) = (x as f32, y as f32);
        let wx = (noise.at(fx / 30.0, fy / 30.0) - 0.5) * 34.0 + (noise.at(fx / 11.0 + 7.3, fy / 11.0) - 0.5) * 7.0;
        let wy = (noise.at(fx / 30.0 + 11.1, fy / 30.0 + 5.7) - 0.5) * 24.0 + (noise.at(fx / 11.0, fy / 11.0 + 3.1) - 0.5) * 7.0;
        let q = (fy + wy).clamp(0.0, (h - 1) as f32) as usize * w + (fx + wx).clamp(0.0, (w - 1) as f32) as usize;
        hard[y * w + x] = field[q] * 0.72 + noise.at(fx / 34.0 + 2.2, fy / 21.0) * 0.42 + noise.at(fx / 12.0, fy / 12.0 + 9.0) * 0.1;
    } }
    // between a seventh and a third of the ground is stone, whatever the picture
    let cut = clamp(0.56, quantile(&hard, 0.70), quantile(&hard, 0.86));
    let hard = blur(&hard, w, h, 1, 1);
    let mut stone: Vec<u8> = hard.iter().map(|v| (smooth(cut - 0.05, cut + 0.07, *v) * 255.0) as u8).collect();

    // a stone too small to notice is only something to bump into
    let mut mask: Vec<u8> = stone.iter().map(|v| if *v > 100 { 255 } else { 0 }).collect();
    sieve(&mut mask, w, h, true, 330);
    for i in 0..n { if mask[i] == 0 { stone[i] = stone[i].min(40) } }
    Relief { shape, stone, edges }
}

//! Random numbers, a smooth noise texture and small maths.

pub fn clamp(v: f32, lo: f32, hi: f32) -> f32 { v.max(lo).min(hi) }
pub fn mix(a: f32, b: f32, t: f32) -> f32 { a + (b - a) * t }
pub fn smooth(lo: f32, hi: f32, v: f32) -> f32 { let t = clamp((v - lo) / (hi - lo), 0.0, 1.0); t * t * (3.0 - 2.0 * t) }
pub fn hyp(x: f32, y: f32) -> f32 { (x * x + y * y).sqrt() }
pub fn unit(x: f32, y: f32) -> (f32, f32) { let d = hyp(x, y); if d > 1e-4 { (x / d, y / d) } else { (0.0, -1.0) } }

pub struct Rng(u32);
impl Rng {
    pub fn new(seed: u32) -> Self { Rng(seed.wrapping_mul(0x9E37_79B9) ^ 0x5bd1_e995 | 1) }
    pub fn u(&mut self) -> u32 { let s = &mut self.0; *s ^= *s << 13; *s ^= *s >> 17; *s ^= *s << 5; *s }
    pub fn f(&mut self) -> f32 { (self.u() >> 8) as f32 / 16_777_216.0 }
    pub fn r(&mut self, a: f32, b: f32) -> f32 { a + (b - a) * self.f() }
    pub fn n(&mut self, n: usize) -> usize { (self.f() * n as f32) as usize }
    pub fn sign(&mut self) -> f32 { if self.f() < 0.5 { -1.0 } else { 1.0 } }
}

/// Tiling smooth noise, one feature per unit, evened out so that a share p of
/// the plane is below p.
pub struct Noise(Vec<f32>);
const N: usize = 256;
impl Noise {
    pub fn new(rng: &mut Rng) -> Self {
        let mut v = vec![0f32; N * N];
        for (cells, amp) in [(32usize, 1.0f32), (64, 0.38), (128, 0.14)] {
            let g: Vec<f32> = (0..cells * cells).map(|_| rng.f()).collect();
            let s = N / cells;
            for y in 0..N { for x in 0..N {
                let (gx, gy) = (x / s, y / s);
                let (tx, ty) = (smooth(0.0, 1.0, (x % s) as f32 / s as f32), smooth(0.0, 1.0, (y % s) as f32 / s as f32));
                let at = |a: usize, b: usize| g[(b % cells) * cells + a % cells];
                v[y * N + x] += amp * mix(mix(at(gx, gy), at(gx + 1, gy), tx), mix(at(gx, gy + 1), at(gx + 1, gy + 1), tx), ty);
            } }
        }
        let mut o: Vec<u32> = (0..(N * N) as u32).collect();
        o.sort_by(|a, b| v[*a as usize].total_cmp(&v[*b as usize]));
        for (rank, i) in o.iter().enumerate() { v[*i as usize] = rank as f32 / (N * N) as f32 }
        Noise(v)
    }
    #[inline] pub fn at(&self, x: f32, y: f32) -> f32 {
        let (x, y) = (x * 8.0, y * 8.0);
        let (fx, fy) = (x.floor(), y.floor());
        let (tx, ty) = (x - fx, y - fy);
        let (a, b) = (fx as i32 as usize & 255, fy as i32 as usize & 255);
        let (a1, b1) = ((a + 1) & 255, (b + 1) & 255);
        mix(mix(self.0[b * N + a], self.0[b * N + a1], tx), mix(self.0[b1 * N + a], self.0[b1 * N + a1], tx), ty)
    }
    /// One raw texel, for cheap grain.
    #[inline] pub fn grain(&self, x: usize, y: usize) -> f32 { self.0[(y * 37 & 255) * N + (x * 53 & 255)] }
}

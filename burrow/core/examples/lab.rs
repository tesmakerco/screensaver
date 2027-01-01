//! Headless lab: no window, writes PPM frames and prints numbers.
//!   lab frames SHOT.ppm FOG.ppm OUTDIR T1,T2,.. [zoom] [seed] [noplay|play]
//!   lab chan   SHOT.ppm FOG.ppm OUTDIR           hardness and shapes as pictures
//!   lab soak   W H HOURS SEED [SHOT.ppm FOG.ppm]
//!   lab bench  SHOT.ppm FOG.ppm
//!   lab fight  SEED play|noplay                  a minute and a half of play, counted
//!   lab clear  W H SPEED SEED                    how long the desktop lasts
//!   lab tails  SEED [HZ]                         how much bodies shake
//!   lab eyes   OUTDIR SEED                       what the eyes left behind do
use burrow_core::{draw::Vertex, *};
use std::io::Write;

pub fn read_ppm(p: &str) -> (usize, usize, Vec<u8>) {
    let d = std::fs::read(p).unwrap(); let (mut at, mut f) = (0, vec![]);
    while f.len() < 4 { while d[at].is_ascii_whitespace() { at += 1 } if d[at] == b'#' { while d[at] != b'\n' { at += 1 } continue } let s = at; while !d[at].is_ascii_whitespace() { at += 1 } f.push(String::from_utf8_lossy(&d[s..at]).to_string()) }
    (f[1].parse().unwrap(), f[2].parse().unwrap(), d[at + 1..].to_vec())
}
fn write_ppm(p: &str, w: usize, h: usize, d: &[u8]) { let mut f = std::fs::File::create(p).unwrap(); write!(f, "P6\n{w} {h}\n255\n").unwrap(); f.write_all(d).unwrap() }

/// A made-up desktop: dark, rows of "text", one light window.
pub fn synthetic(cw: usize, ch: usize) -> Vec<u8> {
    let mut s = vec![18u8; cw * ch * 3];
    let mut put = |x: usize, y: usize, v: u8| if x < cw && y < ch { for c in 0..3 { s[(y * cw + x) * 3 + c] = v } };
    for y in ch / 5..ch / 2 { for x in cw / 2..cw * 3 / 4 { put(x, y, 235) } }
    let mut r = 7u32; let mut rnd = || { r ^= r << 13; r ^= r >> 17; r ^= r << 5; r };
    for row in 0..ch / 13 { let y = row * 13 + 6; let mut x = 10; let end = if row % 3 == 0 { cw / 3 } else { cw / 4 };
        while x < end { if rnd() % 6 != 0 { for a in 0..3 { for b in 0..6 { if rnd() % 5 < 3 { put(x + a, y + b, 190) } } } } x += 4 } }
    s
}
fn fog_of(s: &[u8], cw: usize, ch: usize) -> Vec<u8> {
    let b = 24; let mut o = vec![0u8; s.len()];
    for y in 0..ch { for x in 0..cw { let (qx, qy) = (x / b * b, y / b * b); let mut t = [0u32; 3]; let mut n = 0; for yy in (qy..(qy + b).min(ch)).step_by(6) { for xx in (qx..(qx + b).min(cw)).step_by(6) { for c in 0..3 { t[c] += s[(yy * cw + xx) * 3 + c] as u32 } n += 1 } } for c in 0..3 { o[(y * cw + x) * 3 + c] = (t[c] / n) as u8 } } }
    o
}
pub fn frame(t: f32, dt: f32, play: bool) -> BwFrame { BwFrame { dt, elapsed: t, veil: ((t - 150.0) / 150.0).clamp(0.0, 1.0), interactive: (play || t >= 120.0) as u8, play: play as u8, video: 0, pad: 0 } }

/// Stand-in for the shader, close enough to judge shapes by.
fn render(w: &World, shot: &[u8], plain: &[u8], fog: &[u8], (ox, oy, vw, vh): (f32, f32, f32, f32), zoom: f32) -> (usize, usize, Vec<u8>) {
    let (iw, ih) = ((vw * zoom) as usize, (vh * zoom) as usize);
    let mut im = vec![0f32; iw * ih * 3];
    let t = &w.terr; let (cw, ch) = (t.w, t.h);
    let cell = |x: i32, y: i32| (y.clamp(0, ch as i32 - 1) as usize) * cw + x.clamp(0, cw as i32 - 1) as usize;
    let lerp = |x: f32, y: f32, c: usize| { let (fx, fy) = (x / 2.0 - 0.5, y / 2.0 - 0.5); let (a, b) = (fx.floor(), fy.floor()); let (u, v) = (fx - a, fy - b); let g = |i: usize| t.px[i * 4 + c] as f32 / 255.0; let (a, b) = (a as i32, b as i32); (g(cell(a, b)) * (1.0 - u) + g(cell(a + 1, b)) * u) * (1.0 - v) + (g(cell(a, b + 1)) * (1.0 - u) + g(cell(a + 1, b + 1)) * u) * v };
    for y in 0..ih { for x in 0..iw {
        let (px, py) = (ox + (x as f32 + 0.5) / zoom, oy + (y as f32 + 0.5) / zoom);
        let i = cell((px / 2.0) as i32, (py / 2.0) as i32) * 3;
        let (r, g, b) = (lerp(px, py, 0), lerp(px, py, 1), lerp(px, py, 2));
        let s = ((r - 0.5) * 3.0 + 0.5).clamp(0.0, 1.0); let up = lerp(px, py - 4.0, 0); let e = (g * 1.6).clamp(0.0, 1.0);
        for c in 0..3 {
            let f = fog[i + c] as f32;
            let soil = f * (1.0 + 0.25 * b) + 13.0 + 24.0 * b + 26.0 * (r - up).max(0.0) * s;
            let air = f * 0.38;
            let desk = shot[i + c] as f32 * s + plain[i + c] as f32 * (1.0 - s);
            im[(y * iw + x) * 3 + c] = desk * (1.0 - e) + (soil * s + air * (1.0 - s)) * e;
        }
    } }
    for l in &w.layers { for q in l.chunks_exact(3) { tri(&mut im, iw, ih, q, ox, oy, zoom) } }
    (iw, ih, im.iter().map(|v| v.clamp(0.0, 255.0) as u8).collect())
}
fn tri(im: &mut [f32], iw: usize, ih: usize, q: &[Vertex], ox: f32, oy: f32, z: f32) {
    let p: Vec<(f32, f32)> = q.iter().map(|v| ((v.x - ox) * z, (v.y - oy) * z)).collect();
    let area = (p[1].0 - p[0].0) * (p[2].1 - p[0].1) - (p[2].0 - p[0].0) * (p[1].1 - p[0].1);
    if area.abs() < 1e-5 { return }
    let lo = |f: fn(&(f32, f32)) -> f32| p.iter().map(f).fold(1e9, f32::min).floor().max(0.0) as usize; let hi = |f: fn(&(f32, f32)) -> f32, m: usize| (p.iter().map(f).fold(-1e9, f32::max).ceil().max(0.0) as usize).min(m);
    for y in lo(|a| a.1)..hi(|a| a.1, ih) { for x in lo(|a| a.0)..hi(|a| a.0, iw) {
        let (fx, fy) = (x as f32 + 0.5, y as f32 + 0.5);
        let e = |a: usize, b: usize| ((p[b].0 - p[a].0) * (fy - p[a].1) - (fx - p[a].0) * (p[b].1 - p[a].1)) / area;
        let (c, a, b) = (e(0, 1), e(1, 2), e(2, 0));
        // half-open edges, so shared ones are not drawn twice
        if a < 0.0 || b < 0.0 || c <= 0.0 { continue }
        let m = |f: fn(&Vertex) -> u8| f(&q[0]) as f32 * a + f(&q[1]) as f32 * b + f(&q[2]) as f32 * c;
        let al = m(|v| v.a) / 255.0; let i = (y * iw + x) * 3;
        im[i] = im[i] * (1.0 - al) + m(|v| v.r); im[i + 1] = im[i + 1] * (1.0 - al) + m(|v| v.g); im[i + 2] = im[i + 2] * (1.0 - al) + m(|v| v.b);
    } }
}
fn load(shot: &str, fog: &str) -> (usize, usize, Vec<u8>, Vec<u8>) {
    if shot == "synthetic" { let (w, h) = (860, 540); let s = synthetic(w, h); let f = fog_of(&s, w, h); return (w, h, s, f) }
    let (w, h, s) = read_ppm(shot); let (a, b, f) = read_ppm(fog); assert_eq!((w, h), (a, b)); (w, h, s, f)
}
fn rss() -> usize { std::fs::read_to_string("/proc/self/statm").unwrap().split(' ').nth(1).unwrap().parse::<usize>().unwrap() * 4 }

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let arg = |i: usize| a.get(i).map(|s| s.as_str());
    match a[0].as_str() {
        "frames" => {
            let (cw, ch, shot, fog) = load(&a[1], &a[2]); let out = &a[3];
            let plain: Vec<u8> = arg(8).map(|p| read_ppm(p).2).unwrap_or(fog.clone());
            let times: Vec<f32> = a[4].split(',').map(|v| v.parse().unwrap()).collect();
            let zoom: f32 = arg(5).map_or(1.0, |v| v.parse().unwrap()); let seed = arg(6).map_or(7, |v| v.parse().unwrap()); let play = arg(7) == Some("play");
            let mut w = World::new(cw, ch, cw as f32 * 2.0, ch as f32 * 2.0, &shot, &fog, &[], 0.0, seed, 4.0);
            let (mut t, mut k) = (0.0f32, 0);
            while k < times.len() {
                // "play": a pointer that wanders and clicks, and somebody on the keys
                if play && t > 10.0 {
                    let f = (t * 60.0) as u32;
                    w.pointer(w.w * (0.5 + 0.3 * (t * 0.31).sin()), w.h * (0.55 + 0.3 * (t * 0.47).sin()));
                    if f % 90 < 2 { w.button(0, f % 90 == 0, w.players[0].px, w.players[0].py) }
                    if f % 200 == 20 { w.button(1, true, w.players[0].px, w.h * 0.1) } if f % 200 == 110 { w.button(1, false, 0.0, 0.0) }
if f % 240 == 0 { w.key(1, true) } if f % 240 == 200 { w.key(1, false) } if f % 300 == 0 { w.key(8, true) } if f % 50 == 0 { w.key(4, true) } if f % 50 == 6 { w.key(4, false) }
                }
                w.step(&frame(t, 1.0 / 60.0, play)); t += 1.0 / 60.0;
                if t >= times[k] {
                    println!("{}", w.stats());
                    let (iw, ih, d) = render(&w, &shot, &plain, &fog, (0.0, 0.0, w.w, w.h), zoom);
                    write_ppm(&format!("{out}/f{:04}.ppm", (times[k] * 10.0) as u32), iw, ih, &d);
                    // close-ups of each worm, 5x
                    let (s, z) = (110.0f32, 4.0f32); let n = w.worms.len(); let q = (s * z) as usize; let mut sheet = vec![0u8; q * q * n * 3];
                    for j in 0..n { let o = &w.worms[j]; if !o.shown() && !(j == 0) { continue } let (cx, cy) = if o.shown() { (o.x, o.y) } else { w.dir.hole.or(w.bits.last().map(|b| (b.x, b.y))).unwrap_or((w.bulges[0], w.bulges[1])) };
                        let (iw, _, d) = render(&w, &shot, &plain, &fog, (cx - s / 2.0, cy - s / 2.0, s, s), z); for y in 0..q { sheet[(y * q * n + j * q) * 3..(y * q * n + j * q + q) * 3].copy_from_slice(&d[y * iw * 3..(y + 1) * iw * 3]) } }
                    write_ppm(&format!("{out}/w{:04}.ppm", (times[k] * 10.0) as u32), q * n, q, &sheet);
                    k += 1;
                }
            }
        }
        "chan" => {
            let (cw, ch, shot, fog) = load(&a[1], &a[2]); let out = &a[3];
            let w = World::new(cw, ch, cw as f32 * 2.0, ch as f32 * 2.0, &shot, &fog, &[], 0.0, 7, 4.0);
            let g = |v: Vec<u8>| v.iter().flat_map(|b| [*b; 3]).collect::<Vec<u8>>();
            write_ppm(&format!("{out}/stone.ppm"), cw, ch, &g(w.terr.stone.clone()));
            write_ppm(&format!("{out}/shape.ppm"), cw, ch, &g(w.terr.flags.iter().map(|f| f * 100).collect()));
            println!("stone {:.3} shape {:.3} edges {}", w.terr.stone.iter().filter(|v| **v > 127).count() as f32 / (cw * ch) as f32, w.terr.flags.iter().filter(|v| **v > 0).count() as f32 / (cw * ch) as f32, w.edges.len());
        }
        "soak" => {
            let (pw, ph, hours, seed): (usize, usize, f64, u32) = (a[1].parse().unwrap(), a[2].parse().unwrap(), a[3].parse().unwrap(), a[4].parse().unwrap());
            let (cw, ch, shot, fog) = if let Some(s) = arg(5) { load(s, &a[6]) } else { let (w, h) = (pw / 2, ph / 2); let s = synthetic(w, h); let f = fog_of(&s, w, h); (w, h, s, f) };
            let mut w = World::new(cw, ch, cw as f32 * 2.0, ch as f32 * 2.0, &shot, &fog, &[], 0.0, seed, 4.0);
            let dt = 1.0 / 30.0; let n = (hours * 3600.0 / dt) as u64; let start = std::time::Instant::now(); let mut mark = start;
            let (mut lo, mut hi, mut longest) = (1.0f32, 0.0f32, 0.0f32); let mut lohi = (1.0f32, 0.0f32);
            for k in 0..n {
                let t = k as f64 * dt; w.step(&frame(t as f32, dt as f32, false));
                if w.terr.bare() == 0.0 { let o = w.terr.open(); lo = lo.min(o); hi = hi.max(o); lohi = (lohi.0.min(o), lohi.1.max(o)) }
                for q in &w.worms { if q.shown() { assert!(q.x.is_finite() && q.y.is_finite() && q.x >= 0.0 && q.y >= 0.0 && q.x <= w.w && q.y <= w.h, "worm off screen"); longest = longest.max(q.still.2) } }
                assert!(w.bits.len() <= 900 && w.shots.len() <= 262);
                if k % (n / 12).max(1) == 0 && k > 0 { println!("{:.2} h  {:.3} ms/step  rss {} MB  open {:.1}..{:.1}%  stony {:.3}  still {:.1} s  {}", t / 3600.0, mark.elapsed().as_secs_f64() * 1000.0 / (n / 12) as f64, rss() / 1024, lohi.0 * 100.0, lohi.1 * 100.0, w.terr.px.chunks(4).filter(|p| p[0] > 127 && p[2] > 127).count() as f32 / (cw * ch) as f32, longest, w.stats()); mark = std::time::Instant::now(); lohi = (1.0, 0.0) }
            }
            println!("done {hours} h in {:.0} s, open {:.1}..{:.1}% in the arena, longest still {longest:.1} s", start.elapsed().as_secs_f32(), lo * 100.0, hi * 100.0);
            assert!(lo > 0.15 && hi < 0.40, "open space out of range"); assert!(longest < 20.0, "a worm was stuck");
        }
        // fight SEED play|noplay: a minute and a half in a finished world, and what everybody did
        "fight" => {
            let (cw, ch) = (800, 500); let s = synthetic(cw, ch); let f = fog_of(&s, cw, ch); let play = arg(2) == Some("play");
            let mut w = World::new(cw, ch, 1600.0, 1000.0, &s, &f, &[], 0.0, a[1].parse().unwrap(), 4.0); let mut t = 0.0f32;
            while t < 1200.0 && w.terr.bare() > 0.0 || t < 330.0 { w.step(&frame(t, 1.0 / 30.0, false)); t += 1.0 / 30.0 }
            let (k0, s0, r0) = (w.kills, w.thrown, w.ropes); let mut mood = [0u32; 7]; let (mut far, mut n, mut fire, mut sees, mut hp) = (0.0f64, 0u32, 0u32, 0u32, 0.0f64); let mut guns = [0u32; 3]; let mut died = 0;
            for k in 0..60 * 90 {
                if play { if k % 120 == 0 { w.key(1, k % 240 == 0); w.key(0, k % 240 != 0) } if k % 300 == 0 { w.key(12, true) } if k % 300 == 60 { w.key(12, false) } w.pointer(800.0 + 500.0 * (t * 0.9).sin(), 200.0) }
                let was: Vec<_> = w.worms.iter().map(|q| (q.alive(), q.x, q.y)).collect();
                w.step(&frame(t, 1.0 / 60.0, play)); t += 1.0 / 60.0;
                for (i, (q, o)) in w.worms.iter().zip(was).enumerate() { if i == 0 && play { died += (o.0 && !q.alive()) as u32; continue } let d = (q.x - o.1).hypot(q.y - o.2); if q.alive() && o.0 && d < 40.0 { far += d as f64; n += 1; mood[q.ai.mood as usize] += 1; hp += q.health as f64; fire += q.wish.gun.is_some() as u32; sees += (q.reload > 0.0) as u32; guns[q.gun as usize] += 1 } }
            }
            let pc = |v: u32| v * 100 / n.max(1);
            println!("kills {} (player died {died}) shots {} ropes {}  {:.0} px/s  health {:.0}  idle/dig/walk/peek/swing/duel/hang {:?} %  gun out {}%, just shot {}%  guns {:?}  open {:.2} stuck {}", w.kills - k0, w.thrown - s0, w.ropes - r0, far / n as f64 * 60.0, hp / n as f64, mood.map(pc), pc(fire), pc(sees), guns.map(pc), w.terr.open(), w.stuck);
        }
        // clear W H SPEED SEED [SHOT.ppm FOG.ppm]: how long the worms take over the desktop
        "clear" => {
            let (pw, ph, speed, seed): (usize, usize, f32, u32) = (a[1].parse().unwrap(), a[2].parse().unwrap(), a[3].parse().unwrap(), a[4].parse().unwrap());
            let (cw, ch, shot, fog) = if let Some(s) = arg(5) { load(s, &a[6]) } else { let (w, h) = (pw / 2, ph / 2); let s = synthetic(w, h); let f = fog_of(&s, w, h); (w, h, s, f) };
            let mut w = World::new(cw, ch, cw as f32 * 2.0, ch as f32 * 2.0, &shot, &fog, &[], 0.0, seed, speed);
            let all = w.terr.flags.iter().filter(|f| **f != 0).count() as f32; let mut row = String::new(); let mut clean = 0.0;
            for k in 0..60 * 60 * 30 {
                let t = k as f32 / 30.0; w.step(&BwFrame { dt: 1.0 / 30.0, elapsed: t, veil: ((t * speed - 600.0) / 600.0).clamp(0.0, 1.0), interactive: 0, play: 0, video: 0, pad: 0 });
                let left = w.terr.left.iter().sum::<u32>() as f32 / all; if left == 0.0 && t > 5.0 && clean == 0.0 { clean = t }
                if k % (30 * 60) == 30 { row += &format!(" {:.0}/{:.0}", w.terr.bare() * 100.0, left * 100.0) }
                if w.terr.bare() == 0.0 { println!("{cw}x{ch} speed {speed}: writing gone at {:.1} min, desktop at {:.1} min; per minute desktop/writing left %:{row}  {}", clean / 60.0, t / 60.0, w.stats()); return }
            }
            println!("NOT cleared in an hour:{row}  {}", w.stats());
        }
        // eyes OUTDIR SEED: a worm comes apart, and what its eyes do for half a minute, a picture every half second
        "eyes" => {
            let (cw, ch) = (800, 500); let s = synthetic(cw, ch); let f = fog_of(&s, cw, ch);
            let mut w = World::new(cw, ch, 1600.0, 1000.0, &s, &f, &[], 0.0, a[2].parse().unwrap(), 4.0); let mut t = 0.0f32;
            while t < 1200.0 && w.terr.bare() > 0.0 || t < 330.0 { w.step(&frame(t, 1.0 / 30.0, false)); t += 1.0 / 30.0 }
            let at = |w: &World| w.bits.iter().filter(|b| b.kind == bits::Kind::Eye).map(|b| (b.x, b.y, b.age, b.tone[2])).collect::<Vec<_>>();
            w.bits.clear();
            while at(&w).is_empty() { w.step(&frame(t, 1.0 / 60.0, false)); t += 1.0 / 60.0 }
            for k in 0..30 * 60 {
                w.step(&frame(t, 1.0 / 60.0, false)); t += 1.0 / 60.0; let e = at(&w); if e.is_empty() { break }
                if k % 30 == 0 { let (iw, ih, d) = render(&w, &s, &f, &f, (e[0].0 - 45.0, e[0].1 - 32.0, 90.0, 60.0), 5.0); write_ppm(&format!("{}/e{:02}.ppm", a[1], k / 30), iw, ih, &d); println!("{:.0} {e:.1?}", t) }
            }
        }
        // tails SEED: how much bodies shake. A joint that moves back against its own last move, frame to frame.
        "tails" => {
            let (cw, ch) = (800, 500); let s = synthetic(cw, ch); let f = fog_of(&s, cw, ch);
            let mut w = World::new(cw, ch, 1600.0, 1000.0, &s, &f, &[], 0.0, a[1].parse().unwrap(), 4.0); let n = w.worms.len();
            let mut past: Vec<Vec<[(f32, f32); worms::NODES]>> = vec![vec![]; n]; let mut sum = [0.0f64; worms::NODES]; let (mut m, mut bad) = (0u64, 0u64); let mut by = std::collections::BTreeMap::new();
            let hz: f32 = arg(2).map_or(60.0, |v| v.parse().unwrap()); for k in 0..(hz * 400.0) as u32 {
                w.step(&frame(k as f32 / hz, 1.0 / hz, false));
                for (i, q) in w.worms.iter().enumerate() {
                    if !q.shown() { past[i].clear(); continue }
                    past[i].push(q.drawn); if past[i].len() > 3 { past[i].remove(0); } if past[i].len() < 3 { continue }
                    let p = &past[i]; let mut worst = 0.0f32;
                    for j in 0..worms::NODES {
                        let v = |a: usize| (p[a + 1][j].0 - p[a][j].0, p[a + 1][j].1 - p[a][j].1); let (u, v) = (v(0), v(1));
                        let turn = if u.0 * v.0 + u.1 * v.1 < 0.0 { u.0.hypot(u.1).min(v.0.hypot(v.1)) } else { 0.0 };
                        sum[j] += turn as f64; worst = worst.max(turn);
                    }
                    m += 1; let e = by.entry((q.ai.mood as u8, q.grounded < 0.1)).or_insert((0u32, 0u32)); e.0 += 1; if worst > 0.5 { bad += 1; e.1 += 1 }
                }
            }
            println!("back and forth per joint, px a frame: {:.3?}; frames with a joint shaking over half a px: {:.1}%  {by:?}", sum.map(|v| v / m as f64), bad as f64 * 100.0 / m as f64);
        }
        "bench" => {
            let (cw, ch, shot, fog) = load(&a[1], &a[2]);
            let t0 = std::time::Instant::now();
            let mut w = World::new(cw, ch, cw as f32 * 2.0, ch as f32 * 2.0, &shot, &fog, &[], 0.0, 7, 4.0);
            println!("{cw}x{ch} cells, new {:.0} ms", t0.elapsed().as_secs_f32() * 1000.0);
            let mut t = 0.0f32;
            for (name, end) in [("0-120", 120.0f32), ("120-150", 150.0), ("150-300", 300.0), ("300-600", 600.0)] {
                let mut v = vec![]; let (mut tiles, mut verts) = (0usize, 0usize);
                while t < end { let s = std::time::Instant::now(); w.step(&frame(t, 1.0 / 60.0, false)); v.push(s.elapsed().as_secs_f32() * 1000.0); t += 1.0 / 60.0; tiles += w.terr.dirty.iter_mut().map(|d| std::mem::take(d) as usize).sum::<usize>(); verts += w.layers[0].len() + w.layers[1].len() }
                let n = v.len(); let mean = v.iter().sum::<f32>() / n as f32; v.sort_by(f32::total_cmp);
                println!("T {name}: mean {mean:.3} ms, p99 {:.3}, max {:.3}; {:.1} dirty tiles and {} vertices a frame", v[n * 99 / 100], v[n - 1], tiles as f32 / n as f32, verts / n);
            }
            println!("{}", w.stats());
        }
        _ => panic!("frames, chan, soak, fight, clear, eyes or bench"),
    }
}

//! Rules that must hold, without a window. The long runs are in examples/lab.rs.
use burrow_core::{guns::*, rope::*, util::*, worms::*, *};

fn desk(cw: usize, ch: usize) -> (Vec<u8>, Vec<u8>) {
    let mut s = vec![18u8; cw * ch * 3];
    let mut r = 7u32; let mut rnd = || { r ^= r << 13; r ^= r >> 17; r ^= r << 5; r };
    // letters 3x6 cells, 4 apart, lines 13 apart
    for row in 0..ch / 13 { let y = row * 13 + 5; let mut x = 8; while x < cw * 2 / 3 { if rnd() % 6 != 0 { for a in 0..3 { for b in 0..6 { if rnd() % 5 < 3 && y + b < ch { for c in 0..3 { s[((y + b) * cw + x + a) * 3 + c] = 200 } } } } } x += 4 } }
    let f = vec![40u8; s.len()]; (s, f)
}
fn world(cw: usize, ch: usize, holes: &[[f32; 4]], seed: u32) -> World { let (s, f) = desk(cw, ch); World::new(cw, ch, cw as f32 * 2.0, ch as f32 * 2.0, &s, &f, holes, 0.0, seed, 4.0) }
fn frame(t: f32, dt: f32, play: bool, video: bool) -> BwFrame { BwFrame { dt, elapsed: t, veil: ((t - 150.0) / 150.0).clamp(0.0, 1.0), interactive: (play || t >= 120.0) as u8, play: play as u8, video: video as u8, pad: 0 } }

/// The rope is the earlier game's: the same swing, tick by tick, as its own rules give (src/sim.rs there).
#[test] fn the_rope_swings_as_in_the_game() {
    let mut w = world(800, 500, &[], 3);
    for (i, p) in w.terr.px.chunks_mut(4).enumerate() { p[1] = 255; p[0] = if i / 800 < 10 { 255 } else { 0 } }
    for (far, reel) in [(80.0f64, 0.0f64), (150.0, 0.0), (200.0, 1.0)] {
        // theirs, from the hook at 0, 0
        let (mut x, mut y, mut vx, mut vy, mut len) = (far * 0.6, far * 0.8, 0.0f64, 0.0f64, far * 0.65);
        let k = K as f64; let q = &mut w.worms[0];
        q.place(800.0 + (x * k) as f32, 19.0 + (y * k) as f32); q.life = Life::Alive; q.grown = 1.0; q.ai = Default::default();
        q.rope = Rope { hook: Hook::Held, x: 800.0, y: 19.0, len: (len * k) as f32, ..Default::default() };
        q.wish = Wish { reel: -REEL * reel as f32, ..Default::default() };
        let (mut off, mut high) = (0.0f64, 1e9f64);
        for t in 1..=90 {
            len = (len - 2.4 * reel).max(12.0);
            let d = x.hypot(y);
            if d > len { let (ux, uy) = (-x / d, -y / d); let out = -(vx * ux + vy * uy); let f = ((d - len) * 0.012 + out.max(0.0) * 0.12).min(0.55); vx += ux * f; vy += uy * f }
            vy += 0.09; vx *= 0.997; vy *= 0.997; x += vx; y += vy;
            for _ in 0..(t * 120 / 45 - (t - 1) * 120 / 45) { w.move_worm(0, 1.0 / 120.0) }
            let q = &w.worms[0]; if y * k < 12.0 { break }   // at the roof bodies differ
            off = off.max((q.x as f64 - 800.0 - x * k).hypot(q.y as f64 - 19.0 - y * k)); high = high.min(y * k);
        }
        println!("rope {far}, reeling {reel}: never more than {off:.0} px from the earlier game's, up to {high:.0} px under the hook");
        assert!(off < 22.0 && w.worms[0].rope.held());
    }
}
#[test] fn letting_go_keeps_speed_and_a_lost_hold_lets_go() {
    let mut w = world(400, 300, &[], 3);
    for (i, p) in w.terr.px.chunks_mut(4).enumerate() { p[1] = 255; p[0] = if i / 400 < 10 { 255 } else { 0 } }
    w.worms[0].place(400.0, 219.0); w.worms[0].life = Life::Alive; w.worms[0].vx = 400.0;
    w.worms[0].rope = Rope { hook: Hook::Held, x: 400.0, y: 19.0, len: 200.0, ..Default::default() };
    for _ in 0..20 { w.move_worm(0, 1.0 / 120.0) }
    let before = hyp(w.worms[0].vx, w.worms[0].vy); w.worms[0].rope.drop(); w.move_worm(0, 1.0 / 120.0); let after = hyp(w.worms[0].vx, w.worms[0].vy);
    assert!((after / before - 1.0).abs() < 0.04, "{before} {after}");
    w.worms[0].rope = Rope { hook: Hook::Held, x: 400.0, y: 19.0, len: 200.0, ..Default::default() };
    w.blast(400.0, 15.0, 34.0, 0, 0); w.move_worm(0, 1.0 / 120.0);
    assert!(!w.worms[0].rope.on());
}

/// Share of the letters' own fine detail that shows in another picture (1 = the same, 0 = nothing).
fn echo(a: &[f32], b: &[f32], cw: usize, ch: usize) -> f32 {
    let fine = |v: &[f32]| { let mut o = vec![0.0; v.len()]; for y in 7..ch - 7 { for x in 7..cw - 7 { let mut s = 0.0; for q in -6i32..=6 { for p in -6i32..=6 { s += v[(y as i32 + q) as usize * cw + (x as i32 + p) as usize] } } o[y * cw + x] = v[y * cw + x] - s / 169.0 } } o };
    let (a, b) = (fine(a), fine(b)); let dot = |p: &[f32], q: &[f32]| p.iter().zip(q).map(|(x, y)| (x * y) as f64).sum::<f64>();
    (dot(&a, &b) / (dot(&a, &a) * dot(&b, &b)).sqrt().max(1e-9)) as f32
}
#[test] fn no_letters_left_in_stone_or_holes() {
    let (cw, ch) = (500, 320); let (s, _) = desk(cw, ch); let mut w = world(cw, ch, &[], 5);
    let ink: Vec<f32> = s.iter().step_by(3).map(|v| *v as f32).collect();
    let stone: Vec<f32> = w.terr.stone.iter().map(|v| *v as f32).collect();
    let mut t = 0.0; while !bw_covered(&mut w) { w.step(&frame(t, 1.0 / 30.0, false, false)); t += 1.0 / 30.0; assert!(t < 2400.0, "the worms never got to all of it: {}", w.stats()) }
    println!("desktop gone after {:.0} min", t / 60.0); assert!(w.terr.px.chunks(4).all(|p| p[1] == 255));
    let solid: Vec<f32> = w.terr.px.chunks(4).map(|p| p[0] as f32).collect(); let hard: Vec<f32> = w.terr.px.chunks(4).map(|p| p[2] as f32).collect();
    let (a, b, c) = (echo(&ink, &stone, cw, ch), echo(&ink, &solid, cw, ch), echo(&ink, &hard, cw, ch));
    println!("letters echoed: stone map {a:.3}, solidity at veil 1 {b:.3}, hardness at veil 1 {c:.3} (letters themselves 1.000)");
    assert!(a.abs() < 0.08 && b.abs() < 0.08 && c.abs() < 0.08);
}

#[test] fn the_quiet_start_is_quiet() {
    let mut dirt = 0;   // beside a video: only this, and some of it
    for seed in 1..9 { for video in [false, true] {
        let mut w = world(600, 400, &[], seed); let mut t = 0.0;
        while t < 400.0 {
            w.step(&frame(t, 1.0 / 30.0, false, video));
            let n = w.worms.iter().filter(|q| q.shown()).count();
            if t < 45.0 { assert_eq!((n, w.dug, w.terr.bare() < 0.9999 && t > 1.0), (0, 0, false)) } if t < 90.0 { assert!(n <= 1 && w.ropes == 0) } if t < 120.0 { assert!(n <= 4 && w.thrown == 0) }
            if !(15.0..47.0).contains(&t) { assert!(w.bulges[3] < 0.01) } assert!(w.bulges[3] <= 2.0);
            t += 1.0 / 30.0;
        }
        if video { assert_eq!(w.thrown, 0, "grenades over a video"); dirt += w.clods } else { assert!(w.thrown > 0) }
    } }
    assert!(dirt > 0, "no dirt thrown beside a video");
}

#[test] fn random_hands() {
    let hole = [300.0, 200.0, 320.0, 180.0];
    for seed in 1..13u32 {
        let play = seed % 2 == 0; let mut w = world(600, 400, &[hole], seed); let mut r = Rng::new(seed * 77); let mut t = if play { 0.0 } else { 110.0 }; let (mut joined, mut inside) = (0, 0);
        for _ in 0..30 * 420 {
            for _ in 0..r.n(4) {
                let (x, y) = (r.r(-300.0, 1500.0), r.r(-300.0, 1100.0));
                match r.n(9) { 0 | 1 => w.pointer(x, y), 2 => w.button(r.n(3) as u8, r.f() < 0.5, x, y), 3 if r.f() < 0.1 => w.pointer_gone(), 4 if r.f() < 0.02 => w.pointer(f32::NAN, y), _ => w.key(r.n(24) as u8, r.f() < 0.5) }
            }
            // now and then everyone lets go for a while
            let dt = if r.f() < 0.01 { r.r(0.0, 0.4) } else { 1.0 / 30.0 };
            w.step(&frame(t, dt, play, seed % 3 == 0)); t += 1.0 / 30.0;
            joined = joined.max(w.steered(0) as u8);
            for q in &w.worms { if q.shown() {
                assert!(q.x.is_finite() && q.y.is_finite() && q.x >= 0.0 && q.x <= 1200.0 && q.y >= 0.0 && q.y <= 800.0);
                if q.x > hole[0] + 3.0 && q.x < hole[0] + hole[2] - 3.0 && q.y > hole[1] + 3.0 && q.y < hole[1] + hole[3] - 3.0 && q.ai.mood != ai::Mood::Hang { inside += 1 }
            } }
            for l in &w.layers { assert!(l.len() < 200_000 && l.len() % 3 == 0); for v in l { assert!(v.x.is_finite() && v.y.is_finite() && (v.a == 0 || v.r <= v.a.saturating_add(1) && v.g <= v.a.saturating_add(1))) } }
        }
        for y in 100..190 { for x in 150..310 { let p = &w.terr.px[(y * 600 + x) * 4..]; assert_eq!((p[0], p[1]), (255, 0), "video hole touched") } }
        assert_eq!(joined, 1); assert_eq!(inside, 0, "a worm inside the video");
        println!("seed {seed}: {}", w.stats());
    }
}

#[test] fn first_input_brings_a_worm_and_keys_do_what_they_say() {
    let mut w = world(600, 400, &[], 4); let h = 1.0 / 60.0; let mut t = 0.0;
    let mut run = |w: &mut World, s: f32| { for _ in 0..(s / h) as i32 { w.step(&frame(t, h, true, false)); t += h } };
    run(&mut w, 5.0); assert!(w.worms.iter().all(|q| !q.shown()));
    w.pointer(700.0, 500.0); run(&mut w, 0.1); assert!(!w.worms[0].shown(), "a resting pointer is not a player");
    w.pointer(720.0, 500.0); run(&mut w, 0.1); assert!(w.worms[0].alive() && hyp(w.worms[0].x - 720.0, w.worms[0].y - 500.0) < 200.0);
    // clear air over a flat floor of earth
    for (i, p) in w.terr.px.chunks_mut(4).enumerate() { p[1] = 255; p[2] = 0; p[0] = if i / 600 < 330 { 0 } else { 255 } }
    let calm = |w: &mut World| { for (k, q) in w.worms.iter_mut().enumerate() { q.health = 100.0; if k > 0 { q.life = Life::Out } } };
    w.worms[0].place(500.0, 640.0); calm(&mut w); run(&mut w, 0.5);
    let x = w.worms[0].x; w.key(play::RIGHT, true); run(&mut w, 1.0); assert!(w.worms[0].x > x + 100.0, "walks right: {x} {}", w.worms[0].x);
    w.key(play::RIGHT, false); run(&mut w, 0.3); assert!(w.worms[0].vx.abs() < 5.0, "and stops: {} {}", w.worms[0].vx, w.worms[0].grounded);
    let y = w.worms[0].y; let mut top = y; let mut ups = 0; let mut was = 0.0; w.key(play::JUMP, true);
    for _ in 0..200 { run(&mut w, h * 1.01); top = top.min(w.worms[0].y); let v = w.worms[0].vy; if v < -100.0 && was >= -100.0 { ups += 1 } was = v }
    w.key(play::JUMP, false); println!("jump {:.0} px, {ups} in 3.3 s", y - top); assert!((y - top - 61.0).abs() < 6.0 && ups >= 2, "as high as in the earlier game, and again while held");
    run(&mut w, 1.6);
    // each thing in hand does its own
    let (n, y) = (w.thrown, w.worms[0].y); w.button(0, true, w.worms[0].x + 260.0, y); w.button(0, false, w.worms[0].x + 260.0, y); run(&mut w, 0.1); assert_eq!(w.thrown, n + 1); assert!(w.worms[0].load[Gun::M79 as usize] > 1.5, "one round, then it loads");
    w.key(play::PICK + 2, true); run(&mut w, 2.0); assert_eq!(w.players[0].gun, Gun::Dirt);
    let n = w.piled; let to = w.worms[0].x - 250.0; w.button(0, true, to, 655.0); run(&mut w, 1.2); w.button(0, false, to, 655.0); run(&mut w, 0.8); assert!(w.clods >= 3 && w.piled > n + 200, "{} {}", w.clods, w.piled);
    // the rope is there while a button for it is down, whatever is in hand; Space lets go
    w.terr.px.chunks_mut(4).take(600 * 20).for_each(|p| p[0] = 255);
    for (pick, b) in [(play::PICK + 2, 1u8), (play::PICK, 1)] {
        w.worms[0].place(600.0, 330.0); w.key(pick, true); w.button(b, true, 640.0, 20.0); run(&mut w, 0.6); assert!(w.worms[0].rope.held());
        let len = w.worms[0].rope.len; assert!(len < 215.0, "hauls up: {len}"); w.key(play::UP, true); run(&mut w, 0.4); w.key(play::UP, false); assert!(w.worms[0].rope.len < len - 60.0, "reels in");
        w.button(b, false, 640.0, 20.0); run(&mut w, 0.05); assert!(!w.worms[0].rope.on(), "goes with the button");
        w.button(b, true, 640.0, 20.0); run(&mut w, 0.5); w.key(play::JUMP, true); w.key(play::JUMP, false); run(&mut w, 0.1); assert!(!w.worms[0].rope.on(), "Space lets go");
        w.button(b, false, 640.0, 20.0);
    }
    run(&mut w, 7.0); assert!(w.steered(0)); run(&mut w, 1.5); assert!(!w.steered(0), "left alone it plays by itself");
}

#[test] fn the_abi_takes_nonsense() { unsafe {
    let nul = std::ptr::null_mut(); assert!(bw_failed(nul)); bw_step(nul, std::ptr::null()); bw_free(nul); assert!(bw_new(std::ptr::null()).is_null());
    let (s, f) = desk(300, 200); let holes = [100.0f32, 100.0, 50.0, 50.0];
    let q = BwInit { cw: 300, ch: 200, w: 599.0, h: 399.0, shot: s.as_ptr(), plain: s.as_ptr(), fog: f.as_ptr(), holes: holes.as_ptr(), n_holes: 1, top: 30.0, seed: 0, speed: 4.0 };
    let w = bw_new(&q); drop((s, f)); assert!(!w.is_null());
    for k in 0..12_000 { bw_step(w, &frame(k as f32 / 30.0, 1.0 / 30.0, false, false)) }
    bw_step(w, &BwFrame { dt: f32::NAN, elapsed: f32::INFINITY, veil: f32::NAN, interactive: 1, play: 0, video: 0, pad: 0 });
    bw_key(w, 200, 1); bw_button(w, 9, 1, f32::NAN, 1e30); bw_pointer(w, 1e30, -1e30); assert!(!bw_take_dirty(w, 9999));
    let mut n = 0; assert!(!bw_verts(w, 1, &mut n).is_null() && n > 0); assert!(!bw_verts(w, 7, &mut n).is_null()); assert!(!bw_bulges(w).is_null() && !bw_pixels(w).is_null());
    let mut b = [1u8; 24]; assert_eq!(bw_stats(w, b.as_mut_ptr(), 24), 23); assert_eq!(b[23], 0); assert!(!bw_failed(w));
    // after a panic everything is a no-op
    (*w).worms.clear(); std::panic::set_hook(Box::new(|_| {})); bw_step(w, &frame(1.0, 0.01, false, false)); let _ = std::panic::take_hook();
    assert!(bw_failed(w)); bw_step(w, &frame(1.0, 0.01, false, false)); assert!(bw_verts(w, 1, &mut n).is_null() && n == 0); bw_free(w);
} }

/// The desktop gone at once, instead of after a quarter of an hour of shooting.
fn bury(w: &mut World) { for p in w.terr.px.chunks_mut(4) { if p[1] < 255 { p[0] = 255; p[1] = 255 } } let (a, b) = (w.terr.w, w.terr.h); w.terr.mark(0, 0, a, b) }
/// An open arena with every worm out, at rest and spared.
fn arena(seed: u32) -> (World, f32) {
    let mut w = world(800, 500, &[], seed); let mut t = 0.0;
    while t < 125.0 { w.step(&frame(t, 1.0 / 30.0, false, false)); t += 1.0 / 30.0 }
    bury(&mut w);
    while t < 310.0 { w.step(&frame(t, 1.0 / 30.0, false, false)); t += 1.0 / 30.0 }
    for q in w.worms.iter_mut() { q.spare = 1e6; if !q.alive() { q.place(800.0, 500.0); q.life = Life::Alive; q.size = 1.0; q.grown = 1.0 } }
    (w, t)
}
#[test] fn taking_over_a_worm_lets_go_of_its_rope() {
    let (mut w, t) = arena(3);
    let hang = |w: &mut World| w.worms[0].rope = Rope { hook: Hook::Held, x: w.worms[0].x, y: 0.0, len: w.worms[0].y, ..Default::default() };
    hang(&mut w); w.key(play::RIGHT, true);
    assert!(!w.worms[0].rope.on()); w.step(&frame(t, 1.0 / 60.0, false, false)); assert!(w.worms[0].player && !w.worms[0].rope.on());
    hang(&mut w); w.key(play::LEFT, true); assert!(w.worms[0].rope.on(), "their own stays");
}
/// Nobody plays, a third too much of the ground is gone: they shoot it full again.
#[test] fn an_empty_world_is_shot_full_again() {
    let (mut w, mut t) = arena(6);
    for (i, p) in w.terr.px.chunks_mut(4).enumerate() { let (x, y) = (i % 800, i / 800); p[0] = if (x / 90 + y / 80) % 3 == 0 { 255 } else { 0 } }
    w.terr.mark(0, 0, 800, 500); for _ in 0..60 { w.step(&frame(t, 1.0 / 30.0, false, false)); t += 1.0 / 30.0 }
    let (from, n, p) = (w.terr.open(), w.clods, w.piled);
    for _ in 0..30 * 90 { w.step(&frame(t, 1.0 / 30.0, false, false)); t += 1.0 / 30.0 }
    println!("open {from:.2} to {:.2} in 90 s with {} clods, {} cells piled, {} healed", w.terr.open(), w.clods - n, w.piled - p, w.terr.healed);
    assert!(from > 0.55 && w.terr.open() < 0.45 && w.clods > n + 60);
}

/// The speed setting brings the takeover on sooner; it must not hurry anyone in it.
#[test] fn speed_leaves_the_play_alone() {
    let run = |speed: f32| {
        let (cw, ch) = (600, 300);
        let (s, f) = desk(cw, ch);
        let mut w = World::new(cw, ch, 1200.0, 600.0, &s, &f, &[], 0.0, 5, speed);
        // straight to the arena, all of it earth, then a minute of play
        bury(&mut w); let mut t = 1300.0 / speed; let (mut far, mut n) = (0.0f64, 0u32);
        for k in 0..60 * 90 {
            t += 1.0 / 60.0;
            let was: Vec<_> = w.worms.iter().map(|q| (q.alive(), q.x, q.y)).collect();
            w.step(&BwFrame { dt: 1.0 / 60.0, elapsed: t, veil: 1.0, interactive: 0, play: 0, video: 0, pad: 0 });
            if k > 60 * 30 { for (q, o) in w.worms.iter().zip(was) { let d = (q.x - o.1).hypot(q.y - o.2); if q.alive() && o.0 && d < 40.0 { far += d as f64; n += 1 } } }
        }
        (w.now, far / n as f64 * 60.0)
    };
    let (a, b) = (run(4.0), run(16.0));
    println!("px/s at 4: {:.0}, at 16: {:.0}", a.1, b.1);
    assert!((a.0 - b.0).abs() < 1e-6);
    assert!((a.1 / b.1 - 1.0).abs() < 0.35, "{a:?} {b:?}");
}

/// Lobbed, and gone the moment it meets the ground.
#[test] fn the_round_goes_off_on_impact() {
    let mut w = world(600, 300, &[], 3);
    for (i, p) in w.terr.px.chunks_mut(4).enumerate() { p[1] = 255; p[2] = 0; p[0] = if i / 600 >= 250 { 255 } else { 0 } }
    let mut q = Worm::new(); q.x = 200.0; q.y = 460.0; q.gun = Gun::M79; q.aim = w.lob(200.0, 460.0, 600.0, 499.0, false, Gun::M79).unwrap();
    w.launch(0, &mut q);
    let (mut t, mut top) = (0.0, 460.0f32); let mut last = (0.0, 0.0);
    while !w.shots.is_empty() { last = (w.shots[0].x, w.shots[0].y); top = top.min(last.1); w.move_shots(1.0 / 120.0); t += 1.0 / 120.0; assert!(t < 3.0) }
    println!("landed {:.0},{:.0} after {t:.2} s, {:.0} px up", last.0, last.1, 460.0 - top);
    assert_eq!(w.blasts, 1); assert!((last.0 - 600.0).abs() < 30.0 && top < 456.0);
    assert!(!w.terr.solid(last.0, 510.0));
}

/// Two of them face to face on open ground, 160 px apart.
fn pair(gun: Gun) -> World {
    let mut w = world(600, 300, &[], 3); w.t_scene = 400.0; w.joined = true; w.thrown = 1;
    for (i, p) in w.terr.px.chunks_mut(4).enumerate() { p[1] = 255; p[2] = 0; p[0] = if i / 600 >= 250 { 255 } else { 0 } }
    for (k, x) in [(0, 400.0), (1, 560.0)] { let q = &mut w.worms[k]; q.place(x, 492.0); q.life = Life::Alive; q.size = 1.0; q.grown = 1.0; q.gun = gun; q.aim = (1.0, match gun { Gun::M79 | Gun::Dirt => -0.12, _ => 0.0 }) }
    w
}
/// Every gun does about the damage it does in the earlier game, runs dry, and loads again.
#[test] fn guns_hurt_run_dry_and_load() {
    let h = 1.0 / 120.0;
    for (gun, least, most) in [(Gun::Chain, 8.0, 8.1), (Gun::M79, 60.0, 81.0), (Gun::Dirt, 4.0, 4.1)] {
        let mut w = pair(gun); let mut q = std::mem::replace(&mut w.worms[0], Worm::new()); w.launch(0, &mut q); w.worms[0] = q;
        for _ in 0..240 { w.move_shots(h) }
        let took = 100.0 - w.worms[1].health; println!("{gun:?} took {took:.0}"); assert!(took >= least && took <= most, "{gun:?} {took}");
    }
    let mut w = pair(Gun::Chain); w.worms[1].life = Life::Out;
    let (mut t, mut dry) = (0.0, 0.0); let n = w.thrown;
    while t < 12.0 { w.worms[0].wish = Wish { fire: true, ..Default::default() }; w.move_worm(0, h); w.shots.clear(); t += h; if dry == 0.0 && w.worms[0].load[0] > 0.0 { dry = t } }
    println!("dry after {dry:.1} s, {} shots in 12 s", w.thrown - n); assert!((dry - 40.0 * 5.0 / 45.0).abs() < 0.6 && (60..=80).contains(&(w.thrown - n)));
}
/// Dirt changes the desktop where it lands and in a thin rim around that, not in a square.
#[test] fn dirt_leaves_no_square() {
    for salt in 0..20 {
        let mut w = world(600, 400, &[], 5); let was = w.terr.px.clone(); let (cw, n) = (w.terr.w, w.terr.px.len() / 4);
        let noise = Noise::new(&mut Rng::new(9)); assert!(w.terr.lump(610.0, 420.0, CLOD * 1.6, &noise, salt as f32 * 2.3, &[]) > 100);
        let earth: Vec<(i32, i32)> = (0..n).filter(|i| w.terr.px[i * 4 + 1] == 255).map(|i| ((i % cw) as i32, (i / cw) as i32)).collect();
        for i in (0..n).filter(|i| w.terr.px[i * 4..i * 4 + 4] != was[i * 4..i * 4 + 4]) {
            let (x, y) = ((i % cw) as i32, (i / cw) as i32); assert!(earth.iter().any(|e| (e.0 - x).abs() <= 2 && (e.1 - y).abs() <= 2), "changed at {x},{y}, away from the dirt");
        }
    }
}
/// Along the bottom of the screen a worm is all there, not half below it.
#[test] fn the_bottom_cuts_nobody_off() {
    let mut all = 0;
    for seed in 1..4 {
        let mut w = world(600, 400, &[], seed); w.worms[0].place(300.0, 780.0); w.worms[0].life = Life::Alive; w.worms[0].size = 1.0; w.worms[0].grown = 1.0; let mut t = 130.0; let mut n = 0;
        for k in 0..60 * 40 {
            if k % 120 == 0 { w.key(play::RIGHT, k % 240 == 0); w.key(play::LEFT, k % 240 != 0) }
            w.step(&frame(t, 1.0 / 60.0, true, false)); t += 1.0 / 60.0; let q = &w.worms[0]; if !q.alive() || q.y < 780.0 { continue }
            n += 1; for b in &q.body[1..] { assert!(b.1 + q.r() * 0.6 <= 800.0, "{:?}", q.body) }
        }
        all += n;
    }
    assert!(all > 300, "{all}");
}
/// What it is all about: words and boxes hold a worm up and hold its rope, the bare desktop does not.
#[test] fn words_and_boxes_hold_a_worm_and_its_rope() {
    let (cw, ch) = (600usize, 400usize);
    // a line of words across the middle, a box below and to the right of it
    let shot: Vec<u8> = (0..cw * ch).flat_map(|i| { let (x, y) = (i % cw, i / cw); let word = (200..206).contains(&y) && x % 6 < 4 && x % 40 < 34; let side = (300..500).contains(&x) && (300..302).contains(&y);
        if word || side { [225u8, 225, 225] } else { [22, 24, 30] } }).collect();
    let mut w = World::new(cw, ch, 1200.0, 800.0, &shot, &vec![60u8; cw * ch * 3], &[], 0.0, 3, 4.0);
    for (x, y, floor) in [(300.0, 370.0, 400.0), (800.0, 560.0, 600.0)] {
        let q = &mut w.worms[0]; q.place(x, y); q.life = Life::Alive; q.size = 1.0; q.grown = 1.0; q.rope.drop();
        for _ in 0..240 { w.worms[0].wish = Wish { mx: 0.5, ..Default::default() }; w.move_worm(0, 1.0 / 120.0) }
        let q = &w.worms[0]; assert!(q.x > x + 40.0 && q.y < floor && q.y > floor - 24.0, "walks along the top of it: {} {}", q.x, q.y);
        // from below, up into it
        let q = &mut w.worms[0]; q.place(x, floor + 90.0); q.wish = Wish { throw: Some((0.0, -1.0)), ..Default::default() };
        for _ in 0..60 { w.move_worm(0, 1.0 / 120.0); w.worms[0].wish = Wish::default() }
        let q = &w.worms[0]; assert!(q.rope.held() && (q.rope.y - floor).abs() < 20.0, "holds: {} {}", q.rope.held(), q.rope.y);
    }
}
/// The panel shows while somebody is at it, says what is loading, and goes when they stop.
#[test] fn the_panel_comes_and_goes() {
    let mut w = world(600, 400, &[], 3); let mut t = 130.0; let mut go = |w: &mut World, s: f32| for _ in 0..(s * 60.0) as i32 { w.step(&frame(t, 1.0 / 60.0, true, false)); t += 1.0 / 60.0 };
    go(&mut w, 1.0); assert_eq!(w.panel()[0], 0.0);
    w.key(play::RIGHT, true); go(&mut w, 5.0); assert_eq!(w.panel()[0], 1.0, "a key held down counts"); w.key(play::RIGHT, false);
    for (k, g) in ALL.into_iter().enumerate() { w.key(play::PICK + k as u8, true); go(&mut w, 0.1); assert_eq!((w.panel()[1], w.worms[0].gun), (k as f32, g)) }
    w.key(play::NEXT, true); go(&mut w, 0.1); assert_eq!(w.panel()[1], 0.0); w.key(play::BACK, true); w.key(play::BACK, true); go(&mut w, 1.0); assert_eq!(w.panel()[1], 1.0);
    w.key(play::FIRE, true); go(&mut w, 0.2); w.key(play::FIRE, false); assert!(w.panel()[3] < 0.0, "loading"); go(&mut w, 2.5); assert_eq!((w.panel()[0], w.panel()[3]), (1.0, 1.0));
    go(&mut w, 1.0); assert_eq!(w.panel()[0], 0.0);
}
/// Dark red pieces close to the ground's own shade, two eyes, drops that soak in, and in the end nothing left lying about.
#[test] fn a_worm_comes_apart_and_the_mess_goes() {
    use bits::Kind;
    let mut w = pair(Gun::M79); w.hurt(1, 500.0, 200.0, -100.0, 0);
    let n = |w: &World, k: Kind| w.bits.iter().filter(|b| b.kind == k).count();
    assert!((14..=18).contains(&n(&w, Kind::Meat)) && n(&w, Kind::Eye) == 2 && n(&w, Kind::Drop) == 26);
    for b in &w.bits { if b.kind == Kind::Meat { assert!(b.tone[0] <= 150.0 && b.tone[0] > b.tone[1] * 1.15 && b.r >= 7.0 * 0.33 - 0.01 && b.r <= 7.0 * 0.8 + 0.01) } }
    for _ in 0..60 * 3 { w.move_bits(1.0 / 60.0) }
    let stains = n(&w, Kind::Stain); let still = w.bits.iter().filter(|b| b.kind == Kind::Meat && b.vx.abs() < 4.0 && b.vy.abs() < 8.0).count();
    println!("{stains} stains, {still} pieces at rest"); assert!(stains > 9 && still > 10);
    w.terr.dig(560.0, 505.0, 400.0, 60000.0); for _ in 0..40 { w.move_bits(1.0 / 60.0) } assert!(n(&w, Kind::Stain) < stains / 3, "stains go with the earth");
    for _ in 0..60 * 20 { w.move_bits(1.0 / 60.0) } assert_eq!(n(&w, Kind::Meat) + n(&w, Kind::Stain), 0);
    for _ in 0..60 * 30 { w.move_bits(1.0 / 60.0) } assert_eq!(n(&w, Kind::Eye), 0, "the eyes nod off in the end");
}
/// The eyes left behind blink, one at a time, and jump when somebody comes by.
#[test] fn eyes_blink_and_jump() {
    use bits::Kind;
    let mut w = pair(Gun::M79); w.hurt(1, 500.0, 0.0, 0.0, 0); w.worms[0].life = Life::Out;
    for _ in 0..60 * 4 { w.move_bits(1.0 / 60.0) }
    let eyes = |w: &World| w.bits.iter().filter(|b| b.kind == Kind::Eye).map(|b| (b.x, b.y, b.tone[2])).collect::<Vec<_>>();
    let (mut shut, mut both, mut was) = (0, 0, 0);
    for _ in 0..60 * 15 { w.move_bits(1.0 / 60.0); let n = eyes(&w).iter().filter(|e| e.2 < 0.3).count(); if n > was { shut += 1 } both += (n == 2) as u32; was = n }
    println!("{shut} blinks in 15 s, both shut for {both} frames"); assert!((4..=24).contains(&shut) && both < 60);
    let (x, y, _) = eyes(&w)[0]; w.worms[0].place(x + 12.0, y - 6.0); w.worms[0].life = Life::Alive;
    let mut top = y; for _ in 0..30 { w.move_bits(1.0 / 60.0); top = top.min(eyes(&w)[0].1) } assert!(y - top > 15.0, "jumps: {}", y - top);
    for k in 0..40 { w.burst(300.0 + k as f32 * 9.0, 480.0, 0.0, 0.0, 7.0, [150.0; 3]) } for _ in 0..60 * 5 { w.move_bits(1.0 / 60.0) } assert!(eyes(&w).len() <= 12);
}
/// Somebody plays: the others come for them. Nobody does: they mostly go about their own business.
#[test] fn they_fight_whoever_plays() {
    let run = |play: bool| { let (mut w, mut t) = arena(9); for q in w.worms.iter_mut() { q.spare = 0.0 } let n = w.kills; let shots = w.thrown;
        for k in 0..60 * 90 { if play && k % 120 == 0 { w.key(play::RIGHT, k % 240 == 0) } w.step(&frame(t, 1.0 / 60.0, play, false)); t += 1.0 / 60.0 } (w.kills - n, w.thrown - shots) };
    let (a, b) = (run(true), run(false)); println!("in 90 s: kills, shots {a:?} with a player, {b:?} without"); assert!(a.0 >= 4 && a.1 as f32 > b.1 as f32 * 1.3);
}
/// Nothing changes the desktop but what worms do: with none about it stays as it is.
#[test] fn no_worms_no_change() {
    let mut w = world(600, 400, &[], 4); let mut t = 200.0; let mut was = vec![];
    for k in 0..30 * 300 { for q in w.worms.iter_mut() { q.life = Life::Down(9.0) } w.step(&frame(t, 1.0 / 30.0, false, false)); t += 1.0 / 30.0; if k == 30 { was = w.terr.px.clone() } }
    assert!(w.terr.px == was);
}
/// The takeover stays quiet: no fire, light or blood in it until most of it is earth.
#[test] fn colour_waits_for_the_earth() {
    let mut w = world(600, 400, &[], 4); w.t_scene = 140.0; w.blast(600.0, 400.0, BLAST, 0, 0);
    w.burst(600.0, 400.0, 0.0, 0.0, 7.0, [150.0; 3]);
    assert!(w.bits.iter().all(|b| matches!(b.kind, bits::Kind::Dust | bits::Kind::Crumb)));
    w.joined = true; w.blast(600.0, 400.0, BLAST, 0, 0); assert!(w.bits.iter().any(|b| b.kind == bits::Kind::Glow));
}
/// Bodies used to shake: what lets a tail fall and what lifts it off the ground did not agree.
#[test] fn bodies_lie_still_and_do_not_shake() {
    for hz in [60.0f32, 165.0] {
        let mut w = world(800, 500, &[], 7); let mut past: Vec<Vec<[(f32, f32); NODES]>> = vec![vec![]; w.worms.len()]; let (mut n, mut bad) = (0u32, 0u32);
        for k in 0..(hz * 260.0) as u32 {
            w.step(&frame(k as f32 / hz, 1.0 / hz, false, false));
            for (i, q) in w.worms.iter().enumerate() {
                let p = &mut past[i]; if !q.shown() { p.clear(); continue }
                p.push(q.drawn); if p.len() < 3 { continue } if p.len() > 3 { p.remove(0); }
                n += 1; bad += (0..NODES).any(|j| { let v = |a: usize| (p[a + 1][j].0 - p[a][j].0, p[a + 1][j].1 - p[a][j].1); let (a, b) = (v(0), v(1)); a.0 * b.0 + a.1 * b.1 < 0.0 && hyp(a.0, a.1).min(hyp(b.0, b.1)) > 0.5 }) as u32;
            }
        }
        let share = bad as f32 / n as f32; println!("{hz} Hz: a joint jumps back in {:.2}% of frames", share * 100.0);
        assert!(share < 0.02);
    }
}
/// Solid earth with a worm in the middle.
fn block(seed: u32) -> World {
    let mut w = world(600, 300, &[], seed);
    for p in w.terr.px.chunks_mut(4) { p[0] = 255; p[1] = 255; p[2] = 0; p[3] = 255 }
    let q = &mut w.worms[0]; q.place(300.0, 300.0); q.life = Life::Alive; q.grown = 1.0; w
}
#[test] fn digging_leaves_a_tunnel_that_shows() {
    let mut w = block(1);
    for _ in 0..240 { w.worms[0].wish = Wish { mx: 1.0, ..Default::default() }; w.move_worm(0, 1.0 / 120.0) }
    let x = w.worms[0].x; assert!(x > 400.0, "{x}");
    for k in 1..8 { let a = mix(310.0, x, k as f32 / 8.0); assert!((0..5).any(|d| w.terr.tunnel(a, 300.0 - d as f32 * 3.0) > 0.8), "nothing to see at {a}") }
    let wall = w.terr.idx(350.0, 300.0 - 7.0 - 5.0); assert!(w.terr.px[wall * 4 + 3] < 250, "the ground beside it is marked too");
    assert!(w.terr.tunnel(310.0, 200.0) == 0.0);
    // dirt thrown in covers it, a blast wipes it
    let noise = Noise::new(&mut Rng::new(3)); w.terr.lump(350.0, 300.0, 20.0, &noise, 0.0, &[]); assert_eq!(w.terr.px[w.terr.idx(350.0, 300.0) * 4 + 3], 255);
    w.terr.crater(390.0, 300.0, 20.0, &noise, 0.0); assert!(w.terr.tunnel(390.0, 300.0) == 0.0);
}
#[test] fn a_worm_takes_the_tunnel_it_finds() {
    // a tunnel bends round to the right; the way there is a little below the straight line
    let mut better = 0;
    for seed in 1..=6 {
        let run = |dug: bool| {
            let mut w = block(seed); w.terr.dig(300.0, 300.0, 11.0, 60000.0);
            if dug { let mut x = 300.0; while x < 520.0 { let y = 300.0 + 34.0 * smooth(300.0, 380.0, x); w.terr.dig(x, y, 10.5, 60000.0); w.terr.track(x, y, 14.0); x += 2.0 } }
            w.worms[0].ai = Default::default(); w.along = 0.0; let mut t = 0.0;
            while w.worms[0].x < 500.0 && t < 12.0 { w.send(0, 540.0, 330.0); let wish = w.think(0, 1.0 / 60.0); w.worms[0].wish = wish; for _ in 0..2 { w.move_worm(0, 1.0 / 120.0) } t += 1.0 / 60.0 }
            (t, w.along, w.dug)
        };
        let (a, b) = (run(true), run(false)); println!("tunnel: {a:.1?}  none: {b:.1?}");
        assert!(a.0 < 12.0 && a.1 > 0.5 && b.1 < a.1); better += (a.2 * 2 < b.2) as u32;
    }
    assert!(better >= 5, "it digs far less where somebody has dug before");
}
#[test] fn tunnel_marks_wear_off_in_the_earth() {
    let mut w = block(4); for q in &mut w.worms { q.life = Life::Out } w.dir = Default::default();
    w.terr.track(700.0, 200.0, 30.0); let i = w.terr.idx(700.0, 200.0) * 4 + 3; let first = w.terr.px[i]; assert!(first < 60);
    let mut half = 0; for k in 0..30 * 200 { w.step(&frame(10.0, 1.0 / 30.0, false, false)); if k == 30 * 40 { half = w.terr.px[i] } }
    assert!(half > first && half < 200, "{first} {half}"); assert_eq!(w.terr.px[i], 255);
}

#[test] fn the_settings_hold() {
    let mut w = world(400, 300, &[], 3);
    w.tune(0, 2.0); assert_eq!(w.worms.len(), 2);
    w.tune(0, 99.0); assert_eq!(w.worms.len(), 16);
    w.tune(0, f32::NAN); w.tune(0, 0.0); assert_eq!(w.worms.len(), 16);
    // no gun at all is refused, and one that is off cannot be picked
    w.tune(3, 0.0); assert!(w.has(Gun::Chain) && w.has(Gun::M79) && w.has(Gun::Dirt));
    w.tune(3, (1 << Gun::Dirt as u8) as f32);
    w.pick(Gun::M79); assert!(w.players[0].gun == Gun::Dirt);
    // no blood, no eyes
    w.tune(1, 0.0); w.tune(2, 0.0);
    w.burst(400.0, 300.0, 0.0, 0.0, 9.0, [90.0, 70.0, 60.0]);
    assert!(!w.bits.iter().any(|b| matches!(b.kind, bits::Kind::Meat | bits::Kind::Eye)));
    w.tune(1, 1.0); w.tune(2, 1.0); w.joined = true;
    w.burst(400.0, 300.0, 0.0, 0.0, 9.0, [90.0, 70.0, 60.0]);
    assert!(w.bits.iter().any(|b| matches!(b.kind, bits::Kind::Meat)));
}

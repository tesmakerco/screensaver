//! Walking speeds through open ground, soil and stone.
use burrow_core::{util::*, worms::*, *};
#[test] fn walks_climbs_and_digs_at_sane_speeds() {
    let s = vec![20u8; 600 * 300 * 3];
    for (name, hard, wall, least, most) in [("open", 0u8, false, 100.0, 125.0), ("soil", 0, true, 60.0, 115.0), ("stone", 255, true, 8.0, 45.0)] {
        for d in [(1.0f32, 0.0f32), (-1.0, 0.0), (0.7, 0.7), (0.7, -0.7), (0.0, -1.0)] {
            if !wall && d.1 != 0.0 { continue }
            let mut w = World::new(600, 300, 1200.0, 600.0, &s, &s, &[], 0.0, 1, 4.0);
            for (i, p) in w.terr.px.chunks_mut(4).enumerate() { p[1] = 255; p[2] = hard; p[0] = if wall || i / 600 > 160 { 255 } else { 0 } }
            w.terr.dig(600.0, 300.0, 14.0, 60000.0);
            let q = &mut w.worms[0]; q.place(600.0, 300.0); q.life = Life::Alive; q.grown = 1.0;
            for _ in 0..240 { let q = &mut w.worms[0]; q.wish = if d.1 == 0.0 { Wish { mx: d.0, ..Default::default() } } else { Wish { mx: 0.0, dig: Some(d), ..Default::default() } }; w.move_worm(0, 1.0 / 120.0) }
            let q = &w.worms[0]; let v = hyp(q.x - 600.0, q.y - 300.0) / 2.0;
            println!("{name} {d:?}: {v:.0} px/s, at {:.0},{:.0}", q.x, q.y);
            assert!(v >= least && v <= most + 5.0);
        }
    }
}

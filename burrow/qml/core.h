#pragma once
// The Rust side (burrow/core/src/lib.rs). Every call is safe on a null or failed world.
#include <QtGlobal>
struct World;
extern "C" {
struct BwInit {
  quint32 cw, ch;
  float w, h;
  const uchar *shot, *plain, *fog;  // cw*ch*3
  const float *holes;
  quint32 n_holes;
  float top;
  quint32 seed;
  float speed;
};
struct BwFrame {
  float dt, elapsed, veil;
  quint8 interactive, play, video, pad;
};
struct BwVertex {
  float x, y;
  uchar r, g, b, a;
};
World *bw_new(const BwInit *);
void bw_free(World *);
void bw_tune(World *, quint8 what, float value);   // lib.rs, Tune
void bw_step(World *, const BwFrame *);
void bw_pointer(World *, float x, float y);
void bw_pointer_gone(World *);
void bw_button(World *, quint8 button, quint8 down, float x, float y);
void bw_key(World *, quint8 action, quint8 down);
void bw_panel(World *, float *out);   // 8 numbers
const uchar *bw_pixels(World *);
bool bw_take_dirty(World *, quint32 tile);
const BwVertex *bw_verts(World *, quint32 layer, quint32 *n);
const float *bw_bulges(World *);
quint32 bw_stats(World *, char *buf, quint32 cap);
bool bw_failed(World *);
bool bw_covered(World *);
}

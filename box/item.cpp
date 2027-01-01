#include "item.h"
#include <QDebug>
#include <QQuickWindow>
#include <QRandomGenerator>
#include <QSGGeometryNode>
#include <QSGOpacityNode>
#include <QSGTextureMaterial>
#include <QSGVertexColorMaterial>
#include <cmath>

using Vertex = WallpaperBox::Vertex;
namespace {
struct P { float x, y; };
struct Ink {
  std::vector<Vertex> &out;
  float soft;
  qint64 left = 40000000;      // how long it may look for ears in one frame: past that, shapes are cut roughly
  Vertex at(P p, const float *c, float k) const {
    const float a = qBound(0.f, c[3], 1.f) * k;
    auto q = [a](float v) { return uchar(qBound(0.f, v, 1.f) * a * 255 + 0.5f); };
    return {p.x, p.y, q(c[0]), q(c[1]), q(c[2]), uchar(a * 255 + 0.5f)};
  }
  void tri(P a, P b, P c, const float *t, float ka, float kb, float kc) { out.push_back(at(a, t, ka)); out.push_back(at(b, t, kb)); out.push_back(at(c, t, kc)); }
  void band(P a, P b, P c, P d, const float *t, float inner, float outer) { tri(a, b, c, t, inner, inner, outer); tri(b, d, c, t, inner, outer, outer); }
  static int around(float r) { return r < 2 ? 6 : qBound(8, int(6 + 4.5f * std::sqrt(r)), 96); }

  void disc(P o, float r, const float *t) {
    float k = 1;
    if (r < soft) { k = r / soft; r = soft; }     // smaller than a pixel: fainter instead
    const float in = qMax(0.f, r - soft / 2), ex = r + soft / 2; const int n = around(r);
    P a{1, 0};
    for (int i = 1; i <= n; i++) { const float g = i * 6.2831853f / n; const P b{std::cos(g), std::sin(g)};
      const P ai{o.x + a.x * in, o.y + a.y * in}, bi{o.x + b.x * in, o.y + b.y * in}, ae{o.x + a.x * ex, o.y + a.y * ex}, be{o.x + b.x * ex, o.y + b.y * ex};
      tri(o, ai, bi, t, k, k, k); band(ai, bi, ae, be, t, k, 0); a = b; }
  }
  void glow(P o, float r, const float *t) {
    const int n = around(r); P a{o.x + r, o.y};
    for (int i = 1; i <= n; i++) { const float g = i * 6.2831853f / n; const P b{o.x + std::cos(g) * r, o.y + std::sin(g) * r}; tri(o, a, b, t, 1, 0, 0); a = b; }
  }
  void ring(P o, float r, float thick, const float *t) {
    const float k = qMin(1.f, thick / soft), h = qMax(thick, soft) / 2, s = soft / 2; const int n = around(r + h);
    const float q[4] = {qMax(0.f, r - h - s), qMax(0.f, r - h + s), r + h - s, r + h + s};
    P a{1, 0};
    for (int i = 1; i <= n; i++) { const float g = i * 6.2831853f / n; const P b{std::cos(g), std::sin(g)};
      auto p = [&](P d, int j) { return P{o.x + d.x * q[j], o.y + d.y * q[j]}; };
      band(p(a, 1), p(b, 1), p(a, 0), p(b, 0), t, k, 0); band(p(a, 1), p(b, 1), p(a, 2), p(b, 2), t, k, k); band(p(a, 2), p(b, 2), p(a, 3), p(b, 3), t, k, 0); a = b; }
  }
  void line(P a, P b, float half, const float *t) {
    float dx = b.x - a.x, dy = b.y - a.y; const float len = std::hypot(dx, dy);
    if (len < 0.01f) { disc(a, half, t); return; }
    dx /= len; dy /= len;
    const float k = qMin(1.f, half * 2 / soft), h = qMax(half, soft / 2);
    // one outline, round at both ends, filled from the middle out
    const int cap = half < 1 ? 2 : qBound(3, around(half) / 2, 24);
    std::vector<P> dir, mid;
    const float along = std::atan2(dy, dx);
    for (int e = 0; e < 2; e++) for (int i = 0; i <= cap; i++) {
      const float g = along + 3.14159265f * (float(i) / cap - 0.5f + e);
      dir.push_back({std::cos(g), std::sin(g)}); mid.push_back(e ? a : b);
    }
    const float in = qMax(0.f, h - soft / 2), ex = h + soft / 2; const int n = int(dir.size());
    for (int i = 0; i < n; i++) { const int j = (i + 1) % n;
      const P ai{mid[i].x + dir[i].x * in, mid[i].y + dir[i].y * in}, bi{mid[j].x + dir[j].x * in, mid[j].y + dir[j].y * in}, ae{mid[i].x + dir[i].x * ex, mid[i].y + dir[i].y * ex}, be{mid[j].x + dir[j].x * ex, mid[j].y + dir[j].y * ex};
      tri(P{(a.x + b.x) / 2, (a.y + b.y) / 2}, ai, bi, t, k, k, k); band(ai, bi, ae, be, t, k, 0); }
  }
  void poly(const float *xy, int n, bool smooth, const float *t) {
    std::vector<P> p; float area = 0;
    for (int i = 0; i < n; i++) { const P q{xy[i * 2], xy[i * 2 + 1]}; if (p.empty() || std::hypot(q.x - p.back().x, q.y - p.back().y) > 0.01f) p.push_back(q); }
    while (p.size() > 1 && std::hypot(p[0].x - p.back().x, p[0].y - p.back().y) <= 0.01f) p.pop_back();
    n = int(p.size()); if (n < 3) return;
    for (int i = 0; i < n; i++) { const P a = p[i], b = p[(i + 1) % n]; area += a.x * b.y - b.x * a.y; }
    if (area < 0) std::reverse(p.begin(), p.end());
    auto side = [](P a, P b, P c) { return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x); };
    if (smooth) for (int i = 0; i < n; i++) {
      const P a = p[i], b = p[(i + 1) % n]; const float l = std::hypot(b.x - a.x, b.y - a.y); const P o{(b.y - a.y) / l * soft, -(b.x - a.x) / l * soft};
      band(a, b, {a.x + o.x, a.y + o.y}, {b.x + o.x, b.y + o.y}, t, 1, 0);
    }
    std::vector<int> v(n); for (int i = 0; i < n; i++) v[i] = i;
    // cut off ears until three corners are left
    int stuck = 0, i = 0;
    while (v.size() > 3 && stuck < int(v.size()) && left > 0) {
      const int m = int(v.size()); i %= m;
      const P a = p[v[(i + m - 1) % m]], b = p[v[i]], c = p[v[(i + 1) % m]];
      bool ear = side(a, b, c) > 0;
      left -= m;
      for (int k = 0; k < m && ear; k++) { const P q = p[v[k]]; if (k == i || k == (i + 1) % m || k == (i + m - 1) % m) continue; if (side(a, b, q) >= 0 && side(b, c, q) >= 0 && side(c, a, q) >= 0) ear = false; }
      if (!ear) { i++; stuck++; continue; }
      tri(a, b, c, t, 1, 1, 1); v.erase(v.begin() + i); stuck = 0;
    }
    if (v.size() == 3) tri(p[v[0]], p[v[1]], p[v[2]], t, 1, 1, 1);
    else for (size_t k = 1; k + 1 < v.size(); k++) tri(p[v[0]], p[v[k]], p[v[k + 1]], t, 1, 1, 1);
  }
};

struct Shapes : QSGGeometryNode {
  QSGGeometry geo{QSGGeometry::defaultAttributes_ColoredPoint2D(), 0};
  QSGVertexColorMaterial ink;
  Shapes() { geo.setDrawingMode(QSGGeometry::DrawTriangles); geo.setVertexDataPattern(QSGGeometry::StreamPattern); setGeometry(&geo); ink.setFlag(QSGMaterial::Blending); setMaterial(&ink); }
};
struct Sheet : QSGOpacityNode {
  QSGGeometryNode quad;
  QSGGeometry geo{QSGGeometry::defaultAttributes_TexturedPoint2D(), 4};
  QSGTextureMaterial clear;
  QSGOpaqueTextureMaterial solid;
  Sheet() { quad.setFlag(OwnedByParent, false); geo.setDrawingMode(QSGGeometry::DrawTriangleStrip); quad.setGeometry(&geo); clear.setFlag(QSGMaterial::Blending); quad.setMaterial(&clear); quad.setOpaqueMaterial(nullptr); appendChildNode(&quad); }
  ~Sheet() override { removeChildNode(&quad); }
};
struct Page : QSGNode {
  struct Tex { std::unique_ptr<QSGTexture> t; quint32 version = 0; };
  std::vector<Tex> tex;
};
}  // namespace

bool WallpaperBox::begin(const QString &folder, const QVariantMap &world, const QString &shot, const QString &savePath) {
  m_box.begin(folder, world, shot, savePath, QRandomGenerator::global()->generate());
  look();
  return !m_failed;
}

void WallpaperBox::look() {
  for (const QString &l : m_box.takeLog()) qInfo().noquote() << "wallpaper:" << l;
  if (m_box.ok() || m_failed) return;
  m_failed = true;
  qWarning().noquote() << "wallpaper stopped:" << m_box.problem();
  emit failedChanged();
}

void WallpaperBox::step(qreal dt, qreal time, qreal takeover, bool canPlay, bool playing) {
  if (m_failed) return;
  if (m_box.frame(dt, time, takeover, canPlay, playing)) { build(); update(); }
  look();
}

void WallpaperBox::send(const QString &kind, const QVariant &a, const QVariant &b, const QVariant &c) {
  if (m_failed) return;
  m_box.event(kind, a, b, c);
  look();
}

void WallpaperBox::build() {
  m_verts.clear(); m_runs.clear();
  const float dpr = window() ? float(window()->effectiveDevicePixelRatio()) : 1;
  Ink ink{m_verts, 1 / qMax(0.5f, dpr)};
  const auto &cmds = m_box.commands();
  const float *q = cmds.data(), *end = q + cmds.size();
  auto shapes = [&]() -> void { if (m_runs.empty() || m_runs.back().pic >= 0 || m_runs.back().count > 60000) { Run r; r.from = int(m_verts.size()); m_runs.push_back(r); } };
  while (q < end && m_verts.size() < 6000000) {      // far past what can be drawn in time
    const int op = int(*q);      // every command was looked through in Box::take
    if (op != Box::Tex) shapes();
    switch (op) {
      case Box::Poly: { const int k = int(q[1]); ink.poly(q + 7, k, q[2] > 0, q + 3); q += 7 + k * 2; break; }
      case Box::Line: ink.line({q[1], q[2]}, {q[3], q[4]}, q[5], q + 6); q += 10; break;
      case Box::Disc: ink.disc({q[1], q[2]}, q[3], q + 5); q += 9; break;
      case Box::Glow: ink.glow({q[1], q[2]}, q[3], q + 5); q += 9; break;
      case Box::Ring: ink.ring({q[1], q[2]}, q[3], q[4], q + 5); q += 9; break;
      case Box::Tex: {
        Run r; r.pic = int(q[1]); r.smooth = q[7] > 0; r.alpha = q[6];
        for (int i = 0; i < 4; i++) r.uv[i] = q[2 + i];
        for (int i = 0; i < 8; i++) r.xy[i] = q[8 + i];
        m_runs.push_back(r); q += 16; break;
      }
      default: q = end;
    }
    if (op != Box::Tex && !m_runs.empty() && m_runs.back().pic < 0) m_runs.back().count = int(m_verts.size()) - m_runs.back().from;
  }
}

QSGNode *WallpaperBox::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
  auto *page = static_cast<Page *>(old);
  if (!page) page = new Page;
  const auto &pics = m_box.pictures();
  if (page->tex.size() < pics.size()) page->tex.resize(pics.size());
  QSGNode *child = page->firstChild();
  for (const Run &r : m_runs) {
    auto *shapes = r.pic < 0 ? dynamic_cast<Shapes *>(child) : nullptr;
    auto *sheet = r.pic >= 0 ? dynamic_cast<Sheet *>(child) : nullptr;
    if (!shapes && !sheet) {
      QSGNode *fresh = r.pic < 0 ? static_cast<QSGNode *>(shapes = new Shapes) : static_cast<QSGNode *>(sheet = new Sheet);
      fresh->setFlag(QSGNode::OwnedByParent);
      if (child) page->insertChildNodeBefore(fresh, child); else page->appendChildNode(fresh);
      child = fresh;
    }
    if (shapes) {
      shapes->geo.allocate(r.count);
      if (r.count) memcpy(shapes->geo.vertexData(), m_verts.data() + r.from, size_t(r.count) * sizeof(Vertex));
      shapes->markDirty(QSGNode::DirtyGeometry);
    } else {
      auto &t = page->tex[r.pic]; const auto &pic = pics[r.pic];
      if (!t.t || t.version != pic.version) { t.t.reset(window()->createTextureFromImage(pic.image)); t.version = pic.version; }
      const float iw = pic.image.width(), ih = pic.image.height();
      const float u0 = r.uv[0] / iw, v0 = r.uv[1] / ih, u1 = (r.uv[0] + r.uv[2]) / iw, v1 = (r.uv[1] + r.uv[3]) / ih;
      auto *v = sheet->geo.vertexDataAsTexturedPoint2D();
      v[0].set(r.xy[0], r.xy[1], u0, v0); v[1].set(r.xy[2], r.xy[3], u1, v0); v[2].set(r.xy[6], r.xy[7], u0, v1); v[3].set(r.xy[4], r.xy[5], u1, v1);
      sheet->clear.setTexture(t.t.get());
      sheet->clear.setFiltering(r.smooth ? QSGTexture::Linear : QSGTexture::Nearest);
      sheet->setOpacity(r.alpha);
      sheet->quad.markDirty(QSGNode::DirtyGeometry | QSGNode::DirtyMaterial);
    }
    child = child->nextSibling();
  }
  while (child) { QSGNode *next = child->nextSibling(); page->removeChildNode(child); delete child; child = next; }
  return page;
}

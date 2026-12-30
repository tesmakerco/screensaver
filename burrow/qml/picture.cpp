#include "picture.h"
#include "core.h"
#include <QQuickWindow>
#include <QSGDynamicTexture>
#include <QSGGeometryNode>
#include <QSGMaterial>
#include <QSGTextureProvider>
#include <QSGVertexColorMaterial>
#include <array>
#include <memory>

namespace {

// Tiling noise: r = soft clods, g = fine grain, b = small pebbles.
QImage grain() {
  constexpr int N = 256;
  quint32 seed = 0x2545f491;
  auto rnd = [&] { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; return float(seed >> 8) / 16777216.f; };
  auto octave = [&](int step) {
    const int n = N / step;
    std::vector<float> grid(n * n), out(N * N);
    for (float &v : grid) v = rnd();
    for (int y = 0; y < N; y++)
      for (int x = 0; x < N; x++) {
        const int i = x / step, j = y / step, i1 = (i + 1) % n, j1 = (j + 1) % n;
        float u = float(x % step) / step, v = float(y % step) / step;
        u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v);
        out[y * N + x] = (grid[j * n + i] * (1 - u) + grid[j * n + i1] * u) * (1 - v) + (grid[j1 * n + i] * (1 - u) + grid[j1 * n + i1] * u) * v;
      }
    return out;
  };
  const auto a = octave(16), b = octave(8), c = octave(4), d = octave(2);
  std::vector<float> peb(N * N);
  for (int k = 0; k < 170; k++) {
    const float cx = rnd() * N, cy = rnd() * N, rx = 1.3f + rnd() * rnd() * 3.2f, ry = rx * (0.6f + rnd() * 0.3f), hi = 0.4f + rnd() * 0.6f;
    for (int y = int(cy - 5); y <= int(cy + 5); y++)
      for (int x = int(cx - 5); x <= int(cx + 5); x++) {
        const float e = 1 - std::hypot((x - cx) / rx, (y - cy) / ry);
        float &p = peb[((y + N) % N) * N + (x + N) % N];
        p = std::max(p, qBound(0.f, e * 2, 1.f) * hi);
      }
  }
  QImage im(N, N, QImage::Format_RGBX8888);
  for (int y = 0; y < N; y++) {
    uchar *p = im.scanLine(y);
    for (int x = 0; x < N; x++, p += 4) {
      const int i = y * N + x;
      p[0] = uchar(255 * (0.4f * a[i] + 0.35f * b[i] + 0.25f * c[i]));
      p[1] = uchar(255 * (0.55f * d[i] + 0.45f * rnd()));
      p[2] = uchar(255 * peb[i]);
      p[3] = 255;
    }
  }
  return im;
}

struct Uniforms {   // std140, after the matrix
  float opacity = 1, closed = 0;
  float size[2] = {1, 1};
  float cells[2] = {1, 1};   // px covered by the cell map
  float pad[2] = {0, 0};
  std::array<float, 16> bulges{};
};

// The dirt, and the sprites behind it: both read the cell map, so both use the
// same uniforms; the sprites leave the rest of the pictures out.
class Material : public QSGMaterial {
public:
  Material(bool sprites, const QString &shaders) : m_sprites(sprites), m_shaders(shaders) { setFlag(Blending); setFlag(NoBatching); }
  QSGMaterialType *type() const override { static QSGMaterialType earth, sprites; return m_sprites ? &sprites : &earth; }
  int compare(const QSGMaterial *o) const override { return this == o ? 0 : (this < o ? -1 : 1); }
  QSGMaterialShader *createShader(QSGRendererInterface::RenderMode) const override;
  // The cell map comes from another item: it may be replaced or go at any time.
  QSGTexture *cellMap() const { return source ? source->texture() : nullptr; }

  Uniforms u;
  QPointer<QSGTextureProvider> source;
  std::unique_ptr<QSGTexture> shot, plain, fog, noise;
private:
  bool m_sprites;
  QString m_shaders;
};

class Shader : public QSGMaterialShader {
public:
  explicit Shader(const QString &base) {
    setShaderFileName(VertexStage, base + ".vert.qsb");
    setShaderFileName(FragmentStage, base + ".frag.qsb");
  }
  bool updateUniformData(RenderState &state, QSGMaterial *to, QSGMaterial *) override {
    char *out = state.uniformData()->data();
    const QMatrix4x4 m = state.combinedMatrix();
    memcpy(out, m.constData(), 64);
    Uniforms u = static_cast<Material *>(to)->u;
    u.opacity = state.opacity();
    memcpy(out + 64, &u, sizeof u);
    return true;
  }
  void updateSampledImage(RenderState &state, int binding, QSGTexture **texture, QSGMaterial *to, QSGMaterial *) override {
    auto *m = static_cast<Material *>(to);
    QSGTexture *t = nullptr;
    // once closed, the shot and the backdrop are gone and the fog stands in
    if (binding == 1) t = m->cellMap();
    else if (binding == 2) t = m->fog.get();
    else if (binding == 3) t = m->noise.get();
    else if (binding == 4) t = m->plain ? m->plain.get() : m->fog.get();
    else if (binding == 5) t = m->shot ? m->shot.get() : m->fog.get();
    if (!t) return;
    t->setFiltering(QSGTexture::Linear);
    const auto wrap = binding == 3 ? QSGTexture::Repeat : QSGTexture::ClampToEdge;
    t->setHorizontalWrapMode(wrap);
    t->setVerticalWrapMode(wrap);
    t->commitTextureOperations(state.rhi(), state.resourceUpdateBatch());
    *texture = t;
  }
};

QSGMaterialShader *Material::createShader(QSGRendererInterface::RenderMode) const {
  return new Shader(m_shaders + (m_sprites ? "tucked" : "dirt"));
}

class Node : public QSGGeometryNode {
public:
  Node(Material *m, QSGGeometry *g) : material(m) {
    setGeometry(g);
    setMaterial(m);
    setFlags(OwnsGeometry | OwnsMaterial | UsePreprocess);
  }
  // Have the cell map drawn before this is.
  void preprocess() override {
    if (auto *t = qobject_cast<QSGDynamicTexture *>(material->cellMap())) t->updateTexture();
  }
  Material *material;
  std::vector<uchar> shown;   // the blocks the geometry covers
};

void uniforms(Uniforms &u, const BurrowDirt *d) {
  u.closed = d->closed();
  u.size[0] = float(d->area().width());
  u.size[1] = float(d->area().height());
  u.cells[0] = d->cw() * BurrowDirt::Cell;
  u.cells[1] = d->ch() * BurrowDirt::Cell;
}

// One quad per run of blocks along a row.
void cover(QSGGeometry *g, const std::vector<uchar> &on, int bw, int bh, QSizeF area) {
  constexpr float size = BurrowDirt::Block * BurrowDirt::Cell;
  std::vector<QSGGeometry::Point2D> v;
  for (int y = 0; y < bh; y++)
    for (int x = 0; x < bw; x++) {
      if (!on[y * bw + x]) continue;
      const int from = x;
      while (x < bw && on[y * bw + x]) x++;
      const float x0 = from * size, x1 = qMin(x * size, float(area.width())), y0 = y * size, y1 = qMin((y + 1) * size, float(area.height()));
      for (const auto &[px, py] : {std::pair{x0, y0}, {x1, y0}, {x0, y1}, {x0, y1}, {x1, y0}, {x1, y1}}) v.push_back({px, py});
    }
  g->allocate(int(v.size()));
  if (!v.empty()) memcpy(g->vertexData(), v.data(), v.size() * sizeof v[0]);
}

}  // namespace

BurrowView::BurrowView() {
  setFlag(ItemHasContents);
  connect(this, &BurrowView::changed, this, &QQuickItem::update);
}

void BurrowView::setDirt(BurrowDirt *d) {
  if (m_dirt == d) return;
  if (m_dirt) disconnect(m_dirt, nullptr, this, nullptr);
  m_dirt = d;
  if (d) connect(d, &BurrowDirt::stepped, this, &QQuickItem::update);
  emit changed();
}

QSGTextureProvider *BurrowView::cellTexture() const {
  return m_cells && m_cells->isTextureProvider() ? m_cells->textureProvider() : nullptr;
}

QSGNode *BurrowEarth::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
  auto *node = static_cast<Node *>(old);
  QSGTextureProvider *source = cellTexture();
  if (!m_dirt || !m_dirt->world() || !source) { delete node; return nullptr; }

  // where there is anything to draw: what has been touched, and the bulges
  const int bw = m_dirt->blocksX(), bh = m_dirt->blocksY();
  const float *b = bw_bulges(m_dirt->world());
  std::vector<uchar> on = m_dirt->active();
  if (m_dirt->closed() > 0) on.assign(on.size(), 1);
  else if (b) {
    constexpr float size = BurrowDirt::Block * BurrowDirt::Cell;
    for (int k = 0; k < 4; k++) {
      const float x = b[k * 4], y = b[k * 4 + 1], r = b[k * 4 + 2];
      if (r <= 0 || b[k * 4 + 3] <= 0) continue;
      for (int j = qMax(0, int((y - r) / size)); j <= qMin(bh - 1, int((y + r) / size)); j++)
        for (int i = qMax(0, int((x - r) / size)); i <= qMin(bw - 1, int((x + r) / size)); i++) on[j * bw + i] = 1;
    }
  }
  // Nothing yet: no node, nothing read by the graphics card.
  if (!node && std::find(on.begin(), on.end(), 1) == on.end()) return nullptr;

  if (!node) {
    auto *m = new Material(false, m_shaders.toLocalFile());
    auto *g = new QSGGeometry(QSGGeometry::defaultAttributes_Point2D(), 0);
    g->setDrawingMode(QSGGeometry::DrawTriangles);
    node = new Node(m, g);
    m->fog.reset(window()->createTextureFromImage(m_dirt->fog()));
    m->noise.reset(window()->createTextureFromImage(grain()));
    if (m_dirt->closed() < 1) {
      m->plain.reset(window()->createTextureFromImage(m_dirt->plain()));
      m->shot.reset(window()->createTextureFromImage(m_dirt->takeShot()));
    }
  }
  Material *m = node->material;
  m->source = source;
  if (m_dirt->closed() >= 1) { m->shot.reset(); m->plain.reset(); }
  uniforms(m->u, m_dirt);
  if (b) std::copy(b, b + 16, m->u.bulges.begin());
  else m->u.bulges.fill(0);
  if (on != node->shown) {
    cover(node->geometry(), on, bw, bh, m_dirt->area());
    node->shown = std::move(on);
    node->markDirty(QSGNode::DirtyGeometry);
  }
  node->markDirty(QSGNode::DirtyMaterial);
  return node;
}

QSGNode *BurrowSprites::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
  quint32 n = 0;
  const BwVertex *v = m_dirt && m_dirt->world() ? bw_verts(m_dirt->world(), m_front ? 1 : 0, &n) : nullptr;
  QSGTextureProvider *source = !m_front ? cellTexture() : nullptr;
  if (!v || n < 3 || (!m_front && !source)) { delete old; return nullptr; }
  auto *node = static_cast<QSGGeometryNode *>(old);
  if (!node) {
    auto *g = new QSGGeometry(QSGGeometry::defaultAttributes_ColoredPoint2D(), 0);
    g->setDrawingMode(QSGGeometry::DrawTriangles);
    g->setVertexDataPattern(QSGGeometry::StreamPattern);
    if (!m_front) node = new Node(new Material(true, m_shaders.toLocalFile()), g);
    else {
      node = new QSGGeometryNode;
      node->setGeometry(g);
      node->setMaterial(new QSGVertexColorMaterial);
      node->setFlags(QSGNode::OwnsGeometry | QSGNode::OwnsMaterial);
    }
  }
  if (!m_front) {
    Material *m = static_cast<Node *>(node)->material;
    m->source = source;
    uniforms(m->u, m_dirt);
    node->markDirty(QSGNode::DirtyMaterial);
  }
  static_assert(sizeof(BwVertex) == sizeof(QSGGeometry::ColoredPoint2D));
  node->geometry()->allocate(int(n));
  memcpy(node->geometry()->vertexData(), v, n * sizeof(BwVertex));
  node->markDirty(QSGNode::DirtyGeometry);
  return node;
}

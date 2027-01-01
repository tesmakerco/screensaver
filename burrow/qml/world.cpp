#include "world.h"
#include "core.h"
#include <QFile>
#include <QQuickWindow>
#include <QRandomGenerator>
#include <QSGSimpleTextureNode>
#include <algorithm>

namespace {
QImage load(const QVariant &path) {
  const QString p = path.toString();
  return p.isEmpty() ? QImage() : QImage(p).convertToFormat(QImage::Format_RGB888);
}
// An image at one pixel a cell, rows packed tight.
std::vector<uchar> cells(const QImage &im, int cw, int ch) {
  const QImage s = im.scaled(cw, ch, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB888);
  std::vector<uchar> out(size_t(cw) * ch * 3);
  for (int y = 0; y < ch; y++) memcpy(out.data() + size_t(y) * cw * 3, s.constScanLine(y), size_t(cw) * 3);
  return out;
}
// The screen with everything small taken away: for each spot the commonest colour
// near it, run together with the like of it round about, so that no block shows.
// What is none of the common colours takes after the nearest spot that is, so the
// edge of a window stays where it is.
std::vector<uchar> paper(const std::vector<uchar> &px, int w, int h) {
  constexpr int B = 16;
  const int bw = (w + B - 1) / B, bh = (h + B - 1) / B;
  struct Tone { float c[3]; };
  std::vector<Tone> usual(bw * bh);
  std::vector<int> count(4096), sum(4096 * 3);
  std::vector<int> used;
  for (int by = 0; by < bh; by++)
    for (int bx = 0; bx < bw; bx++) {
      for (int y = qMax(0, by * B - 8); y < qMin(h, by * B + B + 8); y++)
        for (int x = qMax(0, bx * B - 8); x < qMin(w, bx * B + B + 8); x++) {
          const uchar *p = &px[(size_t(y) * w + x) * 3];
          const int k = (p[0] >> 4) << 8 | (p[1] >> 4) << 4 | p[2] >> 4;
          if (!count[k]++) used.push_back(k);
          for (int c = 0; c < 3; c++) sum[k * 3 + c] += p[c];
        }
      const int best = *std::max_element(used.begin(), used.end(), [&](int a, int b) { return count[a] < count[b]; });
      for (int c = 0; c < 3; c++) usual[by * bw + bx].c[c] = float(sum[best * 3 + c]) / count[best];
      for (int k : used) { count[k] = 0; sum[k * 3] = sum[k * 3 + 1] = sum[k * 3 + 2] = 0; }
      used.clear();
    }
  std::vector<uchar> out(px.size());
  std::vector<int> far(size_t(w) * h, 1 << 20);   // steps to a spot with a common colour
  for (int y = 0; y < h; y++)
    for (int x = 0; x < w; x++) {
      const size_t i = (size_t(y) * w + x) * 3;
      const int bx = x / B, by = y / B;
      const Tone *best = nullptr;
      float least = 30;
      for (int j = qMax(0, by - 1); j <= qMin(bh - 1, by + 1); j++)
        for (int k = qMax(0, bx - 1); k <= qMin(bw - 1, bx + 1); k++) {
          const Tone &t = usual[j * bw + k];
          const float d = qAbs(t.c[0] - px[i]) + qAbs(t.c[1] - px[i + 1]) + qAbs(t.c[2] - px[i + 2]);
          if (d < least) { least = d; best = &t; }
        }
      if (!best) { for (int c = 0; c < 3; c++) out[i + c] = uchar(usual[by * bw + bx].c[c] + 0.5f); continue; }
      far[size_t(y) * w + x] = 0;
      // the blocks around weigh in by how near and how alike they are
      auto near = [](float d) { d = qAbs(d); return 0.02f + (d < 0.5f ? 0.75f - d * d : d < 1.5f ? 0.5f * (1.5f - d) * (1.5f - d) : 0.f); };
      float all = 0, sum[3] = {};
      for (int j = qMax(0, by - 1); j <= qMin(bh - 1, by + 1); j++)
        for (int k = qMax(0, bx - 1); k <= qMin(bw - 1, bx + 1); k++) {
          const Tone &t = usual[j * bw + k];
          const float d = qAbs(t.c[0] - best->c[0]) + qAbs(t.c[1] - best->c[1]) + qAbs(t.c[2] - best->c[2]), q = d * d / 900;
          const float v = near((x + 0.5f) / B - k - 0.5f) * near((y + 0.5f) / B - j - 0.5f) / (1 + q * q);
          all += v;
          for (int c = 0; c < 3; c++) sum[c] += v * t.c[c];
        }
      for (int c = 0; c < 3; c++) out[i + c] = uchar(sum[c] / all + 0.5f);
    }
  // there and back over the picture: everything else from the nearest of those
  auto take = [&](int x, int y, int dx, int dy, int step) {
    const int a = x + dx, b = y + dy;
    if (a < 0 || b < 0 || a >= w || b >= h) return;
    const size_t i = size_t(y) * w + x, j = size_t(b) * w + a;
    if (far[j] + step >= far[i]) return;
    far[i] = far[j] + step;
    memcpy(&out[i * 3], &out[j * 3], 3);
  };
  for (int y = 0; y < h; y++)
    for (int x = 0; x < w; x++) { take(x, y, -1, 0, 3); take(x, y, 0, -1, 3); take(x, y, -1, -1, 4); take(x, y, 1, -1, 4); }
  for (int y = h - 1; y >= 0; y--)
    for (int x = w - 1; x >= 0; x--) { take(x, y, 1, 0, 3); take(x, y, 0, 1, 3); take(x, y, 1, 1, 4); take(x, y, -1, 1, 4); }
  return out;
}

// The colours of the finished world: the screen's own, papers and what stood on
// them together, run into each other until nothing can be made out (one value
// every 48 px, then smoothed over two or three of them each way), and moved to the
// middle of the range, so that tunnels read on a dark screen and light ones do not
// glare.
QImage earth(const std::vector<uchar> &shot, const std::vector<uchar> &plain, int w, int h) {
  constexpr int B = 24;
  const int fw = qMax(2, qRound(w / float(B))), fh = qMax(2, qRound(h / float(B)));
  std::vector<float> v(fw * fh * 3), n(fw * fh);
  for (int y = 0; y < h; y++)
    for (int x = 0; x < w; x++) {
      const int q = (y * fh / h) * fw + x * fw / w;
      const size_t i = (size_t(y) * w + x) * 3;
      for (int c = 0; c < 3; c++) v[q * 3 + c] += 0.45f * plain[i + c] + 0.55f * shot[i + c];
      n[q]++;
    }
  for (size_t q = 0; q < n.size(); q++) for (int c = 0; c < 3; c++) v[q * 3 + c] /= n[q] * 255;
  for (int pass = 0; pass < 4; pass++) {
    const std::vector<float> from = v;
    const bool down = pass & 1;
    for (int y = 0; y < fh; y++)
      for (int x = 0; x < fw; x++)
        for (int c = 0; c < 3; c++) {
          auto at = [&](int d) { return from[((down ? qBound(0, y + d, fh - 1) : y) * fw + (down ? x : qBound(0, x + d, fw - 1))) * 3 + c]; };
          v[(y * fw + x) * 3 + c] = (at(-2) + at(2) + 4 * (at(-1) + at(1)) + 6 * at(0)) / 16;
        }
  }
  QImage out(fw, fh, QImage::Format_RGB888);
  for (int y = 0; y < fh; y++)
    for (int x = 0; x < fw; x++) {
      const float *p = &v[(y * fw + x) * 3];
      const float lum = 0.3f * p[0] + 0.6f * p[1] + 0.1f * p[2], want = 0.20f + 0.42f * lum;
      const float strong = 1.25f * qMin(want / qMax(lum, 0.001f), 4.f);
      for (int c = 0; c < 3; c++) out.scanLine(y)[x * 3 + c] = uchar(255 * qBound(0.03f, want + (p[c] - lum) * strong, 0.92f) + 0.5f);
    }
  return out;
}
}  // namespace

BurrowDirt::~BurrowDirt() { bw_free(m_world); }

void BurrowDirt::fail() {
  if (m_failed) return;
  m_failed = true;
  emit failedChanged();
}

bool BurrowDirt::begin(const QVariantMap &info, qreal w, qreal h, qreal speed) {
  if (m_world) return true;
  if (!(w >= 16 && h >= 16)) return false;
  m_area = QSizeF(w, h);
  m_cw = qCeil(w / Cell);
  m_ch = qCeil(h / Cell);

  m_shotPath = info.value("shot").toString();
  m_shot = load(m_shotPath);
  if (m_shot.isNull()) m_shot = load(info.value("backdrop"));   // its colours are still the desktop's
  m_captured = !m_shot.isNull();
  if (!m_captured) {
    // nothing to go by: one dark colour, as if the screen were empty
    m_shot = QImage(8, 8, QImage::Format_RGB888);
    m_shot.fill(QColor(0x0a, 0x0d, 0x12));
  }
  // The launcher's own backdrop and fog are made for snow and rain: a window that
  // will be covered is painted out whole there, and its colour with it.
  const auto shot = cells(m_shot, m_cw, m_ch), plain = paper(shot, m_cw, m_ch);
  m_plain = QImage(plain.data(), m_cw, m_ch, m_cw * 3, QImage::Format_RGB888).copy();
  m_fog = earth(shot, plain, m_cw, m_ch);
  const auto fog = cells(m_fog, m_cw, m_ch);
  std::vector<float> holes;
  for (const QVariant &v : info.value("holes").toList()) {
    const QVariantList q = v.toList();
    if (q.size() >= 4) for (int k = 0; k < 4; k++) holes.push_back(q[k].toFloat());
  }
  const quint32 seed = info.contains("seed") ? info.value("seed").toUInt() : QRandomGenerator::global()->generate();
  const BwInit init{quint32(m_cw), quint32(m_ch), float(w), float(h), shot.data(), plain.data(), fog.data(),
                    holes.data(), quint32(holes.size() / 4), info.value("top").toFloat(), seed, float(speed)};
  m_world = bw_new(&init);
  if (!m_world) { fail(); return false; }
  m_stale.assign(((m_cw + Tile - 1) / Tile) * ((m_ch + Tile - 1) / Tile), 1);
  m_active.assign(blocksX() * blocksY(), 0);
  collect();
  emit begun();
  update();
  return true;
}

bool BurrowDirt::hasShaders(const QUrl &dir) const {
  for (const char *f : {"dirt.vert.qsb", "dirt.frag.qsb", "tucked.vert.qsb", "tucked.frag.qsb"})
    if (!QFile::exists(dir.toLocalFile() + f)) return false;
  return true;
}

void BurrowDirt::step(qreal dt, qreal elapsed, qreal veil, bool interactive, bool play, bool video) {
  if (!m_world) return;
  if (!m_failed) {
    const BwFrame f{float(dt), float(elapsed), float(veil), interactive, play, video, 0};
    bw_step(m_world, &f);
    if (bw_failed(m_world)) fail();
    else collect();
  }
  // The worms cover the desktop themselves, in their own time. Only should the
  // world have failed does the veil close over it.
  m_closed = m_failed ? float(veil) : bw_covered(m_world) ? 1.0f : 0.0f;
  if (m_closed >= 1 && !m_plain.isNull()) {
    // from here on nothing that was on the screen is even kept
    m_shot = m_plain = QImage();
    m_shotPath.clear();
  }
  emit stepped();
}

// Is anything but the untouched desktop in this block, or right beside it?
bool BurrowDirt::touched(const uchar *px, int bx, int by) const {
  const int x0 = qMax(0, bx * Block - 3), x1 = qMin(m_cw, (bx + 1) * Block + 3);
  const int y0 = qMax(0, by * Block - 3), y1 = qMin(m_ch, (by + 1) * Block + 3);
  for (int y = y0; y < y1; y++) {
    const uchar *p = px + (size_t(y) * m_cw + x0) * 4;
    uint odd = 0;
    for (int x = x0; x < x1; x++, p += 4) odd |= uint(p[0] ^ 255) | p[1] | uint(p[3] ^ 255);
    if (odd) return true;
  }
  return false;
}

// Which tiles changed, and what that does to the blocks that show.
void BurrowDirt::collect() {
  const int tw = (m_cw + Tile - 1) / Tile, bw = blocksX(), bh = blocksY(), per = Tile / Block;
  std::vector<int> fresh;
  for (size_t i = 0; i < m_stale.size(); i++)
    if (bw_take_dirty(m_world, quint32(i))) { m_stale[i] = 1; fresh.push_back(int(i)); }
  if (fresh.empty()) return;
  update();
  if (m_closed >= 1) return;   // everything shows
  const uchar *px = bw_pixels(m_world);
  if (!px) return;
  for (int t : fresh) {
    const int tx = t % tw * per, ty = t / tw * per;
    for (int by = qMax(0, ty - 1); by <= qMin(bh - 1, ty + per); by++)
      for (int bx = qMax(0, tx - 1); bx <= qMin(bw - 1, tx + per); bx++) m_active[by * bw + bx] = touched(px, bx, by);
  }
}

QImage BurrowDirt::takeShot() {
  QImage im = std::exchange(m_shot, QImage());
  if (im.isNull()) im = load(m_shotPath);
  return im.isNull() ? m_plain : im;
}

void BurrowDirt::tune(int what, qreal value) { bw_tune(m_world, quint8(what), float(value)); }
void BurrowDirt::pointer(qreal x, qreal y) { bw_pointer(m_world, x, y); }
void BurrowDirt::pointerGone() { bw_pointer_gone(m_world); }
void BurrowDirt::button(int b, bool down, qreal x, qreal y) { bw_button(m_world, quint8(b), down, x, y); }
void BurrowDirt::key(int action, bool down) { bw_key(m_world, quint8(action), down); }
QList<qreal> BurrowDirt::panel() const {
  float v[8] = {};
  bw_panel(m_world, v);
  return QList<qreal>(v, v + 8);
}

QString BurrowDirt::stats() {
  char buf[512];
  return QString::fromUtf8(buf, qMin<quint32>(bw_stats(m_world, buf, sizeof buf), sizeof buf));
}

QSGNode *BurrowDirt::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
  const uchar *px = m_world ? bw_pixels(m_world) : nullptr;
  if (!px) return old;   // failed since: what was sent stays
  const int tw = (m_cw + Tile - 1) / Tile;
  QSGNode *root = old;
  if (!root) {
    root = new QSGNode;
    for (size_t i = 0; i < m_stale.size(); i++) {
      auto *n = new QSGSimpleTextureNode;
      n->setOwnsTexture(true);
      n->setFiltering(QSGTexture::Nearest);
      root->appendChildNode(n);
    }
  }
  size_t i = 0;
  for (QSGNode *c = root->firstChild(); c; c = c->nextSibling(), i++) {
    auto *n = static_cast<QSGSimpleTextureNode *>(c);
    if (!m_stale[i] && n->texture()) continue;
    m_stale[i] = 0;
    const int x = int(i) % tw * Tile, y = int(i) / tw * Tile, w = qMin(Tile, m_cw - x), h = qMin(Tile, m_ch - y);
    const QImage tile(px + (size_t(y) * m_cw + x) * 4, w, h, qsizetype(m_cw) * 4, QImage::Format_RGBA8888_Premultiplied);   // four plain numbers: "premultiplied" keeps Qt from touching them
    n->setTexture(window()->createTextureFromImage(tile.copy()));   // the upload comes later: it needs its own copy
    n->setRect(x, y, w, h);
  }
  return root;
}

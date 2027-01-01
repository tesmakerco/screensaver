#include "box.h"
#include <algorithm>
#include <QDir>
#include <QFile>
#include <QFontMetricsF>
#include <QImageReader>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QPainterPath>
#include <QRegularExpression>
#include <QSaveFile>
#include <cmath>

namespace {
constexpr int Side = 4096;              // longest side of a picture, px
constexpr int MaxPics = 300, MaxTexts = 200, MaxSave = 256 * 1024;
constexpr qint64 MaxPixels = 512ll * 1024 * 1024;      // of all its pictures together, bytes
}

Box::Box(QObject *parent) : QObject(parent) {
  m_dog = std::thread([this] {
    std::unique_lock l(m_lock);
    while (!m_quit) {
      if (!m_watching) { m_bell.wait(l); continue; }
      const auto due = m_due;
      if (m_bell.wait_until(l, due) == std::cv_status::timeout && m_watching && m_due == due) {
        if (m_js) m_js->setInterrupted(true);
        m_watching = false;
      }
    }
  });
}

Box::~Box() {
  { std::lock_guard l(m_lock); m_quit = true; m_watching = false; }
  m_bell.notify_all();
  m_dog.join();
}

void Box::refuse(const QString &why) {
  if (m_problem.isEmpty()) m_problem = why;
  m_ok = false;
}

// While one of these lives, the watchdog is on. Everything that may run a line of the
// scene needs one: also reading a value it made, which can have a getter or a toString.
struct Box::Watch {
  Box &b;
  Watch(Box &box, int ms) : b(box) {
    { std::lock_guard l(b.m_lock); b.m_due = std::chrono::steady_clock::now() + std::chrono::milliseconds(ms); b.m_watching = true; }
    b.m_bell.notify_all();
  }
  ~Watch() {
    { std::lock_guard l(b.m_lock); b.m_watching = false; }
    b.m_bell.notify_all();
  }
};

bool Box::settle(const QJSValue &v) {
  const auto hung = [this] { if (m_js->isInterrupted()) refuse("it stopped answering (a loop that never ends?)"); return m_js->isInterrupted(); };
  if (hung()) return false;
  if (!v.isError()) return true;
  QString file, what, stack; int line = 0;
  {
    Watch w(*this, 500);
    line = v.property("lineNumber").toInt(); file = v.property("fileName").toString();
    what = v.toString().left(400); stack = v.property("stack").toString();
  }
  if (hung()) return false;
  if (file.endsWith("scene.js")) { refuse(QString("scene.js line %1: %2").arg(QString::number(line), what)); return false; }
  // the mistake is in the scene, though it was noticed in here
  const auto at = QRegularExpression("scene\\.js:(\\d+)").match(stack);
  refuse(at.hasMatch() ? QString("scene.js line %1: %2").arg(at.captured(1), what) : what);
  return false;
}

QJSValue Box::run(QJSValue fn, const QJSValueList &args, int ms) {
  Watch w(*this, ms);
  return fn.call(args);
}

bool Box::begin(const QString &folder, const QVariantMap &world, const QString &shot, const QString &savePath, quint32 seed) {
  m_folder = folder; m_shot = shot; m_words = world["words"].toList(); m_size = QPointF(qMax(1.0, world["width"].toDouble()), qMax(1.0, world["height"].toDouble())); m_savePath = savePath; m_seed = seed;
  const QFileInfo file(QDir(folder).filePath("scene.js"));
  if (file.isSymLink() || !file.isFile()) { refuse("there is no scene.js, or it is only a link to one"); return false; }
  QFile pre(":/box/prelude.js"), scene(file.filePath());
  if (!pre.open(QIODevice::ReadOnly)) { refuse("the box itself is broken: no prelude"); return false; }
  if (!scene.open(QIODevice::ReadOnly)) { refuse("there is no scene.js"); return false; }
  if (scene.size() > 2 * 1024 * 1024) { refuse("scene.js is over 2 MB"); return false; }
  m_js = std::make_unique<QJSEngine>();
  QJSValue host = m_js->newQObject(this);
  QJSEngine::setObjectOwnership(this, QJSEngine::CppOwnership);
  m_ok = true;
  QJSValue hooks = m_js->evaluate(QString::fromUtf8(pre.readAll()), "prelude.js").call({host, m_js->globalObject()});
  if (!settle(hooks)) return false;
  m_begin = hooks.property("begin"); m_frame = hooks.property("frame"); m_buffer = hooks.property("buffer"); m_event = hooks.property("event");

  QJsonObject w = QJsonObject::fromVariantMap(world);
  QFile saved(m_savePath.isEmpty() ? QStringLiteral("/nonexistent") : m_savePath);
  if (saved.size() <= MaxSave && saved.open(QIODevice::ReadOnly)) {
    const auto doc = QJsonDocument::fromJson(saved.readAll());
    if (doc.isObject()) w["saved"] = doc.object().value("it");
  }
  const QString code = QString::fromUtf8(scene.readAll());
  // evaluate() itself, so that a mistake names its line, with the same watch over it
  const QJSValue loaded = [&] { Watch w(*this, 5000); return m_js->evaluate(code, "scene.js"); }();
  if (!settle(loaded)) return false;
  const bool draws = [&] { Watch w(*this, 500); return m_js->globalObject().property("frame").isCallable(); }();
  if (!settle({})) return false;
  if (!draws) { refuse("scene.js has no function frame(dt)"); return false; }
  return settle(run(m_begin, {QString::fromUtf8(QJsonDocument(w).toJson(QJsonDocument::Compact))}, 5000));
}

bool Box::frame(double dt, double time, double takeover, bool canPlay, bool playing) {
  if (!m_ok) return false;
  m_now = time;
  const QJSValue n = run(m_frame, {dt, time, takeover, canPlay, playing}, 1500);
  if (!settle(n)) return false;
  QByteArray raw;
  { Watch w(*this, 500); raw = m_buffer.call().toVariant().toByteArray(); }
  if (!settle({})) return false;
  m_drawn = n.isNumber() ? qBound(0, n.toInt(), int(raw.size() / 4)) : 0;
  return take(reinterpret_cast<const float *>(raw.constData()), m_drawn, float(qBound(0.0, takeover * 2 - 1, 1.0)));
}

// What the scene wants drawn, looked through before anything uses it. prelude.js writes
// it, but it runs beside the scene, so nothing in it is taken on trust: every command is
// a known one and whole, every corner count and picture exists, every number is one.
// Pieces of the desktop go as dark as the desktop does (`dusk`, the same sum as in
// Box.qml), here, where a scene cannot leave it out.
bool Box::take(const float *q, qsizetype n, float dusk) {
  m_cmds.clear(); m_cmds.reserve(n);
  const float *end = q + n;
  const auto no = [this] { m_cmds.clear(); refuse("it drew something that makes no sense"); return false; };
  while (q < end) {
    if (!(q[0] >= float(Poly) && q[0] <= float(Tex))) return no();
    const int op = int(q[0]); qsizetype len = op == Tex ? 16 : op == Line ? 10 : 9;
    if (op == Poly) {
      if (end - q < 7 || !(q[1] >= 3 && q[1] <= 400)) return no();
      len = 7 + 2 * int(q[1]);
    }
    if (end - q < len) return no();
    for (qsizetype i = 1; i < len; i++) if (!std::isfinite(q[i])) { m_cmds.clear(); refuse("it drew something with a number that is not one"); return false; }
    const int pic = op == Tex && q[1] >= 0 && q[1] < float(m_pics.size()) ? int(q[1]) : -1;
    if (op == Tex && pic < 0) return no();
    float shown = op == Tex ? qBound(0.f, q[6], 1.f) : 1;
    if (op == Tex && dusk > 0 && (pic == m_shotId || pic == m_plainId)) {
      // black first, then the picture with less of itself
      const float left = shown * (1 - dusk);
      if (shown > 0) { m_cmds.insert(m_cmds.end(), {float(Poly), 4, 0, 0, 0, 0, left < 1 ? 1 - (1 - shown) / (1 - left) : 1}); for (int i = 8; i < 16; i++) m_cmds.push_back(qBound(-1e7f, q[i], 1e7f)); }
      shown = left;
    }
    const size_t at = m_cmds.size();
    m_cmds.push_back(float(op));
    for (qsizetype i = 1; i < len; i++) m_cmds.push_back(qBound(-1e7f, q[i], 1e7f));
    float *c = m_cmds.data() + at;
    if (op == Poly) c[1] = float(int(q[1]));
    if (op == Tex) { c[1] = float(pic); c[6] = shown; }
    if (op == Line) c[5] = qMax(0.f, c[5]);
    if (op == Disc || op == Glow || op == Ring) { c[3] = qMax(0.f, c[3]); c[4] = qMax(0.f, c[4]); }
    q += len;
  }
  return true;
}

// All its pictures together have a most, too.
bool Box::fits(const QImage &im, int inPlaceOf) {
  qint64 sum = im.sizeInBytes();
  for (int i = 0; i < int(m_pics.size()); i++) if (i != inPlaceOf && i != m_shotId && i != m_plainId) sum += m_pics[i].image.sizeInBytes();
  if (sum <= MaxPixels) return true;
  m_js->throwError(QStringLiteral("its pictures are over 512 MB together"));
  return false;
}

void Box::event(const QString &kind, const QVariant &a, const QVariant &b, const QVariant &c) {
  if (!m_ok) return;
  auto js = [&](const QVariant &v) { return v.isValid() ? m_js->toScriptValue(v) : QJSValue(); };
  settle(run(m_event, {kind, js(a), js(b), js(c)}, 1500));
}

// ---- what prelude.js may ask for

QJSValue Box::sized(int id) {
  QJSValue v = m_js->newArray(3);
  const QSize s = id < 0 ? QSize(1, 1) : m_pics[id].image.size();
  v.setProperty(0, id); v.setProperty(1, s.width()); v.setProperty(2, s.height());
  return v;
}

QJSValue Box::text(const QString &what, int px, double r, double g, double b) {
  const QColor c = QColor::fromRgbF(qBound(0.0, r, 1.0), qBound(0.0, g, 1.0), qBound(0.0, b, 1.0));
  const QString key = QString::number(px) + c.name() + what;
  if (const auto it = m_textAt.constFind(key); it != m_textAt.cend()) return sized(*it);
  QFont font; font.setPixelSize(px);
  const QFontMetricsF m(font);
  QImage im(qBound(1, qCeil(m.horizontalAdvance(what)) + 2, Side), qBound(1, qCeil(m.height()), Side), QImage::Format_ARGB32_Premultiplied);
  im.fill(Qt::transparent);
  { QPainter p(&im); p.setRenderHint(QPainter::TextAntialiasing); p.setFont(font); p.setPen(c); p.drawText(QPointF(1, m.ascent()), what); }
  const int old = m_texts < MaxTexts ? -1 : m_named.value(QString("\n%1").arg(m_texts % MaxTexts));
  if (!fits(im, old)) return {};
  // a clock writes something new every second: the oldest writing makes room
  int id;
  if (m_texts < MaxTexts) { id = int(m_pics.size()); m_pics.push_back({im, 1}); m_named.insert(QString("\n%1").arg(m_texts), id); }
  else { id = old; m_textAt.removeIf([id](auto it) { return it.value() == id; }); m_pics[id].image = im; m_pics[id].version++; }
  m_texts++;
  m_textAt.insert(key, id);
  return sized(id);
}

QJSValue Box::image(const QString &name) {
  if (const auto it = m_named.constFind(name); it != m_named.cend()) return sized(*it);
  static const QRegularExpression plain("^[A-Za-z0-9_-]+\\.(png|jpg|jpeg)$");
  const QString path = QDir(m_folder).filePath(name);
  if (!plain.match(name).hasMatch()) { m_js->throwError("draw.image() takes the name of a .png or .jpg beside scene.js, not \"" + name + "\""); return {}; }
  if (QFileInfo(path).isSymLink() || !QFileInfo(path).isFile()) { m_js->throwError("there is no " + name + " beside scene.js"); return {}; }
  if (m_pics.size() >= MaxPics) { m_js->throwError(QStringLiteral("too many pictures")); return {}; }
  QImageReader r(path);
  const QSize s = r.size();
  if (!s.isValid() || s.width() > Side || s.height() > Side) { m_js->throwError(name + " cannot be read, or is over 4096 px"); return {}; }
  const QImage im = r.read().convertToFormat(QImage::Format_ARGB32_Premultiplied);
  if (im.isNull()) { m_js->throwError(name + " cannot be read"); return {}; }
  if (!fits(im, -1)) return {};
  m_named.insert(name, int(m_pics.size()));
  m_pics.push_back({im, 1});
  return sized(int(m_pics.size()) - 1);
}

// The desktop with its writing gone: round each word, whatever colour there is most of.
static QImage wiped(QImage im, const QVariantList &words, QPointF size) {
  const double kx = im.width() / size.x(), ky = im.height() / size.y();
  struct Tone { int n = 0; qint64 r = 0, g = 0, b = 0; };
  std::vector<Tone> tones(4096);
  const QImage was = im;
  for (const QVariant &v : words) {
    const QVariantMap q = v.toMap();
    const QRect at = QRectF((q["x"].toDouble() - 5) * kx, (q["y"].toDouble() - 6) * ky, (q["w"].toDouble() + 10) * kx, (q["h"].toDouble() + 12) * ky).toAlignedRect() & im.rect();
    if (at.isEmpty() || qint64(at.width()) * at.height() > qint64(im.width()) * im.height() / 12) continue;
    std::fill(tones.begin(), tones.end(), Tone());
    for (int y = at.top(); y <= at.bottom(); y++) {
      const QRgb *row = reinterpret_cast<const QRgb *>(was.constScanLine(y));
      for (int x = at.left(); x <= at.right(); x++) { Tone &t = tones[(qRed(row[x]) >> 4) << 8 | (qGreen(row[x]) >> 4) << 4 | qBlue(row[x]) >> 4]; t.n++; t.r += qRed(row[x]); t.g += qGreen(row[x]); t.b += qBlue(row[x]); }
    }
    const Tone &t = *std::max_element(tones.begin(), tones.end(), [](const Tone &a, const Tone &b) { return a.n < b.n; });
    const QRgb fill = qRgb(int(t.r / t.n), int(t.g / t.n), int(t.b / t.n));
    for (int y = at.top(); y <= at.bottom(); y++) std::fill_n(reinterpret_cast<QRgb *>(im.scanLine(y)) + at.left(), at.width(), fill);
  }
  return im;
}

QJSValue Box::screen(bool wipe) {
  int &id = wipe ? m_plainId : m_shotId;
  if (id == -2) {
    id = -1;
    QImage im = m_shot.isEmpty() ? QImage() : QImage(m_shot).convertToFormat(QImage::Format_RGB32);
    if (!im.isNull() && wipe) im = wiped(im, m_words, m_size);
    if (!im.isNull()) { id = int(m_pics.size()); m_pics.push_back({im, 1}); }
  }
  return sized(id);
}

int Box::pixels(const QString &name, int w, int h, const QByteArray &data, int offset) {
  if (w < 1 || h < 1 || w > 2048 || h > 2048 || offset < 0 || data.size() - offset < qsizetype(w) * h * 4) {
    m_js->throwError(QString("draw.pixels() needs %1 numbers for %2 by %3").arg(qint64(w) * h * 4).arg(w).arg(h));
    return -1;
  }
  const QString key = "\t" + name;
  int id = m_named.value(key, -1);
  const QImage im = QImage(reinterpret_cast<const uchar *>(data.constData()) + offset, w, h, w * 4, QImage::Format_RGBA8888).convertToFormat(QImage::Format_RGBA8888_Premultiplied);
  if (!fits(im, id)) return -1;
  if (id < 0) {
    if (m_pics.size() >= MaxPics) { m_js->throwError(QStringLiteral("too many pictures")); return -1; }
    id = int(m_pics.size()); m_pics.push_back({}); m_named.insert(key, id);
  }
  m_pics[id].image = im;
  m_pics[id].version++;
  return id;
}

void Box::log(const QString &line) { if (m_log.size() < 50) m_log << line.left(400); }

void Box::save(const QString &json) {
  if (json.toUtf8().size() > MaxSave) { m_js->throwError(QStringLiteral("save() keeps at most 256 KB")); return; }
  if (m_savePath.isEmpty() || (m_saves && m_now - m_savedAt < 1)) return;    // at most once a second
  m_savedAt = m_now; m_saves++;
  QDir().mkpath(QFileInfo(m_savePath).path());
  QSaveFile f(m_savePath);
  if (f.open(QIODevice::WriteOnly)) { f.write("{\"it\":" + json.toUtf8() + "}\n"); f.commit(); }
}

// The same drawing by hand, for the checker and its pictures: no graphics card needed.
void Box::paint(QPainter &p) const {
  p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
  p.setPen(Qt::NoPen);
  const float *q = m_cmds.data(), *end = q + m_cmds.size();
  auto rgba = [](const float *c) { return QColor::fromRgbF(qBound(0.f, c[0], 1.f), qBound(0.f, c[1], 1.f), qBound(0.f, c[2], 1.f), qBound(0.f, c[3], 1.f)); };
  while (q < end) switch (int(*q)) {
    case Poly: {
      const int k = int(q[1]); QPolygonF s;
      for (int i = 0; i < k; i++) s << QPointF(q[7 + i * 2], q[8 + i * 2]);
      p.setRenderHint(QPainter::Antialiasing, q[2] > 0);
      p.setBrush(rgba(q + 3)); p.drawPolygon(s); p.setRenderHint(QPainter::Antialiasing); q += 7 + k * 2; break;
    }
    case Line: p.setPen(QPen(rgba(q + 6), q[5] * 2, Qt::SolidLine, Qt::RoundCap)); p.drawLine(QPointF(q[1], q[2]), QPointF(q[3], q[4])); p.setPen(Qt::NoPen); q += 10; break;
    case Disc: p.setBrush(rgba(q + 5)); p.drawEllipse(QPointF(q[1], q[2]), q[3], q[3]); q += 9; break;
    case Ring: p.setBrush(Qt::NoBrush); p.setPen(QPen(rgba(q + 5), q[4])); p.drawEllipse(QPointF(q[1], q[2]), q[3], q[3]); p.setPen(Qt::NoPen); q += 9; break;
    case Glow: { QRadialGradient g(QPointF(q[1], q[2]), q[3]); QColor c = rgba(q + 5); g.setColorAt(0, c); c.setAlphaF(0); g.setColorAt(1, c); p.setBrush(g); p.drawEllipse(QPointF(q[1], q[2]), q[3], q[3]); q += 9; break; }
    case Tex: {
      const auto &pic = m_pics[int(q[1])].image; p.save(); p.setOpacity(q[6]); p.setRenderHint(QPainter::SmoothPixmapTransform, q[7] > 0);
      const QPolygonF from{{0, 0}, {1, 0}, {1, 1}, {0, 1}}, to{{q[8], q[9]}, {q[10], q[11]}, {q[12], q[13]}, {q[14], q[15]}};
      QTransform t; if (QTransform::quadToQuad(from, to, t)) { p.setTransform(t, true); p.drawImage(QRectF(0, 0, 1, 1), pic, QRectF(q[2], q[3], q[4], q[5])); }
      p.restore(); q += 16; break;
    }
    default: return;
  }
}

#pragma once
#include <QImage>
#include <QJSEngine>
#include <QObject>
#include <QVariantMap>
#include <atomic>
#include <condition_variable>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>
class QPainter;

// A wallpaper somebody made, running in a box of its own: a plain JavaScript engine
// with nothing in it but the language, `w`, `draw` and a few helpers (prelude.js).
// No files but the pictures beside its scene.js, no network, no programs, no clipboard.
// One that stops answering is stopped, and what it wants drawn is looked through first.
// There is no limit on the memory its own variables use.
class Box : public QObject {
  Q_OBJECT
public:
  struct Picture { QImage image; quint32 version = 0; };
  enum Op { Poly = 1, Line, Disc, Glow, Ring, Tex };

  explicit Box(QObject *parent = nullptr);
  ~Box() override;
  // `world` is what the scene finds in `w`. `shot` only for one that said it looks.
  bool begin(const QString &folder, const QVariantMap &world, const QString &shot, const QString &savePath, quint32 seed);
  bool frame(double dt, double time, double takeover, bool canPlay, bool playing);
  void event(const QString &kind, const QVariant &a = {}, const QVariant &b = {}, const QVariant &c = {});

  bool ok() const { return m_ok; }
  QString problem() const { return m_problem; }
  QStringList takeLog() { return std::exchange(m_log, {}); }
  const std::vector<float> &commands() const { return m_cmds; }
  const std::vector<Picture> &pictures() const { return m_pics; }
  qsizetype drawn() const { return m_drawn; }
  void paint(QPainter &p) const;

  // called from prelude.js
  Q_INVOKABLE QJSValue text(const QString &what, int px, double r, double g, double b);
  Q_INVOKABLE QJSValue image(const QString &name);
  Q_INVOKABLE QJSValue screen(bool wiped);
  Q_INVOKABLE int pixels(const QString &name, int w, int h, const QByteArray &data, int offset);
  Q_INVOKABLE void log(const QString &line);
  Q_INVOKABLE void save(const QString &json);
  Q_INVOKABLE uint seed() const { return m_seed; }

private:
  struct Watch;
  bool settle(const QJSValue &v);
  bool take(const float *from, qsizetype n, float dusk);
  bool fits(const QImage &im, int inPlaceOf);
  QJSValue run(QJSValue fn, const QJSValueList &args, int ms);
  void refuse(const QString &why);
  QJSValue sized(int id);

  std::unique_ptr<QJSEngine> m_js;
  QJSValue m_begin, m_frame, m_buffer, m_event;
  QVariantList m_words;
  QPointF m_size;
  QString m_folder, m_shot, m_savePath, m_problem;
  QStringList m_log;
  bool m_ok = false;
  quint32 m_seed = 1;
  int m_shotId = -2, m_plainId = -2, m_saves = 0, m_texts = 0;
  qsizetype m_drawn = 0;
  double m_now = 0, m_savedAt = -100;
  std::vector<float> m_cmds;
  std::vector<Picture> m_pics;
  QHash<QString, int> m_named, m_textAt;

  // stops a scene that never comes back
  std::thread m_dog;
  std::mutex m_lock;
  std::condition_variable m_bell;
  std::chrono::steady_clock::time_point m_due{};
  bool m_watching = false, m_quit = false;
};

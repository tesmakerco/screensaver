#pragma once
#include <QImage>
#include <QUrl>
#include <QQuickItem>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>
#include <vector>
struct World;

// Owns the world, and is itself its cell map: one texel a cell, in tiles, for a
// ShaderEffectSource to put together. Never shown as it is.
// The world belongs to the GUI thread. The items only read it in updatePaintNode,
// while that thread waits, and copy what they take, so nothing on the render
// thread ever points into it.
class BurrowDirt : public QQuickItem {
  Q_OBJECT
  QML_ELEMENT
  Q_PROPERTY(bool failed READ failed NOTIFY failedChanged)
  Q_PROPERTY(int cw READ cw NOTIFY begun)
  Q_PROPERTY(int ch READ ch NOTIFY begun)
  Q_PROPERTY(bool captured READ captured NOTIFY begun)  // there is a picture of the screen
public:
  static constexpr int Tile = 128, Block = 32;
  static constexpr float Cell = 2;

  BurrowDirt() { setFlag(ItemHasContents); }
  ~BurrowDirt() override;
  Q_INVOKABLE bool begin(const QVariantMap &info, qreal w, qreal h, qreal speed);
  // What the applet sets, straight after begin(): lib.rs, Tune
  Q_INVOKABLE void tune(int what, qreal value);
  Q_INVOKABLE bool hasShaders(const QUrl &dir) const;   // all four compiled files are there
  Q_INVOKABLE void step(qreal dt, qreal elapsed, qreal veil, bool interactive, bool play, bool video);
  Q_INVOKABLE void pointer(qreal x, qreal y);
  Q_INVOKABLE void pointerGone();
  Q_INVOKABLE void button(int button, bool down, qreal x, qreal y);
  Q_INVOKABLE void key(int action, bool down);
  Q_INVOKABLE QList<qreal> panel() const;   // lib.rs, bw_panel
  Q_INVOKABLE QString stats();

  World *world() const { return m_world; }
  bool failed() const { return m_failed; }
  bool captured() const { return m_captured; }
  int cw() const { return m_cw; }
  int ch() const { return m_ch; }
  QSizeF area() const { return m_area; }
  float closed() const { return m_closed; }
  // Blocks of Block x Block cells where the scene has anything to show.
  int blocksX() const { return (m_cw + Block - 1) / Block; }
  int blocksY() const { return (m_ch + Block - 1) / Block; }
  const std::vector<uchar> &active() const { return m_active; }
  // For the picture: the first call hands over what begin() read, later ones
  // (the graphics were lost and came back) read the file again.
  QImage takeShot();
  const QImage &plain() const { return m_plain; }
  const QImage &fog() const { return m_fog; }

signals:
  void failedChanged();
  void begun();
  void stepped();

protected:
  QSGNode *updatePaintNode(QSGNode *, UpdatePaintNodeData *) override;

private:
  void fail();
  void collect();
  bool touched(const uchar *px, int bx, int by) const;

  World *m_world = nullptr;
  int m_cw = 0, m_ch = 0;
  QSizeF m_area;
  float m_closed = 0;
  bool m_failed = false, m_captured = false;
  QString m_shotPath;
  QImage m_shot, m_plain, m_fog;
  std::vector<uchar> m_stale;   // tiles to send to the graphics card
  std::vector<uchar> m_active;
};

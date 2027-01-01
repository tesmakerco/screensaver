#pragma once
#include "box.h"
#include <QElapsedTimer>
#include <QQuickItem>
#include <QtQml/qqmlregistration.h>

// The box on screen. Every shape becomes triangles with soft edges; pictures are
// textures. All of it is built on the GUI thread and only copied on the other.
class WallpaperBox : public QQuickItem {
  Q_OBJECT
  QML_ELEMENT
  Q_PROPERTY(bool failed READ failed NOTIFY failedChanged)
  Q_PROPERTY(QString problem READ problem NOTIFY failedChanged)
public:
  struct Vertex { float x, y; uchar r, g, b, a; };
  struct Run { int pic = -1; bool smooth = true; float alpha = 1; int from = 0, count = 0; float uv[4] = {}, xy[8] = {}; };

  WallpaperBox() { setFlag(ItemHasContents); }
  Q_INVOKABLE bool begin(const QString &folder, const QVariantMap &world, const QString &shot, const QString &savePath);
  Q_INVOKABLE void step(qreal dt, qreal time, qreal takeover, bool canPlay, bool playing);
  Q_INVOKABLE void send(const QString &kind, const QVariant &a = {}, const QVariant &b = {}, const QVariant &c = {});
  bool failed() const { return m_failed; }
  QString problem() const { return m_box.problem(); }

signals:
  void failedChanged();

protected:
  QSGNode *updatePaintNode(QSGNode *, UpdatePaintNodeData *) override;

private:
  void look();
  void build();
  Box m_box;
  bool m_failed = false;
  std::vector<Vertex> m_verts;
  std::vector<Run> m_runs;
};

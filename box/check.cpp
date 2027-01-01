// wallpaper-check FOLDER: runs a wallpaper without a screen, as fast as it goes, and says
// how it went. Can hold keys and the mouse, and write pictures of what it drew.
//   --world FILE   what it finds in `w` (JSON), from the launcher
//   --shot FILE    the desktop it may look at   --behind FILE  one it may not, for the picture
//   --seconds N    how long to run (30)      --play   somebody plays
//   --out FILE     a picture at the end      --at N   ... and at this second
#include "box.h"
#include <QCommandLineParser>
#include <QElapsedTimer>
#include <QFile>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QTextStream>
#include <cmath>

int main(int argc, char **argv) {
  qputenv("QT_QPA_PLATFORM", "offscreen");
  // the desktop's own theme (GTK here) wants a display and quits without one
  qunsetenv("QT_QPA_PLATFORMTHEME");
  qunsetenv("XDG_CURRENT_DESKTOP");
  qputenv("QT_LOGGING_RULES", "qt.qml.usedbeforedeclared=false");
  QGuiApplication app(argc, argv);
  QCommandLineParser a;
  a.addPositionalArgument("folder", "");
  a.addOptions({{"world", "", "f"}, {"shot", "", "f"}, {"behind", "", "f"}, {"seconds", "", "n", "30"}, {"play", ""}, {"out", "", "f"}, {"speed", "", "n", "1"}, {"save", "", "f"}});
  a.process(app);
  QJsonObject w;
  if (QFile f(a.isSet("world") ? a.value("world") : "/nonexistent"); f.open(QIODevice::ReadOnly)) w = QJsonDocument::fromJson(f.readAll()).object();
  if (!w.contains("width")) { w["width"] = 1600; w["height"] = 900; }
  const double W = w["width"].toDouble(), H = w["height"].toDouble(), total = qBound(0.1, a.value("seconds").toDouble(), 3600.0), speed = a.value("speed").toDouble();
  const bool play = a.isSet("play");
  QJsonObject out;
  Box box;
  double worst = 0, sum = 0; int frames = 0; qsizetype most = 0;
  if (box.begin(a.positionalArguments().value(0), w.toVariantMap(), a.value("shot"), a.value("save"), 7)) {
    const double dt = 1 / 60.0;
    static const QStringList keys{"left", "up", "right", "down", "space", "a", "d", "w"};
    for (double t = 0; t < total && box.ok(); t += dt, frames++) {
      if (play && t > 1) {
        box.event("move", W * (0.5 + 0.4 * std::sin(t * 0.7)), H * (0.5 + 0.35 * std::sin(t * 1.1)));
        const int beat = frames % 60;
        if (beat == 0) box.event("press", W * (0.5 + 0.4 * std::sin(t * 0.7)), H * 0.5, frames / 60 % 2);
        if (beat == 20) box.event("release", W * 0.5, H * 0.5, frames / 60 % 2);
        const QString key = keys[frames / 60 % keys.size()];
        if (beat == 5) box.event("key", key, true);
        if (beat == 50) box.event("key", key, false);
        if (beat == 30) box.event("wheel", 1);
      }
      QElapsedTimer c; c.start();
      box.frame(dt, t, qBound(0.0, t * speed / 1200, 1.0), play, play && t > 1);
      const double ms = c.nsecsElapsed() / 1e6;
      if (frames > 5) { worst = qMax(worst, ms); sum += ms; }
      most = qMax(most, box.drawn());
    }
  }
  if (box.ok() && a.isSet("out")) {
    QImage im(int(W), int(H), QImage::Format_ARGB32_Premultiplied);
    const QString under = a.isSet("behind") ? a.value("behind") : a.value("shot");
    const QImage shot = under.isEmpty() ? QImage() : QImage(under);
    im.fill(Qt::black);
    QPainter p(&im);
    if (!shot.isNull() && w["overDesktop"].toBool()) {
      p.drawImage(im.rect(), shot);
      p.fillRect(im.rect(), QColor::fromRgbF(0, 0, 0, qBound(0.0, total * speed / 600 - 1, 1.0)));      // the dark of the second half, as in Box.qml
    }
    box.paint(p); p.end();
    if (!im.save(a.value("out"))) out["picture"] = "could not be written";
  }
  QJsonArray log; for (const QString &l : box.takeLog()) log.append(l);
  out["ok"] = box.ok(); out["problem"] = box.problem(); out["log"] = log; out["frames"] = frames;
  out["average"] = frames > 6 ? sum / (frames - 6) : 0; out["worst"] = worst; out["drawn"] = double(most);
  QTextStream(stdout) << QJsonDocument(out).toJson(QJsonDocument::Compact) << "\n";
  return box.ok() ? 0 : 1;
}

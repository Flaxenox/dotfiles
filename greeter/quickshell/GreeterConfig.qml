pragma Singleton
import QtQuick

QtObject {
  readonly property string user: "flaxenox"
  readonly property string wallpaperPath: "/etc/greetd/theme/wallpaper"
  readonly property string sessionCommand: "/etc/greetd/start-session.sh"
}

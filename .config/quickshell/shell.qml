import Quickshell
import "modules"

ShellRoot {
  Pill {
    id: pillBar
    wallpaperOpen: overlay.open || lockScreen.active
  }
  IslandOverlay {
    id: overlay
    pillHovered: pillBar.hovered
    onRequestLock: lockScreen.lock()
  }
  LockScreen {
    id: lockScreen
    onLocking: overlay.mode = "closed"
  }
}

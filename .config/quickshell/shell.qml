pragma ComponentBehavior: Bound
import Quickshell
import "modules"

ShellRoot {
  BootLock {
    id: bootLock
  }
  Pill {
    id: pillBar
    visible: bootLock.desktopReady
    wallpaperOpen: overlay.open || lockScreen.active
    caffeineEnabled: overlay.caffeineEnabled
    nightLightEnabled: overlay.nightLightEnabled
    recordingActive: overlay.recordingActive
    recordElapsedSec: overlay.recordElapsedSec
    onToggleCaffeine: overlay.caffeineEnabled = !overlay.caffeineEnabled
    onToggleNightLight: overlay.toggleNightLight()
    onStopRecording: overlay.stopRecording()
    onOpenControl: overlay.toggleControl()
    onOpenCalendar: overlay.toggleCalendar()
  }
  IslandOverlay {
    id: overlay
    visible: bootLock.desktopReady
    pillHovered: pillBar.hovered
    pillIdleWidth: pillBar.idleWidth
    onRequestLock: lockScreen.lock()
  }
  LockScreen {
    id: lockScreen
    visible: bootLock.desktopReady
    externalLocked: bootLock.active
    onLocking: overlay.mode = "closed"
  }
}

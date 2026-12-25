//@ pragma Env QSG_RHI_BACKEND=vulkan
pragma ComponentBehavior: Bound
import Quickshell
import Quickshell.Io
import "modules"

ShellRoot {
  IpcHandler {
    target: "colors"
    function reload(): void {
      Colors.reloadColors()
    }
  }
  BootLock {
    id: bootLock
  }
  Pill {
    id: pillBar
    visible: bootLock.desktopReady
    wallpaperOpen: overlay.pillHidden || lockScreen.active
    caffeineEnabled: overlay.caffeineEnabled
    nightLightEnabled: overlay.nightLightEnabled
    recordingActive: overlay.recordingActive
    recordElapsedSec: overlay.recordElapsedSec
    appIconMap: overlay.appIconMap
    hoverOverride: overlay.pillHoverOverride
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
    pillWidth: pillBar.cardWidth
    pillHeight: pillBar.cardHeight
    pillRadius: pillBar.cardRadius
    onRequestLock: lockScreen.lock()
    onRequestLogout: lockScreen.lockForLogout()
  }
  LockScreen {
    id: lockScreen
    visible: bootLock.desktopReady
    externalLocked: bootLock.active
    caffeineEnabled: overlay.caffeineEnabled
    onLocking: overlay.mode = "closed"
  }
  LazyLoader {
    id: screenshotPillLoader
    active: overlay.screenshotSelecting
    ScreenshotPill {
      onTakeFull: overlay.takeFullFromPicker()
    }
  }
}

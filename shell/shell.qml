//@ pragma Env QS_CRASHREPORT_URL=https://github.com/caelestia-dots/shell/issues/new?template=crash.yml
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

import "modules"
import "modules/drawers"
import "modules/surfaces"
import "modules/background"
import "modules/areapicker"
import "modules/displays"
import "modules/cheatsheet"
import "modules/lock"
import QtQuick
import Quickshell
import qs.services

ShellRoot {
    id: root
    settings.watchFiles: true
    Binding {
        target: ShellState
        property: "shellRoot"
        value: root
    }
    GSFLoader {}
    ServiceLoader {}

    // Singletons are lazy; this binding is what makes the `layout` IPC target
    // exist even on a shell with no bar. The surface renderers bind too.
    QtObject {
        readonly property var layoutState: SurfaceLayout.layout
    }

    Background {}
    Surfaces {}
    Drawers {}
    AreaPicker {}
    DisplaySwitcher {}
    CheatSheet {}
    Lock {
        id: lock
    }

    ConfigToasts {}
    Shortcuts {}
    BatteryMonitor {}
    IdleMonitors {
        lock: lock
    }
}

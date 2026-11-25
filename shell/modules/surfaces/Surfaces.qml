import QtQuick
import Quickshell
import qs.services

// One Variants per screen, one Variants per window surface on that screen.
//
// Variants, not ScriptModel + Repeater: a window is not an Item, so a Repeater
// cannot parent it, and ScriptModel is a plain list model with no delegate of
// its own. Variants instantiates its child once per model entry regardless of
// type, which is what a toplevel needs (the background does the same).
Variants {
    id: root

    model: Screens.screens

    delegate: Scope {
        id: screenScope

        required property ShellScreen modelData

        Variants {
            model: SurfaceLayout.windowsFor(screenScope.modelData.name)

            WindowSurface {
                required property var modelData

                surface: modelData
                screen: screenScope.modelData
            }
        }

        Variants {
            model: SurfaceLayout.panelsFor(screenScope.modelData.name)

            PanelSurface {
                required property var modelData

                surface: modelData
                screen: screenScope.modelData
            }
        }
    }
}

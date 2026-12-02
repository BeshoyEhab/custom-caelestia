pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.components.images
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    // Values of background.desktopClock.position, in menu order.
    readonly property list<string> positionKeys: ["top-left", "top-center", "top-right", "middle-left", "middle-center", "middle-right", "bottom-left", "bottom-center", "bottom-right", "auto-empty", "auto-full"]

    readonly property string clockStyleLabel: {
        const style = Config.background.desktopClock.clockStyle;
        if (style === "cookie")
            return qsTr("Cookie (Android)");
        if (style === "analog")
            return qsTr("Analog");
        return qsTr("Digital");
    }

    title: qsTr("Wallpaper & style")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        ClipRect {
            id: wallWrapper

            Layout.alignment: Qt.AlignHCenter
            implicitWidth: {
                const screen = root.nState.screen;
                return implicitHeight / screen.height * screen.width;
            }
            implicitHeight: {
                const screen = root.nState.screen;
                const cWidth = root.cappedWidth;
                return Math.min(Math.round(cWidth * 0.4), cWidth / screen.width * screen.height);
            }

            color: Colours.tPalette.m3surfaceContainer
            radius: Tokens.rounding.large

            Loader {
                anchors.centerIn: parent
                opacity: Config.background.wallpaperEnabled ? 0 : 1
                active: opacity > 0

                sourceComponent: ColumnLayout {
                    spacing: Tokens.spacing.extraSmall

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "hide_image"
                        color: Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.extraLarge
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: qsTr("Wallpaper disabled")
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.large
                    }
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }
            }

            Item {
                anchors.fill: parent
                opacity: Config.background.wallpaperEnabled ? 1 : 0

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }

                Loader {
                    id: wallIndicatorLoader

                    anchors.centerIn: parent

                    opacity: 0
                    active: opacity > 0

                    sourceComponent: StyledRect {
                        implicitWidth: wallLoadingIndicator.implicitSize + Tokens.padding.largeIncreased * 2
                        implicitHeight: wallLoadingIndicator.implicitSize + Tokens.padding.largeIncreased * 2

                        color: Colours.palette.m3primaryContainer
                        radius: Tokens.rounding.full

                        LoadingIndicator {
                            id: wallLoadingIndicator

                            anchors.centerIn: parent
                            containsIcon: true
                            implicitSize: Math.min(wallWrapper.implicitWidth, wallWrapper.implicitHeight) * 0.4
                        }
                    }

                    Behavior on opacity {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }
                }

                Timer {
                    id: wallLoadDebounceTimer

                    interval: 100
                    onTriggered: {
                        if (wallImg.status !== Image.Ready)
                            wallIndicatorLoader.opacity = 1;
                    }
                }

                FadeImage {
                    id: wallImg

                    anchors.fill: parent
                    fillMode: {
                        switch (GlobalConfig.background.wallpaperMode) {
                        case "fit": return Image.PreserveAspectFit;
                        case "stretch": return Image.Stretch;
                        default: return Image.PreserveAspectCrop;
                        }
                    }
                    source: Wallpapers.colourSource
                    preventInit: wallIndicatorLoader.opacity > 0
                    fadeOutAnim: Anim.DefaultEffects
                    fadeInAnim: Anim.SlowEffects

                    onSourceChanged: wallLoadDebounceTimer.restart()

                    onStatusChanged: {
                        if (status === Image.Ready) {
                            wallLoadDebounceTimer.stop();
                            wallIndicatorLoader.opacity = 0;
                        }
                    }
                }
            }
        }

        ButtonRow {
            Layout.alignment: Qt.AlignHCenter
            spacing: Tokens.spacing.small

            IconTextButton {
                icon: "wallpaper"
                text: qsTr("Wallpapers")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                type: IconTextButton.Tonal
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                disabled: !Config.background.wallpaperEnabled
                onClicked: root.nState.openSubPage(1) // Wallpaper page
            }

            IconTextButton {
                icon: "palette"
                text: qsTr("Colours")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                type: IconTextButton.Tonal
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                onClicked: root.nState.openSubPage(3) // Colours page
            }
        }

        // Wallpaper
        SectionHeader {
            first: true
            text: qsTr("Wallpaper")
        }

        ToggleRow {
            first: true
            text: qsTr("Display wallpaper")
            checked: Config.background.wallpaperEnabled
            onToggled: GlobalConfig.background.wallpaperEnabled = checked
        }

        SelectRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            last: true
            label: qsTr("Wallpaper mode")
            subtext: {
                const m = GlobalConfig.background.wallpaperMode;
                if (m === "fit") return qsTr("Fit (preserve aspect ratio)");
                if (m === "stretch") return qsTr("Stretch (fill screen)");
                return qsTr("Crop (fill & clip)");
            }
            enabled: Config.background.wallpaperEnabled
            menuItems: [
                MenuItem {
                    text: qsTr("Crop")
                    icon: GlobalConfig.background.wallpaperMode === "crop" ? "check" : ""
                    activeIcon: "crop"
                },
                MenuItem {
                    text: qsTr("Fit")
                    icon: GlobalConfig.background.wallpaperMode === "fit" ? "check" : ""
                    activeIcon: "fit_screen"
                },
                MenuItem {
                    text: qsTr("Stretch")
                    icon: GlobalConfig.background.wallpaperMode === "stretch" ? "check" : ""
                    activeIcon: "aspect_ratio"
                }
            ]
            active: {
                const m = GlobalConfig.background.wallpaperMode;
                if (m === "fit") return menuItems[1];
                if (m === "stretch") return menuItems[2];
                return menuItems[0];
            }
            onSelected: {
                const idx = menuItems.indexOf(item);
                GlobalConfig.background.wallpaperMode = idx === 1 ? "fit" : idx === 2 ? "stretch" : "crop";
            }
        }

        // Video
        SectionHeader {
            text: qsTr("Video")
        }

        SelectRow {
            first: true
            label: qsTr("Video backend")
            subtext: GlobalConfig.background.videoBackend === "qs" ? qsTr("In-shell player (more RAM)") : qsTr("mpvpaper (less RAM)")
            enabled: Config.background.wallpaperEnabled
            menuItems: [
                MenuItem {
                    text: qsTr("mpvpaper")
                    icon: GlobalConfig.background.videoBackend !== "qs" ? "check" : ""
                    activeIcon: "movie"
                },
                MenuItem {
                    text: qsTr("In-shell")
                    icon: GlobalConfig.background.videoBackend === "qs" ? "check" : ""
                    activeIcon: "movie"
                }
            ]
            active: GlobalConfig.background.videoBackend === "qs" ? menuItems[1] : menuItems[0]
            onSelected: {
                GlobalConfig.background.videoBackend = menuItems.indexOf(item) === 1 ? "qs" : "mpvpaper";
            }
        }

        ToggleRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            text: qsTr("Stop video when hidden")
            subtext: GlobalConfig.background.videoAutoStop ? qsTr("Saves CPU + RAM, abrupt resume") : qsTr("Pause only, seamless resume")
            checked: GlobalConfig.background.videoAutoStop
            enabled: Config.background.wallpaperEnabled && GlobalConfig.background.videoBackend !== "qs"
            onToggled: GlobalConfig.background.videoAutoStop = checked
        }

        SelectRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            last: true
            label: qsTr("Auto-stop trigger")
            subtext: GlobalConfig.background.videoAutoMode === "MAX" ? qsTr("Any fullscreen or maximized") : GlobalConfig.background.videoAutoMode === "FULL" ? qsTr("Any fullscreen window") : qsTr("Hidden only")
            enabled: Config.background.wallpaperEnabled && GlobalConfig.background.videoBackend !== "qs"
            menuItems: [
                MenuItem {
                    text: qsTr("Hidden only")
                    icon: GlobalConfig.background.videoAutoMode === "" ? "check" : ""
                },
                MenuItem {
                    text: qsTr("Fullscreen")
                    icon: GlobalConfig.background.videoAutoMode === "FULL" ? "check" : ""
                },
                MenuItem {
                    text: qsTr("Fullscreen / maximized")
                    icon: GlobalConfig.background.videoAutoMode === "MAX" ? "check" : ""
                }
            ]
            active: {
                const m = GlobalConfig.background.videoAutoMode;
                if (m === "FULL") return menuItems[1];
                if (m === "MAX") return menuItems[2];
                return menuItems[0];
            }
            onSelected: {
                const idx = menuItems.indexOf(item);
                GlobalConfig.background.videoAutoMode = idx === 1 ? "FULL" : idx === 2 ? "MAX" : "";
            }
        }

        // Rotation
        SectionHeader {
            text: qsTr("Rotation")
        }

        ToggleRow {
            first: true
            text: qsTr("Auto-rotate wallpaper")
            subtext: GlobalConfig.background.wallpaperRotation ? qsTr("Every %1h").arg(GlobalConfig.background.wallpaperRotationInterval) : qsTr("Disabled")
            checked: GlobalConfig.background.wallpaperRotation
            onToggled: GlobalConfig.background.wallpaperRotation = checked
        }

        StepperRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            last: true
            label: qsTr("Rotation interval")
            subtext: qsTr("Hours between wallpaper changes")
            value: GlobalConfig.background.wallpaperRotationInterval
            from: 1
            to: 24
            stepSize: 1
            enabled: GlobalConfig.background.wallpaperRotation
            onMoved: v => GlobalConfig.background.wallpaperRotationInterval = v
        }

        // Style
        SectionHeader {
            text: qsTr("Style")
        }

        ToggleRow {
            first: true
            text: qsTr("Transparency")
            // TRANSLATORS: %1/%2 = opacity values from 0 to 1 for the base surface and layered surfaces
            subtext: qsTr("Base %1, layers %2").arg(Colours.transparency.base).arg(Colours.transparency.layers)
            checked: Colours.transparency.enabled
            onToggled: GlobalConfig.appearance.transparency.enabled = checked
        }

        SelectRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            last: true
            menuOnTop: true
            label: qsTr("Theme mode")
            subtext: {
                const fm = GlobalConfig.services.forceMode;
                if (fm === "light") return qsTr("Forced light");
                if (fm === "dark") return qsTr("Forced dark");
                return qsTr("Follow wallpaper");
            }
            menuItems: [
                MenuItem {
                    text: qsTr("Auto")
                    icon: GlobalConfig.services.forceMode ? "" : "check"
                    activeIcon: "wallpaper"
                },
                MenuItem {
                    text: qsTr("Light")
                    icon: GlobalConfig.services.forceMode === "light" ? "check" : ""
                    activeIcon: "light_mode"
                },
                MenuItem {
                    text: qsTr("Dark")
                    icon: GlobalConfig.services.forceMode === "dark" ? "check" : ""
                    activeIcon: "dark_mode"
                }
            ]
            active: {
                const fm = GlobalConfig.services.forceMode;
                if (fm === "light") return menuItems[1];
                if (fm === "dark") return menuItems[2];
                return menuItems[0];
            }
            onSelected: {
                const idx = menuItems.indexOf(item);
                GlobalConfig.services.forceMode = idx === 1 ? "light" : idx === 2 ? "dark" : "";
            }
        }

        // Visualiser
        SectionHeader {
            text: qsTr("Visualiser")
        }

        ToggleRow {
            first: true
            text: qsTr("Background visualiser")
            subtext: qsTr("Audio bars behind the wallpaper")
            checked: Config.background.visualiser.enabled
            onToggled: GlobalConfig.background.visualiser.enabled = checked
        }

        ToggleRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            text: qsTr("Auto-hide")
            subtext: qsTr("Hide when windows cover the desktop")
            checked: Config.background.visualiser.autoHide
            onToggled: GlobalConfig.background.visualiser.autoHide = checked
            enabled: Config.background.visualiser.enabled
        }

        ToggleRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            text: qsTr("Blur")
            subtext: qsTr("Soften the bars into the wallpaper")
            checked: Config.background.visualiser.blur
            onToggled: GlobalConfig.background.visualiser.blur = checked
            enabled: Config.background.visualiser.enabled
        }

        ToggleRow {
            text: qsTr("Microphone")
            subtext: qsTr("React to microphone input too (lights the mic indicator)")
            checked: Config.background.visualiser.mic
            onToggled: GlobalConfig.background.visualiser.mic = checked
            enabled: Config.background.visualiser.enabled
        }

        SliderRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            label: qsTr("Rounding")
            valueLabel: `×${Config.background.visualiser.rounding.toFixed(1)}`
            value: Config.background.visualiser.rounding / 2
            enabled: Config.background.visualiser.enabled
            onMoved: v => GlobalConfig.background.visualiser.rounding = v * 2
        }

        SliderRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            label: qsTr("Spacing")
            valueLabel: `×${Config.background.visualiser.spacing.toFixed(1)}`
            value: Config.background.visualiser.spacing / 2
            enabled: Config.background.visualiser.enabled
            onMoved: v => GlobalConfig.background.visualiser.spacing = v * 2
        }

        SliderRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            last: true
            label: qsTr("Centre gap")
            subtext: qsTr("Empty space between the left and right halves")
            // 0.8 is the useful ceiling: the gap takes the middle of the width
            // and each half shrinks to (1 - gap) / 2, so 1.0 would leave no bars.
            valueLabel: `${Math.round(Config.background.visualiser.centerGap * 100)}%`
            value: Math.min(Config.background.visualiser.centerGap, 0.8) / 0.8
            enabled: Config.background.visualiser.enabled
            onMoved: v => GlobalConfig.background.visualiser.centerGap = v * 0.8
        }

        // Clock
        SectionHeader {
            text: qsTr("Clock")
        }

        ToggleRow {
            first: true
            text: qsTr("Desktop clock")
            subtext: qsTr("Show a clock on the wallpaper")
            checked: Config.background.desktopClock.enabled
            onToggled: GlobalConfig.background.desktopClock.enabled = checked
        }

        SelectRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing

            label: qsTr("Clock position")
            subtext: qsTr("Preset corner, or the wallpaper's empty/busiest area")
            menuOnTop: true
            menuItems: [
                MenuItem {
                    text: qsTr("Top left")
                    icon: GlobalConfig.background.desktopClock.position === "top-left" ? "check" : ""
                    activeIcon: "grid_view"
                },
                MenuItem {
                    text: qsTr("Top center")
                    icon: GlobalConfig.background.desktopClock.position === "top-center" ? "check" : ""
                    activeIcon: "grid_view"
                },
                MenuItem {
                    text: qsTr("Top right")
                    icon: GlobalConfig.background.desktopClock.position === "top-right" ? "check" : ""
                    activeIcon: "grid_view"
                },
                MenuItem {
                    text: qsTr("Middle left")
                    icon: GlobalConfig.background.desktopClock.position === "middle-left" ? "check" : ""
                    activeIcon: "grid_view"
                },
                MenuItem {
                    text: qsTr("Middle center")
                    icon: GlobalConfig.background.desktopClock.position === "middle-center" ? "check" : ""
                    activeIcon: "grid_view"
                },
                MenuItem {
                    text: qsTr("Middle right")
                    icon: GlobalConfig.background.desktopClock.position === "middle-right" ? "check" : ""
                    activeIcon: "grid_view"
                },
                MenuItem {
                    text: qsTr("Bottom left")
                    icon: GlobalConfig.background.desktopClock.position === "bottom-left" ? "check" : ""
                    activeIcon: "grid_view"
                },
                MenuItem {
                    text: qsTr("Bottom center")
                    icon: GlobalConfig.background.desktopClock.position === "bottom-center" ? "check" : ""
                    activeIcon: "grid_view"
                },
                MenuItem {
                    text: qsTr("Bottom right")
                    icon: GlobalConfig.background.desktopClock.position === "bottom-right" ? "check" : ""
                    activeIcon: "grid_view"
                },
                MenuItem {
                    text: qsTr("Emptiest area")
                    icon: GlobalConfig.background.desktopClock.position === "auto-empty" ? "check" : ""
                    activeIcon: "auto_awesome"
                },
                MenuItem {
                    text: qsTr("Busiest area")
                    icon: GlobalConfig.background.desktopClock.position === "auto-full" ? "check" : ""
                    activeIcon: "auto_awesome"
                }
            ]
            active: {
                const i = root.positionKeys.indexOf(GlobalConfig.background.desktopClock.position);
                return menuItems[i >= 0 ? i : 6];
            }
            onSelected: {
                const idx = menuItems.indexOf(item);
                if (idx >= 0)
                    GlobalConfig.background.desktopClock.position = root.positionKeys[idx];
            }
        }

        NavRow {
            last: true
            icon: "schedule"
            label: qsTr("Clock appearance")
            status: root.clockStyleLabel
            onClicked: root.nState.openSubPage(4)
        }
    }
}

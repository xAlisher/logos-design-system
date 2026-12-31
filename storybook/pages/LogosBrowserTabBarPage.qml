pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

import Logos.Theme
import Logos.Controls
import Logos.Icons

// Catalog page for LogosBrowserTabBar and LogosBrowserTab: a browser's tabs,
// for things the user opens, reorders and closes.
Rectangle {
    property string figmaUrl: ""
    property bool designed: false

    color: Theme.palette.background
    implicitHeight: content.implicitHeight + 2 * Theme.spacing.xxlarge

    component Section: ColumnLayout {
        property alias title: heading.text
        Layout.fillWidth: true
        spacing: Theme.spacing.medium

        LogosText {
            id: heading
            font.pixelSize: Theme.typography.primaryText
            font.weight: Theme.typography.weightBold
            color: Theme.palette.text
        }
        Rectangle {
            Layout.fillWidth: true; height: Theme.size.borderWidth
            color: Theme.palette.borderHairline
        }
    }

    component Caption: LogosText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        font.pixelSize: Theme.typography.secondaryText
        color: Theme.palette.textTertiary
    }

    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: Theme.spacing.xxlarge
        spacing: Theme.spacing.xxlarge

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.tiny

            LogosText {
                text: "LogosBrowserTabBar"
                font.pixelSize: Theme.typography.titleText
                font.weight: Theme.typography.weightBold
                color: Theme.palette.text
            }
            LogosText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: "Public API: tabs, showToolTips, newTabRequested(), moveRequested(from, to), "
                      + "toolTipRequested(text, item). LogosBrowserTab: text, iconSource, iconColor, busy, current, "
                      + "closable, enabled, clicked(), closeRequested(), pressAndHold()"
                font.pixelSize: Theme.typography.secondaryText
                color: Theme.palette.textSecondary
            }
            Caption {
                text: "Things the user opens, reorders and closes, as in a web browser. The bar asks and the app "
                      + "decides: it never adds, removes or moves a tab, and never changes which one is current. "
                      + "For the fixed sections of a page, use LogosTabBar."
            }
        }

        Section {
            title: "An app with tabs"

            // The app's state: its tabs, and which one is in front.
            QtObject {
                id: app
                property int front: 1
                property int opened: 3

                function open() {
                    openTabs.append({ key: opened, title: "Notes " + (opened - 2), glyph: "" })
                    front = opened++
                }
                function close(index) {
                    const wasFront = openTabs.get(index).key === front
                    openTabs.remove(index)
                    if (wasFront)
                        front = openTabs.count > 0 ? openTabs.get(Math.min(index, openTabs.count - 1)).key : -1
                }
                function title() {
                    for (let i = 0; i < openTabs.count; ++i)
                        if (openTabs.get(i).key === front)
                            return openTabs.get(i).title
                    return ""
                }
            }

            ListModel {
                id: openTabs
                ListElement { key: 0; title: "Files"; glyph: "pages" }
                ListElement { key: 1; title: "A document with a title longer than its tab"; glyph: "list" }
                ListElement { key: 2; title: "Search"; glyph: "search" }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                LogosBrowserTabBar {
                    Layout.fillWidth: true
                    Accessible.name: "Open documents"
                    onNewTabRequested: app.open()
                    onMoveRequested: (from, to) => openTabs.move(from, to, 1)

                    Repeater {
                        model: openTabs
                        LogosBrowserTab {
                            required property int index
                            required property int key
                            required property string title
                            required property string glyph
                            text: title
                            iconSource: glyph.length > 0 ? LogosIcons[glyph] : ""
                            iconColor: Theme.palette.textSecondary
                            current: key === app.front
                            onClicked: app.front = key
                            onCloseRequested: app.close(index)
                        }
                    }
                }
                Caption {
                    Layout.margins: Theme.spacing.large
                    text: openTabs.count > 0 && app.front >= 0 ? "In front: " + app.title() : "Nothing is open. The + opens a tab."
                }
            }
            Caption {
                text: "Drag a tab to move it; a middle click closes it. From the keyboard: Tab goes to the current tab, "
                      + "the arrow keys, Home and End to another, Enter chooses it and Delete closes it."
            }
        }

        Section {
            title: "More tabs than fit"

            LogosBrowserTabBar {
                id: crowded
                property int front: 7
                Layout.fillWidth: true
                Accessible.name: "Open pages"

                Repeater {
                    model: 24
                    LogosBrowserTab {
                        required property int index
                        text: "Page " + (index + 1)
                        current: index === crowded.front
                        onClicked: crowded.front = index
                    }
                }
            }
            Caption {
                text: "The tabs narrow together, then the bar scrolls: with the wheel, a finger, or the ‹ and › at its "
                      + "ends. The current tab comes into view and the + stays in it. This app takes no request to "
                      + "close or move a tab, so a dragged one slides back."
            }
        }

        Section {
            title: "Still starting"

            LogosBrowserTabBar {
                id: starting
                property int front: 1
                Layout.fillWidth: true
                Accessible.name: "Open apps, some starting"

                Repeater {
                    model: ["Started", "Starting, in front", "Starting"]
                    LogosBrowserTab {
                        required property int index
                        required property string modelData
                        text: modelData
                        iconSource: Qt.resolvedUrl("sample-app-icon.png")
                        busy: index > 0 && stillStarting.checked
                        current: index === starting.front
                        onClicked: starting.front = index
                    }
                }
            }
            LogosCheckbox { id: stillStarting; text: "busy"; checked: true }
            Caption { text: "The spinner takes the icon's place, so the title stays where it is." }
        }

        Section {
            title: "No tab in front"

            LogosBrowserTabBar {
                Layout.fillWidth: true
                Accessible.name: "Open apps"

                LogosBrowserTab { text: "Home"; closable: false }
                LogosBrowserTab { text: "Artwork"; iconSource: Qt.resolvedUrl("sample-app-icon.png") }
                LogosBrowserTab { text: "No icon" }
                LogosBrowserTab { text: "Disabled"; enabled: false }
            }
            Caption { text: "The first can't be closed. The second shows an app's icon in its own colours." }
        }
    }
}

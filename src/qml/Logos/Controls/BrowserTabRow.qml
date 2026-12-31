import QtQuick

import Logos.Theme

// Internal. The row of LogosBrowserTabs in a LogosBrowserTabBar: how wide each
// is, which one Tab stops at, the keys that move between them, and where each
// shows while one is dragged. A tab reads its own part from the row it is in.
Row {
    id: root

    // The width the bar has for its tabs.
    property real available: 0
    // From the number of tabs alone, never from a tab as laid out: that would
    // loop while a Repeater adds or removes some.
    readonly property int tabWidth: Math.max(Theme.controls.browserTab.minWidth,
                                             Math.min(Theme.controls.browserTab.maxWidth,
                                                      Math.floor(available / Math.max(1, tabs.length))))
    readonly property int tabsWidth: tabWidth * tabs.length
    // They don't fit at their least width, and scroll.
    readonly property bool crowded: tabsWidth > available

    // The tabs in the order they show.
    property var tabs: []
    readonly property Item currentTab: tabs.find(tab => tab.current) || null
    readonly property Item focusedTab: tabs.find(tab => tab.activeFocus) || null
    // The row is one Tab stop: where the focus is, else at the current tab, or
    // the first where that one can't take the focus.
    readonly property Item tabStop: focusedTab || (currentTab && currentTab.enabled ? currentTab
                                                   : tabs.find(tab => tab.enabled)) || null

    // The tabs draw their own tooltips.
    property bool showToolTips: true

    // How far the bar has scrolled it.
    property real scrolled: 0

    // The tab that a drag of this press moves, or none.
    property Item pressedTab: null
    // The tab being dragged, until it is back in a place of the row.
    property Item dragged: null
    // Where the pointer took hold of it, and is now, over what is seen of the row.
    property real grabX: 0
    property real pointerX: 0
    // Its place under the pointer, all of it seen, also when the tabs around it
    // come, go or scroll.
    readonly property real draggedX: scrolled + Math.max(0, Math.min(Math.min(available, tabsWidth) - tabWidth,
                                                                     pointerX - grabX))
    // It was let go, and glides to its place from this far.
    property bool dropped: false
    property real glideOffset: 0
    // It is in hand.
    readonly property bool dragging: dragged !== null && !dropped
    // The tabs it passes make room by sliding.
    property bool slides: true
    readonly property int slideDuration: 150

    // The place among the tabs that the dragged one is over.
    readonly property int dropIndex: {
        const place = Math.round(draggedX / tabWidth)
        return !tabs.includes(dragged) ? -1 : d.direction > 0 ? place : tabs.length - 1 - place
    }

    // A tab was dropped on another's place. The app moves it, or not.
    signal moveRequested(int from, int to)
    // A tab took the focus, which should be in view.
    signal focusMoved(Item tab)
    // The tooltip a tab has now, or none if empty.
    signal toolTipWanted(Item tab, string text)

    // How far `tab` shows from its place.
    function shiftOf(tab) {
        if (tab === dragged)
            return dropped ? glideOffset : draggedX - tab.x
        const from = tabs.indexOf(dragged)
        if (from < 0 || dropped)
            return 0
        const index = tabs.indexOf(tab)
        if (index > from && index <= dropIndex)
            return -tabWidth * d.direction
        if (index < from && index >= dropIndex)
            return tabWidth * d.direction
        return 0
    }

    function drag(fromSceneX, sceneX) {
        // From where it shows, which is not its place while it still glides.
        grabX = pressedTab.mapFromItem(null, fromSceneX, 0).x
        dragTo(sceneX)
        glide.stop()
        dragged = pressedTab
        dropped = false
        pressedTab = null
    }

    function dragTo(sceneX) {
        pointerX = mapFromItem(null, sceneX, 0).x - scrolled
    }

    // The user let go of it. Asks for the move, and then chooses it, as with a
    // click: the app may add or remove a tab at that, and the places would be
    // others. Then every tab goes to the place it has: the app's new order at
    // once, as the tabs already show it, or back to the old one.
    function drop() {
        if (!dragging)
            return
        const from = tabs.indexOf(dragged)
        const to = dropIndex
        const tab = tabs[from]
        const x = dragged.x
        const shown = draggedX
        if (tab && tab.enabled) {
            if (from !== to)
                moveRequested(from, to)
            tab.clicked()
        }
        forceLayout()
        slides = dragged.x === x
        d.glideFrom(shown)
    }

    // The drag ended otherwise: back to the place it has, and nothing is asked.
    function cancel() {
        if (!dragging)
            return
        pressedTab = null
        d.glideFrom(draggedX)
    }

    // Closed from the keyboard: the next tab gets the focus once it is gone,
    // unless something else has it by then.
    function closeFromKeyboard(tab) {
        d.closing = tabs.indexOf(tab)
        tab.closeRequested()
    }

    QtObject {
        id: d

        readonly property int direction: root.effectiveLayoutDirection === Qt.RightToLeft ? -1 : 1
        property int closing: -1

        function refresh() {
            const found = []
            for (let i = 0; i < root.children.length; ++i) {
                const child = root.children[i]
                // While the bar itself is hidden none is visible: count them all.
                if (!(child instanceof Repeater) && (child.visible || !root.visible))
                    found.push(child)
            }
            const old = root.tabs
            if (found.length === old.length && found.every((tab, i) => tab === old[i]))
                return
            root.tabs = found
            if (closing >= 0 && !found.includes(old[closing]) && focusIsFree() && !focusFrom(closing, 1))
                focusFrom(closing - 1, -1)
            closing = -1
        }

        // A focused item that goes leaves the focus to what it was in.
        function focusIsFree() {
            const focused = root.Window.activeFocusItem
            let item = root
            while (item && item !== focused)
                item = item.parent
            return item === focused
        }

        // The tab in hand, to its place.
        function glideFrom(x) {
            root.glideOffset = x - root.dragged.x
            root.dropped = true
            root.slides = true
            glide.start()
        }

        // To the first tab from `index` on, by `step`, that can take it.
        function focusFrom(index, step) {
            while (root.tabs[index] && !root.tabs[index].enabled)
                index += step
            if (root.tabs[index])
                root.tabs[index].forceActiveFocus(Qt.TabFocusReason)
            return index in root.tabs
        }
    }

    // A tab that comes or goes, at once; a new order, which only the layout
    // tells, before the frame is drawn.
    onChildrenChanged: d.refresh()
    onPositioningComplete: d.refresh()

    Keys.onPressed: function(event) {
        const index = tabs.indexOf(focusedTab)
        // With a modifier they are the app's, such as Alt+Left to go back.
        if (index < 0 || event.modifiers & ~Qt.KeypadModifier)
            return
        if (event.key === Qt.Key_Left)
            d.focusFrom(index - d.direction, -d.direction)
        else if (event.key === Qt.Key_Right)
            d.focusFrom(index + d.direction, d.direction)
        else if (event.key === Qt.Key_Home)
            d.focusFrom(0, 1)
        else if (event.key === Qt.Key_End)
            d.focusFrom(tabs.length - 1, -1)
        else
            return
        event.accepted = true
    }

    // Of the row and not of each tab: what is pressed next goes to the item that
    // has the drag too, and a tab would make a click of another button's.
    DragHandler {
        target: null
        yAxis.enabled: false
        // Not a press on the ×, or on what covers the tabs.
        grabPermissions: PointerHandler.ApprovesTakeOverByAnything
                         | (root.pressedTab ? PointerHandler.CanTakeOverFromItems : 0)
        // Once it drags, any: with a button named it would hold on to a pointer
        // whose release was lost.
        acceptedButtons: active ? Qt.NoButton : Qt.LeftButton
        // A finger scrolls the tabs while they don't fit.
        acceptedDevices: root.crowded ? PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
                                      : PointerDevice.AllDevices
        onActiveChanged: {
            // Again during a drag: another finger came or went.
            if (active && root.dragging)
                root.cancel()
            else if (active && root.pressedTab)
                root.drag(centroid.scenePressPosition.x, centroid.scenePosition.x)
        }
        onActiveTranslationChanged: {
            if (active)
                root.dragTo(centroid.scenePosition.x)
        }
        onGrabChanged: (transition, point) => {
            // Only a release is a drop, and not another button, or a touch that
            // the system takes away.
            if (transition === PointerDevice.UngrabExclusive && point.state === EventPoint.Released)
                root.drop()
            else if (transition === PointerDevice.UngrabExclusive || transition === PointerDevice.CancelGrabExclusive)
                root.cancel()
            // A press, also of another button. The tab under it heard it first.
            else if (transition === PointerDevice.GrabPassive) {
                root.cancel()
                root.pressedTab = root.tabs.find(tab => tab.pressed) || null
            }
        }
    }

    // Wherever the focus is: a press on a tab leaves it there.
    Shortcut {
        sequences: [StandardKey.Cancel]
        context: Qt.ApplicationShortcut
        enabled: root.dragging
        onActivated: root.cancel()
        onActivatedAmbiguously: root.cancel()
    }

    NumberAnimation {
        id: glide
        target: root
        property: "glideOffset"
        to: 0
        duration: root.slideDuration
        easing.type: Easing.OutCubic
        onFinished: {
            root.dragged = null
            root.dropped = false
        }
    }
}

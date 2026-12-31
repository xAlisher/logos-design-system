import QtQuick
import QtTest

import Logos.Theme
import Logos.Controls
import LogosTests

TestCase {
    id: root
    name: "LogosBrowserTabBar"
    width: 1300
    height: 200
    // Input can't reach anything in an invisible TestCase, the default.
    visible: true
    when: windowShown

    // An app as a tabbed shell is one: a fixed first tab, the open apps from
    // its model, a tab that is there at times, and its own state of what is in
    // front. `obeys` off: it refuses everything it is asked.
    Component {
        id: appComponent
        Item {
            id: app

            property alias bar: bar
            property alias open: openApps
            property alias showToolTips: bar.showToolTips
            property string front: "home"
            property bool settings: false
            property bool obeys: true
            property int newTabs: 0
            property var clicks: []
            property var closes: []
            property var tips: []
            property Item tipped: null
            property var moves: []

            function clicked(name) {
                clicks.push(name)
                if (obeys)
                    front = name
            }
            function close(name) {
                closes.push(name)
                for (let i = 0; obeys && i < openApps.count; ++i)
                    if (openApps.get(i).name === name)
                        openApps.remove(i)
            }
            function names() {
                const out = []
                for (let i = 0; root.tabAt(bar, i); ++i)
                    out.push(root.tabAt(bar, i).text)
                return out.join(" ")
            }

            width: 1280
            height: 60

            ListModel { id: openApps }

            LogosBrowserTabBar {
                id: bar
                width: parent.width
                onNewTabRequested: ++app.newTabs
                onToolTipRequested: (text, item) => {
                    app.tips.push(text)
                    app.tipped = item
                }
                onMoveRequested: (from, to) => {
                    app.moves.push(from + ">" + to)
                    // The first tab is the app's own and stays first.
                    if (app.obeys && from > 0 && to > 0)
                        openApps.move(from - 1, to - 1, 1)
                }

                LogosBrowserTab {
                    text: "Home"
                    current: app.front === "home"
                    closable: false
                    onClicked: app.clicked("home")
                }
                Repeater {
                    model: openApps
                    LogosBrowserTab {
                        required property string name
                        text: name
                        current: app.front === name
                        onClicked: app.clicked(name)
                        onCloseRequested: app.close(name)
                    }
                }
                Repeater {
                    model: app.settings ? 1 : 0
                    LogosBrowserTab { text: "Settings"; current: app.front === "settings" }
                }
            }
        }
    }

    Component { id: tabComponent; LogosBrowserTab { text: "Alone" } }

    function create(names, properties) {
        const app = createTemporaryObject(appComponent, root, properties || {})
        verify(app)
        for (const name of names || [])
            app.open.append({ name: name })
        settle(app.bar)
        return app
    }

    // The tab at a place, as the user counts them.
    function tabAt(bar, index) {
        return Array.from(bar.tabs).filter(item => item instanceof LogosBrowserTab && item.visible)[index] || null
    }

    // The tabs laid out, and drawn.
    function settle(bar) {
        waitForRendering(bar, 200)
        tryVerify(() => !isPolishScheduled(bar))
        wait(0)
    }

    function many(count) {
        return Array.from({ length: count }, (_, i) => "App" + (i + 1))
    }

    readonly property string longTitle: "A title much longer than the tab it is in"

    function tipOf(item) {
        return Array.from(item.data).find(child => child instanceof LogosToolTip)
    }

    function xOf(tab) {
        return tab.mapToItem(root, 0, 0).x
    }

    // Where a tab shows, in the part of the bar the tabs are seen through.
    function shownX(app, tab) {
        return tab.mapToItem(app.bar.viewItem, 0, 0).x
    }

    // Drags with the mouse from the middle of a tab, `dx` to the right.
    function dragBy(tab, dx, release) {
        const y = tab.height / 2
        mousePress(tab, tab.width / 2, y)
        const start = tab.mapToItem(root, tab.width / 2, y)
        for (let i = 1; i <= 10; ++i)
            mouseMove(root, start.x + dx * i / 10, start.y)
        if (release !== false)
            mouseRelease(root, start.x + dx, start.y)
    }

    function cleanup() {
        ThemeManager.setDensity("")
        ThemeManager.select("dark")
        mouseMove(root, root.width - 1, root.height - 1)
    }

    // ---- The app decides ----

    function test_a_click_asks_and_the_app_brings_the_tab_to_front() {
        const app = create(["Wallet", "Chat"])
        mouseClick(tabAt(app.bar, 1))
        compare(app.clicks.join(), "Wallet")
        verify(tabAt(app.bar, 1).current)
        verify(!tabAt(app.bar, 0).current)
    }

    function test_nothing_changes_when_the_app_refuses() {
        const app = create(["Wallet", "Chat"], { obeys: false })
        mouseClick(tabAt(app.bar, 1))
        mouseClick(tabAt(app.bar, 2).closeItem)
        dragBy(tabAt(app.bar, 1), 260)
        compare(app.clicks.join(), "Wallet,Wallet")
        compare(app.closes.join(), "Chat")
        compare(app.moves.join(), "1>2")
        compare(app.names(), "Home Wallet Chat")
        verify(tabAt(app.bar, 0).current)
        verify(!tabAt(app.bar, 1).current)
        // And the app's binding still holds.
        app.front = "Chat"
        verify(tabAt(app.bar, 2).current)
    }

    function test_a_click_on_the_current_tab_asks_again() {
        const app = create()
        mouseClick(tabAt(app.bar, 0))
        mouseClick(tabAt(app.bar, 0))
        compare(app.clicks.join(), "home,home")
        verify(tabAt(app.bar, 0).current)
    }

    // LogosTabBar keeps the last tab marked at -1.
    function test_no_tab_is_current() {
        const app = create(["Wallet"], { front: "Wallet" })
        const tab = tabAt(app.bar, 1)
        const t = Theme.controls.browserTab
        verify(Qt.colorEqual(tab.backgroundItem.color, t.backgroundCurrent))
        app.front = "nothing"
        for (let i = 0; i < 2; ++i) {
            const other = tabAt(app.bar, i)
            verify(!other.current)
            verify(Qt.colorEqual(other.backgroundItem.color, "transparent"), other.text)
            verify(Qt.colorEqual(other.labelItem.color, t.text), other.text)
        }
    }

    // ---- The current tab's look ----

    // A bar over a page, as an app has them.
    Component {
        id: windowComponent
        Rectangle {
            property alias bar: bar
            property int front: 1
            width: 900
            height: 80
            color: Theme.palette.background
            LogosBrowserTabBar {
                id: bar
                width: parent.width
                Repeater {
                    model: 3
                    LogosBrowserTab {
                        required property int index
                        text: "Tab " + index
                        current: index === front
                    }
                }
            }
        }
    }

    function test_only_the_current_tab_has_the_line() {
        const app = create(["Wallet", "Chat"])
        const lines = () => [0, 1, 2].map(i => tabAt(app.bar, i).indicatorItem.visible).join()
        compare(lines(), "true,false,false")
        app.front = "Chat"
        compare(lines(), "false,false,true")
        mouseMove(tabAt(app.bar, 1), 40, 15)
        tryVerify(() => tabAt(app.bar, 1).hovered)
        compare(lines(), "false,false,true")
        app.front = ""
        compare(lines(), "false,false,false")
    }

    // Down each tab: the line on the current one's upper edge, then one colour
    // into the page. Under the others, the bar's own line, hovered or not.
    function test_the_current_tab_runs_into_the_page() {
        const page = createTemporaryObject(windowComponent, root)
        for (const front of [0, 1, 2]) {
            page.front = front
            settle(page.bar)
            const image = grabImage(page)
            const t = Theme.controls.browserTab
            for (let i = 0; i < 3; ++i) {
                const tab = tabAt(page.bar, i)
                const top = tab.mapToItem(page, 0, 0).y
                for (const x of [0, tab.width / 2, tab.width - t.gap - 1]) {
                    const at = y => image.pixel(tab.mapToItem(page, x, 0).x, y)
                    const where = "tab " + i + " of front " + front + " at " + x
                    verify(Qt.colorEqual(at(top - 1), t.background), where)
                    for (let y = 0; y < t.indicatorHeight; ++y)
                        verify(Qt.colorEqual(at(top + y), i === front ? t.indicator : t.background), where)
                    verify(Qt.colorEqual(at(top + t.indicatorHeight), i === front ? t.backgroundCurrent : t.background), where)
                    for (let y = page.bar.height - 6; y < page.bar.height + 10; ++y) {
                        const under = y >= page.bar.height ? Theme.palette.background
                                    : i === front ? t.backgroundCurrent
                                    : y === page.bar.height - 1 ? t.border : t.background
                        verify(Qt.colorEqual(at(y), under), where + ", y " + y + ": " + at(y))
                    }
                }
            }
        }
        const other = tabAt(page.bar, 0)
        mouseMove(other, 40, 15)
        tryVerify(() => other.hovered)
        settle(page.bar)
        const image = grabImage(page)
        const x = other.mapToItem(page, 40, 0).x
        const t = Theme.controls.browserTab
        verify(Qt.colorEqual(image.pixel(x, page.bar.height - 1), t.border))
        verify(Qt.colorEqual(image.pixel(x, page.bar.height - 2), t.backgroundHover))
    }

    // In a layout that gives it more height than it asks for.
    function test_the_tabs_of_a_taller_bar_stand_on_its_lower_edge() {
        const page = createTemporaryObject(windowComponent, root)
        page.bar.height = 60
        settle(page.bar)
        const tab = tabAt(page.bar, 1), button = page.bar.newTabItem
        compare(tab.mapToItem(page.bar, 0, tab.height).y, 60)
        compare(tab.height, Theme.controls.browserTab.height)
        compare(button.mapToItem(tab, 0, button.height / 2).y, tab.height / 2)
        const x = tab.mapToItem(page, 100, 0).x
        const image = grabImage(page)
        for (let y = 50; y < 70; ++y)
            verify(Qt.colorEqual(image.pixel(x, y), Theme.palette.background), "y " + y)
    }

    // On a page that paints it, the theme's gradient goes on up into the tab.
    Component { id: gradientPage; LogosSurface { slot: "background"; anchors.fill: parent; z: -1 } }

    function test_the_current_tab_continues_the_pages_gradient() {
        verify(ThemeManager.select("test.gradient"))
        const app = create(["Wallet"])
        const tab = tabAt(app.bar, 0), other = tabAt(app.bar, 1)
        verify(!tab.backgroundItem.hasGradient)
        createTemporaryObject(gradientPage, root)
        verify(tab.backgroundItem.hasGradient)
        verify(!other.backgroundItem.hasGradient)
        app.front = "Wallet"
        verify(!tab.backgroundItem.hasGradient)
        verify(other.backgroundItem.hasGradient)
    }

    function test_the_focus_ring_is_apart_from_the_line() {
        const app = create(["Wallet"])
        const tab = tabAt(app.bar, 0)
        tab.forceActiveFocus(Qt.TabFocusReason)
        verify(tab.current && tab.focusRingItem.visible && tab.indicatorItem.visible)
        const line = tab.indicatorItem, ring = tab.focusRingItem
        verify(ring.y - (line.y + line.height) >= 2, ring.y)
        verify(ring.x >= 2 && ring.x + ring.width <= line.width - 2)
        verify(ring.y + ring.height < tab.height)
    }

    function test_a_disabled_tab_is_dimmed_and_still_part_of_the_page() {
        const app = create(["Wallet"])
        const tab = tabAt(app.bar, 0), other = tabAt(app.bar, 1)
        app.front = "Wallet"
        other.enabled = false
        verify(other.contentItem.opacity < 1)
        verify(other.closeItem.opacity < 1)
        compare(other.opacity, 1)
        compare(other.backgroundItem.opacity, 1)
        compare(tab.contentItem.opacity, 1)
        mouseClick(other)
        mouseClick(other.closeItem)
        mouseClick(other, 20, 15, Qt.MiddleButton)
        compare(app.clicks.length + app.closes.length, 0)
        mouseMove(other, 40, 15)
        wait(50)
        verify(Qt.colorEqual(other.backgroundItem.color, Theme.controls.browserTab.backgroundCurrent))
        app.front = "home"
        verify(Qt.colorEqual(other.backgroundItem.color, "transparent"))
        compare(app.bar.newTabItem.opacity, 1)
        app.bar.enabled = false
        verify(app.bar.newTabItem.opacity < 1)
    }

    // ---- Closing ----

    function test_the_close_button_asks_once_and_is_not_a_click() {
        const app = create(["Wallet", "Chat"])
        mouseClick(tabAt(app.bar, 1).closeItem)
        compare(app.closes.join(), "Wallet")
        compare(app.clicks.length, 0)
        compare(app.names(), "Home Chat")
    }

    function test_a_middle_click_closes() {
        const app = create(["Wallet", "Chat"])
        mouseClick(tabAt(app.bar, 2), 40, 15, Qt.MiddleButton)
        compare(app.closes.join(), "Chat")
        compare(app.clicks.length, 0)
    }

    SignalSpy { id: closeSpy; signalName: "closeRequested" }

    function test_a_tab_that_cannot_close() {
        const app = create()
        const home = tabAt(app.bar, 0)
        closeSpy.target = home
        closeSpy.clear()
        verify(!home.closeItem.visible)
        mouseClick(home, 40, 15, Qt.MiddleButton)
        home.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Delete)
        compare(closeSpy.count, 0)
        closeSpy.target = null
    }

    // ---- Tabs that come and go ----

    function test_tabs_share_the_width_between_their_limits() {
        const t = Theme.controls.browserTab
        const app = create(["Wallet", "Chat"])
        for (let i = 0; i < 3; ++i)
            compare(tabAt(app.bar, i).width, t.maxWidth)
        for (const name of many(7))
            app.open.append({ name: name })
        settle(app.bar)
        // Ten: an equal share, in whole pixels.
        const share = tabAt(app.bar, 0).width
        verify(share < t.maxWidth && share > t.minWidth, share)
        compare(share, Math.floor(share))
        for (let i = 0; i < 10; ++i) {
            compare(tabAt(app.bar, i).width, share)
            compare(tabAt(app.bar, i).x, i * share)
        }
        verify(app.bar.newTabItem.x + app.bar.newTabItem.width <= app.bar.availableWidth)
        app.width = 390
        settle(app.bar)
        compare(tabAt(app.bar, 0).width, t.minWidth)
    }

    function test_the_order_is_the_order_declared() {
        const app = create(["Wallet", "Chat"], { settings: true })
        compare(app.names(), "Home Wallet Chat Settings")
        app.open.insert(0, { name: "Notes" })
        settle(app.bar)
        compare(app.names(), "Home Notes Wallet Chat Settings")
        app.settings = false
        app.open.move(2, 0, 1)
        settle(app.bar)
        compare(app.names(), "Home Chat Notes Wallet")
    }

    function test_a_hidden_tab_takes_no_place() {
        const app = create(["Wallet", "Chat"])
        tabAt(app.bar, 1).visible = false
        settle(app.bar)
        compare(app.names(), "Home Chat")
        compare(tabAt(app.bar, 1).x, tabAt(app.bar, 0).width)
        // But a bar that is hidden as a whole keeps its tabs.
        const room = app.bar.implicitWidth
        app.bar.visible = false
        app.open.append({ name: "Notes" })
        verify(app.bar.implicitWidth > room)
        app.bar.visible = true
        settle(app.bar)
        compare(app.names(), "Home Chat Notes")
    }

    function test_the_bar_asks_for_room_for_its_tabs() {
        const app = create(["Wallet", "Chat"])
        app.bar.width = Qt.binding(() => app.bar.implicitWidth)
        settle(app.bar)
        compare(tabAt(app.bar, 2).width, Theme.controls.browserTab.maxWidth)
        const button = app.bar.newTabItem
        compare(button.mapToItem(app.bar, button.width, 0).x, app.bar.width - app.bar.rightPadding)
    }

    function test_no_warnings_while_tabs_come_and_go() {
        failOnWarning(/Binding loop|TypeError|ReferenceError|Cannot/)
        const app = create(["Wallet"])
        for (const width of [1280, 390]) {
            app.width = width
            for (const name of many(14))
                app.open.append({ name: name })
            settle(app.bar)
            app.front = "App14"
            app.settings = true
            app.open.insert(0, { name: "First" })
            settle(app.bar)
            app.open.remove(3, 9)
            app.settings = false
            settle(app.bar)
            app.open.clear()
            settle(app.bar)
        }
        compare(app.names(), "Home")
    }

    // LogosTabBar draws a new tab at its old place for a frame.
    function test_a_new_tab_is_in_its_place_when_first_drawn() {
        const app = create(["Wallet", "Chat"])
        const drawn = []
        const record = () => {
            const tab = tabAt(app.bar, 3)
            if (tab)
                drawn.push(tab.x + " " + tab.width + " " + app.bar.newTabItem.x)
        }
        const window = app.Window.window
        window.afterFrameEnd.connect(record)
        app.open.append({ name: "Notes" })
        tryVerify(() => drawn.length > 0)
        window.afterFrameEnd.disconnect(record)
        const width = Theme.controls.browserTab.maxWidth
        compare(drawn[0], 3 * width + " " + width + " " + (4 * width + Theme.spacing.tiny))
    }

    // ---- The new-tab button ----

    function test_the_new_tab_button_asks_and_follows_the_last_tab() {
        const app = create(["Wallet"])
        const button = app.bar.newTabItem
        mouseClick(button)
        compare(app.newTabs, 1)
        compare(app.names(), "Home Wallet")
        compare(xOf(button), xOf(tabAt(app.bar, 1)) + tabAt(app.bar, 1).width + Theme.spacing.tiny)
    }

    // ---- Dragging ----

    function test_a_drag_asks_once_when_it_is_dropped() {
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 1)
        const width = tab.width
        dragBy(tab, 1.8 * width, false)
        compare(app.moves.length, 0)
        compare(app.names(), "Home Wallet Chat Notes")
        // It follows the pointer, over the others, which make room.
        verify(Math.abs(shownX(app, tab) - 2.8 * width) < 1, shownX(app, tab))
        verify(tab.z > tabAt(app.bar, 3).z)
        tryVerify(() => shownX(app, tabAt(app.bar, 2)) === width)
        tryVerify(() => shownX(app, tabAt(app.bar, 3)) === 2 * width)
        compare(shownX(app, tabAt(app.bar, 0)), 0)
        compare(app.clicks.length, 0)
        mouseRelease(root, xOf(tab) + width / 2, tab.height / 2)
        compare(app.moves.join(), "1>3")
        // The user has it in hand: it comes to the front, as with a click.
        compare(app.clicks.join(), "Wallet")
        verify(tab.current)
        compare(app.names(), "Home Chat Notes Wallet")
        tryVerify(() => shownX(app, tab) === 3 * width)
        for (let i = 0; i < 4; ++i)
            compare(shownX(app, tabAt(app.bar, i)), i * width)
    }

    // The app may add or remove one at the click, as when it starts it again:
    // the places in the request are those that the user saw.
    function test_a_drop_asks_for_the_move_before_the_click() {
        const app = create(["Wallet", "Chat", "Notes", "Radio"])
        const tab = tabAt(app.bar, 3)
        tab.clicked.connect(() => app.open.remove(0))
        dragBy(tab, tab.width)
        compare(app.moves.join(), "3>4")
        compare(app.clicks.join(), "Notes")
        compare(app.names(), "Home Chat Radio Notes")
        tryVerify(() => shownX(app, tab) === 3 * tab.width)
    }

    function test_the_others_slide_aside() {
        const app = create(["Wallet", "Chat", "Notes"])
        const width = tabAt(app.bar, 1).width
        // Also after a move that the app made.
        for (const place of [1, 2]) {
            const tab = tabAt(app.bar, place), other = tabAt(app.bar, place + 1)
            const from = tab.x, to = other.x
            const at = tab.mapToItem(root, width / 2, 15)
            mousePress(root, at.x, at.y)
            mouseMove(root, at.x + 20, at.y)
            mouseMove(root, at.x + 0.8 * width, at.y)
            verify(shownX(app, other) > (from + to) / 2, shownX(app, other))
            tryVerify(() => shownX(app, other) === from)
            mouseRelease(root, at.x + 0.8 * width, at.y)
            tryVerify(() => shownX(app, tab) === to)
        }
        compare(app.moves.join(), "1>2,2>3")
    }

    // Before it has reached its place.
    function test_a_tab_grabbed_again_while_it_glides() {
        const app = create(["Wallet", "Chat", "Notes"], { obeys: false })
        const tab = tabAt(app.bar, 1), width = tab.width
        dragBy(tab, 1.45 * width)
        wait(40)
        const shown = xOf(tab)
        verify(shown > 1.1 * width, shown)
        mousePress(root, shown + 50, 20)
        for (let i = 1; i <= 12; ++i)
            mouseMove(root, shown + 50 + i, 20)
        // On from there, and not back to where it was dropped.
        verify(xOf(tab) <= shown + 12, xOf(tab) + " from " + shown)
        const grabbed = shown + 62 - xOf(tab)
        wait(250)
        // It stays in hand, also when the glide would have ended.
        mouseMove(root, 2 * width + grabbed, 20)
        verify(Math.abs(xOf(tab) - 2 * width) < 1, xOf(tab))
        app.moves = []
        mouseRelease(root, 2 * width + grabbed, 20)
        compare(app.moves.join(), "1>2")
    }

    // With no time between the two.
    function test_a_drag_right_after_another() {
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 1), at = tab.width / 2
        dragBy(tab, tab.width)
        const x = xOf(tab) + at
        send(x, Qt.LeftButton, Qt.LeftButton)
        send(x - 20, 0, Qt.LeftButton)
        send(x - tab.width, 0, Qt.LeftButton)
        wait(50)
        compare(shownX(app, tab), tab.width)
        send(x - tab.width, Qt.LeftButton, 0)
        compare(app.moves.join(), "1>2,2>1")
    }

    // Its tabs are all others after the move.
    Component {
        id: arrayComponent
        LogosBrowserTabBar {
            id: bar
            property var names: ["Wallet", "Chat", "Notes"]
            width: 1280
            onMoveRequested: (from, to) => {
                const next = Array.from(names)
                next.splice(to, 0, ...next.splice(from, 1))
                names = next
            }
            Repeater {
                model: bar.names
                LogosBrowserTab {
                    required property string modelData
                    text: modelData
                }
            }
        }
    }

    function test_a_drop_with_an_array_for_a_model() {
        failOnWarning(/Binding loop|TypeError|ReferenceError|Cannot/)
        const bar = createTemporaryObject(arrayComponent, root)
        settle(bar)
        for (const names of ["Chat Wallet Notes", "Wallet Chat Notes"]) {
            dragBy(tabAt(bar, 0), tabAt(bar, 0).width)
            settle(bar)
            compare([0, 1, 2].map(i => tabAt(bar, i).text).join(" "), names)
            for (let i = 0; i < 3; ++i)
                tryVerify(() => shownX({ bar: bar }, tabAt(bar, i)) === i * tabAt(bar, 0).width)
        }
    }

    function test_up_and_down_is_no_drag() {
        const app = create(["Wallet", "Chat"])
        const tab = tabAt(app.bar, 1)
        const at = tab.mapToItem(root, 50, 15)
        mousePress(root, at.x, at.y)
        for (let i = 1; i <= 10; ++i)
            mouseMove(root, at.x + i % 3, at.y + 8 * i)
        compare(tab.z, 0)
        mouseRelease(root, at.x, at.y + 80)
        compare(app.clicks.length + app.moves.length, 0)
    }

    // The mouse, or another device, with all the buttons that are down. No
    // `button` moves it.
    function send(x, button, held, device) {
        Pointer.send(root.Window.window, device || PointerDevice.Mouse, x, 23, button, held)
    }

    function sendDrag(tab, dx, device) {
        const x = xOf(tab) + 40
        send(x, Qt.LeftButton, Qt.LeftButton, device)
        for (let i = 1; i <= 10; ++i)
            send(x + dx * i / 10, 0, Qt.LeftButton, device)
        return x + dx
    }

    // A second button, while the left one is down.
    function press2(x, button) {
        send(x, 0, Qt.LeftButton)
        send(x, button, Qt.LeftButton | button)
    }

    // Which goes up first, and the left one last.
    function release2(x, button) {
        send(x, button, Qt.LeftButton)
        send(x - 15, 0, Qt.LeftButton)
        send(x - 30, 0, Qt.LeftButton)
        send(x - 30, Qt.LeftButton, 0)
    }

    function test_only_a_release_drops_data() {
        return [
            { tag: "right press", stop: x => press2(x, Qt.RightButton), then: x => release2(x, Qt.RightButton) },
            { tag: "right press on the +", stop: () => press2(1000, Qt.RightButton),
              then: () => release2(1000, Qt.RightButton) },
            { tag: "right press outside", stop: () => press2(1400, Qt.RightButton),
              then: () => release2(1400, Qt.RightButton) },
            { tag: "middle press", stop: x => press2(x, Qt.MiddleButton), then: x => release2(x, Qt.MiddleButton) },
            { tag: "lost release", stop: x => send(x + 1, 0, 0), then: x => send(x - 30, 0, 0) },
            { tag: "taken finger", touch: true, stop: () => Pointer.cancelTouch(root.Window.window) }
        ]
    }

    function test_only_a_release_drops(data) {
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 1), width = tab.width
        // Such as a field of the page: a press on a tab leaves it the focus.
        tabAt(app.bar, 3).forceActiveFocus(Qt.TabFocusReason)
        const touch = touchEvent(root)
        const x = data.touch ? touchMove(touch, tab, 1.8 * width) : sendDrag(tab, 1.8 * width)
        tryVerify(() => shownX(app, tabAt(app.bar, 2)) === width)
        verify(shownX(app, tab) > 2 * width)
        data.stop(x)
        // The rest of the press is nothing, also before the tab is back.
        if (data.then)
            data.then(x)
        for (let i = 0; i < 4; ++i)
            tryVerify(() => shownX(app, tabAt(app.bar, i)) === i * width, 1000, "tab " + i)
        compare(tab.z, 0)
        compare(JSON.stringify([app.clicks, app.moves, app.closes]), "[[],[],[]]")
        compare(app.newTabs, 0)
        verify(tabAt(app.bar, 3).activeFocus)
        // And the next drag is one again.
        if (data.touch)
            touchDrag(tab, width)
        else
            send(sendDrag(tab, width), Qt.LeftButton, 0)
        compare(app.moves.join(), "1>2")
        compare(app.clicks.join(), "Wallet")
    }

    // It ends the drag, as another button does, and starts none of its own.
    function test_a_second_finger_ends_the_drag_data() {
        return [{ tag: "on another tab", tab: 3, dx: -10 }, { tag: "a tap on another tab", tab: 3, dx: 0 },
                { tag: "a tap on the same tab", tab: 1, dx: 0 }]
    }

    function test_a_second_finger_ends_the_drag(data) {
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 1), width = tab.width
        const touch = touchEvent(root)
        const first = touchMove(touch, tab, width), second = xOf(tabAt(app.bar, data.tab)) + width / 2 + 30
        touch.stationary(1).press(2, root, second, 23).commit()
        for (let i = 1; i <= 10; ++i) {
            touch.stationary(1).move(2, root, second + data.dx * i, 23).commit()
            wait(10)
            compare(shownX(app, tabAt(app.bar, 3)), 3 * width)
        }
        touch.stationary(1).release(2, root, second + 10 * data.dx, 23).commit()
        for (let i = 1; i <= 20; ++i) {
            touch.move(1, root, first + 2 * i, 23).commit()
            wait(10)
        }
        touch.release(1, root, first + 40, 23).commit()
        compare(app.moves.length, 0)
        for (let i = 0; i < 4; ++i)
            tryVerify(() => shownX(app, tabAt(app.bar, i)) === i * width)
        // The next one is a drag again.
        touchDrag(tab, width)
        compare(app.moves.join(), "1>2")
    }

    // Two fingers down before either moves are no drag, nor is what is left of
    // them.
    function test_two_fingers_at_once_drag_nothing() {
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 1), other = tabAt(app.bar, 3), width = tab.width
        const touch = touchEvent(root)
        const first = xOf(tab) + 50, second = xOf(other) + 50
        touch.press(1, root, first, 23).press(2, root, second, 23).commit()
        for (let i = 1; i <= 10; ++i) {
            touch.move(1, root, first + 8 * i, 23).move(2, root, second - 8 * i, 23).commit()
            wait(10)
        }
        compare(tab.z + other.z, 0)
        touch.stationary(1).release(2, root, second - 80, 23).commit()
        for (let i = 11; i <= 20; ++i) {
            touch.move(1, root, first + 8 * i, 23).commit()
            wait(10)
        }
        touch.release(1, root, first + 160, 23).commit()
        compare(app.moves.length, 0)
        for (let i = 0; i < 4; ++i)
            compare(shownX(app, tabAt(app.bar, i)), i * width)
    }

    function test_the_close_button_starts_no_drag_data() {
        return [{ tag: "mouse, a few pixels", dx: 4, closes: "Wallet" }, { tag: "mouse, further", dx: 12, closes: "Wallet" },
                { tag: "mouse, just off it", dx: 14, closes: "" }, { tag: "mouse, off it", dx: -60, closes: "" },
                { tag: "mouse, over the next tab", dx: 260, closes: "" },
                { tag: "finger, a few pixels", dx: 16, touch: true, closes: "Wallet" },
                { tag: "finger, off it", dx: -60, touch: true, closes: "" }]
    }

    function test_the_close_button_starts_no_drag(data) {
        if (data.touch)
            ThemeManager.setDensity("touch")
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 1), button = tab.closeItem
        // Nor does it drag the tab of the press before.
        mouseClick(tab)
        app.clicks = []
        if (data.touch) {
            touchDrag(button, data.dx)
        } else {
            dragBy(button, data.dx, false)
            compare(tab.z, 0)
            mouseRelease(root, xOf(button) + button.width / 2 + data.dx, 23)
        }
        compare(app.clicks.length + app.moves.length, 0)
        compare(app.closes.join(), data.closes)
    }

    // The menu it opened stays the tab's.
    function test_a_long_press_drags_nothing_data() {
        return [{ tag: "mouse" }, { tag: "finger", touch: true }]
    }

    function test_a_long_press_drags_nothing(data) {
        const app = create(["Wallet", "Chat"])
        const tab = tabAt(app.bar, 1), width = tab.width
        let menus = 0
        tab.pressAndHold.connect(() => ++menus)
        const at = tab.mapToItem(root, 40, 15), touch = touchEvent(root)
        const send = data.touch ? (action, x) => touch[action](1, root, x, at.y).commit()
                                : (action, x) => ({ press: mousePress, move: mouseMove, release: mouseRelease })[action](root, x, at.y)
        send("press", at.x)
        tryVerify(() => menus === 1)
        for (let i = 1; i <= 10; ++i) {
            send("move", at.x + width * i / 10)
            wait(10)
        }
        send("release", at.x + width)
        compare(app.clicks.length + app.moves.length, 0)
        compare(shownX(app, tab), width)
        // The next press is a drag again.
        if (data.touch)
            touchDrag(tab, width)
        else
            dragBy(tab, width)
        compare(app.moves.join(), "1>2")
        compare(menus, 1)
    }

    // The time since the press before doesn't count.
    function test_a_drag_soon_after_a_click() {
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 2), width = tab.width
        const at = tab.mapToItem(root, width / 2, 15)
        mouseClick(tabAt(app.bar, 1))
        wait(400)
        mousePress(root, at.x, at.y)
        wait(400)
        for (let i = 1; i <= 10; ++i)
            mouseMove(root, at.x + width * i / 10, at.y)
        mouseRelease(root, at.x + width, at.y)
        compare(app.moves.join(), "2>3")
    }

    function test_the_others_stay_put_when_the_app_moves_the_tab() {
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 3)
        dragBy(tab, -2 * tab.width, false)
        const wallet = tabAt(app.bar, 1)
        tryVerify(() => shownX(app, wallet) === 2 * tab.width)
        mouseRelease(root, xOf(tab) + tab.width / 2, tab.height / 2)
        compare(app.moves.join(), "3>1")
        compare(app.names(), "Home Notes Wallet Chat")
        // Already where it belongs: it doesn't jump and slide again.
        compare(shownX(app, wallet), 2 * tab.width)
        wait(50)
        compare(shownX(app, wallet), 2 * tab.width)
    }

    function test_a_refused_drag_slides_back() {
        const app = create(["Wallet", "Chat"], { obeys: false })
        const tab = tabAt(app.bar, 1)
        dragBy(tab, tab.width)
        compare(app.moves.join(), "1>2")
        tryVerify(() => shownX(app, tab) === tab.width)
        tryVerify(() => shownX(app, tabAt(app.bar, 2)) === 2 * tab.width)
        compare(tab.z, 0)
    }

    function test_a_short_drag_moves_nothing() {
        const app = create(["Wallet", "Chat"])
        const tab = tabAt(app.bar, 1)
        dragBy(tab, 60)
        compare(app.moves.length, 0)
        compare(app.clicks.join(), "Wallet")
        tryVerify(() => shownX(app, tab) === tab.width)
    }

    function test_a_tab_stays_inside_the_row() {
        const app = create(["Wallet", "Chat"])
        dragBy(tabAt(app.bar, 1), -900, false)
        compare(shownX(app, tabAt(app.bar, 1)), 0)
        mouseRelease(root, 0, 15)
        compare(app.moves.join(), "1>0")
    }

    // The dragged tab's middle is where the pointer took hold of it.
    function underPointer(tab, x) {
        return Math.abs(tab.mapToItem(root, tab.width / 2, 0).x - x) < 1
    }

    function test_a_dragged_tab_stays_under_the_pointer_as_others_come_and_go() {
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 2)
        const x = xOf(tab) + tab.width / 2 - 60
        dragBy(tab, -60, false)
        verify(underPointer(tab, x))
        app.open.remove(0)
        settle(app.bar)
        verify(underPointer(tab, x), xOf(tab))
        app.open.insert(0, { name: "Radio" })
        app.open.insert(0, { name: "Docs" })
        settle(app.bar)
        verify(underPointer(tab, x), xOf(tab))
        // And is dropped where it shows.
        mouseRelease(root, x, 15)
        compare(app.moves.join(), "3>2")
        compare(app.names(), "Home Docs Chat Radio Notes")
    }

    function test_a_tab_dragged_past_the_end_stays_in_view() {
        const app = create(many(30), { width: 390 })
        const view = app.bar.viewItem, tab = tabAt(app.bar, 1)
        dragBy(tab, 900, false)
        compare(shownX(app, tab), view.width - tab.width)
        // The pointer has left it, and the tab under it doesn't show through.
        tryVerify(() => !tab.hovered)
        verify(Qt.colorEqual(tab.backgroundItem.color, Theme.controls.browserTab.backgroundHover))
        // The wheel takes it further, under the same pointer.
        mouseWheel(view, 100, 15, 0, -720)
        compare(view.contentX, 720)
        compare(shownX(app, tab), view.width - tab.width)
        mouseRelease(root, 1000, 15)
        const place = app.names().split(" ").indexOf("App1")
        verify(place > 10, place)
        tryVerify(() => shows(app, tab))
        verify(tab.current)
        // Also when it is in front already, and the user has scrolled.
        mouseWheel(view, 100, 15, 0, -60)
        dragBy(tab, -900, false)
        compare(shownX(app, tab), 0)
        mouseRelease(root, 0, 15)
        tryVerify(() => shows(app, tab) && app.bar.scrollLeftItem.visible)
    }

    function test_a_tab_hidden_while_it_is_dragged() {
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 1)
        dragBy(tab, 300, false)
        tab.visible = false
        settle(app.bar)
        mouseRelease(root, 600, 20)
        compare(app.names(), "Home Chat Notes")
        compare(app.clicks.length + app.moves.length, 0)
    }

    function test_a_tab_disabled_while_it_is_dragged() {
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 1)
        dragBy(tab, tab.width, false)
        tab.enabled = false
        mouseRelease(root, 600, 20)
        compare(app.clicks.length + app.moves.length, 0)
        tryVerify(() => shownX(app, tab) === tab.x)
    }

    function test_a_tab_closed_while_it_is_dragged() {
        failOnWarning(/Binding loop|TypeError|ReferenceError|Cannot/)
        const app = create(["Wallet", "Chat", "Notes"])
        const tab = tabAt(app.bar, 1)
        dragBy(tab, tab.width, false)
        app.open.remove(0)
        mouseRelease(root, 600, 20)
        compare(app.moves.length, 0)
        compare(app.clicks.length, 0)
        settle(app.bar)
        compare(app.names(), "Home Chat Notes")
        tryVerify(() => shownX(app, tabAt(app.bar, 1)) === tabAt(app.bar, 1).width)
    }

    // ---- More tabs than fit ----

    function inView(app, tab) {
        const left = shownX(app, tab)
        return left >= -0.5 && left + tab.width <= app.bar.viewItem.width + 0.5
    }

    function test_the_current_tab_scrolls_into_view() {
        const app = create(many(30))
        const bar = app.bar
        verify(!bar.scrollLeftItem.visible)
        verify(bar.scrollRightItem.visible)
        verify(!inView(app, tabAt(bar, 25)))
        app.front = "App25"
        tryVerify(() => inView(app, tabAt(bar, 25)))
        tryVerify(() => bar.scrollLeftItem.visible)
        app.front = "home"
        tryVerify(() => bar.viewItem.contentX === 0)
        app.front = "App30"
        tryVerify(() => !bar.scrollRightItem.visible)
        verify(inView(app, tabAt(bar, 30)))
        // Clear of the arrow, not under it.
        app.front = "App10"
        tryVerify(() => shownX(app, tabAt(bar, 10)) >= bar.scrollLeftItem.width)
    }

    function test_the_current_tab_stays_in_view_as_the_bar_narrows() {
        const app = create(many(30))
        app.front = "App15"
        tryVerify(() => inView(app, tabAt(app.bar, 15)))
        for (const width of [700, 390]) {
            app.width = width
            tryVerify(() => inView(app, tabAt(app.bar, 15)), 2000, width + " px")
        }
    }

    // Clear of the arrows too.
    function shows(app, tab) {
        const bar = app.bar, x = shownX(app, tab)
        return x >= (bar.scrollLeftItem.visible ? bar.scrollLeftItem.cover : 0) - 0.5
            && x + tab.width <= bar.viewItem.width - (bar.scrollRightItem.visible ? bar.scrollRightItem.cover : 0) + 0.5
    }

    function test_the_current_tab_stays_in_view_as_others_come_and_go() {
        const app = create(many(30), { width: 390 })
        app.front = "App20"
        const tab = tabAt(app.bar, 20)
        tryVerify(() => shows(app, tab))
        app.open.remove(0, 6)
        settle(app.bar)
        tryVerify(() => shows(app, tab))
        for (const name of many(5))
            app.open.insert(0, { name: "New " + name })
        settle(app.bar)
        tryVerify(() => shows(app, tab))
    }

    function test_the_focused_tab_stays_in_view_as_others_come_and_go() {
        const app = create(many(30), { width: 390 })
        tabAt(app.bar, 0).forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_End)
        const tab = tabAt(app.bar, 30)
        tryVerify(() => shows(app, tab))
        for (const name of many(5))
            app.open.insert(27, { name: "New " + name })
        settle(app.bar)
        tryVerify(() => shows(app, tab))
        verify(tab.activeFocus)
        // The app brings another to the front: that is the news now.
        app.front = "App2"
        tryVerify(() => shows(app, tabAt(app.bar, 2)))
    }

    function test_tabs_that_come_and_go_leave_a_scrolled_bar_alone() {
        const app = create(many(30), { width: 390 })
        const view = app.bar.viewItem
        const looks = [() => mouseWheel(view, 100, 15, 0, -600),
                       () => mouseClick(app.bar.scrollRightItem),
                       () => touchDrag(tabAt(app.bar, 2), -200)]
        for (let i = 0; i < looks.length; ++i) {
            app.front = "home"
            tryVerify(() => view.contentX === 0)
            looks[i]()
            tryVerify(() => view.contentX > 100 && !view.moving, 3000)
            wait(250)
            const x = view.contentX
            app.open.append({ name: "Later " + i })
            wait(250)
            compare(view.contentX, x)
            app.front = "App1"
            tryVerify(() => shows(app, tabAt(app.bar, 1)))
        }
    }

    // A scroll knows its end when it begins.
    function test_no_scroll_ends_past_the_last_tab() {
        const app = create(many(11), { width: 390 })
        const view = app.bar.viewItem
        app.front = "App11"
        tryVerify(() => view.contentX > 0)
        app.front = "App10"
        app.open.remove(10)
        settle(app.bar)
        wait(300)
        compare(view.contentX, view.contentWidth - view.width)
        app.front = "home"
        tryVerify(() => view.contentX === 0)
        mouseClick(app.bar.scrollRightItem)
        wait(250)
        mouseClick(app.bar.scrollRightItem)
        tryVerify(() => view.contentX > view.width)
        app.open.remove(3, 7)
        settle(app.bar)
        wait(300)
        compare(view.contentX, view.contentWidth - view.width)
    }

    function test_a_new_tab_in_front_is_in_view() {
        const app = create(many(30))
        app.open.append({ name: "Notes" })
        app.front = "Notes"
        tryVerify(() => tabAt(app.bar, 31) && inView(app, tabAt(app.bar, 31)))
    }

    function test_the_new_tab_button_stays_in_view() {
        const app = create(many(30))
        const button = app.bar.newTabItem
        const right = button.mapToItem(app.bar, button.width, 0).x
        verify(right <= app.bar.width, right)
        verify(button.mapToItem(app.bar, 0, 0).x >= app.bar.viewItem.width)
    }

    function test_the_arrows_scroll_without_choosing() {
        const app = create(many(30))
        mouseClick(app.bar.scrollRightItem)
        tryVerify(() => app.bar.viewItem.contentX > app.bar.viewItem.width / 2)
        // To a whole pixel, or every edge is blurred.
        wait(250)
        compare(app.bar.viewItem.contentX % 1, 0)
        tryVerify(() => app.bar.scrollLeftItem.visible)
        const x = app.bar.viewItem.contentX
        mouseClick(app.bar.scrollLeftItem)
        tryVerify(() => app.bar.viewItem.contentX < x)
        compare(app.clicks.length, 0)
        verify(tabAt(app.bar, 0).current)
    }

    function test_the_wheel_scrolls() {
        const app = create(many(30))
        mouseWheel(app.bar.viewItem, 300, 15, 0, -120)
        compare(app.bar.viewItem.contentX, 120)
        mouseWheel(app.bar.viewItem, 300, 15, 0, 960)
        compare(app.bar.viewItem.contentX, 0)
    }

    // What the bar is in may scroll with it then.
    Component { id: wheelArea; MouseArea { width: 1280; height: 60; property int turns: 0; onWheel: ++turns } }

    function test_the_wheel_is_the_apps_when_all_tabs_fit() {
        const area = createTemporaryObject(wheelArea, root)
        const app = appComponent.createObject(area)
        for (const name of ["Wallet", "Chat"])
            app.open.append({ name: name })
        settle(app.bar)
        mouseWheel(app.bar.viewItem, 100, 15, 0, -120)
        compare(area.turns, 1)
        app.width = 200
        settle(app.bar)
        mouseWheel(app.bar.viewItem, 20, 15, 0, -120)
        compare(area.turns, 1)
        verify(app.bar.viewItem.contentX > 0)
    }

    // Over the tabs an arrow fades into the bar's colour, and leaves its line.
    function test_an_arrow_reads_as_the_edge_of_the_bar() {
        const app = create(many(30), { width: 700 })
        app.front = "App15"
        tryVerify(() => app.bar.scrollLeftItem.visible && app.bar.scrollRightItem.visible)
        wait(250)
        const image = grabImage(app.bar)
        const t = Theme.controls.browserTab
        const view = app.bar.viewItem.mapToItem(app.bar, 0, 0).x
        for (const x of [view + 1, view + app.bar.viewItem.width - 2]) {
            verify(Qt.colorEqual(image.pixel(x, 20), t.background), x + ": " + image.pixel(x, 20))
            verify(Qt.colorEqual(image.pixel(x, app.bar.height - 1), t.border), x + ": the line")
        }
    }

    function test_the_mouse_moves_a_tab_while_they_scroll() {
        const app = create(many(30))
        dragBy(tabAt(app.bar, 3), 2 * tabAt(app.bar, 3).width)
        compare(app.moves.join(), "3>5")
        compare(app.bar.viewItem.contentX, 0)
    }

    function test_a_pen_and_a_touchpad_move_a_tab_while_they_scroll_data() {
        return [{ tag: "pen", device: PointerDevice.Stylus }, { tag: "touchpad", device: PointerDevice.TouchPad }]
    }

    function test_a_pen_and_a_touchpad_move_a_tab_while_they_scroll(data) {
        const app = create(many(30))
        const tab = tabAt(app.bar, 3)
        send(sendDrag(tab, 2 * tab.width, data.device), Qt.LeftButton, 0, data.device)
        compare(app.moves.join(), "3>5")
        compare(app.bar.viewItem.contentX, 0)
    }

    // Under it is a tab, which is not what the user pressed.
    function test_an_arrow_starts_no_drag() {
        const app = create(many(30), { width: 390 })
        dragBy(app.bar.scrollRightItem, 12)
        compare(app.clicks.length + app.moves.length, 0)
        tryVerify(() => app.bar.viewItem.contentX > 200)
    }

    // Presses the middle of an item and moves by `dx`, to the x it returns.
    function touchMove(touch, item, dx) {
        const start = item.mapToItem(root, item.width / 2, item.height / 2)
        touch.press(1, root, start.x, start.y).commit()
        for (let i = 1; i <= 10; ++i) {
            touch.move(1, root, start.x + dx * i / 10, start.y).commit()
            wait(10)
        }
        return start.x + dx
    }

    function touchDrag(item, dx) {
        const touch = touchEvent(root)
        touch.release(1, root, touchMove(touch, item, dx), 23).commit()
    }

    function test_a_finger_scrolls_tabs_that_do_not_fit() {
        const app = create(many(30))
        touchDrag(tabAt(app.bar, 8), -300)
        tryVerify(() => app.bar.viewItem.contentX > 200)
        // Neither does a short one, which ends on the tab it began on.
        tryVerify(() => !app.bar.viewItem.moving)
        touchDrag(tabAt(app.bar, 12), 25)
        compare(app.clicks.length + app.closes.length + app.moves.length, 0)
        // And moves one while they do.
        const few = create(["Wallet", "Chat"])
        touchDrag(tabAt(few.bar, 1), 240)
        compare(few.moves.join(), "1>2")
        compare(few.closes.length, 0)
    }

    // ---- Keyboard ----

    Component {
        id: betweenFields
        Item {
            property alias before: before
            property alias after: after
            property alias bar: bar
            property int front: 1
            width: 900
            height: 200
            LogosTextField { id: before; width: 200 }
            LogosBrowserTabBar {
                id: bar
                y: 60
                width: 900
                Repeater {
                    model: 3
                    LogosBrowserTab {
                        required property int index
                        text: "Tab " + index
                        current: index === front
                    }
                }
            }
            LogosTextField { id: after; y: 120; width: 200 }
        }
    }

    function test_the_tabs_are_one_tab_stop_at_the_current_one() {
        const page = createTemporaryObject(betweenFields, root)
        settle(page.bar)
        page.before.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Tab)
        verify(tabAt(page.bar, 1).activeFocus)
        verify(tabAt(page.bar, 1).focusRingItem.visible)
        keyClick(Qt.Key_Tab)
        verify(page.bar.newTabItem.activeFocus)
        keyClick(Qt.Key_Tab)
        verify(!page.bar.newTabItem.activeFocus)
        verify(!tabAt(page.bar, 2).activeFocus)
        // With none current, at the first.
        page.front = -1
        page.bar.newTabItem.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Backtab)
        verify(tabAt(page.bar, 0).activeFocus)
    }

    function test_the_arrows_move_the_focus_and_enter_or_space_chooses() {
        const app = create(["Wallet", "Chat"])
        const bar = app.bar
        tabAt(bar, 0).forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Right)
        verify(tabAt(bar, 1).activeFocus)
        compare(app.clicks.length, 0)
        keyClick(Qt.Key_End)
        verify(tabAt(bar, 2).activeFocus)
        keyClick(Qt.Key_Right)
        verify(tabAt(bar, 2).activeFocus)
        keyClick(Qt.Key_Return)
        compare(app.clicks.join(), "Chat")
        keyClick(Qt.Key_Left)
        keyClick(Qt.Key_Space)
        compare(app.clicks.join(), "Chat,Wallet")
        keyClick(Qt.Key_Home)
        verify(tabAt(bar, 0).activeFocus)
        keyClick(Qt.Key_Enter)
        compare(app.clicks.join(), "Chat,Wallet,home")
    }

    function test_a_key_held_down_counts_once() {
        const app = create(["Wallet", "Chat", "Notes", "Radio"])
        const window = app.Window.window
        tabAt(app.bar, 1).forceActiveFocus(Qt.TabFocusReason)
        for (const key of [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter]) {
            app.clicks = []
            HeldKey.hold(window, key, 3)
            compare(app.clicks.join(), "Wallet")
        }
        HeldKey.hold(window, Qt.Key_Delete, 3)
        compare(app.closes.join(), "Wallet")
        // The arrows do go on.
        HeldKey.hold(window, Qt.Key_Right, 1)
        verify(tabAt(app.bar, 3).activeFocus)
    }

    function test_the_arrows_and_delete_with_alt_or_ctrl_are_the_apps() {
        const app = create(["Wallet", "Chat"])
        const keys = []
        app.Keys.pressed.connect(event => keys.push(event.key))
        tabAt(app.bar, 1).forceActiveFocus(Qt.TabFocusReason)
        for (const key of [Qt.Key_Left, Qt.Key_Right, Qt.Key_Home, Qt.Key_End, Qt.Key_Delete])
            for (const modifier of [Qt.AltModifier, Qt.ControlModifier]) {
                keyClick(key, modifier)
                verify(tabAt(app.bar, 1).activeFocus, key + " " + modifier)
                compare(keys.pop(), key)
            }
        compare(app.closes.length, 0)
        // A Mac sends its arrows as the keypad's.
        keyClick(Qt.Key_Right, Qt.KeypadModifier)
        verify(tabAt(app.bar, 2).activeFocus)
    }

    function test_the_keys_pass_over_a_disabled_tab() {
        const app = create(["Wallet", "Chat", "Notes"])
        const bar = app.bar, tab = i => tabAt(bar, i)
        tab(1).enabled = false
        tab(3).enabled = false
        tab(0).forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Right)
        verify(tab(2).activeFocus)
        keyClick(Qt.Key_Right)
        verify(tab(2).activeFocus)
        keyClick(Qt.Key_Left)
        verify(tab(0).activeFocus)
        keyClick(Qt.Key_End)
        verify(tab(2).activeFocus)
        // Nor does one get the focus when its neighbour closes.
        keyClick(Qt.Key_Delete)
        compare(app.names(), "Home Wallet Notes")
        verify(tab(0).activeFocus)
        // Tab doesn't stop at a current one that is disabled.
        app.front = "Notes"
        bar.newTabItem.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Backtab)
        verify(tab(0).activeFocus)
    }

    // Qt warns when a focused item stops being a Tab stop, and keeps it one.
    function test_the_app_changes_the_current_tab_under_the_focus() {
        failOnWarning(/Binding loop|TypeError|ReferenceError|Cannot/)
        const page = createTemporaryObject(betweenFields, root)
        settle(page.bar)
        tabAt(page.bar, 1).forceActiveFocus(Qt.TabFocusReason)
        page.front = 2
        verify(tabAt(page.bar, 1).activeFocus)
        keyClick(Qt.Key_Tab)
        verify(page.bar.newTabItem.activeFocus)
        keyClick(Qt.Key_Backtab)
        verify(tabAt(page.bar, 2).activeFocus)
    }

    function test_the_focused_tab_is_in_view() {
        const app = create(many(30))
        tabAt(app.bar, 0).forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_End)
        tryVerify(() => inView(app, tabAt(app.bar, 30)))
        verify(tabAt(app.bar, 0).current)
    }

    function test_delete_closes_and_the_next_tab_gets_the_focus() {
        const app = create(["Wallet", "Chat", "Notes"])
        tabAt(app.bar, 1).forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Delete)
        compare(app.closes.join(), "Wallet")
        compare(app.names(), "Home Chat Notes")
        verify(tabAt(app.bar, 1).activeFocus)
        keyClick(Qt.Key_End)
        keyClick(Qt.Key_Delete)
        compare(app.names(), "Home Chat")
        verify(tabAt(app.bar, 1).activeFocus)
    }

    // The app may ask first, or say no: by the time the tab goes, the user may
    // be somewhere else.
    function test_a_tab_that_goes_later_takes_no_focus() {
        const page = createTemporaryObject(betweenFields, root)
        const app = create(["Wallet", "Chat", "Notes"], { obeys: false })
        for (const elsewhere of [page.before, tabAt(app.bar, 3)]) {
            const name = tabAt(app.bar, 1).text
            tabAt(app.bar, 1).forceActiveFocus(Qt.TabFocusReason)
            keyClick(Qt.Key_Delete)
            compare(app.closes.pop(), name)
            elsewhere.forceActiveFocus(Qt.TabFocusReason)
            const focused = app.Window.activeFocusItem
            app.open.remove(0)
            settle(app.bar)
            compare(app.Window.activeFocusItem, focused)
        }
    }

    function test_the_new_tab_button_says_what_it_does() {
        const app = create()
        const button = app.bar.newTabItem
        const tip = Array.from(button.data).find(item => item instanceof LogosToolTip)
        verify(!tip.visible)
        mouseMove(button, 10, 10)
        tryVerify(() => tip.opened)
        compare(tip.text, "New tab")
    }

    function test_the_new_tab_button_from_the_keyboard() {
        const app = create()
        compare(app.bar.newTabItem.background.border.width, 0)
        app.bar.newTabItem.forceActiveFocus(Qt.TabFocusReason)
        compare(app.bar.newTabItem.background.border.width, Theme.size.focusWidth)
        keyClick(Qt.Key_Return)
        compare(app.newTabs, 1)
    }

    function test_a_click_leaves_the_focus_where_it_is() {
        const page = createTemporaryObject(betweenFields, root)
        settle(page.bar)
        page.before.forceActiveFocus()
        const focused = page.Window.activeFocusItem
        mouseClick(tabAt(page.bar, 2))
        mouseClick(tabAt(page.bar, 2).closeItem)
        compare(page.Window.activeFocusItem, focused)
    }

    // ---- Screen readers ----

    function test_roles_names_and_the_selected_tab() {
        const app = create(["Wallet"], { front: "Wallet" })
        const home = tabAt(app.bar, 0), tab = tabAt(app.bar, 1)
        compare(app.bar.Accessible.role, Accessible.PageTabList)
        compare(tab.Accessible.role, Accessible.PageTab)
        compare(tab.Accessible.name, "Wallet")
        verify(tab.Accessible.selectable)
        verify(tab.Accessible.selected)
        verify(!home.Accessible.selected)
        compare(tab.closeItem.Accessible.role, Accessible.Button)
        compare(tab.closeItem.Accessible.name, "Close Wallet")
        compare(app.bar.newTabItem.Accessible.role, Accessible.Button)
        compare(app.bar.newTabItem.Accessible.name, "New tab")
        home.Accessible.pressAction()
        compare(app.clicks.join(), "home")
    }

    function test_a_disabled_tab_does_not_answer() {
        const app = create(["Wallet"])
        const tab = tabAt(app.bar, 1)
        tab.forceActiveFocus(Qt.TabFocusReason)
        for (const item of [tab, app.bar]) {
            item.enabled = false
            tab.Accessible.pressAction()
            tab.closeItem.Accessible.pressAction()
            for (const key of [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_Delete])
                keyClick(key)
            mouseClick(tab)
            mouseClick(tab, 40, 15, Qt.MiddleButton)
            compare(app.clicks.length + app.closes.length, 0)
            item.enabled = true
        }
        tab.forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Return)
        tab.Accessible.pressAction()
        compare(app.clicks.join(), "Wallet,Wallet")
    }

    // ---- The title and the icon ----

    function test_a_long_title_is_elided_clear_of_the_close_button() {
        const app = create(["A title much longer than the tab it is in"])
        const tab = tabAt(app.bar, 1)
        verify(tab.labelItem.truncated)
        const right = tab.labelItem.mapToItem(tab, tab.labelItem.width, 0).x
        verify(right <= tab.closeItem.x, right + " " + tab.closeItem.x)
        // One that can't close gives its title the ×'s room.
        tab.closable = false
        settle(app.bar)
        compare(tab.labelItem.mapToItem(tab, tab.labelItem.width, 0).x,
                tab.width - Theme.controls.browserTab.gap - Theme.controls.browserTab.paddingX)
    }

    function test_a_title_is_one_line() {
        const app = create(["First\nSecond\nThird"])
        const tab = tabAt(app.bar, 1)
        compare(tab.labelItem.lineCount, 1)
        verify(tab.labelItem.contentHeight < tab.height)
    }

    function test_a_tab_without_an_icon_starts_with_its_title() {
        const app = create(["Wallet"])
        const tab = tabAt(app.bar, 1)
        verify(!tab.iconItem.visible)
        compare(tab.labelItem.mapToItem(tab, 0, 0).x, Theme.controls.browserTab.paddingX)
        tab.iconSource = "qrc:/test-icon.png"
        settle(app.bar)
        verify(tab.iconItem.visible)
        compare(tab.labelItem.mapToItem(tab, 0, 0).x,
                Theme.controls.browserTab.paddingX + Theme.controls.browserTab.iconSize
                + Theme.controls.browserTab.spacing)
    }

    // Beside an icon hardly a letter fits in the narrowest tab.
    function test_a_narrow_tab_with_an_icon_leaves_its_title_to_the_tip() {
        const app = create(many(30))
        const tab = tabAt(app.bar, 1)
        compare(tab.width, Theme.controls.browserTab.minWidth)
        verify(tab.labelItem.visible)
        tab.iconSource = "qrc:/test-icon.png"
        settle(app.bar)
        verify(!tab.labelItem.visible)
        verify(tab.iconItem.visible)
        const tip = Array.from(tab.data).find(item => item instanceof LogosToolTip)
        compare(tip.text, "App1")
        compare(tab.Accessible.name, "App1")
        // A title that shows whole needs none.
        app.width = 1280
        app.open.remove(1, 29)
        settle(app.bar)
        verify(tab.labelItem.visible)
        compare(tip.text, "")
    }

    function test_an_icon_that_cannot_be_loaded_leaves_the_title() {
        const app = create(many(30))
        const tab = tabAt(app.bar, 1)
        for (const color of ["transparent", "red"]) {
            tab.iconColor = color
            tab.iconSource = "file:///no/such/icon.png"
            settle(app.bar)
            verify(!tab.iconItem.visible, color)
            verify(tab.labelItem.visible, color)
            tab.iconSource = "qrc:/test-icon.png"
            settle(app.bar)
            verify(tab.iconItem.visible, color)
        }
    }

    function test_an_icon_shows_its_own_colours_or_the_tint() {
        const app = create(["Wallet"])
        const tab = tabAt(app.bar, 1)
        tab.iconSource = "qrc:/test-icon.png"
        const own = tab.iconItem.children[0], tinted = tab.iconItem.children[1]
        verify(own instanceof LogosArtwork && tinted instanceof LogosIcon)
        verify(own.visible && !tinted.visible)
        compare(own.source, tab.iconSource)
        tab.iconColor = "red"
        verify(!own.visible && tinted.visible)
        compare(tinted.source, tab.iconSource)
        verify(Qt.colorEqual(tinted.color, "red"))
    }

    // ---- Busy ----

    function spinnerOf(tab) {
        return Array.from(tab.iconItem.children).find(child => child instanceof LogosSpinner)
    }

    function test_a_busy_tab_has_a_spinner_in_the_icons_place_data() {
        return [{ tag: "own colours", tint: "transparent" }, { tag: "tinted", tint: "red" }]
    }

    function test_a_busy_tab_has_a_spinner_in_the_icons_place(data) {
        const app = create(["Wallet", "Chat"])
        const tab = tabAt(app.bar, 1), spinner = spinnerOf(tab)
        tab.iconSource = "qrc:/test-icon.png"
        tab.iconColor = data.tint
        settle(app.bar)
        const icon = Array.from(tab.iconItem.children).find(child => child.visible)
        const title = xOf(tab.labelItem), width = tab.labelItem.width
        verify(icon !== spinner && !spinner.running)
        tab.busy = true
        settle(app.bar)
        verify(spinner.visible && spinner.running)
        verify(!icon.visible)
        compare(spinner.mapToItem(tab.iconItem, 0, 0), Qt.point(0, 0))
        compare(spinner.width, Theme.controls.browserTab.iconSize)
        compare(spinner.height, Theme.controls.browserTab.iconSize)
        compare(xOf(tab.labelItem), title)
        compare(tab.labelItem.width, width)
        tab.busy = false
        settle(app.bar)
        verify(icon.visible)
        verify(!spinner.visible && !spinner.running)
        compare(xOf(tab.labelItem), title)
    }

    function test_a_busy_tab_without_an_icon_shows_the_spinner_until_it_ends() {
        const app = create(["Wallet"])
        const tab = tabAt(app.bar, 1), title = xOf(tab.labelItem)
        for (const source of ["", "file:///no/such/icon.png"]) {
            tab.iconSource = source
            tab.busy = true
            settle(app.bar)
            verify(tab.iconItem.visible && spinnerOf(tab).visible, source)
            tab.busy = false
            settle(app.bar)
            verify(!tab.iconItem.visible, source)
            compare(xOf(tab.labelItem), title)
        }
    }

    function test_the_spinner_has_the_titles_colour() {
        const app = create(["Wallet"])
        const tab = tabAt(app.bar, 1), t = Theme.controls.browserTab
        tab.busy = true
        verify(Qt.colorEqual(spinnerOf(tab).ringColor, t.text))
        app.front = "Wallet"
        verify(Qt.colorEqual(spinnerOf(tab).ringColor, t.textCurrent))
    }

    function test_a_hidden_busy_tab_does_not_spin() {
        const app = create(["Wallet"])
        const tab = tabAt(app.bar, 1)
        tab.busy = true
        verify(spinnerOf(tab).running)
        app.bar.visible = false
        verify(!spinnerOf(tab).running)
    }

    function test_a_busy_tab_says_so_and_can_be_chosen_and_closed() {
        const app = create(["Wallet", "Chat", "Notes", "Radio"])
        const tabs = [1, 2, 3, 4].map(i => tabAt(app.bar, i))
        compare(tabs[0].Accessible.description, "")
        for (const tab of tabs)
            tab.busy = true
        compare(tabs[0].Accessible.name, "Wallet")
        compare(tabs[0].Accessible.description, "Starting")
        mouseClick(tabs[3])
        compare(app.clicks.join(), "Radio")
        mouseClick(tabs[0].closeItem)
        mouseClick(tabs[1], 40, 15, Qt.MiddleButton)
        tabs[2].forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Delete)
        compare(app.closes.join(), "Wallet,Chat,Notes")
        compare(app.names(), "Home Radio")
        tabs[3].busy = false
        compare(tabs[3].Accessible.description, "")
    }

    // Whatever the file's own colour: grey, for the arrows.
    function test_a_tinted_icon_and_the_arrows_show_in_exactly_their_colour() {
        const app = create(many(30))
        const tab = tabAt(app.bar, 1)
        tab.iconSource = "qrc:/test-icon.png"
        tab.iconColor = "red"
        for (const icon of [tab.iconItem.children[1], app.bar.scrollLeftItem.contentItem.children[0],
                            app.bar.scrollRightItem.contentItem.children[0]]) {
            compare(icon.contrast, -1)
            compare(icon.brightness, 0.5)
        }
    }

    // ---- Tooltips ----

    function test_a_cut_off_title_shows_in_a_tip_until_a_press() {
        const app = create([longTitle, "Chat"])
        const tab = tabAt(app.bar, 1), tip = tipOf(tab)
        mouseMove(tab, 40, 15)
        tryVerify(() => tip.opened)
        // A right click for a menu, a click or a drag.
        for (const button of [Qt.RightButton, Qt.LeftButton]) {
            mousePress(tab, 40, 15, button)
            tryVerify(() => !tip.visible)
            mouseRelease(tab, 40, 15, button)
            mouseMove(tab, 45, 15)
            wait(tip.delay + 100)
            verify(!tip.visible)
            // Back again, it shows again.
            mouseMove(tabAt(app.bar, 2), 40, 15)
            tryVerify(() => !tab.hovered)
            mouseMove(tab, 40, 15)
            tryVerify(() => tip.opened)
        }
        compare(app.tips.length, 0)
    }

    function test_the_app_shows_the_tips() {
        const app = create([longTitle, "Chat", longTitle], { showToolTips: false })
        const tab = tabAt(app.bar, 1), own = tipOf(tab)
        mouseMove(tab, 40, 15)
        compare(app.tips.join("|"), longTitle)
        compare(app.tipped, tab)
        mouseMove(tab, 60, 15)
        wait(own.delay + 100)
        verify(!own.visible)
        compare(app.tips.length, 1)
        // A title that shows whole has none.
        mouseMove(tabAt(app.bar, 2), 40, 15)
        tryVerify(() => app.tips.join("|") === longTitle + "|")
        compare(app.tipped, null)
        // From one to the next the last word is the new one's, though the old
        // one can be left after it.
        mouseMove(tabAt(app.bar, 3), 40, 15)
        mouseMove(app.bar.newTabItem, 10, 10)
        wait(own.delay + 100)
        compare(app.tips[app.tips.length - 1], "New tab")
        compare(app.tipped, app.bar.newTabItem)
        verify(!tipOf(app.bar.newTabItem).visible)
        mouseMove(root, 5, 150)
        tryVerify(() => app.tips[app.tips.length - 1] === "")
        compare(app.tipped, null)
        // The × says nothing of its own.
        const count = app.tips.length
        mouseMove(tabAt(app.bar, 2).closeItem, 10, 10)
        wait(100)
        compare(app.tips.length, count)
    }

    function test_the_apps_tip_goes_data() {
        return [
            { tag: "its tab closes", go: app => app.open.remove(0) },
            { tag: "another tab closes", go: app => app.open.remove(1) },
            { tag: "the tabs scroll", go: app => mouseWheel(app.bar.viewItem, 60, 15, 0, -240) },
            { tag: "the bar narrows", go: app => app.width = 800 },
            { tag: "the bar shows its own", go: app => app.showToolTips = true },
            { tag: "a menu opens", go: app => mousePress(tabAt(app.bar, 1), 40, 15, Qt.RightButton) }
        ]
    }

    function test_the_apps_tip_goes(data) {
        const app = create(Array(30).fill(longTitle), { width: 900, showToolTips: false })
        mouseMove(tabAt(app.bar, 1), 40, 15)
        compare(app.tips.length, 1)
        data.go(app)
        compare(app.tips[1], "")
        mouseRelease(root, 5, 150, Qt.RightButton)
    }

    // Its tabs keep their width, and move with its right end.
    function test_the_apps_tip_goes_as_a_mirrored_bar_narrows() {
        const app = create([longTitle], { showToolTips: false })
        app.bar.LayoutMirroring.enabled = true
        app.bar.LayoutMirroring.childrenInherit = true
        settle(app.bar)
        mouseMove(tabAt(app.bar, 1), 200, 15)
        compare(app.tips.length, 1)
        app.width = 1200
        compare(app.tips.join("|"), longTitle + "|")
    }

    // ---- Touch ----

    function touchTap(item, x, y) {
        const touch = touchEvent(root), at = item.mapToItem(root, x, y)
        touch.press(1, root, at.x, at.y).commit()
        wait(30)
        touch.release(1, root, at.x, at.y).commit()
    }

    function test_a_finger_taps_a_tab_its_close_button_and_the_new_tab_button_data() {
        return [{ tag: "comfortable" }, { tag: "touch" }]
    }

    function test_a_finger_taps_a_tab_its_close_button_and_the_new_tab_button(data) {
        ThemeManager.setDensity(data.tag)
        const app = create(["Wallet", "Chat"])
        touchTap(tabAt(app.bar, 1), 40, 15)
        compare(app.clicks.join(), "Wallet")
        compare(app.closes.length, 0)
        verify(tabAt(app.bar, 1).current)
        const button = tabAt(app.bar, 2).closeItem
        touchTap(button, button.width / 2, button.height / 2)
        compare(app.closes.join(), "Chat")
        compare(app.clicks.join(), "Wallet")
        touchTap(app.bar.newTabItem, 15, 15)
        compare(app.newTabs, 1)
    }

    // A finger leaves the + without a word, so no tip may be left by its tap.
    function test_a_tap_on_the_new_tab_button_leaves_no_tip_data() {
        return [{ tag: "own tips", show: true }, { tag: "the app's tips", show: false }]
    }

    function test_a_tap_on_the_new_tab_button_leaves_no_tip(data) {
        const app = create([], { showToolTips: data.show })
        const button = app.bar.newTabItem, tip = tipOf(button)
        for (let i = 1; i <= 2; ++i) {
            touchTap(button, 15, 15)
            compare(app.newTabs, i)
            wait(tip.delay + 100)
            verify(!tip.visible)
            compare(app.tipped, null)
        }
        // The pointer comes back, and so does the tip.
        mouseMove(root, 5, 150)
        tryVerify(() => !button.hovered)
        mouseMove(button, 15, 15)
        tryVerify(() => data.show ? tip.opened : app.tipped === button)
        mouseClick(button, 15, 15)
        wait(tip.delay + 100)
        verify(!tip.visible)
        compare(app.tipped, null)
    }

    // A finger's right click: the tab's menu, and nothing beside it.
    function test_a_long_press_gives_one_thing_data() {
        const rows = []
        for (const density of ["comfortable", "touch"])
            for (const show of [true, false])
                rows.push({ tag: density + (show ? ", own tips" : ", the app's tips"), density: density, show: show })
        return rows
    }

    function test_a_long_press_gives_one_thing(data) {
        ThemeManager.setDensity(data.density)
        const app = create([longTitle], { showToolTips: data.show })
        const tab = tabAt(app.bar, 1), tip = tipOf(tab)
        let menus = 0
        const openMenu = () => ++menus
        tab.pressAndHold.connect(openMenu)
        const touch = touchEvent(root), at = tab.mapToItem(root, 40, 20)
        touch.press(1, root, at.x, at.y).commit()
        tryVerify(() => menus === 1)
        wait(tip.delay + 100)
        verify(!tip.visible)
        touch.release(1, root, at.x, at.y).commit()
        wait(tip.delay + 100)
        verify(!tip.visible)
        compare(menus, 1)
        compare(app.clicks.length + app.closes.length + app.tips.length, 0)

        // With no menu it is a click.
        tab.pressAndHold.disconnect(openMenu)
        touch.press(1, root, at.x, at.y).commit()
        wait(1000)
        verify(!tip.visible)
        touch.release(1, root, at.x, at.y).commit()
        compare(app.clicks.join(), longTitle)
        compare(app.closes.length + app.tips.length, 0)
    }

    function test_a_long_press_on_the_new_tab_button_data() {
        return [{ tag: "own tips", show: true }, { tag: "the app's tips", show: false }]
    }

    function test_a_long_press_on_the_new_tab_button(data) {
        ThemeManager.setDensity("touch")
        const app = create([], { showToolTips: data.show })
        const button = app.bar.newTabItem, tip = tipOf(button)
        mousePress(button, 15, 15)
        if (data.show)
            tryVerify(() => tip.opened)
        wait(1200)
        compare(tip.visible, data.show)
        mouseRelease(button, 15, 15)
        // Without a tip of its own it is a click.
        compare(app.newTabs, data.show ? 0 : 1)
    }

    function test_touch_targets() {
        ThemeManager.setDensity("touch")
        const app = create(many(8))
        const min = Theme.size.touchTarget
        const tab = tabAt(app.bar, 1)
        for (const item of [tab, tab.closeItem, app.bar.newTabItem]) {
            verify(item.width >= min, item + " " + item.width)
            verify(item.height >= min, item + " " + item.height)
        }
        // What is left of the narrowest tab beside its × is a target too.
        app.width = 390
        settle(app.bar)
        compare(tab.width, Theme.controls.browserTab.minWidth)
        verify(tab.closeItem.x >= min, tab.closeItem.x)
        verify(app.bar.scrollRightItem.width >= min)
        verify(app.bar.scrollRightItem.height >= min)
    }

    // ---- Right to left ----

    function test_mirrored() {
        const app = create(["Wallet", "Chat"])
        app.bar.LayoutMirroring.enabled = true
        app.bar.LayoutMirroring.childrenInherit = true
        settle(app.bar)
        const width = tabAt(app.bar, 0).width
        verify(xOf(tabAt(app.bar, 0)) > xOf(tabAt(app.bar, 1)))
        verify(xOf(app.bar.newTabItem) < xOf(tabAt(app.bar, 2)))
        const tab = tabAt(app.bar, 1)
        verify(tab.closeItem.mapToItem(tab, 0, 0).x < tab.labelItem.mapToItem(tab, 0, 0).x)
        compare(tab.labelItem.effectiveHorizontalAlignment, Text.AlignRight)
        // The gap is after a tab, which is on its left now.
        compare(tab.backgroundItem.mapToItem(tab, 0, 0).x, Theme.controls.browserTab.gap)
        compare(tab.backgroundItem.width, tab.width - Theme.controls.browserTab.gap)
        const other = tabAt(app.bar, 2), place = xOf(tab), next = xOf(other)
        dragBy(tab, -width, false)
        tryVerify(() => xOf(other) === place)
        mouseRelease(root, next + width / 2, tab.height / 2)
        compare(app.moves.join(), "1>2")
        tabAt(app.bar, 0).forceActiveFocus(Qt.TabFocusReason)
        keyClick(Qt.Key_Left)
        verify(tabAt(app.bar, 1).activeFocus)
    }

    function test_the_current_tab_stays_in_view_when_the_direction_changes() {
        const app = create(many(30))
        app.front = "App1"
        settle(app.bar)
        const left = app.bar.scrollLeftItem, right = app.bar.scrollRightItem
        const inView = () => {
            const tab = tabAt(app.bar, 1), x = shownX(app, tab)
            return x >= (left.visible ? left.cover : 0)
                && x + tab.width <= app.bar.viewItem.width - (right.visible ? right.cover : 0)
        }
        tryVerify(inView)
        app.bar.LayoutMirroring.enabled = true
        app.bar.LayoutMirroring.childrenInherit = true
        tryVerify(inView)
        // The arrows stay at the end they scroll to.
        verify(left.visible)
        compare(shownX(app, left), 0)
        compare(shownX(app, right) + right.width, app.bar.viewItem.width)
    }

    // ---- Outside a bar ----

    function test_a_tab_by_itself() {
        const tab = createTemporaryObject(tabComponent, root)
        compare(tab.width, Theme.controls.browserTab.maxWidth)
        compare(tab.height, Theme.controls.browserTab.height)
        verify(tab.activeFocusOnTab)
    }
}

import QtQuick
import QtTest
import "../../src/qml"

// Pictures with round corners on screens of different scale. Only OpenGL and Vulkan draw them, so this
// runs in `check-scale.sh` and not with the other tests.
TestCase {
    id: test
    name: "Scale"

    Component {
        id: windows

        Window {
            property alias round: round
            property alias square: square
            property bool crop: false
            color: "white"

            component Picture: SafeImage {
                y: 20
                width: 240
                height: 160
                source: Qt.resolvedUrl("../qml/files/quarters.png")
                crop: parent.Window.window.crop
            }
            Picture { id: square; x: 20 }
            Picture { id: round; x: 300; radius: 30 }
        }
    }

    // Where the pictures differ, apart from the corners. The square one is drawn in the usual way.
    function differences(win, crop) {
        const ratio = win.devicePixelRatio
        const a = grabImage(win.square)
        const b = grabImage(win.round)
        const top = crop ? 0 : 20
        const found = []
        for (let x = 3; x < 240; x += 9) {
            for (let y = 3; y < 160; y += 7) {
                const corner = Math.min(x, 240 - x) < 30 && Math.min(y - top, 160 - top - y) < 30
                // The colors mix in the middle.
                if (corner || Math.abs(x - 120) < 3 || Math.abs(y - 80) < 3) {
                    continue
                }
                const at = [Math.round(x * ratio), Math.round(y * ratio)]
                if (!Qt.colorEqual(a.pixel(...at), b.pixel(...at))) {
                    found.push(`${x},${y}`)
                }
            }
        }
        compare(b.pixel(1, Math.ceil((top + 1) * ratio)), Qt.color("white"), "the corner is round")
        verify(!Qt.colorEqual(a.pixel(1, Math.ceil((top + 1) * ratio)), "white"))
        return found
    }

    function test_round_pictures_look_right_on_every_screen_data() {
        return [{ tag: "fit", crop: false }, { tag: "crop", crop: true }]
    }

    function test_round_pictures_look_right_on_every_screen(data) {
        const screens = Application.screens
        compare(screens.length, 2)
        const win = createTemporaryObject(windows, null, { crop: data.crop })
        const seen = []
        // There, to the other one, and back
        for (const screen of [screens[0], screens[1], screens[0]]) {
            win.visible = false
            win.screen = screen
            win.showFullScreen()
            wait(400)
            tryCompare(win.round, "status", Image.Ready)
            verify(win.round.rounded, "needs OpenGL")
            waitForRendering(win.contentItem, 200)
            seen.push(win.devicePixelRatio)
            const wrong = differences(win, data.crop)
            compare(wrong.length, 0, `at ${win.devicePixelRatio}: ${wrong.slice(0, 5)}`)
        }
        console.log("scales", seen.join(" "))
        verify(seen[0] !== seen[1], "the window moved between two scales")
        compare(seen[2], seen[0])
    }
}

import QtQuick
import QtTest
import "../../src/qml"
import "../../src/qml/colors.js" as Colors

// Everything can be read in both choices of colors. "system" uses the KDE color scheme of the computer
// this runs on.
TestCase {
    id: test
    name: "Theme"

    Theme {
        id: google
        choice: "google"
    }
    Theme {
        id: system
        choice: "system"
    }

    ThinScrollBar {
        id: bar
        theme: google
    }

    function pairs(colors) {
        const list = []
        const add = (ink, surfaces, ratio) => surfaces.forEach(on => list.push({ ink: ink, on: on, ratio: ratio }))
        const plain = ["background", "panel", "field", "popup", "received"]
        for (const ink of ["text", "subtleText", "link", "warning", "error"]) {
            add(ink, plain, 4.5)
        }
        // Dots, icons and focus marks
        add("accent", plain, 3)
        add("accentInk", ["accent"], 4.5)
        add("selectedInk", ["selected"], 4.5)
        add("sentInk", ["sent"], 4.5)
        add("sentSmsInk", ["sentSms"], 4.5)
        add("failedInk", ["failed"], 4.5)
        add("tipInk", ["tip"], 4.5)
        return list.map(p => Object.assign(p, { colors: colors }))
    }

    function test_text_can_be_read_data() {
        const rows = theme => pairs(theme.colors).map(p => Object.assign(p, { tag: `${theme.choice}: ${p.ink} on ${p.on}` }))
        return rows(google).concat(rows(system))
    }

    function test_text_can_be_read(data) {
        const ratio = Colors.contrast(data.colors[data.ink], data.colors[data.on])
        verify(ratio >= data.ratio, `${ratio.toFixed(2)}, needs ${data.ratio}`)
    }

    function test_a_quote_is_as_readable_as_its_bubble_data() {
        return [{ tag: "google", colors: google.colors }, { tag: "system", colors: system.colors }]
    }

    function test_a_quote_is_as_readable_as_its_bubble(data) {
        const colors = data.colors
        for (const [surface, ink] of [["received", "text"], ["sent", "sentInk"], ["sentSms", "sentSmsInk"], ["failed", "failedInk"]]) {
            verify(Colors.contrast(colors[ink], colors.inset(colors[surface])) >= 4.5, surface)
        }
    }

    function test_the_pointer_leaves_text_readable_data() {
        return test_a_quote_is_as_readable_as_its_bubble_data()
    }

    function test_the_pointer_leaves_text_readable(data) {
        const colors = data.colors
        for (const [surface, ink] of [["panel", "text"], ["panel", "subtleText"], ["field", "text"], ["popup", "text"], ["popup", "subtleText"], ["received", "text"],
                ["selected", "selectedInk"]]) {
            const under = Colors.mix(colors[surface], colors[ink], colors.hover(colors[ink]).a)
            verify(Colors.contrast(colors[ink], under) >= 4.5, surface + " " + ink)
        }
    }

    function test_a_field_in_a_popup_can_be_read_data() {
        return test_a_quote_is_as_readable_as_its_bubble_data()
    }

    function test_a_field_in_a_popup_can_be_read(data) {
        const colors = data.colors
        const surface = colors.inset(colors.popup)
        for (const ink of ["text", "subtleText"]) {
            verify(Colors.contrast(colors[ink], surface) >= 4.5, ink)
        }
        verify(Colors.contrast(colors.accent, surface) >= 3)
    }

    function test_the_scroll_handle_can_be_seen_data() {
        return test_a_quote_is_as_readable_as_its_bubble_data()
    }

    function test_the_scroll_handle_can_be_seen(data) {
        const colors = data.colors
        for (const surface of ["panel", "popup"]) {
            const seen = Colors.mix(colors[surface], colors.subtleText, bar.idleOpacity)
            verify(Colors.contrast(seen, colors[surface]) >= 3, surface)
        }
    }

    // The worst case is a white picture.
    function test_marks_on_a_picture_can_be_seen() {
        for (const colors of [google.colors, system.colors]) {
            for (const over of [colors.scrim, colors.backdrop]) {
                const surface = Colors.mix(Qt.color("white"), Qt.alpha(over, 1), over.a)
                verify(Colors.contrast(colors.scrimInk, surface) >= 4.5)
            }
        }
    }

    function test_sms_and_rcs_look_different() {
        for (const colors of [google.colors, system.colors]) {
            verify(!Qt.colorEqual(colors.sent, colors.sentSms))
        }
    }

    function test_contrast_is_that_of_wcag() {
        fuzzyCompare(Colors.contrast(Qt.color("white"), Qt.color("black")), 21, 0.001)
        fuzzyCompare(Colors.contrast(Qt.color("#777777"), Qt.color("white")), 4.48, 0.01)
    }

    function test_a_weak_color_moves_only_as_far_as_it_must() {
        const white = Qt.color("white")
        const strong = Qt.color("#123456")
        verify(Qt.colorEqual(Colors.readable(strong, [white], 4.5), strong))
        const fixed = Colors.readable(Qt.color("#3daee9"), [white], 4.5)
        const ratio = Colors.contrast(fixed, white)
        verify(ratio >= 4.5 && ratio < 6, ratio)
        verify(fixed.b > fixed.r, "is still blue")
    }

    function test_no_color_can_beat_a_gray_in_the_middle() {
        const gray = Qt.color("#777777")
        verify(Colors.contrast(Colors.readable(gray, [gray], 4.5), gray) >= 4.5)
        verify(Colors.contrast(Colors.readable(gray, [gray], 7), gray) > 4.5, "gives the best there is")
    }
}

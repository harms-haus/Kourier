import QtCore
import QtQuick
import "emoji.js" as Emoji

// The emoji the user chose or used, kept in Kourier's settings file.
Settings {
    id: store

    readonly property string defaultBar: "👍 ❤️ 😂 😮 😢 😠 👎"
    readonly property int recentLimit: 24

    // With spaces between
    property string bar: defaultBar
    property string recent: ""
    // An index into `tones` of emoji.js
    property int tone: 0

    location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/kourierrc"
    category: "Emoji"

    // Each emoji once, in the form that the picker uses.
    function split(text) {
        return [...new Set(text.split(" ").filter(e => e.length > 0).map(Emoji.canonical))]
    }

    function noteUsed(emoji) {
        recent = split(emoji + " " + recent).slice(0, recentLimit).join(" ")
    }

    function setBar(list) {
        bar = list.join(" ")
    }

    // Adds it at the end, or takes it off.
    function toggleOnBar(emoji) {
        const list = split(bar)
        const rest = list.filter(e => e !== Emoji.canonical(emoji))
        setBar(rest.length < list.length ? rest : list.concat(emoji))
    }

    // The file can hold anything.
    Component.onCompleted: {
        if (Emoji.tones[tone] === undefined) {
            tone = 0
        }
    }
}

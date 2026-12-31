import QtQuick
import QtTest
import "../../src/qml/emoji.js" as Emoji

TestCase {
    name: "Emoji"

    function found(text) {
        return Emoji.search(text).map(e => e.emoji)
    }

    function test_the_whole_set_is_there() {
        const groups = Emoji.groups()
        compare(groups.length, 9)
        verify(groups.every(g => g.icon.length > 0))
        verify(groups.reduce((n, g) => n + g.emoji.length, 0) > 1900)
    }

    function test_smile_finds_every_smiling_face_data() {
        return ["smile", "smiling", "Smiles ", "smil"].map(t => ({ tag: t }))
    }

    function test_smile_finds_every_smiling_face(data) {
        const result = found(data.tag)
        for (const face of ["😀", "😃", "😄", "😁", "😆", "😅", "🙂", "😊", "😇", "🥰", "☺️", "🥲", "😎", "😺", "😸", "😈"]) {
            verify(result.indexOf(face) >= 0, face)
        }
        verify(result.indexOf("😭") < 0)
    }

    function test_words_match_at_their_start_data() {
        return [
            { tag: "two words", text: "red heart", first: "❤️" },
            { tag: "another form", text: "laughing", has: "😂" },
            { tag: "double letter", text: "run", has: "🏃" },
            { tag: "apostrophe", text: "men's room", has: "🚹" },
            { tag: "without its selector", text: "❤", first: "❤️" },
            { tag: "with a skin tone", text: "👍🏽", first: "👍" },
            { tag: "keyword", text: "lol", has: "🤣" },
            { tag: "the emoji itself", text: "🦀", first: "🦀" },
            { tag: "not inside a word", text: "rab", hasNot: "🦀" }
        ]
    }

    function test_words_match_at_their_start(data) {
        const result = found(data.text)
        if (data.first) {
            compare(result[0], data.first)
        }
        if (data.has) {
            verify(result.indexOf(data.has) >= 0)
        }
        if (data.hasNot) {
            verify(result.indexOf(data.hasNot) < 0)
        }
    }

    function test_nonsense_and_nothing_find_nothing() {
        compare(found("qqqq"), [])
        compare(found("  "), [])
    }

    function test_skin_tones() {
        const [thumb] = Emoji.search("👍")
        compare(Emoji.withTone(thumb, 0), "👍")
        compare(Emoji.withTone(thumb, 3), "👍🏽")
        const [hands] = Emoji.search("🧑‍🤝‍🧑")
        compare(Emoji.withTone(hands, 5), "🧑🏿‍🤝‍🧑🏿")
        const [crab] = Emoji.search("🦀")
        compare(Emoji.withTone(crab, 3), "🦀")
        compare(Emoji.nameOf("👍🏽"), "thumbs up")
        compare(Emoji.nameOf("❤"), "red heart")
        compare(Emoji.nameOf("🧑🏻‍🤝‍🧑🏿"), "people holding hands")
        compare(Emoji.canonical("❤"), "❤️")
        compare(Emoji.canonical("?"), "?")
    }

    function test_opening_and_searching_are_fast() {
        const start = Date.now()
        Emoji.groups()
        Emoji.search("smile")
        Emoji.search("s")
        verify(Date.now() - start < 300, Date.now() - start)
    }
}

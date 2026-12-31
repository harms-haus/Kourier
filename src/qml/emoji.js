.pragma library
.import "emoji-data.js" as Data

// The emoji that Kourier knows, and the search in them.

const icons = {
    "Smileys & Emotion": "😀",
    "People & Body": "👋",
    "Animals & Nature": "🐻",
    "Food & Drink": "🍔",
    "Travel & Places": "🚗",
    "Activities": "⚽",
    "Objects": "💡",
    "Symbols": "❤️",
    "Flags": "🏁"
}
const light = "\u{1f3fb}"
const tones = ["", light, "\u{1f3fc}", "\u{1f3fd}", "\u{1f3fe}", "\u{1f3ff}"]

function words(text) {
    return text.toLowerCase().replace(/['’]/g, "").split(/[\s\-–:,]+/).filter(w => w.length > 0)
}

// "smile", "smiles", "smiled" and "smiling" all become "smil".
function stem(word) {
    const cut = word.replace(/i(es|ed)$/, "y").replace(/(ing|ed|es|e|s)$/, "")
    if (cut.length < 3) {
        return word
    }
    // "running" and "run"
    return cut.length > 3 && /([^aeiouls])\1$/.test(cut) ? cut.slice(0, -1) : cut
}

// Some sources leave out the selector that asks for the colored form.
function withoutSelector(emoji) {
    return emoji.replace(/\ufe0f/g, "")
}

let index = null
// Every emoji in each skin tone, by its form without the selector: { emoji, entry }
let forms = null

function find(emoji) {
    if (forms === null) {
        forms = new Map()
        for (const entry of entries()) {
            for (let tone = 0; tone < (entry.toned ? tones.length : 1); tone++) {
                const form = withTone(entry, tone)
                forms.set(withoutSelector(form), { emoji: form, entry: entry })
            }
        }
    }
    return forms.get(withoutSelector(emoji))
}

// The form of an emoji in our table. Others stay as they are.
function canonical(emoji) {
    const found = find(emoji)
    return found ? found.emoji : emoji
}

function entries() {
    if (index === null) {
        index = []
        for (const group of Data.groups) {
            for (const [emoji, name, keywords, toned] of group.emoji) {
                const nameWords = words(name)
                const all = nameWords.concat(words(keywords))
                index.push({
                    emoji: emoji, name: name, toned: toned,
                    nameWords: nameWords, words: all, stems: all.map(stem)
                })
            }
        }
    }
    return index
}

function plain(entry) {
    return { emoji: entry.emoji, name: entry.name, toned: entry.toned }
}

function groups() {
    return Data.groups.map(g => ({
        name: g.name,
        icon: icons[g.name],
        emoji: g.emoji.map(([emoji, name, , toned]) => ({ emoji: emoji, name: name, toned: toned }))
    }))
}

// Every word has to match a name or a keyword. Those that match the name come first.
function search(text) {
    const wanted = words(text).map(w => ({ word: w, stem: stem(w) }))
    if (wanted.length === 0) {
        return []
    }
    const pasted = find(text.trim())
    if (pasted) {
        return [plain(pasted.entry)]
    }
    const byName = [], byKeyword = []
    for (const entry of entries()) {
        const matches = wanted.every(w => entry.words.some(known => known.startsWith(w.word))
            || entry.stems.indexOf(w.stem) >= 0)
        if (matches) {
            const named = wanted.every(w => entry.nameWords.some(known => known.startsWith(w.word)))
            const list = named ? byName : byKeyword
            list.push(plain(entry))
        }
    }
    return byName.concat(byKeyword)
}

// `tone` is an index into `tones`.
function withTone(entry, tone) {
    return tone > 0 && entry.toned ? entry.toned.split(light).join(tones[tone]) : entry.emoji
}

// The name of an emoji with or without a skin tone, for screen readers.
function nameOf(emoji) {
    // Two people can have a tone each, which is not in the table.
    const found = find(emoji) || find(emoji.replace(/[\u{1f3fb}-\u{1f3ff}]/gu, ""))
    return found ? found.entry.name : emoji
}

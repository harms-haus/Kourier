.pragma library

// Contrast as WCAG defines it, and ways to get enough of it. All of this takes opaque colors.

function channel(value) {
    return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4)
}

function luminance(color) {
    return 0.2126 * channel(color.r) + 0.7152 * channel(color.g) + 0.0722 * channel(color.b)
}

function contrast(one, other) {
    const [dark, light] = [luminance(one), luminance(other)].sort((a, b) => a - b)
    return (light + 0.05) / (dark + 0.05)
}

// `amount` of `other` in `one`, from 0 to 1
function mix(one, other, amount) {
    const part = name => one[name] + (other[name] - one[name]) * amount
    return Qt.rgba(part("r"), part("g"), part("b"), 1)
}

// Black or white, whichever is easier to read
function inkOn(surface) {
    const [black, white] = [Qt.rgba(0, 0, 0, 1), Qt.rgba(1, 1, 1, 1)]
    return contrast(black, surface) > contrast(white, surface) ? black : white
}

// `ink`, moved towards black or white only as far as it needs to stand out from every surface
function readable(ink, surfaces, ratio) {
    const weakest = color => Math.min(...surfaces.map(surface => contrast(color, surface)))
    const [black, white] = [Qt.rgba(0, 0, 0, 1), Qt.rgba(1, 1, 1, 1)]
    const goal = weakest(black) > weakest(white) ? black : white
    for (let amount = 0; amount < 1; amount += 0.05) {
        const color = mix(ink, goal, amount)
        if (weakest(color) >= ratio) {
            return color
        }
    }
    return goal
}

// The same hue, a little calmer, and dark enough for light `ink` on it
function deepen(color, ink, ratio) {
    let result = color
    for (let lightness = 0.4; lightness > 0.1; lightness -= 0.01) {
        result = Qt.hsla(Math.max(0, color.hslHue), color.hslSaturation * 0.65, lightness, 1)
        if (contrast(result, ink) >= ratio) {
            break
        }
    }
    return result
}

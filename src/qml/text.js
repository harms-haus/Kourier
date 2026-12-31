.pragma library

function escapeHtml(text) {
    return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;").replace(/'/g, "&#39;")
}

// A regular expression for this takes quadratic time.
function trimEnd(text, characters) {
    let end = text.length
    while (end > 0 && characters.includes(text[end - 1])) {
        end--
    }
    return text.slice(0, end)
}

// Rich text for a message: everything is escaped, and only web addresses become links.
// Qt has no other way to set the color of a link in a TextEdit.
function linkify(text, linkColor) {
    const address = /https?:\/\/[^\s<>"'\\]+/gi
    let html = ""
    let end = 0
    // Qt's engine has no matchAll.
    for (let match = address.exec(text); match; match = address.exec(text)) {
        const url = trimEnd(match[0], ".,;:!?)]")
        html += escapeHtml(text.slice(end, match.index))
        html += '<a style="color:' + linkColor + '" href="' + escapeHtml(url) + '">' + escapeHtml(url) + "</a>"
        end = match.index + url.length
    }
    return (html + escapeHtml(text.slice(end))).replace(/\n/g, "<br>")
}

// How far a message got, for people. The model has the names of the phone.
function deliveryName(delivery) {
    return { sending: "Sending", sent: "Sent", received: "Delivered", read: "Read", failed: "Failed to send" }[delivery] || ""
}

function isWebAddress(url) {
    return /^https?:\/\//i.test(url)
}

.pragma library

function escapeHtml(text) {
    return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        .replace(/"/g, "&quot;").replace(/'/g, "&#39;")
}

// Rich text for a message: everything is escaped, and only web addresses become links.
// Qt has no other way to set the color of a link in a TextEdit.
function linkify(text, linkColor) {
    const address = /https?:\/\/[^\s<>"']+/gi
    let html = ""
    let end = 0
    // Qt's engine has no matchAll.
    for (let match = address.exec(text); match; match = address.exec(text)) {
        const url = match[0].replace(/[.,;:!?)\]]+$/, "")
        html += escapeHtml(text.slice(end, match.index))
        html += '<a style="color:' + linkColor + '" href="' + escapeHtml(url) + '">' + escapeHtml(url) + "</a>"
        end = match.index + url.length
    }
    return (html + escapeHtml(text.slice(end))).replace(/\n/g, "<br>")
}

function isWebAddress(url) {
    return /^https?:\/\//i.test(url)
}

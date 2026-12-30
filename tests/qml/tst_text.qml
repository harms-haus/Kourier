import QtTest
import "../../src/qml/text.js" as TextTools

// AGENTS.md has the command to run these.
TestCase {
    name: "Text"

    function test_a_long_row_of_dots_does_not_block() {
        const start = Date.now()
        const html = TextTools.linkify("https://a" + ".".repeat(50000) + "x", "red")
        verify(html.includes("x</a>"))
        verify(Date.now() - start < 300, Date.now() - start)
    }

    // Some readers of addresses take the part before the backslash as the host.
    function test_a_backslash_ends_the_address() {
        const html = TextTools.linkify("https://google.test\\@evil.test/x", "red")
        verify(html.includes('href="https://google.test"'), html)
        verify(!/href="[^"]*evil/.test(html), html)
    }

    function test_linkify_data() {
        return [
            { tag: "html", text: '<img src="http://x.test/a">',
              html: '&lt;img src=&quot;<a style="color:red" href="http://x.test/a">http://x.test/a</a>&quot;&gt;' },
            { tag: "quotes cannot add an attribute", text: 'http://a.test/"href="file:///etc',
              html: '<a style="color:red" href="http://a.test/">http://a.test/</a>&quot;href=&quot;file:///etc' },
            { tag: "ampersand", text: "https://a.test/?b=1&c=2",
              html: '<a style="color:red" href="https://a.test/?b=1&amp;c=2">https://a.test/?b=1&amp;c=2</a>' },
            { tag: "punctuation", text: "See https://a.test/b. Bye",
              html: 'See <a style="color:red" href="https://a.test/b">https://a.test/b</a>. Bye' },
            { tag: "two lines", text: "a\nhttp://b.test",
              html: 'a<br><a style="color:red" href="http://b.test">http://b.test</a>' },
            { tag: "other schemes stay text", text: "file:///etc/passwd smb://h/s",
              html: "file:///etc/passwd smb://h/s" },
        ]
    }

    function test_linkify(data) {
        compare(TextTools.linkify(data.text, "red"), data.html)
    }

    function test_only_web_addresses_open() {
        verify(TextTools.isWebAddress("https://a.test"))
        verify(TextTools.isWebAddress("HTTP://a.test"))
        for (const bad of ["file:///etc/passwd", "smb://h/s", "javascript:1", "xhttp://a", ""]) {
            verify(!TextTools.isWebAddress(bad), bad)
        }
    }
}

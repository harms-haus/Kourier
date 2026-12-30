import QtTest
import "../../src/qml/text.js" as TextTools

// Run with: /usr/lib/qt6/bin/qmltestrunner -platform offscreen -input tests/qml
TestCase {
    name: "Text"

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

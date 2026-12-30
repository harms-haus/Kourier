import QtQuick
import QtTest
import "../../src/qml"

// A tiny file can claim a shape that makes Qt scale it up to gigabytes.
Item {
    id: root
    width: 400
    height: 400

    Component {
        id: picture
        SafeImage {
            width: 300
            height: 144
        }
    }

    TestCase {
        name: "Images"
        when: windowShown

        function load(file, crop) {
            const item = createTemporaryObject(picture, root, { source: Qt.resolvedUrl(file), crop: crop })
            tryVerify(() => item.status !== Image.Loading)
            return item
        }

        // Both files are 1 by 1500 pixels.
        function test_a_thin_picture_is_never_scaled_up_data() {
            return [
                { tag: "png, fit", file: "files/chunk-before-ihdr.png", crop: false },
                { tag: "png, crop", file: "files/chunk-before-ihdr.png", crop: true },
                { tag: "jpg, fit", file: "files/marker-zero.jpg", crop: false },
                { tag: "jpg, crop", file: "files/marker-zero.jpg", crop: true }
            ]
        }

        function test_a_thin_picture_is_never_scaled_up(data) {
            // Qt may also refuse a picture that would become less than a pixel wide.
            const item = load(data.file, data.crop)
            verify(item.decodedWidth <= 1, item.decodedWidth)
            verify(item.decodedHeight <= item.sharpBound, item.decodedHeight)
        }

        // 200 by 100 pixels
        function test_a_picture_keeps_its_shape() {
            const fit = load("files/wide.png", false).children[0]
            compare([fit.width, fit.height], [288, 144])
            const crop = load("files/wide.png", true).children[0]
            compare([crop.width, crop.height], [300, 150])
        }

        // 1000 by 500 pixels. Run with QT_SCALE_FACTOR=2 to test a sharper screen.
        function test_a_higher_scale_adds_pixels_and_not_size() {
            const item = load("files/large.png", false)
            const pixels = 400 * Math.min(Screen.devicePixelRatio, 2.5)
            compare([item.decodedWidth, item.decodedHeight], [pixels, pixels / 2])
            compare([item.implicitWidth, item.implicitHeight], [400, 200])
            item.bound = 1000
            compare(item.sharpBound, Screen.devicePixelRatio > 1 ? 1280 : 1000)
        }
    }
}

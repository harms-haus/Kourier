import QtQuick
import QtQuick.Layouts
import QtMultimedia
import org.kde.kirigami as Kirigami

// Plays one video. It starts by itself and stops when it is gone.
Item {
    id: player

    required property Theme theme
    required property string source
    readonly property bool playing: media.playbackState === MediaPlayer.PlayingState
    readonly property bool failed: media.error !== MediaPlayer.NoError

    function toggle() {
        if (playing) {
            media.pause()
        } else {
            media.play()
        }
    }

    function clock(ms) {
        const seconds = Math.max(0, Math.floor(ms / 1000))
        return Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")
    }

    MediaPlayer {
        id: media
        source: player.source
        videoOutput: output
        audioOutput: AudioOutput {}
        Component.onCompleted: play()
    }
    VideoOutput {
        id: output
        anchors.fill: parent
    }
    MouseArea {
        anchors.fill: parent
        onClicked: player.toggle()
    }

    PillButton {
        anchors.centerIn: parent
        theme: player.theme
        size: Kirigami.Units.gridUnit * 4
        fill: player.theme.colors.scrim
        ink: player.theme.colors.scrimInk
        icon.name: "media-playback-start"
        text: "Play"
        focusPolicy: Qt.NoFocus
        visible: !player.playing && !player.failed
        onClicked: player.toggle()
    }

    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: Kirigami.Units.largeSpacing
        height: controls.implicitHeight + Kirigami.Units.smallSpacing * 2
        radius: height / 2
        color: player.theme.colors.scrim
        visible: !player.failed

        RowLayout {
            id: controls
            anchors.fill: parent
            anchors.leftMargin: Kirigami.Units.smallSpacing
            anchors.rightMargin: Kirigami.Units.largeSpacing * 2
            spacing: Kirigami.Units.largeSpacing

            PillButton {
                theme: player.theme
                ink: player.theme.colors.scrimInk
                icon.name: player.playing ? "media-playback-pause" : "media-playback-start"
                text: player.playing ? "Pause" : "Play"
                onClicked: player.toggle()
            }
            Text {
                text: player.clock(media.position) + " / " + player.clock(media.duration)
                textFormat: Text.PlainText
                font: player.theme.captionFont
                color: player.theme.colors.scrimInk
            }
            SeekBar {
                Layout.fillWidth: true
                theme: player.theme
                to: Math.max(1, media.duration)
                value: media.position
                Accessible.name: "Position"
                onMoved: media.position = value
            }
        }
    }
}

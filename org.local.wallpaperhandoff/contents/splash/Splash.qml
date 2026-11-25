import QtQuick

Rectangle {
    color: "black"

    // KSplash sets this property and closes the window at the usual startup stage.
    property int stage

    Image {
        anchors.fill: parent
        source: "wallpaper.jpg"
        fillMode: Image.PreserveAspectCrop
        horizontalAlignment: Image.AlignHCenter
        verticalAlignment: Image.AlignVCenter
        // Load this local image before showing the splash, not after a black frame.
        asynchronous: false
    }
}

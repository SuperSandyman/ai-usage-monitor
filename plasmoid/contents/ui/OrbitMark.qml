import QtQuick

Item {
    property color ink: "#71dfcb"
    width: 20
    height: 20
    Rectangle {
        anchors.centerIn: parent
        width: 19
        height: 11
        rotation: -36
        radius: 6
        color: "transparent"
        border.width: 2
        border.color: parent.ink
    }
    Rectangle {
        width: 5
        height: 5
        radius: 3
        color: parent.ink
        x: 12
        y: 1
    }
}

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    property var report: null
    property bool failed: false
    readonly property var tightest: {
        let result = null
        for (const s of report?.services ?? []) {
            for (const m of s.meters) {
                if (!result || m.used > result.used)
                    result = { name: s.name, label: m.label, used: m.used }
            }
        }
        return result
    }
    readonly property string remaining: tightest ? Math.round(100 - tightest.used) + "%" : "AI"
    readonly property color accent: failed ? "#ec9193" : (tightest?.used ?? 0) >= 90 ? "#ffb27d" : "#71dfcb"
    preferredRepresentation: Plasmoid.formFactor === PlasmaCore.Types.Planar ? fullRepresentation : compactRepresentation
    toolTipMainText: "Orbit  ·  AI Usage"
    toolTipSubText: failed ? "集計に失敗しました" : tightest ?
        tightest.name + "  ·  " + tightest.label + "  残り " + remaining : "トークン使用量を表示"

    Support.DataSource {
        id: source
        engine: "executable"
        interval: 60000
        connectedSources: ["@collector@"]
        onNewData: (name, data) => {
            try {
                const result = JSON.parse(data.stdout)
                if (!Array.isArray(result.services)) throw new Error()
                root.report = result
                root.failed = false
            } catch (e) { root.failed = true }
        }
    }

    compactRepresentation: MouseArea {
        id: trigger
        readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        Layout.minimumWidth: vertical ? 24 : compact.width + 16
        Layout.preferredWidth: Layout.minimumWidth
        Layout.minimumHeight: vertical ? 36 : 20
        hoverEnabled: true
        Accessible.name: root.toolTipSubText
        Accessible.role: Accessible.Button
        Accessible.onPressAction: root.expanded = !root.expanded
        onClicked: root.expanded = !root.expanded
        Rectangle {
            anchors.fill: parent
            anchors.margins: 3
            radius: 6
            color: trigger.containsMouse || root.expanded ? "#227aafa9" : "transparent"
        }
        Row {
            id: compact
            anchors.centerIn: parent
            spacing: 6
            OrbitMark {
                anchors.verticalCenter: parent.verticalCenter
                ink: Kirigami.Theme.backgroundColor.hslLightness > 0.55 ? "#167369" : root.accent
            }
            Text {
                visible: !trigger.vertical
                anchors.verticalCenter: parent.verticalCenter
                color: Kirigami.Theme.textColor
                font.weight: Font.DemiBold
                font.pixelSize: 13
                text: root.failed ? "!" : root.remaining
            }
        }
    }
    fullRepresentation: Dashboard {
        report: root.report
        failed: root.failed
    }
}

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    property var snapshot: null
    property bool loading: false
    property double now: Date.now()
    // Expire old allowances without making a network request.
    readonly property var report: {
        if (!snapshot) return null
        const seconds = now / 1000
        return { at: snapshot.at, dates: snapshot.dates, services: snapshot.services.map(s =>
            Object.assign({}, s, {meters: s.meters.filter(m =>
                m.reset ? m.reset > seconds : seconds - s.at < 900) })) }
    }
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
    readonly property color statusColor: failed ? Kirigami.Theme.negativeTextColor :
        (tightest?.used ?? 0) >= 90 ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.textColor
    preferredRepresentation: Plasmoid.formFactor === PlasmaCore.Types.Planar ? fullRepresentation : compactRepresentation
    toolTipMainText: Plasmoid.title
    toolTipSubText: failed ? "集計に失敗しました" : tightest ?
        tightest.name + "  ·  " + tightest.label + "  残り " + remaining : "トークン使用量を表示"

    function refresh(force) {
        if (loading) return
        loading = true
        source.connectSource("@collector@" + (force ? " --refresh" : ""))
    }

    function slot(ms) {
        const d = new Date(ms)
        return d.setHours(Math.floor(d.getHours()/6)*6, 0, 0, 0)
    }

    Component.onCompleted: refresh(false)
    // Pick up a manual refresh from another monitor via the shared cache.
    onExpandedChanged: if (expanded && snapshot) refresh(false)
    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: {
            const current = Date.now()
            const changed = root.slot(current) !== root.slot(root.now)
            root.now = current
            if (changed) root.refresh(false)
        }
    }
    Support.DataSource {
        id: source
        engine: "executable"
        onNewData: (name, data) => {
            source.disconnectSource(name)
            try {
                const result = JSON.parse(data.stdout)
                if (!Array.isArray(result.services)) throw new Error()
                root.now = Date.now()
                root.snapshot = result
                root.failed = false
            } catch (e) { root.failed = true }
            root.loading = false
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
            anchors.margins: Kirigami.Units.smallSpacing
            radius: Kirigami.Units.cornerRadius
            color: Qt.alpha(Kirigami.Theme.highlightColor, root.expanded ? 0.25 : trigger.containsMouse ? 0.15 : 0)
        }
        Row {
            id: compact
            anchors.centerIn: parent
            spacing: Kirigami.Units.smallSpacing
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                source: "office-chart-bar-symbolic"
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: implicitWidth
                color: root.statusColor
                isMask: true
            }
            PC.Label {
                visible: !trigger.vertical
                anchors.verticalCenter: parent.verticalCenter
                color: root.statusColor
                text: root.failed ? "!" : root.remaining
            }
        }
    }
    fullRepresentation: Dashboard {
        report: root.report
        failed: root.failed
        loading: root.loading
        onRefreshRequested: root.refresh(true)
    }
}

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC

Rectangle {
    id: board
    required property var report
    required property bool failed
    required property bool loading
    signal refreshRequested()
    property int period: 7
    property string selected: ""
    property int hoverDay: -1
    readonly property var services: report?.services ?? []
    readonly property color mint: "#71dfcb"
    readonly property color soft: "#98a9b9"
    readonly property var paletteList: ["#71dfcb", "#ffa581", "#91adff", "#d2daea", "#d5a4ff"]
    readonly property var tags: [">_", "✳", "A", "O", "C"]
    readonly property var setup: ({
        codex: "Codex の次の利用時に制限枠を更新",
        claude: "Claude Code の statusLine に ai-usage claude-status を設定",
        agy: "Antigravity CLI の agy usage --json で取得",
        go: "端末で ai-usage connect go を実行",
        cmd: "端末で ai-usage connect cmd を実行"
    })
    readonly property var urls: ({
        codex: "https://chatgpt.com/codex/settings/usage",
        claude: "https://claude.ai/settings/usage",
        agy: "https://antigravity.google/docs/cli/commands/usage/",
        go: "https://opencode.ai/console",
        cmd: "https://commandcode.ai/usage"
    })
    readonly property var active: services.filter(s => !selected || s.id === selected)
    readonly property var daily: {
        let data = Array(period).fill(0)
        for (const s of active)
            s.days.slice(-period).forEach((n, i) => data[i] += n)
        return data
    }
    readonly property int peakIndex: daily.indexOf(Math.max(...daily))
    readonly property bool hasData: active.some(s => s.days.length > 0)
    function sum(days) { return days.slice(-period).reduce((a,b) => a+b, 0) }
    function amount(n) {
        const p = n >= 1e9 ? 3 : n >= 1e6 ? 2 : n >= 1000 ? 1 : 0
        return (p ? (n / Math.pow(1000,p)).toFixed(2).replace(/\.?0+$/, "") : n) + ["","K","M","B"][p]
    }
    function dateAt(i) { return report?.dates?.slice(-period)[i]?.substring(5).replace("-", "/") ?? "" }
    function stamp(t) { return Qt.formatDateTime(new Date(t*1000), "M/d HH:mm") }
    function level(used) { return used >= 90 ? "#ff928d" : used >= 75 ? "#f4c179" : mint }

    implicitWidth: 408
    implicitHeight: 562
    Layout.minimumWidth: 398
    Layout.preferredWidth: implicitWidth
    Layout.minimumHeight: 562
    Layout.preferredHeight: implicitHeight
    color: "#101720"
    radius: 13
    border.color: "#2b3845"

    component Label: Text {
        color: "#edf3f9"
        font.pixelSize: 13
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
    }

    RowLayout {
        id: top
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        spacing: 8
        OrbitMark {}
        Label { text: "Orbit"; font.pixelSize: 19; font.weight: Font.DemiBold }
        Label { text: "AI USAGE"; font.pixelSize: 10; font.letterSpacing: 1.1; color: soft; Layout.fillWidth: true }
        Rectangle {
            implicitWidth: 108
            implicitHeight: 30
            radius: 8
            color: "#1b2631"
            Row {
                anchors.centerIn: parent
                Repeater {
                    model: [7,30]
                    delegate: Rectangle {
                        required property int modelData
                        width: 51; height: 24; radius: 6
                        color: board.period === modelData ? "#334758" : rangeMouse.containsMouse ? "#263543" : "transparent"
                        Label {
                            anchors.centerIn: parent
                            font.pixelSize: 12
                            color: board.period === modelData ? "#ffffff" : board.soft
                            text: parent.modelData + "日"
                        }
                        MouseArea {
                            id: rangeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { board.hoverDay = -1; board.period = parent.modelData }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: chart
        anchors { top: top.bottom; topMargin: 14; left: parent.left; right: parent.right; leftMargin: 16; rightMargin: 16 }
        height: 148
        radius: 10
        color: "#192530"
        Label {
            x: 14; y: 11
            color: board.soft
            text: (board.selected ? board.active[0]?.name ?? "" : "この端末") + "  /  " +
                  (board.hoverDay < 0 ? "過去" + board.period + "日間" : board.dateAt(board.hoverDay))
            font.pixelSize: 12
        }
        Row {
            x: 13; y: 28; spacing: 7
            Label {
                id: number
                text: !board.hasData ? "—" : board.hoverDay < 0 ? board.amount(board.sum(board.daily)) :
                      board.daily[board.hoverDay].toLocaleString(Qt.locale("en_US"), "f", 0)
                font.pixelSize: 29
                font.weight: Font.DemiBold
            }
            Label { text: "tokens"; color: board.soft; anchors.baseline: number.baseline }
        }
        Row {
            id: bars
            x: 14; y: 70; width: parent.width-28; height: 49
            Repeater {
                model: board.period
                delegate: Item {
                    id: bar
                    required property int index
                    height: bars.height
                    width: bars.width / board.period
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width * (board.period === 7 ? 0.78 : 0.72)
                        height: Math.max(2, parent.height * (board.daily[bar.index] || 0) / Math.max(1, ...board.daily))
                        radius: 3
                        color: !board.daily[bar.index] ? "#40515f" : barMouse.containsMouse ? "#d5fcf1" :
                               bar.index === board.peakIndex ? board.mint : "#508f97"
                    }
                    MouseArea {
                        id: barMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: board.hoverDay = bar.index
                        onExited: if (board.hoverDay === bar.index) board.hoverDay = -1
                    }
                }
            }
        }
        Label { x: 14; y: 124; color: board.soft; text: board.dateAt(0); font.pixelSize: 11 }
        Label { anchors.right: parent.right; anchors.rightMargin: 14; y: 124; color: board.soft; text: "今日"; font.pixelSize: 11 }
    }

    RowLayout {
        id: heading
        anchors { left: chart.left; right: chart.right; top: chart.bottom; topMargin: 13 }
        Label { text: "サブスクリプション"; color: board.soft; font.pixelSize: 11; Layout.fillWidth: true }
        Label { text: "残り枠   /   トークン"; color: board.soft; font.pixelSize: 11 }
    }

    Flickable {
        id: list
        anchors { top: heading.bottom; topMargin: 5; bottom: footer.top; bottomMargin: 6; left: chart.left; right: chart.right }
        contentHeight: rows.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }
        Column {
            id: rows
            width: list.width
            Repeater {
                model: board.services
                delegate: Rectangle {
                    id: service
                    required property var modelData
                    required property int index
                    readonly property bool open: board.selected === modelData.id
                    readonly property var tight: modelData.meters.reduce((a,b) => !a || a.used < b.used ? b : a, null)
                    width: rows.width
                    height: 52 + (open ? details.height + 12 : 0)
                    color: open ? "#202e3c" : selectMouse.containsMouse ? "#192530" : "transparent"
                    radius: 8
                    Rectangle {
                        x: 5; y: 11; width: 30; height: 30; radius: 9
                        color: Qt.alpha(board.paletteList[service.index], 0.13)
                        Label {
                            anchors.centerIn: parent
                            text: board.tags[service.index]
                            color: board.paletteList[service.index]
                            font.pixelSize: service.index === 1 ? 21 : 15
                            font.bold: true
                        }
                    }
                    Label {
                        x: 46; y: 6; height: 20
                        text: service.modelData.name
                        font.weight: Font.DemiBold
                    }
                    Label {
                        anchors.right: parent.right; anchors.rightMargin: 9; y: 6; height: 20
                        text: service.modelData.days.length ? board.amount(board.sum(service.modelData.days)) : "—"
                        color: service.modelData.days.length ? "#edf3f9" : board.soft
                    }
                    Label {
                        id: sub
                        x: 46; y: 26; height: 19
                        width: Math.min(implicitWidth, service.width - 146)
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        color: service.tight ? board.level(service.tight.used) : board.soft
                        text: service.tight ? service.tight.label + "   " + Math.round(100-service.tight.used) + "%" :
                              service.modelData.notice || (service.modelData.at ? "更新待ち" : "上限未取得")
                    }
                    Rectangle {
                        visible: !!service.tight
                        anchors { left: sub.right; leftMargin: 10; right: parent.right; rightMargin: 10 }
                        y: 34; height: 4; radius: 2
                        color: "#314250"
                        Rectangle {
                            width: parent.width * (1 - (service.tight?.used ?? 100)/100)
                            height: 4; radius: 2
                            color: sub.color
                        }
                    }
                    MouseArea {
                        id: selectMouse
                        width: parent.width; height: 52
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            board.selected = service.open ? "" : service.modelData.id
                            Qt.callLater(() => {
                                list.contentY = service.open ? Math.min(service.y, Math.max(0, list.contentHeight - list.height)) : 0
                            })
                        }
                    }
                    Column {
                        id: details
                        visible: service.open
                        x: 46; y: 51; width: parent.width-58; spacing: 5
                        Repeater {
                            model: service.modelData.meters
                            delegate: Label {
                                required property var modelData
                                font.pixelSize: 12
                                text: modelData.label + "   残り " + Math.round(100-modelData.used) + "%" +
                                    (modelData.reset ? "    ·    " + board.stamp(modelData.reset) + " リセット" : "")
                                width: details.width
                                wrapMode: Text.Wrap
                            }
                        }
                        Label {
                            font.pixelSize: 11; color: board.soft; width: details.width; wrapMode: Text.Wrap
                            text: service.modelData.notice || (!service.tight ? board.setup[service.modelData.id] :
                                  "枠の取得  " + board.stamp(service.modelData.at))
                        }
                        Label {
                            text: "公式ページを開く  ↗"
                            color: board.mint
                            font.pixelSize: 12
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.openUrlExternally(board.urls[service.modelData.id])
                            }
                        }
                    }
                }
            }
        }
    }
    RowLayout {
        id: footer
        anchors { bottom: parent.bottom; bottomMargin: 9; left: chart.left; right: chart.right }
        Label {
            Layout.fillWidth: true
            font.pixelSize: 11
            color: board.failed ? "#ff928d" : board.soft
            text: board.loading ? "更新中…" : board.failed ? "更新できませんでした" :
                  !board.report ? "読み込み中…" : "最終更新  " + board.stamp(board.report.at) +
                  (board.services.some(s => s.notice) ? "    ·    一部未取得" : "")
        }
        QQC.Button {
            id: refreshButton
            text: "今すぐ更新"
            enabled: !board.loading
            implicitWidth: 100
            implicitHeight: 28
            onClicked: board.refreshRequested()
            background: Rectangle {
                radius: 7
                color: refreshButton.down ? "#36535b" : refreshButton.hovered ? "#294449" : "#1e333a"
                border.color: refreshButton.visualFocus ? board.mint : "transparent"
            }
            contentItem: Label {
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 12
                color: refreshButton.enabled ? board.mint : board.soft
                text: "↻  " + refreshButton.text
            }
        }
    }
}

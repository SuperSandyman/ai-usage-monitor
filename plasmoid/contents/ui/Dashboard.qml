import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PC
import org.kde.plasma.extras as Extras
import org.kde.plasma.plasmoid

Extras.Representation {
    id: board
    required property var report
    required property bool failed
    required property bool loading
    signal refreshRequested()
    property int period: 7
    property string selected: ""
    property int hoverDay: -1
    readonly property var services: report?.services ?? []
    readonly property int gap: Kirigami.Units.smallSpacing
    readonly property int margin: Kirigami.Units.largeSpacing + gap
    readonly property int unit: Kirigami.Units.gridUnit
    readonly property color accent: Kirigami.Theme.highlightColor
    readonly property color soft: Qt.alpha(Kirigami.Theme.textColor, 0.76)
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

    Layout.minimumWidth: 22 * unit
    Layout.preferredWidth: 24 * unit
    Layout.minimumHeight: 30 * unit
    Layout.preferredHeight: 31 * unit
    background: Rectangle { color: Kirigami.Theme.backgroundColor }

    component Caption: PC.Label {
        color: board.soft
        font: Kirigami.Theme.smallFont
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    header: Extras.PlasmoidHeading {
        leftPadding: board.margin
        rightPadding: board.margin
        topPadding: board.gap * 2
        bottomPadding: board.gap * 2
        contentItem: RowLayout {
            Extras.Heading {
                Layout.fillWidth: true
                level: 2
                text: Plasmoid.title
                elide: Text.ElideRight
            }
            PC.TabBar {
                Layout.preferredWidth: 6 * board.unit
                onCurrentIndexChanged: {
                    board.hoverDay = -1
                    board.period = currentIndex === 1 ? 30 : 7
                }
                PC.TabButton { text: "7日" }
                PC.TabButton { text: "30日" }
            }
        }
    }

    contentItem: ColumnLayout {
        spacing: board.gap
        RowLayout {
            Layout.leftMargin: board.margin
            Layout.rightMargin: board.margin
            Layout.topMargin: board.margin
            spacing: board.gap
            Extras.Heading {
                level: 1
                font.weight: Font.DemiBold
                text: !board.hasData ? "—" : board.hoverDay < 0 ? board.amount(board.sum(board.daily)) :
                      board.daily[board.hoverDay].toLocaleString(Qt.locale("en_US"), "f", 0)
            }
            Caption { text: "トークン" }
            Caption {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: (board.selected ? board.active[0]?.name ?? "" : "この端末") + "  ·  " +
                      (board.hoverDay < 0 ? "過去" + board.period + "日間" : board.dateAt(board.hoverDay))
            }
        }
        Item {
            id: plot
            Layout.fillWidth: true
            Layout.preferredHeight: board.unit * 4
            Layout.leftMargin: board.margin
            Layout.rightMargin: board.margin
            Layout.topMargin: board.gap
            Repeater {
                model: 3
                delegate: Rectangle {
                    required property int index
                    width: plot.width
                    height: 1
                    y: Math.round(index * (plot.height - 1) / 2)
                    color: Qt.alpha(Kirigami.Theme.textColor, index === 2 ? 0.23 : 0.1)
                }
            }
            Row {
                anchors.fill: parent
                Repeater {
                    model: board.period
                    delegate: Item {
                        id: bar
                        required property int index
                        width: plot.width / board.period
                        height: plot.height
                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.round(parent.width * 0.7)
                            height: Math.max(2, Math.round(parent.height * (board.daily[bar.index] || 0) /
                                             Math.max(1, board.daily[board.peakIndex])))
                            topLeftRadius: 2
                            topRightRadius: 2
                            color: !board.daily[bar.index] ? Qt.alpha(Kirigami.Theme.textColor, 0.25) :
                                   Qt.alpha(board.accent, hover.hovered || bar.index === board.peakIndex ? 1 : 0.57)
                        }
                        HoverHandler {
                            id: hover
                            onHoveredChanged: {
                                if (hovered) board.hoverDay = bar.index
                                else if (board.hoverDay === bar.index) board.hoverDay = -1
                            }
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.leftMargin: board.margin
            Layout.rightMargin: board.margin
            Layout.bottomMargin: board.gap
            Caption { Layout.fillWidth: true; text: board.dateAt(0) }
            Caption { text: "今日" }
        }
        Kirigami.Separator { Layout.fillWidth: true }
        RowLayout {
            Layout.leftMargin: board.margin
            Layout.rightMargin: board.margin + Kirigami.Units.iconSizes.small + board.gap
            Caption { Layout.fillWidth: true; text: "サービスと残り枠" }
            Caption { text: "トークン数" }
        }
        Flickable {
            id: list
            Layout.fillHeight: true
            Layout.fillWidth: true
            contentHeight: rows.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            PC.ScrollBar.vertical: PC.ScrollBar {}
            Column {
                id: rows
                width: list.width
                Repeater {
                    model: board.services
                    delegate: Column {
                        id: service
                        required property var modelData
                        readonly property bool open: board.selected === modelData.id
                        readonly property var tight: modelData.meters.reduce((a,b) => !a || a.used < b.used ? b : a, null)
                        width: rows.width

                        PC.ItemDelegate {
                            width: parent.width
                            height: Math.max(2.8 * board.unit, implicitHeight)
                            highlighted: service.open
                            leftPadding: board.margin
                            rightPadding: board.margin
                            Accessible.name: service.modelData.name + " " + balance.text + " " + tokens.text
                            onClicked: {
                                board.selected = service.open ? "" : service.modelData.id
                                Qt.callLater(() => {
                                    list.contentY = service.open ? Math.min(service.y, Math.max(0, list.contentHeight - list.height)) : 0
                                })
                            }
                            contentItem: RowLayout {
                                spacing: board.gap
                                ColumnLayout {
                                    spacing: 0
                                    Layout.fillWidth: true
                                    PC.Label {
                                        text: service.modelData.name
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                    RowLayout {
                                        spacing: board.margin
                                        Caption {
                                            id: balance
                                            Layout.maximumWidth: 9 * board.unit
                                            text: service.tight ? service.tight.label + "   " + Math.round(100 - service.tight.used) + "%" :
                                                  service.modelData.notice || (service.modelData.at ? "更新待ち" : "上限未取得")
                                            color: (service.tight?.used ?? 0) >= 90 ? Kirigami.Theme.negativeTextColor : board.soft
                                        }
                                        PC.ProgressBar {
                                            visible: !!service.tight
                                            Layout.preferredWidth: 6 * board.unit
                                            value: 1 - (service.tight?.used ?? 100) / 100
                                        }
                                    }
                                }
                                PC.Label {
                                    id: tokens
                                    text: service.modelData.days.length ? board.amount(board.sum(service.modelData.days)) : "—"
                                    color: service.modelData.days.length ? Kirigami.Theme.textColor : board.soft
                                }
                                Kirigami.Icon {
                                    source: service.open ? "arrow-down" : "arrow-right"
                                    implicitWidth: Kirigami.Units.iconSizes.small
                                    implicitHeight: implicitWidth
                                    opacity: 0.7
                                }
                            }
                        }
                        ColumnLayout {
                            visible: service.open
                            x: board.margin * 2
                            width: service.width - x * 2
                            spacing: board.gap
                            Repeater {
                                model: service.modelData.meters
                                delegate: PC.Label {
                                    required property var modelData
                                    text: modelData.label + "   残り " + Math.round(100 - modelData.used) + "%" +
                                          (modelData.reset ? "    ·    " + board.stamp(modelData.reset) + " リセット" : "")
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                }
                            }
                            Caption {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                text: service.modelData.notice || (!service.tight ? board.setup[service.modelData.id] :
                                      "枠の取得  " + board.stamp(service.modelData.at))
                            }
                            PC.ToolButton {
                                text: "公式ページを開く"
                                icon.name: "external-link-symbolic"
                                onClicked: Qt.openUrlExternally(board.urls[service.modelData.id])
                            }
                        }
                    }
                }
            }
        }
    }

    footer: Extras.PlasmoidHeading {
        position: PC.ToolBar.Footer
        leftPadding: board.margin
        rightPadding: board.margin
        topPadding: board.gap * 2
        bottomPadding: board.gap * 2
        contentItem: RowLayout {
            Caption {
                Layout.fillWidth: true
                color: board.failed ? Kirigami.Theme.negativeTextColor : board.soft
                text: board.loading ? "更新中…" : board.failed ? "更新できませんでした" :
                      !board.report ? "読み込み中…" : "最終更新  " + board.stamp(board.report.at) +
                      (board.services.some(s => s.notice) ? "    ·    一部未取得" : "")
            }
            PC.Button {
                text: "今すぐ更新"
                icon.name: "view-refresh"
                enabled: !board.loading
                onClicked: board.refreshRequested()
            }
        }
    }
}

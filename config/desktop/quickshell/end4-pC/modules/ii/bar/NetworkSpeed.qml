import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets

MouseArea {
    id: root
    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false

    property bool vertical: false
    property real downloadBytesPerSecond: 0
    property real uploadBytesPerSecond: 0
    property real downloadedBytes: 0
    property real uploadedBytes: 0
    // 只统计物理网卡（/sys/class/net/<iface>/device 存在）。网桥、veth、VPN 等虚拟网卡
    // 转发的流量会在物理网卡上再记一次；而且对 waydroid0 / docker0 这类网桥来说，
    // 容器的「下载」是宿主机的「发送」，累加进来上传速度会虚高。
    property var physicalInterfaces: null // null = 还没查到
    property var previousCounters: ({}) // 网卡名 → { rx, tx }
    property double previousSampleTime: 0

    implicitWidth: vertical ? 36 : speedColumn.implicitWidth + 8
    implicitHeight: vertical ? speedColumn.implicitHeight + 6 : 32

    hoverEnabled: !Config.options.bar.tooltips.clickToShow

    function formatRate(rate, compact) {
        const units = compact
            ? ["B", "K", "M", "G"]
            : ["B/s", "KB/s", "MB/s", "GB/s"]
        let value = Math.max(0, Number(rate) || 0)
        let unitIndex = 0

        while (value >= 1024 && unitIndex < units.length - 1) {
            value /= 1024
            unitIndex++
        }

        const precision = unitIndex > 0 && value < 100 ? 1 : 0
        return `${value.toFixed(precision)}${compact ? "" : " "}${units[unitIndex]}`
    }

    function updateRate(contents) {
        if (physicalInterfaces === null) return

        let receivedDelta = 0
        let transmittedDelta = 0
        const counters = {}
        const lines = contents.split("\n")

        for (const line of lines) {
            const separator = line.indexOf(":")
            if (separator < 0) continue

            const interfaceName = line.slice(0, separator).trim()
            if (!physicalInterfaces.includes(interfaceName)) continue

            const fields = line.slice(separator + 1).trim().split(/\s+/)
            if (fields.length < 9) continue

            const received = Number(fields[0])
            const transmitted = Number(fields[8])
            if (!Number.isFinite(received) || !Number.isFinite(transmitted)) continue

            counters[interfaceName] = { rx: received, tx: transmitted }
            // 逐网卡算差值：新出现的网卡没有基准，计数器回绕/清零时也不计
            const previous = previousCounters[interfaceName]
            if (!previous) continue
            receivedDelta += Math.max(0, received - previous.rx)
            transmittedDelta += Math.max(0, transmitted - previous.tx)
        }

        const sampleTime = Date.now()
        if (previousSampleTime > 0 && sampleTime > previousSampleTime) {
            const elapsedMilliseconds = sampleTime - previousSampleTime
            downloadBytesPerSecond = receivedDelta * 1000 / elapsedMilliseconds
            uploadBytesPerSecond = transmittedDelta * 1000 / elapsedMilliseconds
            downloadedBytes += receivedDelta
            uploadedBytes += transmittedDelta
        }

        previousCounters = counters
        previousSampleTime = sampleTime
    }

    FileView {
        id: networkStats
        path: "/proc/net/dev"
        printErrors: false
        onLoaded: root.updateRate(text())
    }

    Process {
        id: physicalInterfacesProc
        command: ["sh", "-c", 'for d in /sys/class/net/*/device; do [ -e "$d" ] && basename "${d%/device}"; done']
        stdout: StdioCollector {
            onStreamFinished: root.physicalInterfaces = text.trim().split("\n").filter(name => name.length > 0)
        }
    }

    // 网卡会热插拔（USB 网卡、手机共享网络），定期重查
    Timer {
        interval: 10000
        repeat: true
        triggeredOnStart: true
        running: root.visible
        onTriggered: physicalInterfacesProc.running = true
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.visible
        onTriggered: networkStats.reload()
    }

    TextMetrics {
        id: regularRateMetrics
        text: "999.9 MB/s"
        font.pixelSize: Appearance.font.pixelSize.smallest
        font.weight: Font.Medium
    }

    component SpeedLine: RowLayout {
        id: speedLine

        required property string iconName
        required property real rate
        required property color accentColor

        readonly property string rateText: root.formatRate(rate, root.vertical)

        spacing: root.vertical ? 1 : 3

        MaterialSymbol {
            text: speedLine.iconName
            iconSize: root.vertical
                ? Appearance.font.pixelSize.smallest
                : Appearance.font.pixelSize.smaller
            color: speedLine.accentColor
            opacity: speedLine.rate > 0 ? 1 : 0.45

            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
        }

        StyledText {
            Layout.preferredWidth: root.vertical ? -1 : regularRateMetrics.width
            horizontalAlignment: Text.AlignRight
            text: speedLine.rateText
            color: root.contentColor
            font.pixelSize: Appearance.font.pixelSize.smallest
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
        }
    }

    ColumnLayout {
        id: speedColumn
        anchors.centerIn: parent
        spacing: -3

        SpeedLine {
            iconName: "arrow_upward"
            rate: root.uploadBytesPerSecond
            accentColor: Appearance.colors.colTertiary
        }

        SpeedLine {
            iconName: "arrow_downward"
            rate: root.downloadBytesPerSecond
            accentColor: Appearance.colors.colPrimary
        }
    }

    NetworkSpeedPopup {
        hoverTarget: root
        downloadSpeed: root.downloadBytesPerSecond
        uploadSpeed: root.uploadBytesPerSecond
        downloadedBytes: root.downloadedBytes
        uploadedBytes: root.uploadedBytes
    }
}

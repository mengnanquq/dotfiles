import QtQuick
import Quickshell

// 上游已删除 Caelestia.Images（691289d4），IUtils.urlForPath 随之消失；
// 与 lock/caelestia/components/CachingImage.qml 一样改用 Qt.resolvedUrl。

Image {
    id: root

    property string path

    asynchronous: true
    fillMode: Image.PreserveAspectCrop
    source: root.path.length > 0 ? Qt.resolvedUrl(root.path) : ""
    sourceSize: {
        const dpr = (QsWindow.window as QsWindow)?.devicePixelRatio ?? 1;
        return Qt.size(width * dpr, height * dpr);
    }
}

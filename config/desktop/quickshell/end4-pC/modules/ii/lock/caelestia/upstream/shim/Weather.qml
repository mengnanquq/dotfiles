pragma Singleton

import QtQuick
import Quickshell
import qs.services
import qs.modules.common

/**
 * 上游 `Weather` → 本仓库 `Weather`（services/Weather.qml，OpenWeather 当前天气）。
 *
 * 之前这里读的是 Weather.weather.current —— 本仓库的服务根本没有 `weather`
 * 属性，数据在 Weather.data 里，所以天气卡永远是「--°」。现在直接映射 data。
 * 本仓库只拉当前天气，没有逐日/逐小时预报，forecast/hourlyForecast 为空数组。
 */
Singleton {
    id: root

    readonly property var d: Weather.data
    readonly property bool hasData: d !== null && d !== undefined && d.rawTemp !== undefined

    readonly property string temp: hasData ? formatTemp(d.rawTemp) : "--°"
    readonly property string feelsLike: hasData ? formatTemp(d.rawFeels) : "--"
    readonly property string description: hasData ? (d.description ?? "") : ""
    readonly property string icon: hasData ? Icons.getWeatherIcon(d.wCode) : "cloud_off"
    readonly property string city: hasData ? (d.city ?? "") : ""
    readonly property string sunrise: hasData ? (d.sunrise ?? "--") : "--"
    readonly property string sunset: hasData ? (d.sunset ?? "--") : "--"
    // Strings.percent 期望 0~1 的小数
    readonly property real humidity: hasData ? (d.rawHumidity ?? 0) / 100 : 0
    // OpenWeather metric 风速是 m/s，卡片文案是 km/h
    readonly property real windSpeed: hasData ? Math.round((d.rawWind ?? 0) * 3.6) : 0
    readonly property var forecast: []
    readonly property var hourlyForecast: []

    function formatTemp(value, _unused) {
        if (value === undefined || value === null || isNaN(Number(value)))
            return "--°";
        return Math.round(Number(value)) + "°";
    }

    function reload() {
        Weather.getData();
    }
}

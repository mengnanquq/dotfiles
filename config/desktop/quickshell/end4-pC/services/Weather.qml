pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import QtPositioning

import qs.modules.common

Singleton {
    id: root

    // 10 minute
    readonly property int fetchInterval: Config.options.bar.weather.fetchInterval * 60 * 1000
    readonly property string city: Config.options.bar.weather.city
    readonly property bool useUSCS: Config.options.bar.weather.useUSCS
    property bool gpsActive: Config.options.bar.weather.enableGPS

    onUseUSCSChanged: root.getData()
    onCityChanged: root.getData()

    property var location: ({
        valid: false,
        lat: 0,
        lon: 0
    })

    property var data: ({
        uv: 0,
        humidity: 0,
        sunrise: 0,
        sunset: 0,
        windDir: 0,
        wCode: 0,
        city: "",
        wind: "",
        precip: "",
        visib: "",
        press: "",
        temp: "",
        tempFeelsLike: "",
        lastRefresh: ""
    })

    function refineData(data) {
        let temp = {}
        const rainMm = data?.rain?.["1h"] || data?.rain?.["3h"] || 0
        const snowMm = data?.snow?.["1h"] || data?.snow?.["3h"] || 0

        temp.description = data?.weather?.[0]?.description || ""
        temp.cr = data?.clouds?.all !== undefined
            ? Math.round(data.clouds.all * 0.8) + "%"
            : "0%"
        temp.humidity = (data?.main?.humidity || 0) + "%"

        const fmt = (unix) => new Date(unix * 1000).toLocaleTimeString("en-US", {
            hour: "numeric",
            minute: "2-digit",
            second: "2-digit",
            hour12: true
        })

        temp.sunrise = data?.sys?.sunrise ? fmt(data.sys.sunrise) : "0"
        temp.sunset  = data?.sys?.sunset  ? fmt(data.sys.sunset)  : "0"

        temp.windDir = data?.wind?.deg || 0
        temp.owmId = data?.weather?.[0]?.id || 0
        // Icons.getWeatherIcon 用的是 wttr.in(WWO) 代码表，OpenWeather 的 id 体系不同，
        // 直接传 id 永远查不到、图标恒为晴。这里换算成等价的 WWO 代码。
        temp.wCode = root.owmToWwo(temp.owmId)
        temp.rawTemp = data?.main?.temp
        temp.rawFeels = data?.main?.feels_like
        temp.rawHumidity = data?.main?.humidity
        temp.rawWind = data?.wind?.speed
        temp.city = data?.name || "City"

        if (root.useUSCS) {
            temp.wind = (data?.wind?.speed || 0) + " mph"
            temp.precip = ((rainMm + snowMm) * 0.0394).toFixed(2) + " in"
            temp.visib = ((data?.visibility || 0) / 1609).toFixed(1) + " mi"
            temp.press = (data?.main?.pressure || 0) + " hPa"
            temp.temp = Math.round(data?.main?.temp || 0) + "°F"
            temp.tempFeelsLike = Math.round(data?.main?.feels_like || 0) + "°F"
        } else {
            temp.wind = (data?.wind?.speed || 0) + " m/s"
            temp.precip = (rainMm + snowMm).toFixed(1) + " mm"
            temp.visib = ((data?.visibility || 0) / 1000).toFixed(1) + " km"
            temp.press = (data?.main?.pressure || 0) + " hPa"
            let roundedTemp = Math.round(data?.main?.temp || 0)
            let roundedFeels = Math.round(data?.main?.feels_like || 0)

            temp.temp = roundedTemp + "°C"
            temp.tempFeelsLike = roundedFeels + "°C"
        }

        temp.lastRefresh = DateTime.time + " • " + DateTime.date

        root.data = temp
    }

    function getData() {
        const defaultApiKey = "8b05d62206f459e1d298cbe5844d7d87"
        let apiKey = KeyringStorage.keyringData?.apiKeys?.openweather || defaultApiKey

        if (!apiKey || apiKey === "") {
            console.error("[WeatherService] Missing OpenWeather API key.")
            return
        }

        let units = root.useUSCS ? "imperial" : "metric"
        let url = "https://api.openweathermap.org/data/2.5/weather?"

        if (root.gpsActive && root.location.valid) {
            url += `lat=${root.location.lat}&lon=${root.location.lon}`
        } else {
            // 中文城市名（如「德阳」）OpenWeather 的 q= 查不到，先用 geocoding 接口
            // 换成经纬度；结果缓存，城市名不变就不重复查。
            if (root.geoCache.city !== root.city.trim()) {
                root.geocode(apiKey)
                return
            }
            if (!root.geoCache.valid) {
                console.error("[WeatherService] 找不到城市:", root.city)
                return
            }
            url += `lat=${root.geoCache.lat}&lon=${root.geoCache.lon}`
        }

        url += `&units=${units}&lang=zh_cn`
        url += `&appid=${apiKey}`

        let command = `curl -s "${url}"`

        fetcher.command[2] = command
        fetcher.running = true
    }

    property var geoCache: ({ city: "", valid: false, lat: 0, lon: 0 })

    function geocode(apiKey) {
        const c = root.city.trim()
        if (c === "") {
            console.error("[WeatherService] 未设置城市，且 GPS 不可用")
            return
        }
        geocoder.city = c
        geocoder.command = ["curl", "-s", "-G", "https://api.openweathermap.org/geo/1.0/direct",
            "--data-urlencode", `q=${c}`, "-d", "limit=1", "-d", `appid=${apiKey}`]
        geocoder.running = true
    }

    Process {
        id: geocoder
        property string city: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let r = null
                try { r = JSON.parse(text) } catch (e) {}
                if (Array.isArray(r) && r.length > 0) {
                    root.geoCache = { city: geocoder.city, valid: true, lat: r[0].lat, lon: r[0].lon }
                    console.info("[WeatherService] 城市", geocoder.city, "→", r[0].lat, r[0].lon)
                } else {
                    root.geoCache = { city: geocoder.city, valid: false, lat: 0, lon: 0 }
                }
                root.getData()
            }
        }
    }

    // OpenWeather condition id → wttr.in(WWO) code（Icons.weatherIconMap 的键）
    function owmToWwo(id) {
        if (id >= 200 && id < 300) return 200
        if (id >= 300 && id < 400) return 266
        if (id === 511) return 311
        if (id >= 500 && id < 600) return id >= 502 ? 308 : 296
        if (id === 611 || id === 612 || id === 613) return 320
        if (id >= 600 && id < 700) return id >= 602 ? 338 : 326
        if (id >= 700 && id < 800) return 143
        if (id === 800) return 113
        if (id === 801 || id === 802) return 116
        if (id === 803) return 119
        if (id === 804) return 122
        return 113
    }

    function formatCityName(cityName) {
        return cityName.trim().split(/\s+/).join('+')
    }

    Component.onCompleted: {
        if (!root.gpsActive) return
        console.info("[WeatherService] Starting GPS service.")
        positionSource.start()
    }

    Process {
        id: fetcher
        command: ["bash", "-c", ""]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0)
                    return

                try {
                    const parsedData = JSON.parse(text)

                    if (parsedData.cod && parsedData.cod !== 200) {
                        console.error("[WeatherService] API error:", parsedData.message)
                        return
                    }

                    root.refineData(parsedData)
                } catch (e) {
                    console.error("[WeatherService] JSON parse error:", e.message)
                }
            }
        }
    }

    PositionSource {
        id: positionSource
        updateInterval: root.fetchInterval

        onPositionChanged: {
            if (position.latitudeValid && position.longitudeValid) {
                root.location.lat = position.coordinate.latitude
                root.location.lon = position.coordinate.longitude
                root.location.valid = true
                root.getData()
            } else {
                root.gpsActive = root.location.valid ? true : false
                console.error("[WeatherService] Failed to get GPS location.")
            }
        }

        onValidityChanged: {
            if (!positionSource.valid) {
                positionSource.stop()
                root.location.valid = false
                root.gpsActive = false
                console.error("[WeatherService] Could not acquire valid GPS backend.")
            }
        }
    }

    Timer {
        running: !root.gpsActive
        repeat: true
        interval: root.fetchInterval
        triggeredOnStart: !root.gpsActive
        onTriggered: root.getData()
    }
}
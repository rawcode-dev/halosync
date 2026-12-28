// HaloSync — Controller/Protocols/WLEDJSONProtocol.swift
// WLED JSON API protocol encoder.
// Used for initial device discovery and LED count validation.
// Not used in the hot path — DDP is used for real-time data.

import Foundation

/// WLED JSON API encoder.
/// Used for: controller discovery, LED count query, state set, ping.
/// NOT used for real-time frame data (too slow) — DDP handles that.
public struct WLEDJSONProtocol: LEDOutputProtocol, Sendable {

    public var name: String { "WLED JSON" }
    public var defaultPort: UInt16 { 80 }

    // MARK: - Frame Encoding

    /// Encodes an LED frame as WLED JSON (used only for testing/calibration).
    public func encode(frame: LEDFrame, brightness: Float, colorOrder: ColorOrder, sequenceNumber: UInt8) -> Data {
        var segments: [[String: Any]] = []
        var colors: [[Int]] = []

        for led in frame.colors {
            let scaled = led.scaled(by: brightness)
            let (r, g, b) = scaled.toBytes(order: colorOrder)
            colors.append([Int(r), Int(g), Int(b)])
        }

        let segment: [String: Any] = ["i": flattenColors(colors)]
        segments.append(segment)

        let payload: [String: Any] = ["seg": segments]
        return (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
    }

    private func flattenColors(_ colors: [[Int]]) -> [Int] {
        colors.flatMap { $0 }
    }

    // MARK: - API Helpers

    /// Builds a GET request to the WLED JSON info endpoint.
    public static func infoRequest(host: String) -> URLRequest? {
        guard let url = URL(string: "http://\(host)/json/info") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 3)
        req.httpMethod = "GET"
        return req
    }

    /// Builds a POST request to toggle the WLED device power state.
    /// `transition` is in tenths of a second (e.g. 7 = 700ms smooth fade).
    public static func powerRequest(host: String, isOn: Bool, transition: Int = 7) -> URLRequest? {
        guard let url = URL(string: "http://\(host)/json/state") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 3)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = ["on": isOn, "tt": max(0, transition)]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        return req
    }
    
    /// Builds a POST request to set the WLED device to a permanent solid color effect.
    public static func solidColorRequest(host: String, color: SIMD3<Float>, brightness: Float) -> URLRequest? {
        // Just forward to hardwareEffectRequest
        let config = WLEDHardwareEffect(fxID: 0, usesSolidColor: true)
        return hardwareEffectRequest(host: host, config: config, speed: 0.5, intensity: 0.5, brightness: brightness, color: color)
    }
    
    /// Builds a POST request to set the WLED device to a specific hardware effect.
    /// `transition` is in tenths of a second (e.g. 7 = 700ms smooth fade).
    public static func hardwareEffectRequest(
        host: String,
        config: WLEDHardwareEffect,
        speed: Float,
        intensity: Float,
        brightness: Float,
        color: SIMD3<Float>? = nil,
        transition: Int = 7
    ) -> URLRequest? {
        guard let url = URL(string: "http://\(host)/json/state") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 3)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        var segPayload: [String: Any] = ["fx": config.fxID]
        
        // WLED speed and intensity are 0 - 255
        segPayload["sx"] = Int((speed * 255.0).rounded())
        segPayload["ix"] = Int((intensity * 255.0).rounded())
        
        if let paletteID = config.paletteID {
            segPayload["pal"] = paletteID
        }
        
        if config.usesSolidColor, let c = color {
            let r = Int((c.x * 255).rounded())
            let g = Int((c.y * 255).rounded())
            let b = Int((c.z * 255).rounded())
            segPayload["col"] = [[r, g, b]]
        }
        
        let payload: [String: Any] = [
            "on": true,
            "bri": Int((brightness * 255.0).rounded()),
            "tt": max(0, transition),
            "seg": [segPayload]
        ]
        
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        return req
    }

    /// Builds a GET request to fetch the full WLED hardware/system configuration (/json/cfg).
    public static func cfgRequest(host: String) -> URLRequest? {
        guard let url = URL(string: "http://\(host)/json/cfg") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 5)
        req.httpMethod = "GET"
        return req
    }

    /// Safely builds a POST /json/cfg request updating ONLY LED count fields while preserving all other config.
    /// Per WLED 16.1.0 rules, always pass the full JSON payload from GET /json/cfg.
    public static func updateLEDCountRequest(host: String, currentConfigData: Data, ledCount: Int) -> URLRequest? {
        guard ledCount > 0,
              var cfg = (try? JSONSerialization.jsonObject(with: currentConfigData)) as? [String: Any],
              var hw = cfg["hw"] as? [String: Any],
              var led = hw["led"] as? [String: Any],
              var ins = led["ins"] as? [[String: Any]],
              !ins.isEmpty,
              let url = URL(string: "http://\(host)/json/cfg")
        else { return nil }

        ins[0]["len"] = ledCount
        led["ins"] = ins
        led["total"] = ledCount
        hw["led"] = led
        cfg["hw"] = hw

        if var ol = cfg["ol"] as? [String: Any] {
            ol["max"] = max(0, ledCount - 1)
            cfg["ol"] = ol
        }

        guard let body = try? JSONSerialization.data(withJSONObject: cfg) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 5)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        return req
    }

    /// Builds a POST /json/state request to resize segment 0 to cover all configured LEDs.
    public static func segmentRangeRequest(host: String, ledCount: Int) -> URLRequest? {
        guard ledCount > 0, let url = URL(string: "http://\(host)/json/state") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 5)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = ["seg": [["id": 0, "start": 0, "stop": ledCount]]]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        return req
    }

    /// Builds a GET request to fetch all effect names supported by WLED (/json/eff).
    public static func effectsListRequest(host: String) -> URLRequest? {
        guard let url = URL(string: "http://\(host)/json/eff") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 3)
        req.httpMethod = "GET"
        return req
    }

    /// Builds a GET request to fetch all palette names supported by WLED (/json/pal).
    public static func palettesListRequest(host: String) -> URLRequest? {
        guard let url = URL(string: "http://\(host)/json/pal") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 3)
        req.httpMethod = "GET"
        return req
    }

    /// Parses a JSON array of strings (used for /json/eff and /json/pal).
    public static func parseStringListResponse(_ data: Data) -> [String] {
        (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }

    /// Parses a WLED /json/info response into a partial DeviceInfo with telemetry.
    public static func parseInfoResponse(_ data: Data, address: String) -> DeviceInfo? {
        guard
            let json     = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let ledInfo  = json["leds"] as? [String: Any],
            let count    = ledInfo["count"] as? Int,
            let ver      = json["ver"] as? String,
            let name     = json["name"] as? String
        else {
            return nil
        }

        let maxPowerMa = ledInfo["maxpwr"] as? Int
        let ledFPS     = ledInfo["fps"] as? Int
        let wifiInfo   = json["wifi"] as? [String: Any]
        let wifiRSSI   = wifiInfo?["rssi"] as? Int

        return DeviceInfo(
            name:             name,
            address:          address,
            ledCount:         count,
            firmwareVersion:  ver,
            activeProtocol:   .ddp,
            maxPowerMa:       maxPowerMa,
            ledFPS:           ledFPS,
            wifiRSSI:         wifiRSSI,
            connectionStatus: .disconnected
        )
    }
}

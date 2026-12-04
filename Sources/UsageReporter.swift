import Foundation

/// Sends a single anonymous ping roughly once a day so we can see how many
/// installs of Missting are actually active. The id is a random UUID
/// generated on-device and stored locally — never the signed-in Google
/// account, email, or anything from calendar data. Fire-and-forget: failures
/// are silently ignored and never surfaced to the user.
enum UsageReporter {
    private static let endpoint = URL(string: "https://www.phareth.com/api/missting-ping")!
    private static let eventEndpoint = URL(string: "https://www.phareth.com/api/missting-event")!
    private static let minInterval: TimeInterval = 20 * 60 * 60
    private static var pingInFlight = false

    static func pingIfNeeded() {
        let d = UserDefaults.standard
        let now = Date()
        if let last = d.object(forKey: "lastUsagePingDate") as? Date,
           now.timeIntervalSince(last) < minInterval {
            return
        }
        guard !pingInFlight, let url = makeURL(endpoint, extra: []) else { return }
        pingInFlight = true

        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        URLSession.shared.dataTask(with: request) { _, response, _ in
            let ok = ((response as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2
            DispatchQueue.main.async {
                UsageReporter.pingInFlight = false
                // Only mark the day as done once the server actually took the ping,
                // so a failed ping is retried on the next hourly check or wake
                // instead of a whole day later.
                if ok { UserDefaults.standard.set(now, forKey: "lastUsagePingDate") }
            }
        }.resume()
    }

    /// Anonymous count of something Missting did: "join" (user clicked Join),
    /// "autojoin" (Missting opened the meeting itself) or "dismiss" (user
    /// closed the alert). Sends only the same random id and app version as the
    /// ping plus the event type, never the meeting, its title, time or link.
    static func event(_ kind: String) {
        guard let url = makeURL(eventEndpoint, extra: [URLQueryItem(name: "e", value: kind)]) else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        URLSession.shared.dataTask(with: request).resume()
    }

    private static func makeURL(_ base: URL, extra: [URLQueryItem]) -> URL? {
        let d = UserDefaults.standard
        let id: String
        if let existing = d.string(forKey: "usageDeviceID") {
            id = existing
        } else {
            id = UUID().uuidString
            d.set(id, forKey: "usageDeviceID")
        }

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        var comps = URLComponents(url: base, resolvingAgainstBaseURL: false)!
        comps.queryItems = [
            URLQueryItem(name: "id", value: id),
            URLQueryItem(name: "v", value: version),
        ] + extra
        return comps.url
    }
}

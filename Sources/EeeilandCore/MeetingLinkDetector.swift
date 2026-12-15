import Foundation

/// Finds an online-meeting link (Zoom, Google Meet, Teams, Webex, FaceTime) in an event's fields.
public enum MeetingLinkDetector {
    /// Looks in `url`, then `location`, then `notes`; returns the first recognized link.
    public static func detect(url: URL?, location: String?, notes: String?) -> MeetingLink? {
        if let url, let link = classify(url) { return link }
        for text in [url?.absoluteString, location, notes] {
            if let text, let link = detect(in: text) { return link }
        }
        return nil
    }

    /// The first recognized meeting link in free text (plain URLs, `<…>`-wrapped, HTML attributes, bare hosts).
    public static func detect(in text: String) -> MeetingLink? {
        let range = NSRange(text.startIndex..., in: text)
        for match in candidatePattern.matches(in: text, range: range) {
            guard let r = Range(match.range, in: text) else { continue }
            var token = String(text[r])
            while let last = token.last, ".,;:!?'\"".contains(last) { token.removeLast() }
            if !token.contains("://") { token = "https://" + token }
            if let url = URL(string: token), let link = classify(url) { return link }
        }
        return nil
    }

    /// Recognizes `url` as a meeting link of a known service, or nil.
    public static func classify(_ url: URL) -> MeetingLink? {
        let scheme = url.scheme?.lowercased() ?? ""
        let host = url.host?.lowercased() ?? ""
        let path = url.path.lowercased()
        if scheme == "zoommtg" { return MeetingLink(service: .zoom, url: url) }
        guard scheme == "https" || scheme == "http" else { return nil }
        if isDomain(host, "zoom.us"), path.hasPrefix("/j/") || path.hasPrefix("/my/") {
            return MeetingLink(service: .zoom, url: url)
        }
        if host == "meet.google.com", path.range(of: #"^/[a-z]{3}-[a-z]{4}-[a-z]{3}\b"#, options: .regularExpression) != nil {
            return MeetingLink(service: .googleMeet, url: url)
        }
        if (host == "teams.microsoft.com" && path.hasPrefix("/l/meetup-join"))
            || (host == "teams.live.com" && path.hasPrefix("/meet")) {
            return MeetingLink(service: .teams, url: url)
        }
        if host.hasSuffix(".webex.com"), path.count > 1 {
            return MeetingLink(service: .webex, url: url)
        }
        if host == "facetime.apple.com", path.hasPrefix("/join") {
            return MeetingLink(service: .facetime, url: url)
        }
        return nil
    }

    private static func isDomain(_ host: String, _ domain: String) -> Bool {
        host == domain || host.hasSuffix("." + domain)
    }

    /// URL-ish tokens: optional scheme, a dotted host, and a path without whitespace, quotes or brackets.
    private static let candidatePattern: NSRegularExpression = {
        let pattern = #"(?i)(?:(?:https?|zoommtg)://)?(?:[a-z0-9-]+\.)+[a-z]{2,}(?:/[^\s<>"'\)\]\}]*)?"#
        // The literal pattern is valid (covered by tests); the fallback only avoids a force-try.
        return (try? NSRegularExpression(pattern: pattern)) ?? NSRegularExpression()
    }()
}

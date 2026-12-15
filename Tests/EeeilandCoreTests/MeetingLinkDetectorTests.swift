import Testing
import Foundation
@testable import EeeilandCore

struct MeetingLinkDetectorTests {
    private func service(_ text: String) -> MeetingLink.Service? { MeetingLinkDetector.detect(in: text)?.service }

    @Test func zoom() {
        #expect(service("Join: https://us02web.zoom.us/j/81234567890?pwd=abc") == .zoom)
        #expect(service("https://zoom.us/my/someone") == .zoom)
        #expect(service("zoommtg://zoom.us/join?confno=123") == .zoom)
        #expect(service("https://zoom.us/pricing") == nil)
    }

    @Test func googleMeet() {
        #expect(service("Video call: meet.google.com/abc-defg-hij") == .googleMeet)
        #expect(MeetingLinkDetector.detect(in: "meet.google.com/abc-defg-hij.")?.url.absoluteString
                == "https://meet.google.com/abc-defg-hij")
        #expect(service("https://meet.google.com/landing") == nil)
    }

    @Test func teams() {
        #expect(service("<https://teams.microsoft.com/l/meetup-join/19%3ameeting_x%40thread.v2/0?context=%7b%7d>") == .teams)
        #expect(service("https://teams.live.com/meet/9876543210") == .teams)
        #expect(service("https://teams.microsoft.com/") == nil)
    }

    @Test func webexAndFaceTime() {
        #expect(service("https://acme.webex.com/acme/j.php?MTID=m123") == .webex)
        #expect(service("https://www.webex.com") == nil)
        #expect(service("https://facetime.apple.com/join#v=1&p=abc") == .facetime)
    }

    @Test func htmlNotes() {
        let notes = #"<a href="https://meet.google.com/xyz-abcd-efg">Join</a>"#
        #expect(service(notes) == .googleMeet)
    }

    @Test func noLink() {
        #expect(service("Room 4.2, building B. See e.g. example.com/foo") == nil)
        #expect(MeetingLinkDetector.detect(url: nil, location: nil, notes: nil) == nil)
    }

    @Test func fieldPriority() {
        let link = MeetingLinkDetector.detect(url: URL(string: "https://zoom.us/j/1"),
                                              location: "meet.google.com/abc-defg-hij", notes: nil)
        #expect(link?.service == .zoom)
        let fromNotes = MeetingLinkDetector.detect(url: URL(string: "https://example.com"), location: "Office",
                                                   notes: "Dial in https://acme.webex.com/meet/bob")
        #expect(fromNotes?.service == .webex)
    }
}

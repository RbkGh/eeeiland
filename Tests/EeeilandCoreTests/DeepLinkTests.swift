import Foundation
import Testing
@testable import EeeilandCore

struct DeepLinkTests {
    private func parse(_ string: String) -> DeepLink? { DeepLink.parse(URL(string: string)!) }

    @Test func settings() {
        #expect(parse("eeeiland://settings") == .settings(nil))
        #expect(parse("eeeiland://settings/") == .settings(nil))
        #expect(parse("eeeiland://settings/hud") == .settings(.hud))
        #expect(parse("eeeiland://settings/now-playing") == .settings(.nowPlaying))
        #expect(parse("eeeiland://settings/nowPlaying") == .settings(.nowPlaying))
        #expect(parse("eeeiland://settings/lock_screen") == .settings(.lockScreen))
        #expect(parse("eeeiland://settings/weather") == .settings(.calendar))
        #expect(parse("eeeiland://settings/nope") == nil)
    }

    @Test func everyTabRoundTripsThroughItsRawValue() {
        for tab in SettingsTab.allCases {
            #expect(parse("eeeiland://settings/\(tab.rawValue)") == .settings(tab))
        }
    }

    @Test func simpleHosts() {
        #expect(parse("eeeiland://diagnostics") == .diagnostics)
        #expect(parse("eeeiland://onboarding") == .onboarding)
        #expect(parse("EEEILAND://Diagnostics") == .diagnostics)
    }

    @Test func keepAwake() {
        #expect(parse("eeeiland://keep-awake?on=1") == .keepAwake(.on))
        #expect(parse("eeeiland://keep-awake?on=0") == .keepAwake(.off))
        #expect(parse("eeeiland://keep-awake?on=toggle") == .keepAwake(.toggle))
        #expect(parse("eeeiland://keep-awake?on=true") == .keepAwake(.on))
        #expect(parse("eeeiland://keep-awake") == .keepAwake(.toggle))
        #expect(parse("eeeiland://keepawake?on=off") == .keepAwake(.off))
        #expect(parse("eeeiland://keep-awake?on=maybe") == nil)
    }

    @Test func focus() {
        #expect(parse("eeeiland://focus?on=1&name=Work") == .focus(on: true, name: "Work"))
        #expect(parse("eeeiland://focus?on=0") == .focus(on: false, name: nil))
        #expect(parse("eeeiland://focus?name=Deep%20Work") == .focus(on: true, name: "Deep Work"))
        #expect(parse("eeeiland://focus?on=1&name=") == .focus(on: true, name: nil))
        #expect(parse("eeeiland://focus?on=toggle") == nil)
        #expect(parse("eeeiland://focus?on=2") == nil)
    }

    @Test func expand() {
        #expect(parse("eeeiland://expand") == .expand(.home))
        #expect(parse("eeeiland://expand?view=home") == .expand(.home))
        #expect(parse("eeeiland://expand?view=nowPlaying") == .expand(.nowPlaying))
        #expect(parse("eeeiland://expand?view=now-playing") == .expand(.nowPlaying))
        #expect(parse("eeeiland://expand?view=calendar") == .expand(.calendar))
        #expect(parse("eeeiland://expand?view=lock") == nil)
    }

    @Test func rejectsOtherSchemesAndHosts() {
        #expect(parse("https://settings") == nil)
        #expect(parse("eeeiland://") == nil)
        #expect(parse("eeeiland://unknown") == nil)
        #expect(parse("eeeiland:settings") == nil)
    }

    @Test func tabAliases() {
        #expect(SettingsTab(path: "Sound") == .sounds)
        #expect(SettingsTab(path: "bluetooth") == .connectivity)
        #expect(SettingsTab(path: "") == nil)
    }

    @Test func switchActionParsing() {
        #expect(SwitchAction(query: "YES") == .on)
        #expect(SwitchAction(query: "no") == .off)
        #expect(SwitchAction(query: "") == nil)
    }
}

import Testing
import Foundation
@testable import EeeilandCore

// Sample messages. The "observed" ones were copied from `log show --info --predicate 'subsystem ==
// "com.apple.donotdisturb"'` on macOS 26 (Darwin 27) with no Focus switch in the window, i.e. noise the
// parser must ignore. The activation samples are representative of the assertion/state messages the daemon
// logs; the exact wording varies by OS version, which is why the parser matches loosely.

struct FocusLogParserTests {
    // MARK: Observed noise (must be ignored)

    @Test func ignoresAvailableModeListings() {
        let msg = """
        Got available modes, modes=(
            "<DNDMode: 0x7c170e99a0; name: Reduce Interruptions; modeIdentifier: com.apple.focus.reduce-interruptions; \
        symbolImageName: moon.fill; tintColorName: systemIndigoColor; semanticType: 9; visibility: 0>",
            "<DNDMode: 0x7c170eb480; name: Do Not Disturb; modeIdentifier: com.apple.donotdisturb.mode.default; \
        symbolImageName: moon.fill>"
        )
        """
        #expect(FocusLogParser.parse(msg) == nil)
    }

    @Test func ignoresTriggerAndPredicateMessages() {
        let trigger = "Updated assertions for hearing test trigger: mode=<DNDMode: 0x7c21111fe0; name: Do Not Disturb; "
            + "modeIdentifier: com.apple.donotdisturb.mode.default; symbolImageName: moon.fill; isPlaceHolder: NO>"
        let predicate = "Found 0 assertion(s) for predicate: predicate=NOT details.modeIdentifier IN "
            + "{\"com.apple.focus.reduce-interruptions\", \"com.apple.donotdisturb.mode.default\", \"com.apple.sleep.sleep-mode\"}"
        let actions = "[com.apple.proactive.AppPredictionClient:FD88] Got 0 app actions for modeIdentifier "
            + "com.apple.donotdisturb.mode.default. actions = <private>"
        let resolved = "Event was resolved: resolution=<DNDSEventBehaviorResolution: 0x75c4; outcome: allowed; "
            + "reason: disabled; eventBehavior: <DNDClientEventBehavior: 0x75; activeModeUUID: (null); eventDetails: …>>"
        for msg in [trigger, predicate, actions, resolved, "Updated assertions for schedule: settings={\n}"] {
            #expect(FocusLogParser.parse(msg) == nil, "\(msg)")
        }
    }

    @Test func emptyAssertionUpdatesSayNothing() {
        #expect(FocusLogParser.parse("Mode assertion update result:\n assertions=(\n)") == nil)
        #expect(FocusLogParser.parse("Mode assertion update result:\n invalidations=(\n)") == nil)
    }

    @Test func emptyActiveAssertionSnapshotIsOff() {
        #expect(FocusLogParser.parse("Calculate DND state for snapshot: activeAssertionUUIDs=(\n)") == .off(identifier: nil))
        #expect(FocusLogParser.parse("Calculate DND state for snapshot: activeAssertionUUIDs=(\n    9C1F…\n)") == nil)
    }

    // MARK: Activation (representative)

    @Test func activeModeIdentifierForms() {
        #expect(FocusLogParser.parse("State changed; activeModeIdentifier: com.apple.focus.work")
                == .on(identifier: "com.apple.donotdisturb.mode.work", name: nil))
        #expect(FocusLogParser.parse(#"activeModeIdentifier="com.apple.donotdisturb.mode.default""#)
                == .on(identifier: "com.apple.donotdisturb.mode.default", name: nil))
        #expect(FocusLogParser.parse("<DNDState: 0x6000; active: 1; activeModeIdentifiers: (\n    \"com.apple.sleep.sleep-mode\"\n)>")
                == .on(identifier: "com.apple.donotdisturb.mode.sleep", name: nil))
        #expect(FocusLogParser.parse("<DNDState: 0x6000; active: 0; activeModeIdentifier: (null)>") == .off(identifier: nil))
    }

    @Test func assertionUpdateTurnsOn() {
        let msg = """
        Mode assertion update result:
         assertions=(
            "<DNDModeAssertion: 0x600; UUID: 6F0B…; startDate: 2026-12-15 09:00:00 +0000; source: <DNDModeAssertionSource: \
        0x600; clientIdentifier: 'com.apple.donotdisturb.control-center.module'>; details: <DNDModeAssertionDetails: 0x600; \
        identifier: 'com.apple.donotdisturb.control-center.module'; modeIdentifier: 'com.apple.focus.work'; lifetime: (null)>>"
        )
        """
        #expect(FocusLogParser.parse(msg) == .on(identifier: "com.apple.donotdisturb.mode.work", name: nil))
    }

    @Test func invalidationTurnsOff() {
        let msg = """
        Mode assertion update result:
         invalidations=(
            "<DNDModeAssertionInvalidation: 0x600; assertion: <DNDModeAssertion: 0x600; details: <DNDModeAssertionDetails: \
        0x600; modeIdentifier: 'com.apple.sleep.sleep-mode'>>; reason: user-action>"
        )
        """
        #expect(FocusLogParser.parse(msg) == .off(identifier: "com.apple.donotdisturb.mode.sleep"))
        #expect(FocusLogParser.parse("Assertion invalidated: mode.identifier=com.apple.focus.work")
                == .off(identifier: "com.apple.donotdisturb.mode.work"))
    }

    @Test func customModeKeepsIdentifierAndName() {
        let msg = "Taking assertion for focus; details: <DNDModeAssertionDetails: 0x1; name: Deep Work; "
            + "modeIdentifier: '6B2A9C10-1E1E-4C5B-8A60-0F2D8E0C2E11'>"
        #expect(FocusLogParser.parse(msg) == .on(identifier: "6B2A9C10-1E1E-4C5B-8A60-0F2D8E0C2E11", name: "Deep Work"))
    }

    @Test func noActiveModeIsOff() {
        #expect(FocusLogParser.parse("No active mode; clearing state") == .off(identifier: nil))
    }

    // MARK: Identifiers

    @Test func canonicalIdentifiers() {
        let p = "com.apple.donotdisturb.mode."
        #expect(FocusLogParser.canonicalIdentifier("com.apple.focus.work") == p + "work")
        #expect(FocusLogParser.canonicalIdentifier("com.apple.sleep.sleep-mode") == p + "sleep")
        #expect(FocusLogParser.canonicalIdentifier("com.apple.focus.reduce-interruptions") == p + "reduce-interruptions")
        #expect(FocusLogParser.canonicalIdentifier("com.apple.focus.personal-time") == p + "personal")
        #expect(FocusLogParser.canonicalIdentifier(p + "driving") == p + "driving")
        #expect(FocusLogParser.canonicalIdentifier("com.apple.focus.unknown-thing") == "com.apple.focus.unknown-thing")
        #expect(FocusLogParser.canonicalIdentifier("ABC-123") == "ABC-123")
    }

    @Test func modeUsesInfosForCustomModes() {
        let infos = ["X-1": FocusModeInfo(name: "Study", symbol: "graduationcap.fill")]
        let m = FocusLogParser.mode(identifier: "X-1", infos: infos)
        #expect(m.name == "Study" && m.symbol == "graduationcap.fill")
        let sleep = FocusLogParser.mode(identifier: "com.apple.donotdisturb.mode.sleep")
        #expect(sleep.isSleep && sleep.symbol == "bed.double.fill")
    }
}

// Representative `~/Library/DoNotDisturb/DB` contents (macOS 12+ layout as reported by community tools; the
// real files need Full Disk Access to read and their structure may differ by OS version).
struct FocusDatabaseParserTests {
    private let assertions = Data("""
    {
      "data": [{
        "storeAssertionRecords": [
          {
            "assertionUUID": "A1",
            "assertionStartDateTimestamp": 755000000.5,
            "assertionSource": { "assertionClientIdentifier": "com.apple.donotdisturb.control-center.module" },
            "assertionDetails": {
              "assertionDetailsIdentifier": "com.apple.donotdisturb.control-center.module",
              "assertionDetailsModeIdentifier": "com.apple.focus.work",
              "assertionDetailsLifetime": {}
            }
          }
        ],
        "storeInvalidationRecords": [
          {
            "invalidationAssertion": {
              "assertionStartDateTimestamp": 755999999,
              "assertionDetails": { "assertionDetailsModeIdentifier": "com.apple.sleep.sleep-mode" }
            },
            "invalidationReason": 2
          }
        ]
      }],
      "header": { "timestamp": 755000001 }
    }
    """.utf8)

    private let configurations = Data("""
    {
      "data": [{
        "modeConfigurations": {
          "com.apple.focus.work": {
            "mode": { "name": "Office", "modeIdentifier": "com.apple.focus.work", "symbolImageName": "briefcase.fill" }
          },
          "6B2A": {
            "mode": { "name": "Study", "modeIdentifier": "6B2A", "symbolImageName": "graduationcap.fill" }
          }
        }
      }]
    }
    """.utf8)

    @Test func activeAssertionSkipsInvalidations() {
        #expect(FocusDatabaseParser.activeIdentifier(from: assertions) == "com.apple.donotdisturb.mode.work")
    }

    @Test func noActiveAssertion() {
        let empty = Data(#"{"data":[{"storeAssertionRecords":[],"storeInvalidationRecords":[]}]}"#.utf8)
        #expect(FocusDatabaseParser.activeIdentifier(from: empty) == nil)
        #expect(FocusDatabaseParser.activeIdentifier(from: Data("not json".utf8)) == nil)
    }

    @Test func modeInfos() {
        let infos = FocusDatabaseParser.modeInfos(from: configurations)
        #expect(infos["com.apple.donotdisturb.mode.work"] == FocusModeInfo(name: "Office", symbol: "briefcase.fill"))
        #expect(infos["6B2A"]?.name == "Study")
    }

    @Test func activeModeUsesConfiguredName() {
        let mode = FocusDatabaseParser.activeMode(assertions: assertions, configurations: configurations)
        #expect(mode?.identifier == "com.apple.donotdisturb.mode.work")
        #expect(mode?.name == "Office")
    }
}

struct FocusTrackerTests {
    private let work = "com.apple.donotdisturb.mode.work"
    private let sleep = "com.apple.donotdisturb.mode.sleep"

    @Test func onOffAndDedupe() {
        var t = FocusTracker()
        let on = t.apply(.on(identifier: work, name: nil))
        #expect(on == .focus(FocusMode.known[work]!, on: true))
        #expect(t.apply(.on(identifier: work, name: nil)) == nil)
        #expect(t.apply(.off(identifier: nil)) == .focus(FocusMode.known[work]!, on: false))
        #expect(t.apply(.off(identifier: nil)) == nil)
        #expect(t.current == nil)
    }

    @Test func offForOtherModeIsIgnored() {
        var t = FocusTracker()
        _ = t.apply(.on(identifier: work, name: nil))
        #expect(t.apply(.off(identifier: sleep)) == nil)
        #expect(t.current?.identifier == work)
        #expect(t.apply(.off(identifier: work)) != nil)
    }

    @Test func switchingModesAnnouncesTheNewOne() {
        var t = FocusTracker()
        _ = t.apply(.on(identifier: work, name: nil))
        let kind = t.apply(.on(identifier: sleep, name: nil))
        guard case let .focus(mode, on)? = kind else { Issue.record("no notification"); return }
        #expect(mode.isSleep && on)
    }

    @Test func resetIsSilentAndInfosNameModes() {
        var t = FocusTracker(infos: ["C-1": FocusModeInfo(name: "Study", symbol: "book")])
        t.reset(to: FocusMode.known[work])
        #expect(t.apply(.on(identifier: work, name: nil)) == nil)
        guard case let .focus(mode, _)? = t.apply(.on(identifier: "C-1", name: nil)) else {
            Issue.record("no notification"); return
        }
        #expect(mode.name == "Study" && mode.symbol == "book")
    }
}

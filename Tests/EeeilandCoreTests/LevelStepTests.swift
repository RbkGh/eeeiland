import Testing
@testable import EeeilandCore

struct LevelStepTests {
    @Test func stepSizes() { #expect(LevelStep.step(fine: false) == 1.0/16); #expect(LevelStep.step(fine: true) == 1.0/64) }
    @Test func snapsToGrid() {
        #expect(LevelStep.stepped(0.3, up: true, fine: false) == 0.3125)
        #expect(LevelStep.stepped(0.3, up: false, fine: false) == 0.25)
        #expect(LevelStep.stepped(0.25, up: true, fine: false) == 0.3125)
        #expect(LevelStep.stepped(0.25, up: true, fine: true) == 0.265625)
    }
    @Test func clamps() {
        #expect(LevelStep.stepped(1, up: true, fine: false) == 1)
        #expect(LevelStep.stepped(0, up: false, fine: false) == 0)
    }
    @Test func muteTogglesWithoutChangingLevel() {
        let r = LevelStep.applyVolumeKey(.mute, level: 0.5, muted: false, fine: false)
        #expect(r.level == 0.5 && r.muted)
    }
    @Test func volumeKeysUnmute() {
        let up = LevelStep.applyVolumeKey(.soundUp, level: 0.5, muted: true, fine: false)
        #expect(up.level == 0.5625 && !up.muted)
        let down = LevelStep.applyVolumeKey(.soundDown, level: 0.5, muted: true, fine: false)
        #expect(down.level == 0.4375 && !down.muted)
    }
    @Test func glyphs() {
        #expect(HUDGlyph.volume(level: 0.8, muted: true) == "speaker.slash.fill")
        #expect(HUDGlyph.volume(level: 0, muted: false) == "speaker.slash.fill")
        #expect(HUDGlyph.volume(level: 0.2, muted: false) == "speaker.wave.1.fill")
        #expect(HUDGlyph.volume(level: 0.5, muted: false) == "speaker.wave.2.fill")
        #expect(HUDGlyph.volume(level: 0.9, muted: false) == "speaker.wave.3.fill")
        #expect(HUDGlyph.brightness(level: 0.2) == "sun.min.fill")
        #expect(HUDGlyph.brightness(level: 0.7) == "sun.max.fill")
    }
}

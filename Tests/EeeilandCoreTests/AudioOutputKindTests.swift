import Testing
@testable import EeeilandCore

struct AudioOutputKindTests {
    @Test func classifies() {
        typealias K = AudioOutputKind
        #expect(K.classify(transport: K.transportBuiltIn, name: "MacBook Pro Speakers") == .builtInSpeakers)
        #expect(K.classify(transport: K.transportBuiltIn, name: "External Headphones") == .headphones)
        #expect(K.classify(transport: K.transportBluetooth, name: "Ann’s AirPods Pro") == .airpodsPro)
        #expect(K.classify(transport: K.transportBluetooth, name: "AirPods Max") == .airpodsMax)
        #expect(K.classify(transport: K.transportBluetooth, name: "AirPods") == .airpods)
        #expect(K.classify(transport: K.transportBluetooth, name: "Beats Studio") == .beats)
        #expect(K.classify(transport: K.transportBluetooth, name: "WH-1000XM5") == .headphones)
        #expect(K.classify(transport: K.transportBluetooth, name: "JBL Speaker") == .bluetoothSpeaker)
        #expect(K.classify(transport: K.transportHDMI, name: "LG UltraFine") == .display)
        #expect(K.classify(transport: K.transportAirPlay, name: "Living Room") == .airplay)
        #expect(K.classify(transport: K.transportUSB, name: "USB Audio") == .other)
    }

    @Test func symbols() {
        #expect(AudioOutputKind.builtInSpeakers.symbolName == nil)
        #expect(AudioOutputKind.airpodsPro.symbolName == "airpodspro")
        #expect(AudioOutputKind.airplay.symbolName == "airplayaudio")
    }
}

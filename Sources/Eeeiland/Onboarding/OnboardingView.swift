import SwiftUI
import EeeilandCore
import EeeilandSystem

struct OnboardingView: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                OnboardingIllustration(page: model.page)
                    .id(model.page)
                    .transition(.opacity)
            }
            .frame(height: 210)
            .frame(maxWidth: .infinity)
            .clipped()

            ZStack {
                pageContent
                    .id(model.page)
                    .transition(.asymmetric(
                        insertion: .offset(x: 40 * CGFloat(model.direction)).combined(with: .opacity),
                        removal: .offset(x: -40 * CGFloat(model.direction)).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 48)
            .padding(.top, 22)

            footer
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
        }
        .frame(width: 640, height: 460)
        .background(.background)
        .animation(.smooth(duration: 0.35), value: model.page)
    }

    // MARK: Pages

    @ViewBuilder private var pageContent: some View {
        switch model.page {
        case .welcome:
            PageText(title: "Welcome to Eeeiland",
                     text: "Your Mac's notch, alive. Music, volume, battery, devices, Focus, your calendar and the weather show up right where you look — and stay out of the way the rest of the time.")
        case .accessibility:
            PageText(title: "Volume and brightness",
                     text: "To replace the system HUD when you press the volume or brightness keys, Eeeiland needs Accessibility access. Turn on Eeeiland in the list that opens.") {
                StatusLine(state: model.accessibility ? .granted : .notDetermined,
                           granted: "Accessibility is on", pending: "Waiting for Accessibility access…")
                if !model.accessibility {
                    Button("Open Accessibility Settings", action: model.requestAccessibility)
                        .controlSize(.large)
                }
            }
        case .media:
            PageText(title: "Now Playing",
                     text: "Control Music and Spotify from the notch. Allow Eeeiland to talk to them (they need to be open), and allow System Audio Recording the first time music plays to see a live waveform.") {
                HStack(spacing: 16) {
                    ForEach(AutomationProbe.targets, id: \.bundleID) { target in
                        AutomationBadge(name: target.name, permission: model.automation[target.bundleID])
                    }
                }
                HStack(spacing: 10) {
                    Button(model.isRequestingAutomation ? "Asking…" : "Allow Music and Spotify",
                           action: model.requestAutomation)
                        .disabled(model.isRequestingAutomation)
                    Button("Audio Recording Settings…") { openSystemSettings(.audioCapture) }
                }
                .controlSize(.large)
            }
        case .bluetooth:
            PageText(title: "AirPods and devices",
                     text: "See your AirPods, headphones, keyboard and mouse battery as soon as they connect, and get a warning when they run low.") {
                StatusLine(state: PermissionState(model.bluetooth), granted: "Bluetooth is allowed",
                           pending: "Bluetooth isn't set up yet")
                if model.bluetooth != .allowed {
                    Button(model.bluetooth == .notDetermined ? "Allow Bluetooth" : "Open Bluetooth Settings",
                           action: model.requestBluetooth)
                        .controlSize(.large)
                }
            }
        case .calendar:
            PageText(title: "Calendar",
                     text: "Upcoming meetings appear in the notch a few minutes before they start, with a Join button for video calls and a reminder when it's time to leave.") {
                StatusLine(state: model.calendar, granted: "Calendar access is on",
                           pending: "Calendar access isn't set up yet")
                if model.calendar != .granted {
                    Button(model.calendar == .notDetermined ? "Allow Calendar Access" : "Open Calendar Settings",
                           action: model.requestCalendar)
                        .controlSize(.large)
                }
            }
        case .location:
            PageText(title: "Weather and travel time",
                     text: "Your location gives local weather on the Home view and travel times for “time to leave”. You can type a city in Settings instead.") {
                StatusLine(state: model.location, granted: "Location access is on",
                           pending: "Location access isn't set up yet")
                if model.location != .granted {
                    Button(model.location == .notDetermined ? "Allow Location Access" : "Open Location Settings",
                           action: model.requestLocation)
                        .controlSize(.large)
                }
            }
        case .done:
            PageText(title: "You're all set",
                     text: "A few things to try:") {
                VStack(alignment: .leading, spacing: 9) {
                    Tip(symbol: "cursorarrow.motionlines", text: "Hover over the notch to open it.")
                    Tip(symbol: "hand.draw", text: "Swipe left or right on it to skip tracks, up to dismiss, down to switch views.")
                    Tip(symbol: "capsule", text: "Settings live in the menu bar icon — or open Eeeiland again.")
                }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            ProgressDots(count: OnboardingPage.allCases.count, current: model.page.rawValue)
            Spacer()
            if model.page != .welcome && model.page != .done {
                Button("Back", action: model.back)
                    .buttonStyle(.borderless)
                    .padding(.trailing, 6)
            }
            if model.page != .welcome && model.page != .done && !isGranted {
                Button("Skip", action: model.next)
                    .keyboardShortcut(.cancelAction)
            }
            Button(model.page == .done ? "Get Started" : "Continue") {
                model.page == .done ? model.finish() : model.next()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
    }

    private var isGranted: Bool {
        switch model.page {
        case .accessibility: model.accessibility
        case .media: model.automation.values.contains(.granted)
        case .bluetooth: model.bluetooth == .allowed
        case .calendar: model.calendar == .granted
        case .location: model.location == .granted
        case .welcome, .done: true
        }
    }
}

// MARK: Building blocks

private struct PageText<Extra: View>: View {
    let title: String
    let text: String
    @ViewBuilder var extra: Extra

    var body: some View {
        VStack(spacing: 12) {
            Text(title).font(.system(size: 24, weight: .bold))
            Text(text)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 12) { extra }
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
    }
}

extension PageText where Extra == EmptyView {
    init(title: String, text: String) {
        self.init(title: title, text: text) { EmptyView() }
    }
}

private struct StatusLine: View {
    let state: PermissionState
    let granted: String
    let pending: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(color)
                .contentTransition(.symbolEffect(.replace))
            Text(text).foregroundStyle(.secondary)
        }
        .font(.callout)
        .animation(.smooth, value: state)
    }

    private var text: String {
        switch state {
        case .granted: granted
        case .denied: "Denied — you can change this in System Settings"
        case .restricted: "Restricted on this Mac"
        case .notDetermined: pending
        }
    }

    private var icon: String {
        switch state {
        case .granted: "checkmark.circle.fill"
        case .denied, .restricted: "xmark.circle.fill"
        case .notDetermined: "circle.dashed"
        }
    }

    private var color: Color {
        switch state {
        case .granted: .green
        case .denied, .restricted: .red
        case .notDetermined: .secondary
        }
    }
}

private struct AutomationBadge: View {
    let name: String
    let permission: AutomationPermission?

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(color)
            Text("\(name): \(label)").foregroundStyle(.secondary)
        }
        .font(.callout)
    }

    private var label: String {
        switch permission {
        case nil: "Checking…"
        case .granted?: "Allowed"
        case .denied?: "Denied"
        case .notDetermined?: "Not asked"
        case .appNotRunning?: "Not open"
        case .unknown?: "Unknown"
        }
    }

    private var icon: String {
        switch permission {
        case .granted?: "checkmark.circle.fill"
        case .denied?: "xmark.circle.fill"
        default: "circle.dashed"
        }
    }

    private var color: Color {
        switch permission {
        case .granted?: .green
        case .denied?: .red
        default: .secondary
        }
    }
}

private struct Tip: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 22)
            Text(text)
        }
    }
}

private struct ProgressDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == current ? Color.primary : Color.primary.opacity(0.2))
                    .frame(width: index == current ? 16 : 6, height: 6)
            }
        }
        .animation(.smooth(duration: 0.3), value: current)
        .accessibilityElement()
        .accessibilityLabel("Step \(current + 1) of \(count)")
    }
}

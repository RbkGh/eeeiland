import SwiftUI

/// Single-line text that scrolls horizontally when it does not fit its width.
struct MarqueeText: View {
    let text: String
    var font: Font = .system(size: 12, weight: .semibold)
    var color: Color = .white

    private let gap: CGFloat = 32
    private let speed: CGFloat = 30 // points per second
    @State private var textWidth: CGFloat = 0

    var body: some View {
        // The hidden, truncatable base takes the proposed width (so the marquee never widens its
        // container) and gives the line its height. The natural width is measured in a background,
        // which does not feed back into layout.
        Text(text).font(font).lineLimit(1)
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .leading) {
                label
                    .hidden()
                    .background(GeometryReader { proxy in
                        Color.clear
                            .onAppear { textWidth = proxy.size.width }
                            .onChange(of: proxy.size.width) { _, width in textWidth = width }
                    })
            }
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Group {
                        if textWidth > geo.size.width {
                            TimelineView(.animation) { context in
                                let cycle = textWidth + gap
                                let offset = (CGFloat(context.date.timeIntervalSinceReferenceDate) * speed)
                                    .truncatingRemainder(dividingBy: cycle)
                                HStack(spacing: gap) {
                                    label
                                    label
                                }
                                .offset(x: -offset)
                            }
                        } else {
                            label
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
                    .clipped()
                }
            }
    }

    private var label: some View {
        Text(text).font(font).foregroundStyle(color).lineLimit(1).fixedSize()
    }
}

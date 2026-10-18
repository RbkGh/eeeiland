import SwiftUI
import EeeilandSystem

struct DiagnosticsView: View {
    let model: DiagnosticsModel

    var body: some View {
        List(model.rows) { row in
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: row.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(row.ok ? Color.green : Color.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title).font(.headline)
                    Text(row.detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if let pane = row.fix {
                    Button("Open Settings…") { openSystemSettings(pane) }
                }
            }
            .padding(.vertical, 2)
        }
        .frame(width: 480, height: 300)
        .task {
            while !Task.isCancelled {
                model.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

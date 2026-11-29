import SwiftUI

/// Plain buttons keep each tap independent of frequent dashboard refreshes.
struct DashboardSwitch: View {
    let first: LocalizedStringKey
    let second: LocalizedStringKey
    @Binding var selection: Bool

    var body: some View {
        HStack(spacing: 2) {
            choice(first, value: false)
            choice(second, value: true)
        }
        .padding(2)
        .background(Color.primary.opacity(0.11), in: Capsule())
    }

    private func choice(_ title: LocalizedStringKey, value: Bool) -> some View {
        Button {
            selection = value
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, minHeight: 29)
                .foregroundStyle(Color.primary)
                .background(selection == value ? Color.primary.opacity(0.23) : .clear, in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == value ? .isSelected : [])
    }
}

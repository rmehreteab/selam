import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum Theme {
    static let green = Color(red: 0.07, green: 0.55, blue: 0.38)
    static let greenDark = Color(red: 0.03, green: 0.40, blue: 0.27)
    static let gold = Color(red: 0.98, green: 0.74, blue: 0.16)
    static let goldDark = Color(red: 0.80, green: 0.55, blue: 0.04)
    static let clay = Color(red: 0.86, green: 0.33, blue: 0.24)
    static let clayDark = Color(red: 0.66, green: 0.21, blue: 0.14)
    static let sky = Color(red: 0.16, green: 0.53, blue: 0.86)
    static let skyDark = Color(red: 0.08, green: 0.38, blue: 0.68)
    static let locked = Color.gray.opacity(0.35)
    static let lockedDark = Color.gray.opacity(0.55)

    static var card: Color {
        #if os(iOS)
        Color(uiColor: .secondarySystemBackground)
        #else
        Color.gray.opacity(0.12)
        #endif
    }

    static var background: Color {
        #if os(iOS)
        Color(uiColor: .systemBackground)
        #else
        Color.white
        #endif
    }

    static func geez(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight)
    }
}

/// Chunky 3D button: a raised face sitting on a darker "ledge".
struct ChunkyButtonStyle: ButtonStyle {
    var color: Color = Theme.green
    var ledge: Color = Theme.greenDark
    var foreground: Color = .white
    var enabled = true

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && enabled
        configuration.label
            .font(.headline.weight(.heavy))
            .textCase(.uppercase)
            .foregroundStyle(enabled ? foreground : .secondary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(enabled ? color : Theme.locked)
                    .shadow(color: enabled ? ledge : Theme.lockedDark, radius: 0, y: pressed ? 0 : 4)
            )
            .offset(y: pressed ? 4 : 0)
            .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

/// Bordered option tile for multiple-choice answers.
struct OptionTileStyle: ButtonStyle {
    var selected: Bool
    var tint: Color = Theme.sky

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .background {
                // The 3D ledge is a separate shape behind the tile, so the label itself never gets a shadow.
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(selected ? tint.opacity(0.6) : Color.gray.opacity(0.3))
                        .offset(y: configuration.isPressed ? 0 : 3)
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Theme.background)
                    RoundedRectangle(cornerRadius: 14)
                        .fill(selected ? tint.opacity(0.15) : Color.clear)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(selected ? tint : Color.gray.opacity(0.3), lineWidth: 2)
            )
            .offset(y: configuration.isPressed ? 3 : 0)
    }
}

enum Haptics {
    static func success() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    static func error() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        #endif
    }

    static func tap() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }
}

extension View {
    /// Full-screen cover on iOS; sheet elsewhere (lets the views typecheck on macOS).
    @ViewBuilder
    func fullCover<Item: Identifiable, Content: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        #if os(iOS)
        fullScreenCover(item: item, content: content)
        #else
        sheet(item: item, content: content)
        #endif
    }

    @ViewBuilder
    func inlineNavTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// Full-screen pages (like a conversation) hide the tab bar to make room for the keyboard.
    func hidesTabBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .tabBar)
        #else
        self
        #endif
    }
}

/// Simple wrapping layout for word tiles and suggestion chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(proposal: proposal, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(proposal: ProposedViewSize(width: bounds.width, height: nil), subviews: subviews)
        for row in rows {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0; var y: CGFloat = 0 }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> [Row] {
        let maxWidth = proposal.width ?? .infinity
        var rows: [Row] = []
        var current = Row()
        var y: CGFloat = 0
        for (i, sub) in subviews.enumerated() {
            let size = sub.sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > maxWidth && !current.indices.isEmpty {
                current.y = y
                rows.append(current)
                y += current.height + spacing
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(i)
        }
        if !current.indices.isEmpty { current.y = y; rows.append(current) }
        return rows
    }
}

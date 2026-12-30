import SwiftUI

enum Theme {
    static let background = Color(red: 0.05, green: 0.06, blue: 0.10)
    static let card = Color(red: 0.11, green: 0.13, blue: 0.20)
    static let accent = Color(red: 0.35, green: 0.55, blue: 1.0)
    static let accentSoft = Color(red: 0.35, green: 0.55, blue: 1.0).opacity(0.18)
}

extension View {
    func cardStyle() -> some View {
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

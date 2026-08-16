import SwiftUI

/// The shared chrome behind every exportable card: Wrapped, rank-ups, and streak records.
///
/// One shell rather than three lookalike views, so the visual DNA cannot drift as new triggers
/// get added. Content is handed a `unit` equal to 1% of the card's width, and everything inside
/// must size off it. That is what makes the on-screen card and the 1080x1920 export the same
/// layout rather than two approximations of each other.
struct PosterShell<Content: View>: View {
    /// The line along the bottom edge. Always names the app, because these travel.
    let footer: String
    @ViewBuilder let content: (CGFloat) -> Content

    /// 9:16 so the export drops into a Story with no cropping.
    static var aspect: CGFloat { 9.0 / 16.0 }

    var body: some View {
        GeometryReader { geo in
            let unit = geo.size.width / 100

            ZStack {
                Grad.signature

                // A dark wash at the bottom so white type survives the amber end of the gradient.
                LinearGradient(
                    colors: [.clear, .black.opacity(0.35)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: unit * 4) {
                    content(unit)

                    Text(footer)
                        .font(.system(size: unit * 3.6, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(unit * 7)
            }
        }
    }
}

/// A number-and-label pair in poster scale. Emoji get the plain system face because they have no
/// glyph in a rounded black-weight font and would render as a missing-glyph box.
struct PosterStat: View {
    let value: String
    let label: String
    let unit: CGFloat
    var isEmoji = false

    var body: some View {
        VStack(alignment: .leading, spacing: unit * 0.5) {
            Text(value)
                .font(isEmoji
                      ? .system(size: unit * 7)
                      : .system(size: unit * 8, weight: .black, design: .rounded))
                .foregroundStyle(.white)
            Text(label)
                .font(.system(size: unit * 2.6, weight: .heavy, design: .rounded))
                .kerning(unit * 0.2)
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Renders any poster at Story resolution and hands back the image.
@MainActor
enum PosterExporter {
    static func render(_ view: some View) -> UIImage? {
        let renderer = ImageRenderer(content: view.frame(width: 1080, height: 1920))
        renderer.scale = 1
        return renderer.uiImage
    }
}

/// Wraps an exported image so it can drive an `item:` sheet.
struct ShareableImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// Minimal `UIActivityViewController` bridge. `ShareLink` cannot carry a freshly rendered
/// `UIImage` without first writing it to disk. The system sheet surfaces Instagram Stories,
/// Messages, and Save Image on its own; nothing here is a custom social integration.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

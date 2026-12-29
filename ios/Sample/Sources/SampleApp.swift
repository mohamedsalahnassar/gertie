import Gertie
import SwiftUI

@main struct SampleApp: App { var body: some Scene { WindowGroup { Page() } } }

/// One screen: a film at the top of a page that scrolls, on a background of your choice.
struct Page: View {
    private static let films: [(file: String?, name: String)] = [("files/gertie", "Gertie"), ("files/koi", "Koi"), ("files/rain-evening", "Rain"), ("files/rain-dawn", "Rain, dawn"), ("files/glass", "Lenses"), ("Films/plain", "Plain video"), ("Films/newer", "Newer version"), ("Films/cut-off", "Damaged file"), (nil, "Off")]
    private static let grounds: [(name: String, colors: [Color])] = [("Dark", [Color(white: 0.09), Color(white: 0.09)]), ("White", [.white, .white]), ("Blue", [Color(red: 0.07, green: 0.23, blue: 0.48), Color(red: 0.30, green: 0.53, blue: 0.88)]), ("Plum", [Color(red: 0.36, green: 0.16, blue: 0.53), Color(red: 0.88, green: 0.48, blue: 0.37)])]
    @State private var film: GertieFilm?
    @State private var note = ""
    @State private var ground = 0
    @State private var asked = 0
    @State private var scrolledAway = false

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { screen in
                ScrollView {
                    VStack(spacing: 12) {
                        ZStack(alignment: .topLeading) {
                            // scrolled away: the film rests
                            GertieFilmView(film, isActive: !scrolledAway)
                                .aspectRatio(film.map { CGFloat($0.poster.width) / CGFloat($0.poster.height) } ?? 1.95, contentMode: .fit)
                                .background(GeometryReader { g in Color.clear.onChange(of: g.frame(in: .global).maxY <= 0) { scrolledAway = $0 } })
                            Text("Good morning").font(.system(size: 28, weight: .semibold)).foregroundColor(ink).padding(.leading, 20).padding(.top, screen.safeAreaInsets.top + 8)
                        }
                        ForEach(0..<12, id: \.self) { _ in RoundedRectangle(cornerRadius: 12).fill(Color.gray.opacity(0.25)).frame(height: 64).padding(.horizontal, 16) }
                    }
                }
                .clearTop()
                .ignoresSafeArea(edges: .top)
                .background(LinearGradient(colors: Self.grounds[ground].colors, startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(report).font(.footnote).foregroundColor(Color(white: 0.75)).frame(maxWidth: .infinity, minHeight: 54, alignment: .topLeading).padding(.horizontal, 16)
                row(Self.films.map(\.name)) { show(Self.films[$0].file) }
                row(Self.grounds.map(\.name)) { ground = $0 }
            }
            .padding(.vertical, 12).background(Color(white: 0.07).ignoresSafeArea())
        }
        .onAppear { show("files/gertie") }
    }

    /// If a film is not good, the one on the screen stays
    private func show(_ file: String?) {
        asked += 1; let me = asked; note = ""
        guard let file, let url = Bundle.main.url(forResource: file, withExtension: "mp4") else { film = nil; return }
        Task { do { let f = try await GertieFilm.open(url); if me == asked { film = f } } catch { if me == asked { note = "\(url.lastPathComponent) was refused: \(error). The film before stays" } } }
    }
    /// Text on a film without see-through parts takes the colour the film asks for. On the others it follows the app
    private var ink: Color {
        guard let film, film.tag?.mask == nil || film.url.lastPathComponent.hasPrefix("rain") || film.url.lastPathComponent.hasPrefix("glass") else { return ground == 1 ? .black : .white }
        return film.ink == .light ? .white : .black
    }
    private var report: String {
        guard let film else { return "No film. " + note }
        let name = film.url.lastPathComponent
        guard let t = film.tag else { return "\(name): no tag, a plain video. All of it repeats. " + note }
        return "\(name): tag found. " + (t.intro.map { "Once \($0.lowerBound) to \($0.upperBound - 1). " } ?? "") + (t.loop.map { "Repeats \($0.lowerBound) to \($0.upperBound - 1). " } ?? "Stays on the last picture. ") + note
    }
    private func row(_ names: [String], tap: @escaping (Int) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { ForEach(names.indices, id: \.self) { i in Button(names[i]) { tap(i) }.font(.system(size: 15)).foregroundColor(.white).padding(.horizontal, 14).frame(height: 44).background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.18))) } }.padding(.horizontal, 16) }
    }
}

private extension View {
    /// From iOS 26 a scroll view blurs what lies under the status bar. A film at the top should stay sharp
    @ViewBuilder func clearTop() -> some View { if #available(iOS 26, *) { scrollEdgeEffectHidden(true, for: .top) } else { self } }
}

import Gertie
import SwiftUI

@main struct SampleApp: App {
    var body: some Scene { WindowGroup { NavigationStack { Shelf() } } }
}

/// One line of films.json. It has more fields, for the web page and the tool; the player needs none of them
struct Entry: Decodable, Identifiable, Hashable {
    let id: String, title: String, file: String, note: String?
    var url: URL? { Bundle.main.url(forResource: file, withExtension: nil) }

    static let films: [Entry] = {
        struct Index: Decodable { let films: [Entry] }
        guard let u = Bundle.main.url(forResource: "films", withExtension: "json"), let d = try? Data(contentsOf: u) else { return [] }
        return (try? JSONDecoder().decode(Index.self, from: d))?.films ?? []
    }()
    /// From the tests of the library: what happens with files that are not as they should be
    static let odd = [
        Entry(id: "plain", title: "Plain video", file: "Films/plain.mp4", note: "No timeline inside: all of it repeats"),
        Entry(id: "steps", title: "Test strip", file: "Films/steps.mp4", note: "Every picture a little brighter than the last"),
        Entry(id: "newer", title: "From the future", file: "Films/newer.mp4", note: "Made for a later version, so it is refused"),
        Entry(id: "cut-off", title: "Half a file", file: "Films/cut-off.mp4", note: "A download that broke off, so it is refused"),
    ]
}

/// The list
struct Shelf: View {
    var body: some View {
        List {
            Section {
                NavigationLink { Sending() } label: { Label("Sending photos", systemImage: "paperplane") }
                NavigationLink { Wall() } label: { Label("All at once", systemImage: "square.grid.2x2") }
            } header: { Text("In use") }
            Section("Films") { ForEach(Entry.films) { Row(entry: $0) } }
            Section("Odd files") { ForEach(Entry.odd) { Row(entry: $0) } }
        }
        .navigationTitle("Gertie")
        .navigationDestination(for: Entry.self) { Stage(entry: $0) }
    }
}

struct Row: View {
    let entry: Entry
    @State private var film: GertieFilm?
    @State private var refused = false

    var body: some View {
        NavigationLink(value: entry) {
            HStack(spacing: 14) {
                ZStack {
                    Checks(size: 6)
                    if let film { Image(decorative: film.poster, scale: 1).resizable().interpolation(.high).scaledToFit() } else if refused { Image(systemName: "xmark").foregroundStyle(.secondary) }
                }
                .frame(width: 84, height: 56).clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.title).font(.headline)
                    if let line = entry.note ?? film.flatMap({ $0.timelines.count > 1 ? $0.timelines.joined(separator: ", ") : nil }) { Text(line).font(.subheadline).foregroundStyle(.secondary).lineLimit(2) }
                }
            }
            .padding(.vertical, 4)
        }
        .task { guard film == nil, let u = entry.url else { return }; film = try? await GertieFilm.open(u); refused = film == nil }
    }
}

/// What lies behind a film, to see where it is clear
enum Ground: String, CaseIterable, Identifiable {
    case checks = "Checks", white = "White", night = "Night", stripes = "Stripes"
    var id: Self { self }
    @ViewBuilder var view: some View {
        switch self {
        case .checks: Checks(size: 14)
        case .white: Color.white
        case .night: Color(red: 0.05, green: 0.06, blue: 0.10)
        case .stripes: HStack(spacing: 0) { ForEach(0..<9, id: \.self) { i in [Color(red: 0.95, green: 0.35, blue: 0.27), Color(red: 1, green: 0.79, blue: 0.27), Color(red: 0.16, green: 0.62, blue: 0.56)][i % 3] } }
        }
    }
}

struct Checks: View {
    let size: CGFloat
    var body: some View {
        Canvas { c, s in
            c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(white: 0.93)))
            var p = Path(); for y in 0...Int(s.height / size) { for x in 0...Int(s.width / size) where (x + y) % 2 == 1 { p.addRect(CGRect(x: CGFloat(x) * size, y: CGFloat(y) * size, width: size, height: size)) } }
            c.fill(p, with: .color(Color(white: 0.80)))
        }
    }
}

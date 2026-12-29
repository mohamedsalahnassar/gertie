import Gertie
import SwiftUI

/// One film: a button for each timeline it holds, and what it reports while it plays
struct Stage: View {
    let entry: Entry
    @State private var film: GertieFilm?
    @State private var refused: String?
    @State private var ground = Ground.checks
    @State private var asked = "main"
    @State private var replay = 0
    @State private var now = false
    @State private var timeline = ""
    @State private var clip = ""
    @State private var heard: [Heard] = []
    @State private var began = Date()

    struct Heard: Identifiable { let id: Int, at: TimeInterval, kind: String, name: String }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                stage
                if let film {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack { Text("Timelines").font(.headline); Spacer(); Toggle("At once", isOn: $now).fixedSize().font(.subheadline) }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                            ForEach(film.timelines, id: \.self) { name in
                                Button { asked = name; replay += 1 } label: { Text(name).lineLimit(1).frame(maxWidth: .infinity, minHeight: 32) }
                                    .buttonStyle(.bordered).tint(name == timeline ? .accentColor : .secondary)
                            }
                        }
                        Text(now ? "The next one cuts in at once." : "The next one begins when the clip that is playing has ended.").font(.footnote).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Text("Reports").font(.headline); Spacer(); Text([timeline, clip].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline.monospaced()).foregroundStyle(.secondary).accessibilityIdentifier("running") }
                        ForEach(heard) { h in
                            HStack(spacing: 12) {
                                Text(h.at, format: .number.precision(.fractionLength(2))).foregroundStyle(.secondary).frame(width: 60, alignment: .trailing)
                                Text(h.kind).foregroundStyle(h.kind == "cue" ? Color.accentColor : .secondary).frame(width: 72, alignment: .leading)
                                Text(h.name)
                            }
                            .font(.footnote.monospaced())
                        }
                    }
                }
            }
            .padding(20)
        }
        .navigationTitle(entry.title).navigationBarTitleDisplayMode(.inline)
        .task {
            guard film == nil, let u = entry.url else { return }
            do { film = try await GertieFilm.open(u); began = Date() } catch { refused = "\(error)" }
        }
    }

    private var stage: some View {
        VStack(spacing: 12) {
            ZStack {
                ground.view
                if let film {
                    GertieFilmView(film, timeline: asked, replay: replay, now: now)
                        .onTimeline { timeline = $0; clip = ""; note("timeline", $0) }
                        .onClip { clip = $0; note("clip", $0) }
                        .onCue { note("cue", $0) }
                        .onEnd { note("end", $0) }
                        .onError { refused = "\($0)" }
                        .aspectRatio(film.size, contentMode: .fit)
                }
                if let refused { Label("Refused: \(refused)", systemImage: "xmark.octagon").font(.subheadline).padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10)).padding() }
            }
            .frame(maxWidth: .infinity, minHeight: 200, maxHeight: 440).clipShape(RoundedRectangle(cornerRadius: 18))
            Picker("Background", selection: $ground) { ForEach(Ground.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
        }
    }

    private func note(_ kind: String, _ name: String) {
        heard.insert(Heard(id: (heard.first?.id ?? 0) + 1, at: Date().timeIntervalSince(began), kind: kind, name: name), at: 0)
        if heard.count > 12 { heard.removeLast() }
    }
}

/// Every film at the same time. What is scrolled away rests
struct Wall: View {
    @State private var films: [(id: String, film: GertieFilm)] = []
    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                ForEach(0..<(films.isEmpty ? 0 : max(24, films.count)), id: \.self) { i in
                    ZStack { Ground.allCases[i / 2 % 4].view; GertieFilmView(films[i % films.count].film).aspectRatio(films[i % films.count].film.size, contentMode: .fit) }
                        .frame(height: 130).clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(12)
        }
        .navigationTitle("All at once").navigationBarTitleDisplayMode(.inline)
        .task { guard films.isEmpty else { return }; for e in Entry.films { if let u = e.url, let f = try? await GertieFilm.open(u) { films.append((e.id, f)) } } }
    }
}

/// A real use. The film waits as long as the work takes, then finishes its movement and shows that it is done, and the app goes on when the film says so.
struct Sending: View {
    private enum Step { case ready, sending, closing, sent }
    @State private var step = Step.ready
    @State private var again = false
    @State private var progress = 0.0
    @State private var film: GertieFilm?
    private let done = ["done", "success", "finish"]
    private var last: String? { film.flatMap { f in done.first(where: f.timelines.contains) } }
    /// Some films rest in "main" and have a "work" of their own. In the others "main" is the work, and nothing is shown before it
    private var works: Bool { film?.timelines.contains("work") ?? false }
    private var timeline: String { step == .ready ? again && film?.timelines.contains("reset") == true ? "reset" : "main" : step == .sending ? works ? "work" : "main" : last ?? "main" }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            ZStack {
                if step == .ready, !works { Image(systemName: "photo.stack").font(.system(size: 72, weight: .light)).foregroundStyle(.secondary) } else {
                    GertieFilmView(film, timeline: timeline)
                        .onEnd { if $0 == last { step = .sent } }
                        .aspectRatio(film?.size ?? CGSize(width: 1, height: 1), contentMode: .fit)
                }
            }
            .frame(height: 220)
            VStack(spacing: 6) {
                Text(step == .ready ? "3 photos for Mia" : step == .sent ? "They have them" : "Sending").font(.title2.weight(.semibold))
                Text(step == .ready ? "12 MB in full size" : step == .sent ? "Delivered just now" : "\(Int(progress * 3)) of 3 sent").foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            Button { again = again || step == .sent; step = step == .sent ? .ready : .sending } label: { Text(step == .sent ? "Send more" : "Send").frame(maxWidth: .infinity, minHeight: 36) }
                .buttonStyle(.borderedProminent).disabled(step == .sending || step == .closing)
        }
        .padding(24)
        .navigationTitle("Sending photos").navigationBarTitleDisplayMode(.inline)
        .task { // a film that can show the end, or the first one
            for e in Entry.films { guard film == nil, let u = e.url, let f = try? await GertieFilm.open(u) else { continue }; if done.contains(where: f.timelines.contains) || e == Entry.films.last { film = f } }
        }
        .task(id: step) {
            guard step == .sending else { return }; progress = 0
            while progress < 1 { try? await Task.sleep(nanoseconds: 60_000_000); if Task.isCancelled { return }; progress = min(1, progress + .random(in: 0...0.04)) }
            step = last == nil ? .sent : .closing
        }
    }
}

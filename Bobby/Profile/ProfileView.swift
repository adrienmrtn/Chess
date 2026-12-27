import SwiftUI

struct ProfileView: View {
    @Environment(Store.self) private var store
    @State private var confirmReset = false

    var body: some View {
        let progress = store.progress, content = store.content
        let lessons = content.worlds.flatMap(\.units).flatMap(\.lessons)
        let saved = content.puzzles.filter { progress.saved.contains($0.id) }
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 14) {
                    Image("mascot").resizable().scaledToFill().frame(width: 76, height: 76).clipShape(Circle()).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your profile").font(.aTitleSmall).foregroundStyle(Palette.ink)
                        Text("Puzzle rating \(progress.rating)").font(.aBody).monospacedDigit().foregroundStyle(Palette.muted)
                    }
                    Spacer()
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    Stat(value: "\(store.streak)", label: store.streak == 1 ? "day streak" : "days streak")
                    Stat(value: "\(progress.solved.count)", label: "of \(content.puzzles.count) puzzles solved")
                    Stat(value: "\(lessons.filter { progress.lessons.contains($0.id) }.count)", label: "of \(lessons.count) lessons done")
                    Stat(value: "\(progress.rushBest)", label: "best puzzle rush")
                }

                section("This week") {
                    HStack {
                        ForEach(week, id: \.key) { day in
                            VStack(spacing: 6) {
                                Circle().fill(progress.days.contains(day.key) ? Palette.orange : Palette.line).frame(width: 30, height: 30)
                                    .overlay { if progress.days.contains(day.key) { Image(systemName: "flame.fill").font(.system(size: 13)).foregroundStyle(.white) } }
                                Text(day.letter).font(.aCaption).foregroundStyle(day.isToday ? Palette.ink : Palette.muted)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Palette.card))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(week.filter { progress.days.contains($0.key) }.count) active days in the last 7")
                }

                section("Worlds") {
                    VStack(spacing: 14) {
                        ForEach(content.worlds) { world in
                            let stops = world.stops, done = stops.filter(progress.isDone).count
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(world.name).font(.figtree(15, .semibold)).foregroundStyle(Palette.ink)
                                    Spacer()
                                    Text("\(done)/\(stops.count)").font(.aCaption).monospacedDigit().foregroundStyle(Palette.muted)
                                }
                                ProgressTrack(value: stops.isEmpty ? 0 : Double(done) / Double(stops.count))
                            }
                        }
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Palette.card))
                }

                section("Against the computer") {
                    HStack(spacing: 12) {
                        Stat(value: "\(progress.wins)", label: "won")
                        Stat(value: "\(progress.draws)", label: "drawn")
                        Stat(value: "\(progress.losses)", label: "lost")
                    }
                }

                section("Saved puzzles") {
                    if saved.isEmpty {
                        Text("Tap the bookmark on a puzzle to find it here.").font(.aSmall).foregroundStyle(Palette.muted)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(saved) { puzzle in
                                Button { store.open(puzzle) } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(puzzle.title).font(.figtree(15, .semibold)).foregroundStyle(Palette.ink)
                                            Text("Rated \(puzzle.rating)" + (progress.solved.contains(puzzle.id) ? " · solved" : ""))
                                                .font(.aCaption).foregroundStyle(Palette.muted)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
                                    }
                                    .padding(14)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(Palette.card))
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                    }
                }

                Button("Reset my progress") { confirmReset = true }
                    .font(.figtree(15, .semibold))
                    .foregroundStyle(Palette.red)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .background(Palette.bg)
        .confirmationDialog("Erase all your progress? This cannot be undone.", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Erase everything", role: .destructive) { store.progress = Progress() }
        }
    }

    private func section<Body: View>(_ title: String, @ViewBuilder content: () -> Body) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.aCardTitle).foregroundStyle(Palette.ink)
            content()
        }
    }

    private struct Day { let key: String; let letter: String; let isToday: Bool }

    /// The last seven days, today last.
    private var week: [Day] {
        let calendar = Calendar.current, today = Date()
        return (0..<7).reversed().compactMap { back in
            guard let date = calendar.date(byAdding: .day, value: -back, to: today) else { return nil }
            let symbols = calendar.veryShortWeekdaySymbols
            return Day(key: Progress.dayKey(date, calendar: calendar), letter: symbols[(calendar.component(.weekday, from: date) - 1) % symbols.count], isToday: back == 0)
        }
    }
}

private struct Stat: View {
    let value: String
    let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.figtree(26, .semibold)).monospacedDigit().foregroundStyle(Palette.ink)
            Text(label).font(.aCaption).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20).fill(Palette.card))
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI

struct PlayView: View {
    @Environment(Store.self) private var store

    var body: some View {
        let daily = store.dailyPuzzle
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Play").font(.aTitleSmall).foregroundStyle(Palette.ink).padding(.bottom, 4)
                ModeCard(image: "daily", title: "Puzzle of the day",
                         text: daily.title + (store.progress.solved.contains(daily.id) ? " · solved" : "")) { store.open(daily) }
                ModeCard(image: "bot", title: "Against the computer", text: "Three levels, play White or Black") { store.notice = .computerSetup }
                ModeCard(image: "duo", title: "Two players", text: "Pass the phone, one move each") {
                    store.activity = .game(GameSetup(mode: .twoPlayers))
                }
                ModeCard(image: "rush", title: "Puzzle rush",
                         text: "3 minutes, 3 lives" + (store.progress.rushBest > 0 ? " · best \(store.progress.rushBest)" : "")) { store.activity = .rush }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .background(Palette.bg)
    }
}

private struct ModeCard: View {
    let image: String
    let title: String
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(image).resizable().scaledToFill().frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.aCardTitle).foregroundStyle(Palette.ink)
                    Text(text).font(.aSmall).foregroundStyle(Palette.muted).multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 24).fill(Palette.card))
        }
        .buttonStyle(.pressable)
    }
}

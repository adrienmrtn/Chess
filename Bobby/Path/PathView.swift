import SwiftUI

/// Where each stop sits on the winding path. Computed once: the content never changes.
private struct PathLayout {
    struct Node: Identifiable {
        let stop: Stop
        /// Sideways offset from the centre, in points.
        let x: CGFloat
        /// An illustration beside the stop, on the side the path leaves free.
        let sticker: String?
        var id: String { stop.id }
    }
    struct Unit: Identifiable {
        let unit: PathUnit
        let number: Int
        let shade: UnitShade
        let nodes: [Node]
        var id: String { unit.id }
    }
    struct WorldSection: Identifiable {
        let world: World
        let units: [Unit]
        var id: Int { world.id }
    }

    let sections: [WorldSection]

    init(_ content: Curriculum) {
        let art = ["read", "king", "think", "clock", "castle", "sleep"]
        var stopsBefore = 0, stickers = 0, shadedUnits = 0
        sections = content.worlds.map { world in
            WorldSection(world: world, units: world.units.enumerated().map { ui, unit in
                let shade = UnitShade.of(world: world.id, unit: ui, unitsBefore: shadedUnits)
                if world.id > 0 { shadedUnits += 1 }
                var lastSticker = -9
                let nodes = unit.stops.enumerated().map { k, stop -> Node in
                    let x = (sin(Double(k) * 0.9 + Double(stopsBefore) * 0.7) * 70).rounded()
                    var sticker: String?
                    if abs(x) >= 55, k - lastSticker >= 3 {
                        sticker = art[stickers % art.count]
                        stickers += 1
                        lastSticker = k
                    }
                    return Node(stop: stop, x: CGFloat(x), sticker: sticker)
                }
                stopsBefore += unit.stops.count
                return Unit(unit: unit, number: ui + 1, shade: shade, nodes: nodes)
            })
        }
    }
}

struct PathView: View {
    @Environment(Store.self) private var store
    @State private var layout: PathLayout?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Path").font(.aTitleSmall).foregroundStyle(Palette.ink)
                Spacer()
                StreakChip(days: store.streak)
                Button { store.notice = .hearts } label: { HeartsChip(hearts: store.progress.hearts) }
                    .buttonStyle(.pressable)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)

            if let layout {
                PathScroll(layout: layout)
            } else {
                Spacer()
            }
        }
        .background(Palette.bg)
        .onAppear { if layout == nil { layout = PathLayout(store.content) } }
    }
}

private struct PathScroll: View {
    let layout: PathLayout
    @Environment(Store.self) private var store

    var body: some View {
        let status = store.status
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ForEach(layout.sections) { section in
                        WorldBanner(world: section.world, status: status)
                            .padding(.top, section.world.id == 0 ? 6 : 26)
                            .padding(.bottom, 14)
                        ForEach(section.units) { unit in
                            Section {
                                VStack(spacing: 18) {
                                    ForEach(unit.nodes) { node in
                                        StopRow(node: node, shade: unit.shade, state: status.state(of: node.stop), isStart: status.start == node.id)
                                            .id(node.id)
                                    }
                                    Cup(on: unit.unit.stops.allSatisfy(store.progress.isDone))
                                }
                                .padding(.top, 34)
                                .padding(.bottom, 30)
                            } header: {
                                UnitHeader(unit: unit, done: unit.unit.stops.filter(store.progress.isDone).count)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .onAppear { scroll(proxy, to: status.start, animated: false) }
            .onChange(of: store.justFinished) { _, id in
                guard id != nil else { return }
                // Let the full-screen activity leave before moving the path.
                after(0.35) {
                    scroll(proxy, to: store.status.start ?? id, animated: true)
                    store.justFinished = nil
                }
            }
            .onChange(of: store.progress.skippedWorld1) { _, _ in scroll(proxy, to: store.status.start, animated: true) }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy, to id: String?, animated: Bool) {
        // The very first stop sits just under the World 1 banner: leave the top of the path in view.
        guard let id, id != layout.sections.first?.units.first?.nodes.first?.id else { return }
        if animated { withAnimation(.gentle) { proxy.scrollTo(id, anchor: .center) } }
        else { proxy.scrollTo(id, anchor: .center) }
    }
}

// MARK: - Pieces of the path

private struct WorldBanner: View {
    let world: World
    let status: PathStatus
    @Environment(Store.self) private var store

    var body: some View {
        let complete = world.stops.allSatisfy(store.progress.isDone)
        HStack(spacing: 14) {
            Image(world.img).resizable().scaledToFit().frame(width: 92, height: 100).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("WORLD \(world.id + 1)").font(.figtree(12, .bold)).kerning(1.5).foregroundStyle(Palette.blueText)
                Text(world.name).font(.aHeading).foregroundStyle(Palette.ink)
                Text(world.text).font(.aSmall).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                if complete {
                    note("Complete")
                } else if world.id == 0 {
                    if store.progress.skippedWorld1 { note("Skipped · lessons stay open") }
                    else {
                        Button("I already know how to play") { store.notice = .skipWorld1 }
                            .buttonStyle(.secondarySmall)
                            .padding(.top, 8)
                    }
                } else if !status.laterWorldsOpen {
                    note("Finish or skip World 1 to open")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24).fill(Palette.card))
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.figtree(13, .semibold)).foregroundStyle(Palette.muted).padding(.top, 4)
    }
}

private struct UnitHeader: View {
    let unit: PathLayout.Unit
    let done: Int

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text("UNIT \(unit.number)").font(.figtree(12, .bold)).kerning(1.5).opacity(0.85)
                Text(unit.unit.title).font(.figtree(20, .semibold))
                Text(unit.unit.text).font(.aSmall).opacity(0.9).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(done)/\(unit.unit.stops.count)")
                .font(.figtree(14, .bold)).monospacedDigit()
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(.white.opacity(0.22)))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20).fill(unit.shade.fill))
        .background(RoundedRectangle(cornerRadius: 20).fill(unit.shade.lip).offset(y: 4))
        .padding(.bottom, 4)
        .background(Palette.bg) // hides the stops that scroll underneath
        .accessibilityElement(children: .combine)
    }
}

private struct StopRow: View {
    let node: PathLayout.Node
    let shade: UnitShade
    let state: StopState
    let isStart: Bool
    @Environment(Store.self) private var store
    @State private var refusals = 0

    var body: some View {
        ZStack {
            if let sticker = node.sticker {
                Image(sticker).resizable().scaledToFit().frame(width: 112, height: 116)
                    .frame(maxWidth: .infinity, alignment: node.x > 0 ? .leading : .trailing)
                    .accessibilityHidden(true)
            }
            VStack(spacing: 8) {
                if isStart { StartBubble(color: shade.fill) }
                Button {
                    if state == .locked { refusals += 1; Haptics.error() } else { store.open(node.stop) }
                } label: {
                    StopFace(state: state, shade: shade, isLesson: node.stop.isLesson)
                }
                .buttonStyle(StopPress())
                .modifier(Wobble(count: CGFloat(refusals)))
                .animation(.linear(duration: 0.3), value: refusals)
                .accessibilityLabel("\(node.stop.label), \(stateName)")
            }
            .offset(x: node.x)
        }
        .frame(maxWidth: .infinity)
    }

    private var stateName: String {
        switch state {
        case .done: return "done"
        case .now: return "up next"
        case .open: return "open"
        case .locked: return "locked"
        }
    }
}

/// The round button of a stop, with its lip underneath.
private struct StopFace: View {
    let state: StopState
    let shade: UnitShade
    let isLesson: Bool

    var body: some View {
        let (fill, lip, ink): (Color, Color, Color) = {
            switch state {
            case .done: return (Palette.yellow, Palette.yellowDark, Palette.onYellow)
            case .now: return (shade.fill, shade.lip, .white)
            case .open: return (Palette.bg, Palette.lip, shade.fill)
            case .locked: return (Palette.card, Palette.lip, Palette.lip)
            }
        }()
        ZStack {
            Ellipse().fill(lip).offset(y: 7)
            Ellipse().fill(fill)
            if state == .open { Ellipse().strokeBorder(shade.fill, lineWidth: 3) }
            Image(systemName: state == .done ? "checkmark" : state == .locked ? "lock.fill" : isLesson ? "book.closed.fill" : "star.fill")
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(ink)
        }
        .frame(width: 72, height: 66)
        .padding(state == .now ? 8 : 0)
        .overlay { if state == .now { Ellipse().strokeBorder(Palette.line, lineWidth: 4).padding(.bottom, -7) } }
        .padding(.bottom, 7)
    }
}

private struct StopPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? 4 : 0)
            .animation(.quick, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in if pressed { Haptics.press() } }
    }
}

private struct StartBubble: View {
    let color: Color
    @State private var up = false

    var body: some View {
        Text("START")
            .font(.figtree(14, .bold)).kerning(1)
            .foregroundStyle(color)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.bg))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line, lineWidth: 2))
            .offset(y: up ? -5 : 0)
            .onAppear { withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { up = true } }
            .accessibilityHidden(true)
    }
}

private struct Cup: View {
    let on: Bool
    var body: some View {
        Image(systemName: "trophy.fill")
            .font(.system(size: 28))
            .foregroundStyle(on ? Palette.onYellow : Palette.lip)
            .frame(width: 64, height: 64)
            .background(RoundedRectangle(cornerRadius: 20).fill(on ? Palette.yellow : Palette.card))
            .background(RoundedRectangle(cornerRadius: 20).fill(on ? Palette.yellowDark : Palette.lip).offset(y: 5))
            .padding(.bottom, 5)
            .accessibilityLabel(on ? "Unit complete" : "Unit not finished yet")
    }
}

/// A short sideways wobble, for a locked stop that refuses to open.
private struct Wobble: GeometryEffect {
    var count: CGFloat
    var animatableData: CGFloat {
        get { count }
        set { count = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(count * .pi * 2), y: 0))
    }
}

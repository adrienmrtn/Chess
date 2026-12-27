import SwiftUI

/// One lesson, full screen: explanations, moves to find and questions, one step at a time.
/// A wrong move or a wrong answer costs a heart.
struct LessonView: View {
    let lesson: Lesson
    @Environment(Store.self) private var store
    @State private var index = 0
    @State private var done = 0
    @State private var complete = false

    var body: some View {
        ZStack {
            if complete {
                CompletionView(image: "read", title: "Lesson complete!", text: lesson.title, stats: [
                    .init(label: "Steps", value: "\(lesson.steps.count)", color: Palette.green),
                    .init(label: "Hearts", value: "\(store.progress.hearts)", color: Palette.red),
                ]) { store.finish(lesson) }
            } else {
                VStack(spacing: 0) {
                    ActivityBar(progress: Double(done) / Double(lesson.steps.count), onBack: { store.close() }) {
                        HeartsChip(hearts: store.progress.hearts)
                    }
                    StepView(step: lesson.steps[index], lessonTitle: lesson.title, position: "\(index + 1) / \(lesson.steps.count)",
                             isLast: index == lesson.steps.count - 1) {
                        done = index + 1
                        if index == lesson.steps.count - 1 { withAnimation(.gentle) { complete = true } } else { index += 1 }
                    }
                    .id(index) // a fresh board and a fresh state for every step
                }
            }
            HeartBreak(losses: store.heartLosses)
        }
        .background(Palette.bg)
    }
}

private struct StepView: View {
    let step: LessonStep
    let lessonTitle: String
    let position: String
    let isLast: Bool
    let onNext: () -> Void

    @State private var board: BoardModel?
    @State private var done: Bool
    @State private var mistakes = 0
    @State private var message: String?
    @State private var tone = StatusBar.Tone.neutral
    /// The wrong answers already tried, greyed out.
    @State private var ruledOut: Set<Int> = []
    @Environment(Store.self) private var store

    init(step: LessonStep, lessonTitle: String, position: String, isLast: Bool, onNext: @escaping () -> Void) {
        self.step = step
        self.lessonTitle = lessonTitle
        self.position = position
        self.isLast = isLast
        self.onNext = onNext
        _board = State(initialValue: step.fen.flatMap { Position(fen: $0) }.map { BoardModel(position: $0, flipped: step.flip ?? false) })
        _done = State(initialValue: !step.isMoveTask && !step.isQuestion)
        _message = State(initialValue: step.isMoveTask ? "Your move." : nil)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TagPill(text: lessonTitle)
                        Spacer()
                        Text(position).font(.aCaption).monospacedDigit().foregroundStyle(Palette.muted)
                    }
                    Text(step.title).font(.aHeading).foregroundStyle(Palette.ink)
                    Text(step.text).font(.aBody).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let board {
                    // A question leaves less room: its board is smaller.
                    BoardView(model: board).frame(maxWidth: step.isQuestion ? 250 : 480)
                } else {
                    Image(step.img ?? "think").resizable().scaledToFit().frame(height: 200).accessibilityHidden(true)
                }

                if let options = step.options {
                    VStack(spacing: 10) {
                        ForEach(options.indices, id: \.self) { i in
                            let isAnswer = done && i == step.answer
                            Button(options[i]) { choose(i) }
                                .buttonStyle(isAnswer ? PillButtonStyle.correct : PillButtonStyle.secondary)
                                .disabled(ruledOut.contains(i) || (done && !isAnswer))
                                .allowsHitTesting(!done && store.progress.hearts > 0)
                        }
                    }
                }
                if let message { StatusBar(text: message, tone: tone) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button(isLast ? "Finish lesson" : "Continue", action: onNext)
                .buttonStyle(.primary)
                .disabled(!done)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .background(Palette.bg)
        }
        .onAppear(perform: setUpBoard)
    }

    private func setUpBoard() {
        guard let board else { return }
        board.lastMove = step.last ?? []
        board.glow = step.mark
        board.select(step.show)
        board.isInteractive = step.isMoveTask
        board.onMove = play
    }

    private func play(_ move: Move) {
        guard let board, let accept = step.accept else { return }
        if accept.contains(move.squares) {
            board.show(board.position.applying(move), after: move)
            board.isInteractive = false
            done = true
            message = step.right ?? "Exactly."
            tone = .good
            Haptics.success()
        } else {
            board.reject()
            mistakes += 1
            // After two wrong tries, light up the piece to move.
            let helped = mistakes >= 2 && step.hint != nil
            if helped { board.glow = step.hint }
            message = (step.wrong ?? "Not quite. Try again.") + (helped ? " The piece to move is in green." : "")
            tone = .bad
            payForMistake()
        }
    }

    /// A mistake costs a heart; the last one ends the lesson.
    private func payForMistake() {
        guard store.loseHeart() == 0 else { return }
        board?.isInteractive = false
        message = "That was your last heart."
        after(1.6) { store.outOfHearts() }
    }

    private func choose(_ i: Int) {
        if i == step.answer {
            done = true
            message = step.why
            tone = .good
            Haptics.success()
        } else {
            ruledOut.insert(i)
            message = "Not that one. Try again."
            tone = .bad
            payForMistake()
        }
    }
}

import Core
import Foundation
import KanaKanjiConverterModuleWithDefaultDictionary
import Testing

private func shouldStart(
    characters: String?,
    modifierFlags: KeyEventCore.ModifierFlag = [.shift],
    inputLanguage: InputLanguage = .japanese,
    inputState: InputState = .none,
    isCompositionEmpty: Bool = true,
    inputStyle: Config.InputStyle.Value = .default
) -> Bool {
    TemporaryEnglishInputPolicy.shouldStart(
        event: KeyEventCore(
            modifierFlags: modifierFlags,
            characters: characters,
            charactersIgnoringModifiers: characters?.lowercased(),
            keyCode: 0
        ),
        inputLanguage: inputLanguage,
        inputState: inputState,
        isCompositionEmpty: isCompositionEmpty,
        inputStyle: inputStyle
    )
}

@Suite("Shiftで始める一時的な英字入力")
struct TemporaryEnglishInputTests {
    @Test func startsWithShiftAndLetterAtTheBeginningOfInput() {
        #expect(shouldStart(characters: "A"))
        #expect(shouldStart(characters: "Z", inputStyle: .defaultAZIK))
        #expect(shouldStart(characters: "Q", inputStyle: .custom))
    }

    @Test func doesNotStartWithoutShiftOrWithOtherModifiers() {
        #expect(!shouldStart(characters: "a", modifierFlags: []))
        #expect(!shouldStart(characters: "A", modifierFlags: [.shift, .option]))
        #expect(!shouldStart(characters: "A", modifierFlags: [.shift, .control]))
        #expect(!shouldStart(characters: "A", modifierFlags: [.shift, .command]))
    }

    @Test func doesNotStartForShiftedDigitsOrSymbols() {
        // Shift+1 などはこれまでどおり全角記号として入力する
        #expect(!shouldStart(characters: "!"))
        #expect(!shouldStart(characters: "?"))
        #expect(!shouldStart(characters: "_"))
        #expect(!shouldStart(characters: nil))
        #expect(!shouldStart(characters: ""))
    }

    @Test func doesNotStartWhileComposingOrInOtherModes() {
        #expect(!shouldStart(characters: "A", inputState: .composing, isCompositionEmpty: false))
        #expect(!shouldStart(characters: "A", isCompositionEmpty: false))
        #expect(!shouldStart(characters: "A", inputState: .unicodeInput("")))
        #expect(!shouldStart(characters: "A", inputLanguage: .english))
    }

    @Test func doesNotStartForKanaInput() {
        #expect(!shouldStart(characters: "A", inputStyle: .defaultKanaJIS))
        #expect(!shouldStart(characters: "A", inputStyle: .defaultKanaUS))
    }

    @Test func firstLetterBecomesMarkedTextInTemporaryEnglishMode() {
        let event = KeyEventCore(modifierFlags: [.shift], characters: "A", charactersIgnoringModifiers: "a", keyCode: 0)
        let (action, callback) = InputState.none.event(
            eventCore: event,
            userAction: .input([.character("A")]),
            inputLanguage: .english,
            liveConversionEnabled: true,
            enableDebugWindow: false,
            enableSuggestion: false,
            temporaryEnglishMode: true
        )
        guard case .appendPieceToMarkedText(let pieces) = action else {
            Issue.record("Expected appendPieceToMarkedText, got \(action)")
            return
        }
        #expect(pieces == [.character("A")])
        guard case .transition(.composing) = callback else {
            Issue.record("Expected transition(.composing), got \(callback)")
            return
        }
    }

    @Test func englishModeStillInsertsDirectlyWithoutTemporaryMode() {
        let event = KeyEventCore(modifierFlags: [], characters: "a", charactersIgnoringModifiers: "a", keyCode: 0)
        let (action, _) = InputState.none.event(
            eventCore: event,
            userAction: .input([.character("a")]),
            inputLanguage: .english,
            liveConversionEnabled: true,
            enableDebugWindow: false,
            enableSuggestion: false
        )
        guard case .insertWithoutMarkedText(let text) = action else {
            Issue.record("Expected insertWithoutMarkedText, got \(action)")
            return
        }
        #expect(text == "a")
    }

    @Test func enterCommitsAndReturnsToNoneState() {
        let event = KeyEventCore(modifierFlags: [], characters: "\r", charactersIgnoringModifiers: "\r", keyCode: 0x24)
        let (action, callback) = InputState.composing.event(
            eventCore: event,
            userAction: .enter,
            inputLanguage: .english,
            liveConversionEnabled: true,
            enableDebugWindow: false,
            enableSuggestion: false,
            temporaryEnglishMode: true
        )
        guard case .commitMarkedText = action else {
            Issue.record("Expected commitMarkedText, got \(action)")
            return
        }
        guard case .transition(.none) = callback else {
            Issue.record("Expected transition(.none), got \(callback)")
            return
        }
    }

    @MainActor
    @Test func typedLettersAreKeptAsIsWhenConversionIsSuppressed() {
        let manager = SegmentsManager(
            kanaKanjiConverter: .withDefaultDictionary(),
            applicationDirectoryURL: URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true),
            containerURL: nil,
            context: .init(useZenzai: false)
        )
        manager.suppressesConversion = true
        // Shift+a → pple → Space → Shift+l → ove
        manager.insertAtCursorPosition(pieces: [.character("A")], inputStyle: .direct)
        manager.insertAtCursorPosition(pieces: "pple".map { .character($0) }, inputStyle: .direct)
        manager.insertAtCursorPosition(" ", inputStyle: .direct)
        manager.insertAtCursorPosition(pieces: [.character("L")], inputStyle: .direct)
        manager.insertAtCursorPosition(pieces: "ove".map { .character($0) }, inputStyle: .direct)

        // ライブ変換の設定にかかわらず、打った英字がそのまま未確定文字列になる
        let markedText = manager.getCurrentMarkedText(inputState: .composing)
        #expect(markedText.map(\.content) == ["Apple Love"])
        guard case .hidden = manager.getCurrentCandidateWindow(inputState: .composing) else {
            Issue.record("Expected the candidate window to be hidden")
            return
        }
        #expect(manager.requestPredictionCandidates().isEmpty)
        #expect(manager.commitMarkedText(inputState: .composing) == "Apple Love")
        #expect(manager.isEmpty)
    }
}

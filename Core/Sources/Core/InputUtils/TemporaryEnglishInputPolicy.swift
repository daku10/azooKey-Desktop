import Foundation

/// Shiftキーを押しながら英字を打って入力を始めたとき、確定するまで英字のまま入力を続けるかを決める。
///
/// macOS標準の日本語入力やGoogle日本語入力と同様に、Shift+a のあと Shift を離して `pple` と打ち、
/// Enterで確定すると `Apple` になるようにする。確定・取り消しで日本語入力に戻る。
public enum TemporaryEnglishInputPolicy {
    public static func shouldStart(
        characters: String?,
        modifierFlags: KeyEventCore.ModifierFlag,
        inputLanguage: InputLanguage,
        inputState: InputState,
        isCompositionEmpty: Bool,
        inputStyle: Config.InputStyle.Value
    ) -> Bool {
        // 日本語入力で、まだ何も入力していないときだけ始める
        guard inputLanguage == .japanese, inputState == .none, isCompositionEmpty else {
            return false
        }
        // かな入力ではShiftを別の文字の入力に使うため対象外
        switch inputStyle {
        case .defaultKanaJIS, .defaultKanaUS:
            return false
        case .default, .defaultAZIK, .custom:
            break
        }
        guard modifierFlags == [.shift] else {
            return false
        }
        // Shift+数字・記号はこれまでどおり日本語入力として扱う（例: Shift+1 は「！」）
        guard let characters,
              characters.count == 1,
              let character = characters.first,
              character.isASCII,
              character.isLetter
        else {
            return false
        }
        return true
    }
}

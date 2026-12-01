import Carbon.HIToolbox
import Foundation

public struct MappedKeyAcoustic: Equatable {
    public let category: KeySoundCategory
    /// Deterministic index seed so the same physical key consistently picks its own recorded take
    public let variantSeed: Int
    /// Normalized horizontal position on keyboard (-1.0 left edge ... 0.0 center ... +1.0 right edge)
    public let horizontalPosition: Float
    /// Subtle acoustic cavity row factor (-0.015 bottom row ... +0.015 number row)
    public let rowToneOffset: Float
}

public enum KeyCodeMapper {
    public static let modifierKeyCodes: Set<UInt16> = [
        UInt16(kVK_Command),
        UInt16(kVK_RightCommand),
        UInt16(kVK_Shift),
        UInt16(kVK_RightShift),
        UInt16(kVK_Option),
        UInt16(kVK_RightOption),
        UInt16(kVK_Control),
        UInt16(kVK_RightControl),
        UInt16(kVK_CapsLock),
        UInt16(kVK_Function)
    ]

    public static func isModifierKey(_ keyCode: UInt16) -> Bool {
        modifierKeyCodes.contains(keyCode)
    }

    public static func map(keyCode: UInt16) -> MappedKeyAcoustic {
        let code = Int(keyCode)

        switch code {
        case kVK_Space:
            return MappedKeyAcoustic(
                category: .space,
                variantSeed: 0,
                horizontalPosition: 0.0,
                rowToneOffset: -0.02
            )

        case kVK_Return, kVK_ANSI_KeypadEnter:
            return MappedKeyAcoustic(
                category: .enter,
                variantSeed: 0,
                horizontalPosition: 0.65,
                rowToneOffset: -0.01
            )

        case kVK_Delete, kVK_ForwardDelete:
            return MappedKeyAcoustic(
                category: .backspace,
                variantSeed: 0,
                horizontalPosition: 0.72,
                rowToneOffset: 0.005
            )

        case kVK_Shift, kVK_CapsLock, kVK_Tab, kVK_Control, kVK_Option, kVK_Command, kVK_Escape, kVK_Function:
            return MappedKeyAcoustic(
                category: .modifier,
                variantSeed: Int(keyCode) &* 31,
                horizontalPosition: -0.68,
                rowToneOffset: -0.01
            )

        case kVK_RightShift, kVK_RightCommand, kVK_RightOption, kVK_RightControl:
            return MappedKeyAcoustic(
                category: .modifier,
                variantSeed: Int(keyCode) &* 31,
                horizontalPosition: 0.68,
                rowToneOffset: -0.01
            )

        default:
            let pos = horizontalPosition(for: code)
            let rowOffset = rowTone(for: code)
            // Knuth multiplicative hash for well-spread deterministic take assignment across adjacent keys
            let seed = Int((UInt32(keyCode) &* 2_654_435_761) >> 16)
            return MappedKeyAcoustic(
                category: .alpha,
                variantSeed: abs(seed),
                horizontalPosition: pos,
                rowToneOffset: rowOffset
            )
        }
    }

    private static func horizontalPosition(for code: Int) -> Float {
        switch code {
        // Far left column
        case kVK_ANSI_Grave, kVK_ANSI_1, kVK_ANSI_Q, kVK_ANSI_A, kVK_ANSI_Z:
            return -0.62
        // Left-outer
        case kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_W, kVK_ANSI_E, kVK_ANSI_S, kVK_ANSI_D, kVK_ANSI_X, kVK_ANSI_C:
            return -0.38
        // Left-center
        case kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_R, kVK_ANSI_T, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_V, kVK_ANSI_B:
            return -0.14
        // Right-center
        case kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_Y, kVK_ANSI_U, kVK_ANSI_H, kVK_ANSI_J, kVK_ANSI_N, kVK_ANSI_M:
            return 0.14
        // Right-outer
        case kVK_ANSI_8, kVK_ANSI_9, kVK_ANSI_I, kVK_ANSI_O, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_Comma, kVK_ANSI_Period:
            return 0.38
        // Far right
        default:
            return 0.56
        }
    }

    private static func rowTone(for code: Int) -> Float {
        switch code {
        case kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
             kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9, kVK_ANSI_0,
             kVK_ANSI_Minus, kVK_ANSI_Equal, kVK_ANSI_Grave:
            return 0.015
        case kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_E, kVK_ANSI_R, kVK_ANSI_T,
             kVK_ANSI_Y, kVK_ANSI_U, kVK_ANSI_I, kVK_ANSI_O, kVK_ANSI_P,
             kVK_ANSI_LeftBracket, kVK_ANSI_RightBracket:
            return 0.006
        case kVK_ANSI_Z, kVK_ANSI_X, kVK_ANSI_C, kVK_ANSI_V, kVK_ANSI_B,
             kVK_ANSI_N, kVK_ANSI_M, kVK_ANSI_Comma, kVK_ANSI_Period, kVK_ANSI_Slash:
            return -0.012
        default:
            return 0.0
        }
    }
}

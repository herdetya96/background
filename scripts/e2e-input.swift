// Kirim event mouse/keyboard sistem sungguhan (CGEvent) untuk tes end-to-end di CI.
//   swift scripts/e2e-input.swift click X Y      (koordinat global CG, origin kiri-atas)
//   swift scripts/e2e-input.swift type "teks"
//   swift scripts/e2e-input.swift return
//   swift scripts/e2e-input.swift trusted
import ApplicationServices
import CoreGraphics
import Foundation

let args = CommandLine.arguments
func post(_ event: CGEvent?) { event?.post(tap: .cghidEventTap) }

switch args.count > 1 ? args[1] : "" {
case "click":
    let point = CGPoint(x: Double(args[2])!, y: Double(args[3])!)
    post(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left))
    usleep(400_000) // beri waktu lapisan desktop berhenti meneruskan klik (hover)
    post(CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left))
    usleep(80_000)
    post(CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left))
case "move":
    let point = CGPoint(x: Double(args[2])!, y: Double(args[3])!)
    post(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left))
case "type":
    for scalar in args[2].utf16 {
        var char = scalar
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
            event?.keyboardSetUnicodeString(stringLength: 1, unicodeString: &char)
            post(event)
            usleep(30_000)
        }
    }
case "return":
    post(CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: true))
    usleep(30_000)
    post(CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: false))
case "trusted":
    print("AXIsProcessTrusted=\(AXIsProcessTrusted())")
default:
    print("usage: click X Y | type TEXT | return | trusted")
}
usleep(200_000)

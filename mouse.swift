import CoreGraphics
import Foundation
let a = CommandLine.arguments
let p = CGPoint(x: Double(a[2])!, y: Double(a[3])!)
func post(_ t: CGEventType) { CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: .left)!.post(tap: .cghidEventTap); usleep(60_000) }
switch a[1] {
case "click": post(.mouseMoved); post(.leftMouseDown); post(.leftMouseUp)
case "scroll":
    post(.mouseMoved)
    CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(a[4])!, wheel2: 0, wheel3: 0)!.post(tap: .cghidEventTap)
default: post(.mouseMoved)
}

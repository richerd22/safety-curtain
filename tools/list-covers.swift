// Prints one line per Safety Curtain cover window currently on screen:
//   <owner process name>\t<width>x<height>
// A cover is any window at desktop level + 1 owned by the helper or by Resolume.
import CoreGraphics
import Foundation

let level = Int(CGWindowLevelForKey(.desktopWindow)) + 1
let windows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
for w in windows {
    guard (w["kCGWindowLayer"] as? Int) == level, (w["kCGWindowIsOnscreen"] as? Int) == 1 else { continue }
    let owner = w["kCGWindowOwnerName"] as? String ?? ""
    guard owner.contains("Curtain") || owner == "Arena" || owner == "Avenue" else { continue }
    let b = w["kCGWindowBounds"] as? [String: Any] ?? [:]
    print("\(owner)\t\(b["Width"] ?? 0)x\(b["Height"] ?? 0)")
}

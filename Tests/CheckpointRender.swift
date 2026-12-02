import AppKit
import SwiftUI

// Render the real SwiftUI calendar content without sampling the user's desktop.
// The menu-bar panel supplies the translucent window and pointer at runtime.
@main struct CheckpointRender {
    @MainActor static func main() throws {
        let o = Options(checkpoint:true)
        let panel = CalendarPanel(o,Agenda(file:nil),limit:720,prefs:{},edit:{_ in})
        let renderer = ImageRenderer(content:panel.fixedSize().background(Color.white).environment(\.colorScheme,.light))
        renderer.scale = 2
        guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
        let rep = NSBitmapImageRep(cgImage:image)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
        print("Rendered",image.width,image.height)
    }
}

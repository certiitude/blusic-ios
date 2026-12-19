import XCTest
import SwiftUI
import UIKit
@testable import Blusic

/// Run explicitly on each device. Capture the host's UIKit content, including
/// the actual SwiftUI sheet, without a second install/launch between screens.
#if DEBUG
final class LayoutCaptureTests: XCTestCase {
    @MainActor func testNativeLayouts() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true; previous?.makeKeyAndVisible() }
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("LayoutCaptures")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let screens: [(String, [String])] = [
            ("home", ["--blusic-preview-mini"]), ("search", ["--blusic-screen=search"]),
            ("library", ["--blusic-screen=library"]), ("library-light", ["--blusic-screen=library"]),
            ("search-large-text", ["--blusic-screen=search"]), ("settings", ["--blusic-preview-settings"]),
            ("sound", ["--blusic-preview-sound"]), ("queue", ["--blusic-preview-player", "--blusic-queue"]),
            ("lyrics", ["--blusic-preview-player", "--blusic-lyrics"]), ("player", ["--blusic-preview-player"])
        ]
        let library = LibraryStore(inMemory: true)
        library.settings.offlinePlaybackOnly = true
        let player = AudioPlayer(library: library)
        defer { player.pause() }
        for (name, args) in screens {
            let light = name.hasSuffix("-light")
            library.settings.appearance = light ? "light" : "dark"
            let root = RootView(previewArguments: args)
                .environment(library).environment(player).tint(library.settings.color)
                .environment(\.dynamicTypeSize, name.hasSuffix("-large-text") ? .xxxLarge : .large)
                .preferredColorScheme(light ? .light : .dark)
            window.overrideUserInterfaceStyle = light ? .light : .dark
            let host = UIHostingController(rootView: root)
            window.rootViewController = host
            window.makeKeyAndVisible()
            try await Task.sleep(for: .seconds(2))
            window.layoutIfNeeded()
            if args.contains("--blusic-preview-player") {
                XCTAssertTrue(player.isPlaying, "Missing demo playback for \(name)")
            }
            if args.contains(where: { $0.hasPrefix("--blusic-preview-") && $0 != "--blusic-preview-mini" }) {
                XCTAssertNotNil(host.presentedViewController, "Missing sheet for \(name)")
            }
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                XCTAssertTrue(window.drawHierarchy(in: window.bounds, afterScreenUpdates: true), "Incomplete render for \(name)")
            }
            let png = try XCTUnwrap(image.pngData())
            XCTAssertGreaterThan(png.count, 10000)
            try png.write(to: folder.appendingPathComponent(name + ".png"), options: .atomic)
            player.pause()
            host.dismiss(animated: false)
            window.rootViewController = nil
        }
    }
}
#endif

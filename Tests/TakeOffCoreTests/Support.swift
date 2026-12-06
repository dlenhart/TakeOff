import Foundation
import TakeOffCore

func makeApplication(
    _ name: String,
    bundleIdentifier: String? = nil,
    path: String? = nil
) -> InstalledApplication {
    InstalledApplication(
        identity: ApplicationIdentity(
            bundleIdentifier: bundleIdentifier ?? "test.\(name)",
            path: path ?? "/Applications/\(name).app"
        ),
        name: name
    )
}

func makeMotion(items: Int, isLooping: Bool) -> CarouselMotion {
    CarouselMotion(itemCount: items, isLooping: isLooping)
}

func scrolling(points: Double, items: Int, isLooping: Bool) -> CarouselMotion {
    var motion = makeMotion(items: items, isLooping: isLooping)
    try! motion.scrolled(byPoints: points)
    return motion
}

func stepping(_ direction: Int, items: Int, isLooping: Bool) -> CarouselMotion {
    var motion = makeMotion(items: items, isLooping: isLooping)
    motion.step(direction)
    return motion
}

func makeSession(query: String = "", applicationCount: Int = 12) -> LauncherSession {
    let applications = (0..<applicationCount).map { makeApplication("App\($0)") }
    // Descending scores make rank order equal creation order.
    let scores = Dictionary(uniqueKeysWithValues: applications.enumerated().map {
        ($0.element.identity, Double(applicationCount - $0.offset))
    })
    var session = LauncherSession(applications: applications, scores: scores)
    if !query.isEmpty { session.updateQuery(query) }
    return session
}

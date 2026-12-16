import SwiftUI
import SwiftData

@main
struct HissaApp: App {
    private let container: ModelContainer

    init() {
        FileStore.prepare()
        let schema = Schema([Course.self, Lecture.self, LecturePhoto.self, LectureMarker.self])
        do {
            container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema))
        } catch {
            // If the on-disk store cannot be opened, keep the app usable with an in-memory store.
            do {
                container = try ModelContainer(
                    for: schema,
                    configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                )
            } catch {
                fatalError("Unable to create the SwiftData container: \(error)")
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}

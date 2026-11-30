import SwiftUI
import WidgetKit

struct StickyEntry: TimelineEntry {
    let date: Date
    let note: StickySnapshot?
}

struct StickyProvider: TimelineProvider {
    func placeholder(in context: Context) -> StickyEntry {
        StickyEntry(date: Date(), note: StickySnapshot(text: "Jangan lupa minum air 💧", color: .yellow))
    }

    func getSnapshot(in context: Context, completion: @escaping (StickyEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : StickyEntry(date: Date(), note: WidgetData.stickyNote()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StickyEntry>) -> Void) {
        let entry = StickyEntry(date: Date(), note: WidgetData.stickyNote())
        completion(Timeline(entries: [entry], policy: .never))
    }
}

struct StickyNoteWidget: Widget {
    let kind = "StickyNoteWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StickyProvider()) { entry in
            let color = entry.note?.color ?? .yellow
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "pin.fill").font(.caption).foregroundStyle(.red)
                Text(entry.note?.text.isEmpty == false ? entry.note!.text : "Sematkan catatan di app Deskboard 📌")
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(color.ink)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .containerBackground(for: .widget) { color.fill }
            .widgetURL(DeepLink.url("notes"))
        }
        .configurationDisplayName("Sticky Note")
        .description("Catatan yang kamu sematkan, selalu terlihat di Home Screen.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

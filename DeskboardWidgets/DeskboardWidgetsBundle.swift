import SwiftUI
import WidgetKit

@main
struct DeskboardWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodoWidget()
        AgendaWidget()
        PomodoroWidget()
        StickyNoteWidget()
        ProductivityWidget()
        PomodoroLiveActivity()
    }
}

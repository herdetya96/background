import SwiftData
import SwiftUI

struct MenuBarLabel: View {
    @ObservedObject var engine: PomodoroEngine

    var body: some View {
        if let text = engine.menuBarText {
            Text(text).monospacedDigit()
        } else {
            Image(systemName: "rectangle.3.group")
        }
    }
}

/// Panel kecil dari ikon menu bar: pomodoro, tambah tugas cepat, agenda hari ini.
struct MenuBarView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var engine: PomodoroEngine
    @EnvironmentObject private var google: GoogleCalendarService
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    @Query(filter: #Predicate<TodoItem> { $0.isDone == false }, sort: \TodoItem.createdAt, order: .reverse)
    private var todos: [TodoItem]

    @State private var quickTitle = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            pomodoroSection
            Divider()
            todoSection
            if google.isSignedIn {
                Divider()
                agendaSection
            }
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 320)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(Fmt.greeting()).font(.headline)
                Text(Fmt.date(Date(), "EEEE, d MMMM")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { open(.todo) } label: { Image(systemName: "macwindow") }
                .buttonStyle(.borderless)
                .help("Buka jendela Deskboard")
        }
    }

    private var pomodoroSection: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(engine.phaseColor.opacity(0.2), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: engine.progress)
                    .stroke(engine.phaseColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(engine.phase.emoji)
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 0) {
                Text(engine.phase.title).font(.caption).foregroundStyle(.secondary)
                Text(Fmt.duration(engine.remaining))
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .monospacedDigit()
            }
            Spacer()
            Button { engine.reset() } label: { Image(systemName: "arrow.counterclockwise") }
                .buttonStyle(.borderless)
                .help("Ulang")
            Button { engine.toggle() } label: {
                Image(systemName: engine.isRunning ? "pause.fill" : "play.fill")
                    .frame(width: 18)
            }
            .buttonStyle(.borderedProminent)
            .tint(engine.phaseColor)
        }
    }

    private var todoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Tugas (\(todos.count))").font(.subheadline.weight(.semibold))
            TextField("Tambah tugas lalu tekan Enter…", text: $quickTitle)
                .textFieldStyle(.roundedBorder)
                .onSubmit(addTodo)
            ForEach(todos.prefix(5)) { todo in
                HStack(spacing: 8) {
                    Button {
                        withAnimation { todo.toggle() }
                    } label: {
                        Image(systemName: todo.isDone ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(todo.priority == .high ? Color.red : Color.green)
                    }
                    .buttonStyle(.plain)
                    Text(todo.title).lineLimit(1)
                    Spacer()
                    if let due = todo.dueDate {
                        Text(Fmt.relativeDue(due)).font(.caption).foregroundStyle(todo.isOverdue ? Color.red : Color.secondary)
                    }
                }
            }
        }
    }

    private var agendaSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Agenda").font(.subheadline.weight(.semibold))
            let events = google.upcomingEvents.filter { $0.end > Date() }.prefix(3)
            if events.isEmpty {
                Text("Tidak ada acara mendatang").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(events)) { event in
                HStack(spacing: 8) {
                    Circle().fill(Color(hex: event.colorHex ?? "FF3B30")).frame(width: 7, height: 7)
                    Text(event.title).lineLimit(1)
                    Spacer()
                    Text(event.occurs(on: Date()) ? event.timeText : Fmt.relativeDue(event.start))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Widget di desktop", isOn: $appState.showDesktopWidgets)
            Toggle("Notch (Dynamic Island)", isOn: $appState.showNotch)
            HStack {
                Button(appState.isEditingDesktop ? "Selesai mengatur" : "Atur widget desktop") {
                    appState.isEditingDesktop.toggle()
                }
                Spacer()
                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless)
                    .help("Pengaturan")
                Button("Keluar") { NSApp.terminate(nil) }
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    private func addTodo() {
        let title = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        modelContext.insert(TodoItem(title: title, dueDate: Calendar.current.startOfDay(for: Date())))
        quickTitle = ""
    }

    private func open(_ module: AppModule) {
        appState.open(module)
        openWindow(id: AppState.mainWindowID)
        NSApp.activate(ignoringOtherApps: true)
    }
}

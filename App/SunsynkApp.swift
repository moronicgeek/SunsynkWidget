import ServiceManagement
import SwiftUI

@main
struct SunsynkApp: App {
    @StateObject private var monitor = Monitor()
    var body: some Scene {
        Window("Sunsynk", id: "main") {
            StatusView(model: monitor)
                .onAppear { monitor.start() }
        }
        .windowResizability(.contentSize)
        MenuBarExtra("Sunsynk", systemImage: "sun.max") {
            MenuContent(model: monitor)
        }
    }
}

struct MenuContent: View {
    @ObservedObject var model: Monitor
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let error = model.snapshot.error { Text(error) }
        ForEach([Stat.batterySoc, .houseNow, .solarNow, .batteryPower], id: \.self) { stat in
            let value = model.snapshot.values[stat.rawValue]
            Text("\(stat.title(value))   \(stat.format(value))")
        }
        Divider()
        Button("Open Sunsynk") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("Quit Sunsynk") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

struct StatusView: View {
    @ObservedObject var model: Monitor
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginError = false
    @State private var details = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                Text("Sunsynk").font(.title2.bold())
                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
                if let error = model.snapshot.error {
                    Text(error).foregroundStyle(.orange)
                } else if let at = model.snapshot.updated {
                    Text("Updated \(at.formatted(date: .omitted, time: .standard))").foregroundStyle(.secondary)
                }
            }
            HStack {
                TextField("Logger IP", text: $model.host).textFieldStyle(.roundedBorder)
                Button("Scan") { Task { await model.check(scan: true) } }
                Button("Connect") { Task { await model.check(scan: false) } }
                    .keyboardShortcut(.defaultAction)
            }.disabled(model.busy || !model.ready)
            if !model.notice.isEmpty {
                Text(model.notice).foregroundStyle(.orange).font(.callout)
            }
            Divider()
            VStack(spacing: 9) {
                ForEach(Stat.allCases.prefix(details ? Stat.allCases.count - 1 : 6), id: \.self) { stat in
                    let value = model.snapshot.values[stat.rawValue]
                    LabeledContent {
                        Text(stat.format(value)).monospacedDigit().fontWeight(.medium)
                    } label: {
                        Label(stat.title(value), systemImage: stat.symbol)
                    }
                }
            }
            Button(details ? "Fewer readings" : "More readings") { details.toggle() }.buttonStyle(.link)
            Text("Inverter SOC may reflect BSLBATT alone. Combined charge is unknown.")
                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if details {
                Text("Positive battery current means discharge. Lemoen power is estimated from the current difference. Timing and sensor errors can affect it.")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Picker("Poll every", selection: $model.cadence) {
                    ForEach([15, 20, 25, 30], id: \.self) { Text("\($0) s").tag($0) }
                }.fixedSize()
                Spacer()
                Button("Refresh widget") { Task { await model.check(scan: false) } }
                    .disabled(model.busy || !model.ready || model.host.isEmpty)
            }
            Toggle("Open at login", isOn: $login)
                .onChange(of: login) { _, enabled in
                    do {
                        if enabled { try SMAppService.mainApp.register() }
                        else { try SMAppService.mainApp.unregister() }
                        loginError = SMAppService.mainApp.status == .requiresApproval
                    } catch { loginError = true }
                }
            if loginError {
                Button("Check Login Items in System Settings") { SMAppService.openSystemSettingsLoginItems() }
            }
            Text("Right-click the desktop → Edit Widgets → Sunsynk. Close this window to keep polling in the menu bar.")
                .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: 366)
    }
}

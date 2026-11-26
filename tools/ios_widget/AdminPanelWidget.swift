import WidgetKit
import SwiftUI

// Home-screen widgets for the iPhone. They only DRAW numbers that the app saved into the shared App Group
// (the same plain-text values the Android widgets use). They never contact the server and never see an address,
// a sign-in or alert text. The group name is filled in by tools/ios_widget/add_widget.rb.
// AltStore and Sideloadly re-sign the app and may rename the group, so the widget reads the groups its own signature
// really has (the provisioning profile inside the extension) and uses the one that looks like ours.
func discoverGroup() -> String {
    let fallback = "__GROUP__"
    guard let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
          let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
          let text = String(data: data, encoding: .isoLatin1),
          let start = text.range(of: "<?xml"),
          let end = text.range(of: "</plist>"),
          start.lowerBound < end.upperBound else { return fallback }
    let xml = String(text[start.lowerBound..<end.upperBound])
    guard let key = xml.range(of: "com.apple.security.application-groups") else { return fallback }
    let rest = String(xml[key.upperBound...])
    guard let arrayEnd = rest.range(of: "</array>") else { return fallback }
    var scan = String(rest[..<arrayEnd.lowerBound])
    var groups: [String] = []
    while let a = scan.range(of: "<string>"), let b = scan.range(of: "</string>"), a.upperBound <= b.lowerBound {
        groups.append(String(scan[a.upperBound..<b.lowerBound]))
        scan = String(scan[b.upperBound...])
    }
    if groups.contains(fallback) { return fallback }
    if let g = groups.first(where: { $0.lowercased().contains("adminpanel") }) { return g }
    return groups.first ?? fallback
}

let appGroup = discoverGroup()

struct Snapshot {
    var name = ""
    var level = "none"
    var score = -1
    var cpu = -1
    var mem = -1
    var disk = -1
    var cpuText = ""
    var memText = ""
    var diskText = ""
    var total = 0
    var behind = 0
    var healthy = 0
    var warning = 0
    var offline = 0
    var alerts = 0
    var time = 0

    var hasData: Bool { return time > 0 }

    static func load() -> Snapshot {
        let d = UserDefaults(suiteName: appGroup)
        func s(_ key: String) -> String { return d?.string(forKey: key) ?? "" }
        func i(_ key: String, _ fallback: Int) -> Int { return Int(s(key)) ?? fallback }
        var x = Snapshot()
        x.name = s("hw_name")
        x.level = s("hw_level").isEmpty ? "none" : s("hw_level")
        x.score = i("hw_score", -1)
        x.cpu = i("rs_cpu", -1)
        x.mem = i("rs_mem", -1)
        x.disk = i("rs_disk", -1)
        x.cpuText = s("rs_cpu_text")
        x.memText = s("rs_mem_text")
        x.diskText = s("rs_disk_text")
        x.total = i("fl_total", 0)
        x.healthy = i("fl_healthy", 0)
        x.warning = i("fl_warning", 0)
        x.offline = i("fl_offline", 0)
        x.alerts = i("fl_alerts", 0)
        x.time = i("fl_time", 0)
        x.behind = i("fl_behind", 0)
        return x
    }

    static var sample: Snapshot {
        var x = Snapshot()
        x.name = "my-server"
        x.level = "ok"
        x.score = 92
        x.cpu = 18
        x.mem = 54
        x.disk = 71
        x.cpuText = "Low"
        x.memText = "2.1 / 4 GB"
        x.diskText = "28 / 40 GB"
        x.total = 3
        x.healthy = 2
        x.warning = 1
        x.alerts = 2
        x.time = Int(Date().timeIntervalSince1970)
        return x
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let snap: Snapshot
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        return Entry(date: Date(), snap: Snapshot.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: Date(), snap: context.isPreview ? Snapshot.sample : Snapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let entry = Entry(date: Date(), snap: Snapshot.load())
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(15 * 60))))
    }
}

func levelColor(_ level: String) -> Color {
    switch level {
    case "ok": return Color(red: 0.20, green: 0.78, blue: 0.45)
    case "warning": return Color(red: 0.96, green: 0.65, blue: 0.14)
    case "critical": return Color(red: 0.93, green: 0.27, blue: 0.27)
    default: return Color.gray
    }
}

/// Green below 70 percent, amber to 90, red above: for CPU, memory and disk.
func usageColor(_ percent: Int) -> Color {
    if percent < 0 { return Color.gray }
    if percent < 70 { return levelColor("ok") }
    if percent < 90 { return levelColor("warning") }
    return levelColor("critical")
}

func agoString(_ t: Int) -> String {
    if t <= 0 { return "never" }
    let secs = max(0, Int(Date().timeIntervalSince1970) - t)
    if secs < 90 { return "just now" }
    if secs < 3600 { return "\(secs / 60) min ago" }
    if secs < 86400 { return "\(secs / 3600) h ago" }
    return "\(secs / 86400) d ago"
}

extension View {
    @ViewBuilder
    func widgetBackground(_ color: Color) -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(color, for: .widget)
        } else {
            self.background(color)
        }
    }
}

struct Ring: View {
    let fraction: Double
    let color: Color
    let lineWidth: CGFloat

    var body: some View {
        let f = CGFloat(max(0.0, min(1.0, fraction)))
        ZStack {
            Circle().stroke(Color.gray.opacity(0.25), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: f)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

struct OpenApp: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "server.rack").font(.title2)
            Text("Open AdminPanel").font(.footnote).fontWeight(.semibold)
            Text("Switch the widget on in the app: More, Home-screen widget.")
                .font(.caption2)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
        }
        .padding(8)
    }
}

// MARK: Health (small)

struct HealthView: View {
    let s: Snapshot

    var body: some View {
        if !s.hasData {
            OpenApp()
        } else {
            VStack(spacing: 6) {
                ZStack {
                    Ring(fraction: s.score < 0 ? 0.0 : Double(s.score) / 100.0, color: levelColor(s.level), lineWidth: 9)
                    Text(s.score < 0 ? "-" : "\(s.score)")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                }
                .frame(width: 76, height: 76)
                Text(s.name).font(.footnote).fontWeight(.semibold).lineLimit(1)
                Text(s.level == "offline" ? "Offline" : "Updated " + agoString(s.time))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(8)
        }
    }
}

struct HealthWidget: Widget {
    let kind = "HealthWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            HealthView(s: entry.snap).widgetBackground(Color(UIColor.secondarySystemBackground))
        }
        .configurationDisplayName("Server health")
        .description("The health score of the server you opened last.")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: Resources (medium)

struct Dial: View {
    let title: String
    let percent: Int
    let text: String

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Ring(fraction: percent < 0 ? 0.0 : Double(percent) / 100.0, color: usageColor(percent), lineWidth: 7)
                Text(percent < 0 ? "-" : "\(percent)%")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
            }
            .frame(width: 58, height: 58)
            Text(title).font(.caption).fontWeight(.semibold)
            Text(text).font(.system(size: 10)).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

struct ResourcesView: View {
    let s: Snapshot

    var body: some View {
        if !s.hasData {
            OpenApp()
        } else {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Text(s.name).font(.footnote).fontWeight(.semibold).lineLimit(1)
                    Spacer()
                    Text(agoString(s.time)).font(.caption2).foregroundColor(.secondary)
                }
                HStack(spacing: 4) {
                    Dial(title: "CPU", percent: s.cpu, text: s.cpuText)
                    Dial(title: "Memory", percent: s.mem, text: s.memText)
                    Dial(title: "Disk", percent: s.disk, text: s.diskText)
                }
            }
            .padding(8)
        }
    }
}

struct ResourcesWidget: Widget {
    let kind = "ResourcesWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            ResourcesView(s: entry.snap).widgetBackground(Color(UIColor.secondarySystemBackground))
        }
        .configurationDisplayName("Server resources")
        .description("CPU, memory and disk of the server you opened last.")
        .supportedFamilies([.systemMedium])
    }
}

// MARK: Fleet (small)

struct CountRow: View {
    let label: String
    let value: Int
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(label).font(.footnote)
            Spacer()
            Text("\(value)").font(.footnote).fontWeight(.bold)
        }
    }
}

struct FleetView: View {
    let s: Snapshot

    var body: some View {
        if !s.hasData || s.total == 0 {
            OpenApp()
        } else {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(s.total) server" + (s.total == 1 ? "" : "s") + (s.behind > 0 ? " - \(s.behind) behind" : "")).font(.footnote).fontWeight(.semibold)
                CountRow(label: "Healthy", value: s.healthy, color: levelColor("ok"))
                CountRow(label: "Warning", value: s.warning, color: levelColor("warning"))
                CountRow(label: "Offline", value: s.offline, color: Color.gray)
                CountRow(label: "Alerts", value: s.alerts, color: levelColor("critical"))
                Text(agoString(s.time)).font(.caption2).foregroundColor(.secondary)
            }
            .padding(8)
        }
    }
}

struct FleetWidget: Widget {
    let kind = "FleetWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            FleetView(s: entry.snap).widgetBackground(Color(UIColor.secondarySystemBackground))
        }
        .configurationDisplayName("Fleet")
        .description("How many servers are healthy, warning or offline, and the active alerts.")
        .supportedFamilies([.systemSmall])
    }
}

@main
struct AdminPanelWidgets: WidgetBundle {
    var body: some Widget {
        HealthWidget()
        ResourcesWidget()
        FleetWidget()
    }
}

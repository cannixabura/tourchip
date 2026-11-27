import SwiftUI
import WidgetKit

// 主畫面／鎖定畫面的「下一個集合」小工具（規劃：docs/widget_plan.md）。
// 資料由 App（lib/tour/tour_widget.dart）寫進 App Group：文字已經翻譯好、時間已經是集合點當地時間。
// 這裡不連網、不登入、不翻譯，只負責畫；倒數用系統的計時元件自己跑。
// 隱私：快照裡沒有任何人的名字、團號、房號、電話；集合地點在鎖住時遮住（privacySensitive）。

private let appGroup = "group.com.softchip.tourchip"

// MARK: - 快照

struct WidgetSnap: Decodable {
  struct Group: Decodable { let name: String; let color: Int }
  struct Status: Decodable { let text: String; let tone: String?; let short: String?; let ratio: Double? }
  struct Item: Decodable {
    let kind: String
    let at: Double
    let until: Double
    let time: String
    let day: String
    let zone: String
    let title: String
    let place: String
    let sub: String
    let link: String
    let status: Status?
    var atDate: Date { Date(timeIntervalSince1970: at / 1000) }
    var untilDate: Date { Date(timeIntervalSince1970: until / 1000) }
  }
  struct Alert: Decodable { let text: String; let link: String }
  struct Weather: Decodable { let icon: String; let text: String }

  let v: Int
  let state: String // none | ended | group
  let role: String?
  let endsAt: Double?
  let group: Group?
  let items: [Item]?
  let alert: Alert?
  let weather: Weather?
  let link: String?
  let t: [String: String]

  func text(_ k: String, _ fallback: String) -> String { t[k] ?? fallback }
  var isStaff: Bool { role == "staff" }

  static func load() -> WidgetSnap? {
    guard let raw = UserDefaults(suiteName: appGroup)?.string(forKey: "snap"), let data = raw.data(using: .utf8) else { return nil }
    return try? JSONDecoder().decode(WidgetSnap.self, from: data)
  }
}

// MARK: - Timeline

struct GatherEntry: TimelineEntry {
  let date: Date
  let snap: WidgetSnap?
  /// placeholder（還沒有資料時的骨架）
  var preview = false

  /// 這一刻該顯示的狀態：過了解散時間（或回憶卡期限）就當作未入團
  var state: String {
    guard let s = snap else { return "none" }
    if s.state != "none", let e = s.endsAt, e > 0, Date(timeIntervalSince1970: e / 1000) <= date { return "none" }
    return s.state
  }

  /// 這一刻的下一個集合（集合時間過了 30 分鐘換下一個）
  var current: WidgetSnap.Item? { snap?.items?.first { $0.untilDate > date } }
  var upcoming: [WidgetSnap.Item] {
    guard let items = snap?.items, let c = current, let i = items.firstIndex(where: { $0.at == c.at && $0.kind == c.kind }) else { return [] }
    return Array(items.dropFirst(i + 1))
  }
}

struct GatherProvider: TimelineProvider {
  func placeholder(in context: Context) -> GatherEntry { GatherEntry(date: Date(), snap: nil, preview: true) }

  func getSnapshot(in context: Context, completion: @escaping (GatherEntry) -> Void) {
    completion(GatherEntry(date: Date(), snap: WidgetSnap.load(), preview: context.isPreview && WidgetSnap.load() == nil))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<GatherEntry>) -> Void) {
    let snap = WidgetSnap.load()
    let now = Date()
    // 每個集合時間、換下一個的時間、解散時間都排一個 entry，App 沒開也會自己換
    var dates = Set<Date>([now])
    for it in snap?.items ?? [] {
      if it.atDate > now { dates.insert(it.atDate) }
      if it.untilDate > now { dates.insert(it.untilDate) }
    }
    if let e = snap?.endsAt, e > 0 {
      let d = Date(timeIntervalSince1970: e / 1000)
      if d > now { dates.insert(d) }
    }
    let entries = dates.sorted().prefix(40).map { GatherEntry(date: $0, snap: snap) }
    // 排完之後就等 App 更新（App 有變化會呼叫 reloadTimelines）
    completion(Timeline(entries: Array(entries), policy: .never))
  }
}

// MARK: - 樣式

private extension Color {
  init(hex: Int) {
    self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
  }
}

private enum Palette {
  static let ink = Color(red: 0.95, green: 0.94, blue: 1.0)
  static let muted = Color(red: 0.73, green: 0.71, blue: 0.84)
  static let night = Color(red: 0.03, green: 0.04, blue: 0.12)
  static let night2 = Color(red: 0.09, green: 0.07, blue: 0.22)
  static let violet = Color(hex: 0xB44CFF)
  static let ok = Color(hex: 0x4DE3A0)
  static let warn = Color(hex: 0xFFB547)
  static let danger = Color(hex: 0xFF6B7A)
  static func tone(_ t: String?) -> Color {
    switch t {
    case "ok": return ok
    case "warn": return warn
    default: return muted
    }
  }
}

private func url(_ link: String?) -> URL? { URL(string: "tourchip://widget/\(link ?? "home")?homeWidget") }

private func weatherSymbol(_ icon: String) -> String {
  switch icon {
  case "sun": return "sun.max.fill"
  case "partly": return "cloud.sun.fill"
  case "snow": return "snowflake"
  case "storm": return "cloud.bolt.rain.fill"
  case "rain": return "cloud.rain.fill"
  default: return "cloud.fill"
  }
}

/// 倒數：到點之前倒數，到點之後顯示「現在集合」
private struct CountdownText: View {
  let at: Date
  let now: Date
  let nowText: String
  var size: CGFloat = 22
  var body: some View {
    if at > now {
      Text(timerInterval: now...at, countsDown: true)
        .font(.system(size: size, weight: .semibold).monospacedDigit())
        .contentTransition(.numericText())
    } else {
      Text(nowText).font(.system(size: size * 0.8, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
    }
  }
}

// MARK: - 畫面

struct NextGatherView: View {
  @Environment(\.widgetFamily) private var family
  let entry: GatherEntry

  var body: some View {
    Group {
      if entry.preview {
        preview
      } else {
        switch entry.state {
        case "group": groupView
        case "ended": endedView
        default: joinView
        }
      }
    }
    .widgetURL(url(tapLink))
  }

  private var snap: WidgetSnap? { entry.snap }
  private var tint: Color { snap?.group.map { Color(hex: $0.color) } ?? Palette.violet }
  private var nowText: String { snap?.text("now", "Gather now") ?? "Gather now" }
  private var placeWord: String { snap?.text("place", "Meeting point") ?? "Meeting point" }

  private var tapLink: String {
    switch entry.state {
    case "group": return snap?.alert?.link ?? entry.current?.link ?? snap?.link ?? "itinerary"
    case "ended": return "memory"
    default: return "scan"
    }
  }

  // MARK: 未入團

  @ViewBuilder private var joinView: some View {
    let join = snap?.text("join", "Scan your leader's QR code to join") ?? "Scan your leader's QR code to join"
    switch family {
    case .accessoryInline:
      Label(join, systemImage: "qrcode.viewfinder")
    case .accessoryCircular:
      ZStack {
        AccessoryWidgetBackground()
        Image(systemName: "qrcode.viewfinder").font(.title2)
      }
    case .accessoryRectangular:
      HStack(spacing: 6) {
        Image(systemName: "qrcode.viewfinder").font(.title3)
        Text(join).font(.caption).lineLimit(3)
      }.frame(maxWidth: .infinity, alignment: .leading)
    default:
      VStack(alignment: .leading, spacing: 6) {
        appTitle
        Spacer(minLength: 0)
        Image(systemName: "qrcode.viewfinder").font(.system(size: family == .systemSmall ? 30 : 34)).foregroundStyle(Palette.violet)
        Text(join).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(3).minimumScaleFactor(0.8)
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  private var appTitle: some View {
    HStack(spacing: 4) {
      Image(systemName: "flag.fill").font(.caption).foregroundStyle(Palette.violet)
      Text(snap?.text("app", "TourChip") ?? "TourChip").font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
    }
  }

  // MARK: 解散後（回憶卡）

  @ViewBuilder private var endedView: some View {
    let thanks = snap?.text("ended", "Thanks for traveling together") ?? ""
    let memory = snap?.text("memory", "Trip memory card") ?? ""
    switch family {
    case .accessoryInline:
      Label(memory, systemImage: "sparkles")
    case .accessoryCircular:
      ZStack { AccessoryWidgetBackground(); Image(systemName: "sparkles").font(.title2) }
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 1) {
        Text(snap?.group?.name ?? "").font(.headline).lineLimit(1)
        Text(thanks).font(.caption).lineLimit(2)
      }.frame(maxWidth: .infinity, alignment: .leading)
    default:
      VStack(alignment: .leading, spacing: 6) {
        groupTitle
        Spacer(minLength: 0)
        Image(systemName: "sparkles").font(.title2).foregroundStyle(tint)
        Text(thanks).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(2).minimumScaleFactor(0.8)
        Text(memory).font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  private var groupTitle: some View {
    HStack(spacing: 4) {
      Image(systemName: "flag.fill").font(.caption).foregroundStyle(tint)
      Text(snap?.group?.name ?? "").font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
    }
  }

  // MARK: 在團裡

  @ViewBuilder private var groupView: some View {
    if let it = entry.current {
      switch family {
      case .accessoryInline: inline(it)
      case .accessoryCircular: circular(it)
      case .accessoryRectangular: rectangular(it)
      case .systemMedium: medium(it)
      default: small(it)
      }
    } else {
      noneView
    }
  }

  @ViewBuilder private var noneView: some View {
    let none = snap?.text("none", "No gather call right now") ?? ""
    switch family {
    case .accessoryInline: Label(none, systemImage: "flag")
    case .accessoryCircular: ZStack { AccessoryWidgetBackground(); Image(systemName: "flag").font(.title2) }
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 1) {
        Text(snap?.group?.name ?? "").font(.headline).lineLimit(1)
        Text(none).font(.caption).lineLimit(2)
        if let a = snap?.alert { Text(a.text).font(.caption.weight(.semibold)).lineLimit(1) }
      }.frame(maxWidth: .infinity, alignment: .leading)
    default:
      VStack(alignment: .leading, spacing: 6) {
        groupTitle
        Spacer(minLength: 0)
        if let a = snap?.alert { alertBadge(a) }
        Text(none).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(2)
        if let w = snap?.weather { weatherLine(w) }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  /// 「14:30 集合」＋（別天）日期＋（別的時區）城市
  private func timeLine(_ it: WidgetSnap.Item, size: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      if !it.day.isEmpty || !it.zone.isEmpty {
        Text([it.day, it.zone].filter { !$0.isEmpty }.joined(separator: " · "))
          .font(.caption2).foregroundStyle(Palette.muted).lineLimit(1)
      }
      Text(it.title).font(.system(size: size, weight: .bold)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.6)
    }
  }

  private func placeText(_ it: WidgetSnap.Item) -> some View {
    Text(it.place).font(.caption).foregroundStyle(Palette.ink.opacity(0.85)).lineLimit(1).privacySensitive()
  }

  private func statusLine(_ s: WidgetSnap.Status) -> some View {
    HStack(spacing: 4) {
      Circle().fill(Palette.tone(s.tone)).frame(width: 7, height: 7)
      Text(s.text).font(.caption2.weight(.semibold)).foregroundStyle(Palette.tone(s.tone)).lineLimit(1).minimumScaleFactor(0.7)
    }
  }

  private func alertBadge(_ a: WidgetSnap.Alert) -> some View {
    HStack(spacing: 4) {
      Image(systemName: "exclamationmark.triangle.fill")
      Text(a.text).lineLimit(1).minimumScaleFactor(0.7)
    }
    .font(.caption.weight(.bold)).foregroundStyle(Palette.night)
    .padding(.horizontal, 7).padding(.vertical, 3)
    .background(Capsule().fill(Palette.danger))
  }

  private func weatherLine(_ w: WidgetSnap.Weather) -> some View {
    HStack(spacing: 4) {
      Image(systemName: weatherSymbol(w.icon)).symbolRenderingMode(.multicolor)
      Text(w.text).lineLimit(1)
    }.font(.caption2).foregroundStyle(Palette.muted)
  }

  private func small(_ it: WidgetSnap.Item) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      groupTitle
      Spacer(minLength: 0)
      if let a = snap?.alert { alertBadge(a) }
      timeLine(it, size: 20)
      CountdownText(at: it.atDate, now: entry.date, nowText: nowText, size: 22).foregroundStyle(tint)
      placeText(it)
      if let s = it.status { statusLine(s) }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func medium(_ it: WidgetSnap.Item) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        groupTitle
        Spacer(minLength: 4)
        if let w = snap?.weather { weatherLine(w) }
      }
      if let a = snap?.alert { alertBadge(a) }
      HStack(alignment: .bottom) {
        VStack(alignment: .leading, spacing: 2) {
          timeLine(it, size: 22)
          placeText(it)
        }
        Spacer(minLength: 8)
        CountdownText(at: it.atDate, now: entry.date, nowText: nowText, size: 26)
          .foregroundStyle(tint).frame(maxWidth: 120, alignment: .trailing).multilineTextAlignment(.trailing)
      }
      Spacer(minLength: 0)
      let next = entry.upcoming.prefix(2)
      if !next.isEmpty {
        Divider().overlay(Palette.muted.opacity(0.3))
        HStack(spacing: 10) {
          ForEach(Array(next.enumerated()), id: \.offset) { _, n in
            HStack(spacing: 4) {
              Text(n.time).font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.ink)
              Text(n.place).font(.caption).foregroundStyle(Palette.muted).lineLimit(1).privacySensitive()
            }
          }
        }
      }
      if let s = it.status { statusLine(s) }
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func rectangular(_ it: WidgetSnap.Item) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 4) {
        Image(systemName: snap?.alert != nil ? "exclamationmark.triangle.fill" : "flag.fill")
        Text(it.title).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
        if !it.zone.isEmpty { Text(it.zone).font(.caption2).lineLimit(1) }
      }
      CountdownText(at: it.atDate, now: entry.date, nowText: nowText, size: 17)
      if let a = snap?.alert {
        Text(a.text).font(.caption.weight(.semibold)).lineLimit(1)
      } else if snap?.isStaff == true, let s = it.status {
        Text(s.text).font(.caption).lineLimit(1)
      } else {
        // 鎖住時遮住地點，解鎖後才顯示
        Text(it.place).font(.caption).lineLimit(1).privacySensitive()
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .widgetAccentable()
  }

  @ViewBuilder private func circular(_ it: WidgetSnap.Item) -> some View {
    if snap?.isStaff == true, let s = it.status, let r = s.ratio {
      Gauge(value: r) {
        Image(systemName: "flag.fill")
      } currentValueLabel: {
        Text(s.short ?? "").font(.system(size: 12, weight: .semibold)).minimumScaleFactor(0.5)
      }
      .gaugeStyle(.accessoryCircularCapacity)
    } else if it.atDate > entry.date {
      // 集合前 60 分鐘起，圓環跟著時間走
      ProgressView(timerInterval: it.atDate.addingTimeInterval(-3600)...it.atDate, countsDown: true) {
        Image(systemName: "flag.fill")
      } currentValueLabel: {
        Text(it.time).font(.system(size: 12, weight: .semibold)).minimumScaleFactor(0.5)
      }
      .progressViewStyle(.circular)
    } else {
      ZStack {
        AccessoryWidgetBackground()
        VStack(spacing: 0) {
          Image(systemName: "flag.fill").font(.caption)
          Text(it.time).font(.system(size: 12, weight: .semibold)).minimumScaleFactor(0.5)
        }
      }
    }
  }

  private func inline(_ it: WidgetSnap.Item) -> some View {
    Label(snap?.alert?.text ?? [it.title, it.zone].filter { !$0.isEmpty }.joined(separator: " "),
          systemImage: snap?.alert != nil ? "exclamationmark.triangle.fill" : "flag.fill")
  }

  // MARK: 骨架

  private var preview: some View {
    VStack(alignment: .leading, spacing: 6) {
      appTitle
      Spacer(minLength: 0)
      Text("14:30").font(.system(size: 22, weight: .bold)).foregroundStyle(Palette.ink)
      Text("00:23:41").font(.system(size: 20, weight: .semibold).monospacedDigit()).foregroundStyle(Palette.violet)
      Text("··········").font(.caption).foregroundStyle(Palette.muted)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .redacted(reason: .placeholder)
  }
}

// MARK: - Widget

struct NextGatherWidget: Widget {
  let kind = "NextGatherWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: GatherProvider()) { entry in
      NextGatherView(entry: entry)
        .containerBackground(for: .widget) {
          LinearGradient(colors: [Palette.night2, Palette.night], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
    .configurationDisplayName(Text("widget.name"))
    .description(Text("widget.desc"))
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
  }
}

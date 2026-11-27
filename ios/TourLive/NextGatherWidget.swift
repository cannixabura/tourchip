import AppIntents
import SwiftUI
import WidgetKit

// 主畫面／鎖定畫面的「下一個集合」小工具（規劃：docs/widget_plan.md）；共用的快照、樣式也在這裡。
// 資料由 App（lib/tour/tour_widget.dart）寫進 App Group：文字已經翻譯好、時間已經是集合點當地時間。
// 這裡不翻譯，只負責畫；倒數用系統的計時元件自己跑。只有按鈕（TourWidgets.swift 的 WidgetActionIntent）會連網。
// 隱私：快照裡沒有任何人的名字、房號、電話；集合地點、車牌、團號在鎖住時遮住（privacySensitive）。

let tourAppGroup = "group.com.softchip.tourchip"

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
    /// 團員還沒按收到的集合 id（小工具的「收到」按鈕）
    let ack: String?
    var atDate: Date { Date(timeIntervalSince1970: at / 1000) }
    var untilDate: Date { Date(timeIntervalSince1970: until / 1000) }
  }
  struct Alert: Decodable { let text: String; let link: String }
  struct Weather: Decodable { let icon: String; let text: String; let rain: String? }
  /// 按鈕用的憑證（伺服器簽章；只能按收到、我到了）
  struct Act: Decodable { let url: String; let uid: String; let code: String; let exp: Int64; let t: String }
  struct Roll: Decodable { let id: String }
  struct RollStaff: Decodable {
    let title: String
    let here: Int
    let total: Int
    let short: String
    let ratio: Double
    let line: String
    let detail: String
    let help: Int
    let missing: String?
  }
  struct Today: Decodable {
    struct Stop: Decodable {
      let at: Double
      let until: Double
      let time: String
      let place: String
      let sub: String
      var atDate: Date { Date(timeIntervalSince1970: at / 1000) }
      var untilDate: Date { Date(timeIntervalSince1970: until / 1000) }
    }
    struct Day: Decodable { let date: String; let stops: [Stop] }
    let days: [Day]
    let weather: Weather?
  }
  struct Ann: Decodable { let text: String; let at: Double }

  let v: Int
  let state: String // none | ended | group
  let role: String?
  let endsAt: Double?
  let group: Group?
  let items: [Item]?
  let alert: Alert?
  let weather: Weather?
  let link: String?
  let act: Act?
  let roll: Roll?
  let rollStaff: RollStaff?
  let today: Today?
  let ann: Ann?
  let bus: String?
  let t: [String: String]

  func text(_ k: String, _ fallback: String) -> String { t[k] ?? fallback }
  var isStaff: Bool { role == "staff" }

  static func load() -> WidgetSnap? {
    guard let raw = UserDefaults(suiteName: tourAppGroup)?.string(forKey: "snap"), let data = raw.data(using: .utf8) else { return nil }
    return try? JSONDecoder().decode(WidgetSnap.self, from: data)
  }
}

/// 按了按鈕之後先記下來（App 下次寫快照前，小工具就先顯示「已收到」或「沒送出」）
enum WidgetMarks {
  private static let key = "marks"
  static func set(_ mark: String) {
    let d = UserDefaults(suiteName: tourAppGroup)
    var all = d?.dictionary(forKey: key) as? [String: Double] ?? [:]
    let now = Date().timeIntervalSince1970
    all = all.filter { now - $0.value < 86400 }
    all[mark] = now
    d?.set(all, forKey: key)
  }
  /// within：多久之內的才算（秒）
  static func has(_ mark: String, within: Double = 86400) -> Bool {
    guard let at = (UserDefaults(suiteName: tourAppGroup)?.dictionary(forKey: key) as? [String: Double])?[mark] else { return false }
    return Date().timeIntervalSince1970 - at < within
  }
  static func done(_ op: String, _ id: String) -> Bool { has("done:\(op):\(id)") }
  static func failed(_ op: String, _ id: String) -> Bool { !done(op, id) && has("fail:\(op):\(id)", within: 600) }
}

// MARK: - Timeline（三個小工具共用）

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
    let snap = WidgetSnap.load()
    completion(GatherEntry(date: Date(), snap: snap, preview: context.isPreview && snap == nil))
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
    for day in snap?.today?.days ?? [] {
      for s in day.stops where s.untilDate > now { dates.insert(s.untilDate) }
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

extension Color {
  init(hex: Int) {
    self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
  }
}

enum Palette {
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
  static var background: some View {
    LinearGradient(colors: [night2, night], startPoint: .topLeading, endPoint: .bottomTrailing)
  }
}

func tourURL(_ link: String?) -> URL? { URL(string: "tourchip://widget/\(link ?? "home")?homeWidget") }

func weatherSymbol(_ icon: String) -> String {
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
struct CountdownText: View {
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

struct GroupTitle: View {
  let snap: WidgetSnap?
  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: "flag.fill").font(.caption).foregroundStyle(snap?.group.map { Color(hex: $0.color) } ?? Palette.violet)
      Text(snap?.group?.name ?? snap?.text("app", "TourChip") ?? "TourChip").font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
    }
  }
}

struct AlertBadge: View {
  let text: String
  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: "exclamationmark.triangle.fill")
      Text(text).lineLimit(1).minimumScaleFactor(0.7)
    }
    .font(.caption.weight(.bold)).foregroundStyle(Palette.night)
    .padding(.horizontal, 7).padding(.vertical, 3)
    .background(Capsule().fill(Palette.danger))
  }
}

struct WeatherLine: View {
  let w: WidgetSnap.Weather
  var rain = false
  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: weatherSymbol(w.icon)).symbolRenderingMode(.multicolor)
      Text(rain && w.rain != nil ? "\(w.text)  \(w.rain!)" : w.text).lineLimit(1)
    }.font(.caption2).foregroundStyle(Palette.muted)
  }
}

/// 團員的按鈕：領隊在點名 →「我到了」；集合還沒收到 →「收到」。按了先顯示結果，App 下次更新再對齊伺服器。
struct MemberAction: View {
  let snap: WidgetSnap
  let item: WidgetSnap.Item?
  let tint: Color
  var compact = false

  var body: some View {
    if snap.isStaff || snap.act == nil {
      EmptyView()
    } else if let r = snap.roll {
      button(op: "here", id: r.id, label: snap.text("here", "I'm here"), done: snap.text("answered", "Answered"))
    } else if let it = item, let id = it.ack, it.untilDate > Date() {
      button(op: "ack", id: id, label: snap.text("ack", "Got it"), done: snap.text("acked", "Got it"))
    }
  }

  @ViewBuilder private func button(op: String, id: String, label: String, done: String) -> some View {
    if WidgetMarks.done(op, id) {
      HStack(spacing: 4) {
        Circle().fill(Palette.ok).frame(width: 7, height: 7)
        Text(done).font(.caption2.weight(.semibold)).foregroundStyle(Palette.ok).lineLimit(1)
      }
    } else {
      VStack(alignment: .leading, spacing: 2) {
        Button(intent: WidgetActionIntent(op: op, id: id)) {
          Label(label, systemImage: op == "here" ? "hand.raised.fill" : "checkmark")
            .font((compact ? Font.caption : Font.subheadline).weight(.bold))
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: compact ? .infinity : nil)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint)
        if WidgetMarks.failed(op, id) {
          Text(snap.text("retry", "Not sent. Open the app and try again.")).font(.caption2).foregroundStyle(Palette.warn).lineLimit(1).minimumScaleFactor(0.6)
        }
      }
    }
  }
}

/// 未入團、解散後：三個小工具共用
struct IdleView: View {
  @Environment(\.widgetFamily) private var family
  let snap: WidgetSnap?
  let state: String

  var body: some View {
    if state == "ended" { ended } else { join }
  }

  private var tint: Color { snap?.group.map { Color(hex: $0.color) } ?? Palette.violet }

  @ViewBuilder private var join: some View {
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
        GroupTitle(snap: snap)
        Spacer(minLength: 0)
        Image(systemName: "qrcode.viewfinder").font(.system(size: family == .systemSmall ? 30 : 34)).foregroundStyle(Palette.violet)
        Text(join).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(3).minimumScaleFactor(0.8)
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  @ViewBuilder private var ended: some View {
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
        GroupTitle(snap: snap)
        Spacer(minLength: 0)
        Image(systemName: "sparkles").font(.title2).foregroundStyle(tint)
        Text(thanks).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(2).minimumScaleFactor(0.8)
        Text(memory).font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }
}

/// 還沒有資料時的骨架
struct PreviewSkeleton: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      GroupTitle(snap: nil)
      Spacer(minLength: 0)
      Text("14:30").font(.system(size: 22, weight: .bold)).foregroundStyle(Palette.ink)
      Text("00:23:41").font(.system(size: 20, weight: .semibold).monospacedDigit()).foregroundStyle(Palette.violet)
      Text("··········").font(.caption).foregroundStyle(Palette.muted)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .redacted(reason: .placeholder)
  }
}

// MARK: - 「下一個集合」畫面

struct NextGatherView: View {
  @Environment(\.widgetFamily) private var family
  let entry: GatherEntry

  var body: some View {
    Group {
      if entry.preview {
        PreviewSkeleton()
      } else if entry.state == "group" {
        groupView
      } else {
        IdleView(snap: snap, state: entry.state)
      }
    }
    .widgetURL(tourURL(tapLink))
  }

  private var snap: WidgetSnap? { entry.snap }
  private var tint: Color { snap?.group.map { Color(hex: $0.color) } ?? Palette.violet }
  private var nowText: String { snap?.text("now", "Gather now") ?? "Gather now" }

  private var tapLink: String {
    switch entry.state {
    case "group":
      if snap?.roll != nil { return "roll" }
      return snap?.alert?.link ?? entry.current?.link ?? snap?.link ?? "itinerary"
    case "ended": return "memory"
    default: return "scan"
    }
  }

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
    case .accessoryInline: Label(snap?.alert?.text ?? none, systemImage: "flag")
    case .accessoryCircular: ZStack { AccessoryWidgetBackground(); Image(systemName: "flag").font(.title2) }
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 1) {
        Text(snap?.group?.name ?? "").font(.headline).lineLimit(1)
        Text(none).font(.caption).lineLimit(2)
        if let a = snap?.alert { Text(a.text).font(.caption.weight(.semibold)).lineLimit(1) }
      }.frame(maxWidth: .infinity, alignment: .leading)
    default:
      VStack(alignment: .leading, spacing: 6) {
        GroupTitle(snap: snap)
        Spacer(minLength: 0)
        if let a = snap?.alert { AlertBadge(text: a.text) }
        if snap?.roll != nil, let s = snap {
          Text(s.text("rolling", "Roll call")).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(1)
          MemberAction(snap: s, item: nil, tint: tint, compact: family == .systemSmall)
        } else {
          Text(none).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(2)
        }
        if let w = snap?.weather { WeatherLine(w: w) }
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

  /// 有按鈕就顯示按鈕，沒有就顯示狀態
  @ViewBuilder private func footer(_ it: WidgetSnap.Item, compact: Bool) -> some View {
    if let s = snap, !s.isStaff, s.act != nil, s.roll != nil || it.ack != nil {
      MemberAction(snap: s, item: it, tint: tint, compact: compact)
    } else if let s = it.status {
      statusLine(s)
    }
  }

  private func small(_ it: WidgetSnap.Item) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      GroupTitle(snap: snap)
      Spacer(minLength: 0)
      if let a = snap?.alert { AlertBadge(text: a.text) }
      timeLine(it, size: 20)
      CountdownText(at: it.atDate, now: entry.date, nowText: nowText, size: 22).foregroundStyle(tint)
      placeText(it)
      footer(it, compact: true)
    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func medium(_ it: WidgetSnap.Item) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        GroupTitle(snap: snap)
        Spacer(minLength: 4)
        if let a = snap?.ann { Label(a.text, systemImage: "megaphone.fill").font(.caption2).foregroundStyle(Palette.warn).lineLimit(1) }
        else if let w = snap?.weather { WeatherLine(w: w) }
      }
      if let a = snap?.alert { AlertBadge(text: a.text) }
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
      footer(it, compact: false)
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
}

// MARK: - Widget

struct NextGatherWidget: Widget {
  let kind = "NextGatherWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: GatherProvider()) { entry in
      NextGatherView(entry: entry)
        .containerBackground(for: .widget) { Palette.background }
    }
    .configurationDisplayName(Text("widget.gather.name"))
    .description(Text("widget.gather.desc"))
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
  }
}

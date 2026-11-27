import AppIntents
import SwiftUI
import WidgetKit

// 第二版、第三版的小工具（規劃：docs/widget_plan.md）：
// - 「今天行程」TodayWidget（大尺寸）：今天（或明天）的集合點、天氣、我的車、新公告
// - 「點名狀態」RollWidget（領隊用）：點名人數、需要幫忙、還沒回答的團號（鎖住時遮住）
// - 小工具按鈕 WidgetActionIntent：團員按「收到」「我到了」，用伺服器簽章的憑證直接呼叫（小工具沒有 Firebase 登入）
// - 控制中心（iOS 18）：「我迷路了」「集合」只打開 App 的畫面，不會直接送出

// MARK: - 按鈕：收到、我到了

struct WidgetActionIntent: AppIntent {
  static var title: LocalizedStringResource = "TourChip"
  static var isDiscoverable = false

  @Parameter(title: "op") var op: String
  @Parameter(title: "id") var id: String

  init() {}
  init(op: String, id: String) {
    self.op = op
    self.id = id
  }

  func perform() async throws -> some IntentResult {
    var ok = false
    if let act = WidgetSnap.load()?.act, let url = URL(string: act.url) {
      var req = URLRequest(url: url)
      req.httpMethod = "POST"
      req.timeoutInterval = 15
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
      req.httpBody = try? JSONSerialization.data(withJSONObject: [
        "action": "widget", "op": op, "id": id, "uid": act.uid, "code": act.code, "exp": act.exp, "t": act.t,
      ])
      if let (data, resp) = try? await URLSession.shared.data(for: req),
         (resp as? HTTPURLResponse)?.statusCode == 200,
         let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
         j["success"] as? Bool == true {
        ok = true
      }
    }
    WidgetMarks.set("\(ok ? "done" : "fail"):\(op):\(id)")
    WidgetCenter.shared.reloadAllTimelines()
    return .result()
  }
}

// MARK: - 今天行程

struct TodayView: View {
  let entry: GatherEntry

  private var snap: WidgetSnap? { entry.snap }
  private var tint: Color { snap?.group.map { Color(hex: $0.color) } ?? Palette.violet }

  /// 今天還有沒過的集合點就顯示今天；今天都過了（或沒有）而明天有，就顯示明天
  private var day: WidgetSnap.Today.Day? {
    guard let days = snap?.today?.days, let first = days.first else { return nil }
    if first.stops.contains(where: { $0.untilDate > entry.date }) { return first }
    if days.count > 1, !days[1].stops.isEmpty { return days[1] }
    return first
  }

  var body: some View {
    Group {
      if entry.preview {
        PreviewSkeleton()
      } else if entry.state == "group", let s = snap {
        content(s)
      } else {
        IdleView(snap: snap, state: entry.state)
      }
    }
    .widgetURL(tourURL(entry.state == "group" ? (snap?.roll != nil ? "roll" : "itinerary") : entry.state == "ended" ? "memory" : "scan"))
  }

  private func content(_ s: WidgetSnap) -> some View {
    let d = day
    let next = d?.stops.first { $0.untilDate > entry.date }
    return VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline) {
        GroupTitle(snap: s)
        Spacer(minLength: 6)
        if let w = s.today?.weather { WeatherLine(w: w, rain: true) }
      }
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(s.text("today", "Today's plan")).font(.headline).foregroundStyle(Palette.ink)
        if let d { Text(d.date).font(.subheadline).foregroundStyle(Palette.muted) }
      }
      if let a = s.alert { AlertBadge(text: a.text) }
      if s.roll != nil {
        HStack {
          Text(s.text("rolling", "Roll call")).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
          Spacer()
          MemberAction(snap: s, item: nil, tint: tint)
        }
      } else if let it = entry.current, it.kind == "call", let st = it.status ?? (it.ack != nil ? WidgetSnap.Status(text: "", tone: nil, short: nil, ratio: nil) : nil) {
        // 進行中的集合：團員可以直接按收到；領隊看人數
        HStack {
          VStack(alignment: .leading, spacing: 0) {
            Text(it.title).font(.subheadline.weight(.bold)).foregroundStyle(Palette.ink)
            if !st.text.isEmpty { Text(st.text).font(.caption2).foregroundStyle(Palette.tone(st.tone)).lineLimit(1) }
          }
          Spacer()
          MemberAction(snap: s, item: it, tint: tint)
        }
      }
      if let d, !d.stops.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          ForEach(Array(d.stops.prefix(6).enumerated()), id: \.offset) { _, stop in
            row(stop, isNext: next.map { $0.at == stop.at } ?? false)
          }
        }
      } else {
        Text(s.text("noToday", "No meeting points today")).font(.subheadline).foregroundStyle(Palette.muted)
      }
      Spacer(minLength: 0)
      HStack(spacing: 10) {
        if let b = s.bus {
          Label(b, systemImage: "bus.fill").font(.caption).foregroundStyle(Palette.muted).lineLimit(1).privacySensitive()
        }
        Spacer(minLength: 0)
        if let a = s.ann {
          Label(a.text, systemImage: "megaphone.fill").font(.caption).foregroundStyle(Palette.warn).lineLimit(1)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private func row(_ stop: WidgetSnap.Today.Stop, isNext: Bool) -> some View {
    let passed = stop.untilDate <= entry.date
    return HStack(spacing: 8) {
      Text(stop.time).font(.subheadline.weight(.semibold).monospacedDigit())
        .foregroundStyle(passed ? Palette.muted : Palette.ink).frame(width: 52, alignment: .leading)
      VStack(alignment: .leading, spacing: 0) {
        Text(stop.place).font(.subheadline).foregroundStyle(passed ? Palette.muted : Palette.ink).lineLimit(1).privacySensitive()
        if !stop.sub.isEmpty { Text(stop.sub).font(.caption2).foregroundStyle(Palette.muted).lineLimit(1) }
      }
      Spacer(minLength: 4)
      if passed {
        Image(systemName: "checkmark").font(.caption).foregroundStyle(Palette.muted)
      } else if isNext {
        CountdownText(at: stop.atDate, now: entry.date, nowText: snap?.text("now", "Gather now") ?? "", size: 16)
          .foregroundStyle(tint).frame(maxWidth: 90, alignment: .trailing).multilineTextAlignment(.trailing)
      }
    }
    .padding(.vertical, isNext ? 6 : 0)
    .padding(.horizontal, isNext ? 8 : 0)
    .background(isNext ? RoundedRectangle(cornerRadius: 10).fill(tint.opacity(0.18)) : nil)
  }
}

struct TodayWidget: Widget {
  let kind = "TodayWidget"
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: GatherProvider()) { entry in
      TodayView(entry: entry).containerBackground(for: .widget) { Palette.background }
    }
    .configurationDisplayName(Text("widget.today.name"))
    .description(Text("widget.today.desc"))
    .supportedFamilies([.systemLarge])
  }
}

// MARK: - 點名狀態（領隊）

struct RollView: View {
  @Environment(\.widgetFamily) private var family
  let entry: GatherEntry

  private var snap: WidgetSnap? { entry.snap }
  private var tint: Color { snap?.group.map { Color(hex: $0.color) } ?? Palette.violet }

  var body: some View {
    Group {
      if entry.preview {
        PreviewSkeleton()
      } else if entry.state == "group", let s = snap {
        if s.isStaff { staff(s) } else { memberOnly(s) }
      } else {
        IdleView(snap: snap, state: entry.state)
      }
    }
    .widgetURL(tourURL(entry.state != "group" ? (entry.state == "ended" ? "memory" : "scan") : snap?.alert?.link ?? (snap?.rollStaff != nil ? "roll" : "gather")))
  }

  /// 團員放了這個小工具：說明是給領隊用的
  @ViewBuilder private func memberOnly(_ s: WidgetSnap) -> some View {
    let text = s.text("staffOnly", "This widget is for leaders")
    switch family {
    case .accessoryCircular: ZStack { AccessoryWidgetBackground(); Image(systemName: "checklist").font(.title2) }
    case .accessoryRectangular: Text(text).font(.caption).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
    default:
      VStack(alignment: .leading, spacing: 6) {
        GroupTitle(snap: s)
        Spacer(minLength: 0)
        Image(systemName: "checklist").font(.title2).foregroundStyle(tint)
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(2)
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }

  /// 沒有點名時：有集合就顯示集合人數
  private var callItem: WidgetSnap.Item? { entry.current.flatMap { $0.kind == "call" ? $0 : nil } }

  @ViewBuilder private func staff(_ s: WidgetSnap) -> some View {
    let r = s.rollStaff
    switch family {
    case .accessoryCircular:
      let ratio = r?.ratio ?? callItem?.status?.ratio ?? 0
      let short = r?.short ?? callItem?.status?.short ?? "–"
      Gauge(value: ratio) { Image(systemName: "checklist") } currentValueLabel: {
        Text(short).font(.system(size: 12, weight: .semibold)).minimumScaleFactor(0.5)
      }.gaugeStyle(.accessoryCircularCapacity)
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 0) {
        Label(r?.title ?? callItem?.title ?? s.text("roll", "Roll call"), systemImage: s.alert != nil ? "exclamationmark.triangle.fill" : "checklist")
          .font(.headline).lineLimit(1)
        Text(r?.line ?? callItem?.status?.text ?? s.text("noRoll", "No roll call right now")).font(.caption).lineLimit(1)
        if let a = s.alert { Text(a.text).font(.caption.weight(.semibold)).lineLimit(1) }
        else if let d = r?.detail, !d.isEmpty { Text(d).font(.caption).lineLimit(1) }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .widgetAccentable()
    default:
      VStack(alignment: .leading, spacing: 4) {
        GroupTitle(snap: s)
        // 需要幫忙已經寫在點名的人數下面，不重複顯示
        if let a = s.alert, !(r != nil && a.link == "roll") { AlertBadge(text: a.text) }
        Spacer(minLength: 0)
        if let r {
          Text(r.title).font(.caption.weight(.semibold)).foregroundStyle(Palette.muted).lineLimit(1)
          Text(r.line).font(.system(size: family == .systemSmall ? 22 : 26, weight: .bold)).foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.6)
          ProgressView(value: r.ratio).tint(r.help > 0 ? Palette.danger : tint)
          if !r.detail.isEmpty {
            Text(r.detail).font(.caption2.weight(.semibold)).foregroundStyle(r.help > 0 ? Palette.danger : Palette.warn).lineLimit(1)
          }
          if family == .systemMedium, let m = r.missing {
            Text(m).font(.caption2).foregroundStyle(Palette.muted).lineLimit(2).privacySensitive()
          }
        } else if let c = callItem {
          Text(c.title).font(.headline).foregroundStyle(Palette.ink).lineLimit(1)
          if let st = c.status {
            Text(st.text).font(.caption).foregroundStyle(Palette.muted).lineLimit(2)
            ProgressView(value: st.ratio ?? 0).tint(tint)
          }
        } else {
          Text(s.text("noRoll", "No roll call right now")).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(2)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }
}

struct RollWidget: Widget {
  let kind = "RollWidget"
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: GatherProvider()) { entry in
      RollView(entry: entry).containerBackground(for: .widget) { Palette.background }
    }
    .configurationDisplayName(Text("widget.roll.name"))
    .description(Text("widget.roll.desc"))
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
  }
}

// MARK: - 控制中心（iOS 18）：只打開 App 的畫面

struct OpenTourIntent: AppIntent {
  static var title: LocalizedStringResource = "TourChip"
  static var isDiscoverable = false

  @Parameter(title: "target") var target: String

  init() {}
  init(target: String) { self.target = target }

  func perform() async throws -> some IntentResult & OpensIntent {
    .result(opensIntent: OpenURLIntent(tourURL(target)!))
  }
}

/// 「我迷路了」：打開 App 的確認畫面（不會在口袋裡誤觸就送出位置）
struct LostControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: "com.softchip.tourchip.LostControl") {
      ControlWidgetButton(action: OpenTourIntent(target: "lost")) {
        Label { Text("widget.lost.name") } icon: { Image(systemName: "figure.wave") }
      }
    }
    .displayName("widget.lost.name")
  }
}

/// 「集合」：領隊打開發集合，團員打開集合卡
struct GatherControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: "com.softchip.tourchip.GatherControl") {
      ControlWidgetButton(action: OpenTourIntent(target: "call")) {
        Label { Text("widget.call.name") } icon: { Image(systemName: "flag.fill") }
      }
    }
    .displayName("widget.call.name")
  }
}

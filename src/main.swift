import AppKit
import SwiftUI

let fm = FileManager.default
let res = Bundle.main.resourceURL!
let root = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Rime")
let db = root.appendingPathComponent("buci.tsv")
func file(_ u: URL) throws -> String { try String(contentsOf: u, encoding: .utf8) }
let codes = Dictionary(
  uniqueKeysWithValues: (try! file(res.appendingPathComponent("codes.tsv"))).split(separator: "\n")
    .map { line -> (String, String) in
      let a = line.components(separatedBy: "\t")
      return (a[0], a[1])
    })
func normalize(_ s: String) -> String {
  s.lowercased().replacingOccurrences(of: "ü", with: "v").folding(
    options: .diacriticInsensitive, locale: Locale(identifier: "zh_CN")
  ).split(whereSeparator: { $0.isWhitespace || $0 == "'" }).joined(separator: " ")
}
let places = Dictionary(
  (try! file(res.appendingPathComponent("geo.tsv"))).split(separator: "\n").map {
    l -> (String, String) in
    let a = l.components(separatedBy: "\t")
    return (a[0], a[1])
  }, uniquingKeysWith: { a, _ in a })
func guess(_ w: String) -> String {
  places[w]
    ?? normalize(
      (w.applyingTransform(.mandarinToLatin, reverse: false) ?? "").replacingOccurrences(
        of: "[ǖǘǚǜ]", with: "v", options: .regularExpression))
}
func fail(_ s: String) -> NSError {
  NSError(domain: "BuCi", code: 1, userInfo: [NSLocalizedDescriptionKey: s])
}
let names = ["double_pinyin_flypy", "luna_pinyin_simp", "wanxiang"]
let patch = "  \"engine/translators/@before 1\": \"lua_translator@*buci\""
func setup(_ base: URL, _ content: String, _ original: String) throws -> Bool {
  let path = base.appendingPathComponent("buci.tsv")
  func read(_ u: URL) throws -> String { fm.fileExists(atPath: u.path) ? try file(u) : "" }
  guard try read(path) == original else { throw fail("词表已在外部更改，请重新打开补词。") }
  var edits = [(URL, String, String)]()
  for n in names {
    let u = base.appendingPathComponent(n + ".custom.yaml")
    let old = try read(u)
    if old.contains(patch) { continue }
    guard
      (old.isEmpty || old.hasPrefix("patch:\n")) && !old.contains("engine/translators")
        && !old.contains("\n...")
    else { throw fail("请检查 " + n + ".custom.yaml，已有自定义翻译器或特殊格式。") }
    edits.append((u, old, (old.isEmpty ? "patch:\n" : old) + "\n" + patch + "\n"))
  }
  for (src, dst) in [("buci.lua", "lua/buci.lua"), ("geo.tsv", "buci_geo.tsv")] {
    let u = base.appendingPathComponent(dst)
    let old = try read(u)
    let new = try file(res.appendingPathComponent(src))
    if old != new {
      guard old.isEmpty else { throw fail(dst + " 已存在，未覆盖。") }
      edits.insert((u, old, new), at: 0)
    }
  }
  let install = !edits.isEmpty
  if install {
    let backup = base.deletingLastPathComponent().appendingPathComponent(
      "Rime-补词备份-" + UUID().uuidString.prefix(8))
    try fm.createDirectory(at: backup, withIntermediateDirectories: true)
    for (u, old, _) in edits where !old.isEmpty {
      try fm.copyItem(at: u, to: backup.appendingPathComponent(u.lastPathComponent))
    }
    try fm.createDirectory(
      at: base.appendingPathComponent("lua"), withIntermediateDirectories: true)
  }
  edits.append((path, original, content))
  var done = [(URL, String)]()
  do {
    for (u, old, new) in edits {
      guard try read(u) == old else { throw fail("配置已变化，请重试。") }
      try new.write(to: u, atomically: true, encoding: .utf8)
      done.append((u, old))
    }
  } catch {
    for (u, old) in done.reversed() {
      if old.isEmpty {
        try? fm.removeItem(at: u)
      } else {
        try? old.write(to: u, atomically: true, encoding: .utf8)
      }
    }
    throw error
  }
  return install
}
func reload() throws {
  let p = Process()
  p.executableURL = URL(
    fileURLWithPath: "/Library/Input Methods/Squirrel.app/Contents/MacOS/Squirrel")
  p.arguments = ["--reload"]
  try p.run()
}
struct Panel: View {
  @State var original = (try? file(db)) ?? ""
  @State var word = ""
  @State var py = ""
  @State var filter = ""
  @State var msg = ""
  @State var err = false
  @FocusState var focus: Bool
  var geo: Bool { original.hasPrefix("#geo=1") }
  var rows: [String] { original.components(separatedBy: "\n").filter { $0.contains("\t") } }
  var w: String { word.trimmingCharacters(in: .whitespacesAndNewlines) }
  var p: String { normalize(py) }
  var fly: String {
    let a = p.split(separator: " ").compactMap { codes[String($0)] }
    return a.count == w.count && a.count == p.split(separator: " ").count ? a.joined() : ""
  }
  func report(_ text: String, _ error: Bool = false) {
    err = error
    msg = text
  }
  func save(_ lines: [String], _ enabled: Bool, _ note: String) -> Bool {
    let data = ([enabled ? "#geo=1" : "#geo=0"] + lines).joined(separator: "\n") + "\n"
    do {
      let install = try setup(root, data, original)
      original = data
      if install {
        do {
          try reload()
          report("已保存并请求首次部署。若未生效，请在鼠须管菜单选择「重新部署」。")
        } catch { report("已保存，请在鼠须管菜单选择「重新部署」。", true) }
      } else {
        report(note)
      }
      return true
    } catch {
      report(error.localizedDescription, true)
      return false
    }
  }
  func add() {
    guard !fly.isEmpty, w.range(of: "^[\\p{Han}]+$", options: .regularExpression) != nil else {
      report("请输入汉字，每个字对应一个全拼音节，用空格分开。", true)
      return
    }
    let s = w + "\t" + p + "\t" + fly
    let note = "已加入「" + w + "」  ·  " + fly
    if save([s] + rows.filter { $0 != s }, geo, note) {
      word = ""
      py = ""
      filter = ""
      focus = true
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Image(systemName: "text.badge.plus").font(.title).foregroundStyle(.teal)
        Text("补词").font(.title.bold())
        Spacer()
        Text("小鹤双拼  ·  万象  ·  朙月拼音").foregroundStyle(.secondary)
      }
      VStack(alignment: .leading, spacing: 9) {
        TextField("输入要添加的词语", text: $word).font(.title3).focused($focus).onChange(of: word) {
          _, v in py = guess(v.trimmingCharacters(in: .whitespacesAndNewlines))
        }.onSubmit(add)
        HStack {
          TextField("全拼，音节间留空格", text: $py).onSubmit(add)
          Text(fly.isEmpty ? "小鹤双拼" : fly).font(.system(.body, design: .monospaced))
            .foregroundStyle(.secondary).textSelection(.enabled)
        }
        HStack {
          Text("多音字可直接修改全拼，ü 用 v 表示").font(.caption).foregroundStyle(.secondary)
          Spacer()
          Button("添加词语", action: add).buttonStyle(.borderedProminent).disabled(w.isEmpty)
        }
      }.textFieldStyle(.roundedBorder).controlSize(.large)
      Divider()
      HStack {
        Text("个人词表  ·  " + String(rows.count)).bold()
        Spacer()
        TextField("搜索词语或拼音", text: $filter).frame(width: 180).textFieldStyle(.roundedBorder)
      }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 8) {
          if rows.isEmpty {
            Text("添加后，词语和对应的双拼码会显示在这里。").foregroundStyle(.secondary).padding(.vertical, 15)
          }
          ForEach(rows.filter { filter.isEmpty || $0.contains(filter) }, id: \.self) { line in
            let a = line.components(separatedBy: "\t")
            if a.count == 3 {
              HStack {
                Text(a[0]).bold()
                Text(a[1]).foregroundStyle(.secondary)
                Spacer()
                Text(a[2]).monospaced()
                Button {
                  _ = save(rows.filter { $0 != line }, geo, "已从个人词表移除「" + a[0] + "」")
                } label: {
                  Image(systemName: "minus.circle")
                }.buttonStyle(.plain).help("移除这个读音")
              }.textSelection(.enabled)
            }
          }
        }
      }.frame(minHeight: 108)
      Divider()
      Toggle(
        "北京、广州、佛山地名（2,721 条）",
        isOn: Binding(get: { geo }, set: { v in _ = save(rows, v, v ? "已启用地名词表" : "已停用地名词表") })
      ).toggleStyle(.switch)
      Text(
        msg.isEmpty ? (original.isEmpty ? "首次添加或启用地名时会备份配置并请求重新部署。" : "按当前方案输入完整双拼码或全拼即可选词。") : msg
      ).font(.callout).foregroundColor(err ? .red : .secondary).frame(
        minHeight: 34, alignment: .leading)
      HStack {
        Button("放到桌面") {
          do {
            let target = fm.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/补词.app")
            if !fm.fileExists(atPath: target.path) {
              try fm.copyItem(at: Bundle.main.bundleURL, to: target)
              report("已将补词复制到桌面。")
            } else {
              report("桌面上已有补词.app，未覆盖。")
            }
          } catch { report(error.localizedDescription, true) }
        }
        Spacer()
        Button("重新部署") {
          do {
            try reload()
            report("已请求鼠须管重新部署。")
          } catch { report(error.localizedDescription, true) }
        }
      }
    }.padding(22).frame(minWidth: 490, idealWidth: 520, minHeight: 540, idealHeight: 560).onAppear {
      focus = true
      NSApp.activate(ignoringOtherApps: true)
    }
  }
}
final class Delegate: NSObject, NSApplicationDelegate {
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
@main struct BuCi: App {
  @NSApplicationDelegateAdaptor(Delegate.self) var delegate
  var body: some Scene { Window("补词", id: "main") { Panel() }.windowResizability(.contentMinSize) }
}

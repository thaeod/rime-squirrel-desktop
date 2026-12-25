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
func reload() throws {
  let p = Process()
  p.executableURL = URL(
    fileURLWithPath: "/Library/Input Methods/Squirrel.app/Contents/MacOS/Squirrel")
  p.arguments = ["--reload"]
  try p.run()
}
func fail(_ text: String) -> Error {
  NSError(domain: "BuCi", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
}
let lib = root.appendingPathComponent("buci_library.tsv")
let lua = root.appendingPathComponent("lua/buci.lua")
let sources = [
  "全部词库", "自动学习 · 朙月", "自动学习 · 万象", "学术词汇", "万象地名", "万象基础", "朙月拼音", "万象字表", "兼容读音", "常见错音", "名人",
  "艺人",
]
let cities = ["北京", "广州", "佛山"]
let batch = 300
let sep = "\t"
typealias Entry = [String]
func lines(_ text: String) -> [Entry] {
  text.split(separator: "\n").map { $0.components(separatedBy: sep) }
}
func exportLearning(_ name: String, _ index: Int32) throws -> Int32 {
  let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try fm.createDirectory(
    at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 448])
  defer { try? fm.removeItem(at: dir) }
  let f = name + ".userdb"
  try fm.copyItem(at: root.appendingPathComponent(f), to: dir.appendingPathComponent(f))
  let t = dir.appendingPathComponent("snapshot.txt")
  let p = Process()
  p.executableURL = URL(
    fileURLWithPath: "/Library/Input Methods/Squirrel.app/Contents/MacOS/rime_dict_manager")
  p.currentDirectoryURL = dir
  p.arguments = ["-e", name, t.path]
  p.standardOutput = FileHandle.nullDevice
  try p.run()
  p.waitUntilExit()
  guard p.terminationStatus == 0 else { throw fail(name) }
  return loadSource(t.path, index, 0)
}
func loadBase() -> [String] {
  initIndex(res.appendingPathComponent("codes.tsv").path)
  var skipped = [String]()
  for (i, n) in ["luna_pinyin", "wanxiang"].enumerated() {
    if ((try? exportLearning(n, Int32(i + 1))) ?? -1) < 0 { skipped.append(sources[i + 1]) }
  }
  for (i, n) in [
    "academic", "diming", "jichu", "luna", "zi", "duoyin", "cuoyin", "mingren", "yiren",
  ].enumerated() {
    let path =
      n == "luna"
      ? "/Library/Input Methods/Squirrel.app/Contents/SharedSupport/luna_pinyin.dict.yaml"
      : root.appendingPathComponent("dicts/" + n + ".dict.yaml").path
    if loadSource(path, Int32(i + 3), 1) < 0 { skipped.append(sources[i + 3]) }
  }
  freezeBase()
  return skipped
}
final class Store {
  var raw = "", old = "", oldGeo = "", items = [Entry]()
  var body: String { items.map { $0.joined(separator: sep) }.joined(separator: "\n") + "\n" }
  func read() throws {
    if fm.fileExists(atPath: lib.path) {
      raw = try file(lib)
      items = Array(lines(raw).dropFirst())
      guard raw.hasPrefix("#BuCi2 "), items.allSatisfy({ $0.count == 7 }) else {
        throw fail("个人词表格式异常，未修改。")
      }
      return
    }
    old = try file(db)
    oldGeo = try file(root.appendingPathComponent("buci_geo.tsv"))
    let names = Dictionary(
      lines(try file(res.appendingPathComponent("cities.tsv"))).map { ($0[0], $0[1]) },
      uniquingKeysWith: { a, _ in a })
    let personal = lines(old).dropFirst()
    let geo = lines(oldGeo)
    guard old.hasPrefix("#geo="), personal.allSatisfy({ $0.count == 3 }),
      geo.allSatisfy({ $0.count == 3 })
    else { throw fail("旧版词表格式有变化。") }
    items =
      personal.map { $0 + ["手动添加", "90", "0", "0"] }
      + geo.map { $0 + [names[$0[0]] ?? "地名", "1", "0", old.hasPrefix("#geo=0") ? "1" : "0"] }
  }
  func write() throws -> Bool {
    let fresh = try file(res.appendingPathComponent("buci.lua"))
    let current = try file(lua)
    let legacy = try file(res.appendingPathComponent("legacy.lua"))
    guard current == legacy || current == fresh else { throw fail("本机补词插件已有其他更改，未覆盖。") }
    let initial = raw.isEmpty
    if initial {
      guard !fm.fileExists(atPath: lib.path), try file(db) == old,
        try file(root.appendingPathComponent("buci_geo.tsv")) == oldGeo
      else { throw fail("词表有变化，请重新打开应用。") }
      let backup = root.deletingLastPathComponent().appendingPathComponent(
        "Rime-补词升级-" + UUID().uuidString.prefix(8))
      try fm.createDirectory(at: backup, withIntermediateDirectories: true)
      for f in [lua, db, root.appendingPathComponent("buci_geo.tsv")] {
        try fm.copyItem(at: f, to: backup.appendingPathComponent(f.lastPathComponent))
      }
    } else if try file(lib) != raw {
      throw fail("词表有外部修改，请重新打开应用。")
    }
    let data = "#BuCi2 " + UUID().uuidString + "\n" + body
    try data.write(to: lib, atomically: true, encoding: .utf8)
    do { if current != fresh { try fresh.write(to: lua, atomically: true, encoding: .utf8) } } catch
    {
      if initial {
        try? fm.removeItem(at: lib)
      } else {
        try? raw.write(to: lib, atomically: true, encoding: .utf8)
      }
      throw error
    }
    raw = data
    return current != fresh || initial
  }
}
struct Draft: Identifiable {
  let id = UUID()
  var index: Int = -1
  var word = "", pin = "", category = "手动添加", weight = "90"
}
final class Model: ObservableObject {
  let store = Store(), queue = DispatchQueue(label: "buci.index", qos: .userInitiated)
  @Published var data = [Entry]()
  @Published var selected = IndexSet()
  @Published var count = 0
  @Published var busy = true
  @Published var scope = "全部词库"
  @Published var q = ""
  @Published var length = 0
  @Published var page = 0
  @Published var note = "正在建立本机索引…"
  @Published var warning = ""
  @Published var draft: Draft?
  @Published var error = ""
  @Published var rev = 0
  var col = -1, descending = false, serial = 0
  var pending: DispatchWorkItem?
  var managed: [String] {
    ["手动添加"] + cities.map { $0 + "地名" }
      + Set(store.items.map { $0[3] }).subtracting(["手动添加"] + cities.map { $0 + "地名" }).sorted()
  }
  var categories: [String] { ["全部词库", "全部可编辑"] + managed + Array(sources.dropFirst()) + ["回收站"] }
  var selectedIDs: [Int] { selected.compactMap { $0 < data.count ? Int(data[$0][7]) : nil } }
  var editable: Bool { !selected.isEmpty && selectedIDs.allSatisfy { $0 >= 0 } && !busy }
  init() {
    do { try store.read() } catch {
      self.error = error.localizedDescription
      note = "未能加载个人词库"
      return
    }
    refresh()
  }
  func refresh() {
    busy = true
    note = "正在建立本机索引…"
    queue.async {
      let skipped = loadBase()
      DispatchQueue.main.async {
        self.warning = skipped.isEmpty ? "" : "未载入 " + skipped.joined(separator: "、")
        self.reindex()
      }
    }
  }
  func reindex() {
    let body = store.body
    queue.async { updateUser(body) }
    query()
  }
  func query(_ reset: Bool = true, delay: Double = 0) {
    pending?.cancel()
    serial += 1
    let ticket = serial
    if reset { page = 0 }
    selected = []
    busy = true
    let s = scope
    let source = s == "回收站" ? 101 : sources.firstIndex(of: s) ?? 100
    var cat = source == 100 && s != "全部可编辑" ? s : ""
    if cities.contains(String(s.prefix(2))) && s.count == 4 { cat = String(s.prefix(2)) }
    let term = normalize(q).replacingOccurrences(of: " ", with: "")
    let len = length
    let order = col
    let desc = descending
    let start = page * batch
    let category = cat
    let work = DispatchWorkItem { [weak self] in
      guard let self = self else { return }
      let total = Int(
        searchIndex(Int32(source), category, term, Int32(len), Int32(order), desc ? 1 : 0))
      var out = [Entry]()
      for i in start..<max(start, min(total, start + batch)) {
        let a = String(cString: resultAt(Int32(i))!).components(separatedBy: sep)
        out.append(a)
      }
      let result = out
      DispatchQueue.main.async {
        guard ticket == self.serial else { return }
        self.data = result
        self.count = total
        self.busy = false
        self.note = self.warning
        self.rev += 1
      }
    }
    pending = work
    queue.asyncAfter(deadline: .now() + delay, execute: work)
  }
  func change(_ action: () -> Void) -> Bool {
    let old = store.items
    action()
    do {
      let first = try store.write()
      if first { do { try reload() } catch { self.error = "已保存，请手动重新部署鼠须管。" } }
      if !categories.contains(scope) { scope = "全部词库" }
      reindex()
      return true
    } catch {
      store.items = old
      self.error = error.localizedDescription
      return false
    }
  }
  func toggle() {
    guard editable else { return }
    let ids = selectedIDs
    let flag = scope == "回收站" ? "0" : "1"
    _ = change { for i in ids { store.items[i][6] = flag } }
  }
  func edit() {
    guard !busy, selected.count == 1, let i = selected.first, i < data.count, scope != "回收站" else {
      return
    }
    let a = data[i]
    let j = Int(a[7])!
    draft = Draft(
      index: j, word: a[1], pin: a[2], category: j < 0 ? "手动添加" : store.items[j][3],
      weight: j < 0 ? "90" : a[6])
  }
  func save(_ d: Draft, _ code: String) {
    let line = [
      d.word, d.pin, code, d.category, d.weight, String(Int(Date().timeIntervalSince1970)), "0",
    ]
    if store.items.enumerated().contains(where: {
      $0.offset != d.index && $0.element[0] == d.word && $0.element[1] == d.pin
        && $0.element[3] == d.category && $0.element[6] == "0"
    }) {
      error = "该词库已收录同一词语和读音。"
      return
    }
    if change({
      if d.index >= 0 { store.items[d.index] = line } else { store.items.insert(line, at: 0) }
    }) {
      draft = nil
      scope = d.category
      q = d.word
      length = 0
      query()
    }
  }
  func install() throws {
    let dst = fm.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/补词.app")
    let me = Bundle.main.bundleURL
    if dst == me { return }
    let tmp = dst.deletingLastPathComponent().appendingPathComponent(
      "补词-" + UUID().uuidString + ".app")
    if fm.fileExists(atPath: dst.path) {
      guard
        ["local.rime.BuCi", "local.rime.BuCi2"].contains(Bundle(url: dst)?.bundleIdentifier ?? "")
      else { throw fail("桌面上有同名应用，未覆盖。") }
    }
    try fm.copyItem(at: me, to: tmp)
    if fm.fileExists(atPath: dst.path) {
      let back = root.deletingLastPathComponent().appendingPathComponent(
        "补词旧版-" + UUID().uuidString + ".app")
      try fm.moveItem(at: dst, to: back)
      do { try fm.moveItem(at: tmp, to: dst) } catch {
        try? fm.moveItem(at: back, to: dst)
        throw error
      }
    } else {
      try fm.moveItem(at: tmp, to: dst)
    }
    note = "已更新桌面上的补词.app"
  }
}
struct Grid: NSViewRepresentable {
  @ObservedObject var m: Model
  class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let m: Model
    var rev = -1, changing = false
    init(_ model: Model) { m = model }
    func numberOfRows(in tableView: NSTableView) -> Int { m.data.count }
    func tableView(_ t: NSTableView, viewFor c: NSTableColumn?, row: Int) -> NSView? {
      guard let id = c?.identifier, let k = Int(id.rawValue), row < m.data.count else { return nil }
      let a = m.data[row]
      let pos = Int(a[7])!
      let src = Int(a[0])!
      let group = pos < 0 ? sources[src] : (pos < m.store.items.count ? m.store.items[pos][3] : "")
      let cell =
        (t.makeView(withIdentifier: id, owner: self) as? NSTextField)
        ?? NSTextField(labelWithString: "")
      cell.identifier = id
      cell.lineBreakMode = .byTruncatingTail
      cell.font =
        k == 2 || k == 3
        ? .monospacedSystemFont(ofSize: 12, weight: .regular)
        : .systemFont(ofSize: 13, weight: k == 0 ? .medium : .regular)
      cell.textColor =
        k == 4 && pos >= 0 ? .systemTeal : k == -1 ? .secondaryLabelColor : .labelColor
      cell.alignment = k == -1 || k > 4 ? .center : .left
      let values = [a[1], a[2], a[3], a[4], group, a[5], a[6] == "-1" ? "—" : a[6]]
      let val = k == -1 ? String(row + m.page * batch + 1) : values[k]
      cell.stringValue = val.isEmpty ? "—" : val
      cell.toolTip = val
      return cell
    }
    func tableViewSelectionDidChange(_ n: Notification) {
      if !changing, let t = n.object as? NSTableView { m.selected = t.selectedRowIndexes }
    }
    func tableView(_ t: NSTableView, sortDescriptorsDidChange old: [NSSortDescriptor]) {
      guard let s = t.sortDescriptors.first, let k = s.key, let n = Int(k) else { return }
      m.col = n
      m.descending = !s.ascending
      m.query()
    }
    @objc func openRow(_ t: NSTableView) { if t.clickedRow >= 0 { m.edit() } }
  }
  func makeCoordinator() -> Coordinator { Coordinator(m) }
  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSScrollView()
    let t = NSTableView()
    t.style = .plain
    t.rowHeight = 27
    t.allowsMultipleSelection = true
    t.usesAlternatingRowBackgroundColors = true
    t.gridStyleMask = [.solidVerticalGridLineMask, .solidHorizontalGridLineMask]
    t.gridColor = NSColor.separatorColor.withAlphaComponent(0.24)
    t.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
    for (k, name, width) in [
      (-1, "#", 50), (0, "词语", 137), (1, "全拼", 183), (2, "小鹤双拼", 116), (3, "首字母", 78),
      (4, "所属词库", 136), (5, "字数", 58), (6, "权重 / 次数", 94),
    ] {
      let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(String(k)))
      c.title = name
      c.minWidth = CGFloat(width) * 0.75
      c.width = CGFloat(width)
      if k >= 0 { c.sortDescriptorPrototype = NSSortDescriptor(key: String(k), ascending: true) }
      t.addTableColumn(c)
    }
    t.delegate = context.coordinator
    t.dataSource = context.coordinator
    t.target = context.coordinator
    t.doubleAction = #selector(Coordinator.openRow(_:))
    scroll.hasVerticalScroller = true
    scroll.hasHorizontalScroller = true
    scroll.documentView = t
    scroll.borderType = .bezelBorder
    return scroll
  }
  func updateNSView(_ scroll: NSScrollView, context: Context) {
    guard let t = scroll.documentView as? NSTableView else { return }
    let c = context.coordinator
    if c.rev != m.rev {
      c.changing = true
      t.deselectAll(nil)
      t.reloadData()
      if !m.data.isEmpty { t.scrollRowToVisible(0) }
      c.rev = m.rev
      c.changing = false
    }
  }
}
struct Editor: View {
  @ObservedObject var m: Model
  @State var d: Draft
  @FocusState var focus: Bool
  var p: String { normalize(d.pin) }
  var code: String {
    let parts = p.split(separator: " ")
    let v = parts.compactMap { codes[String($0)] }
    return v.count == d.word.count && v.count == parts.count ? v.joined() : ""
  }
  var valid: Bool {
    !code.isEmpty && d.word.range(of: "^[\\p{Han}]+$", options: .regularExpression) != nil
      && (1...999).contains(Int(d.weight) ?? 0) && !d.category.isEmpty
      && !d.category.contains(where: { $0.isWhitespace && $0 != " " })
      && !(sources + ["回收站", "全部可编辑"]).contains(d.category)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(d.index < 0 ? "添加词语" : "编辑词条").font(.title2.bold())
      GridForm
      if !m.error.isEmpty { Text(m.error).foregroundStyle(.red) }
      HStack {
        Spacer()
        Button("取消") {
          m.draft = nil
          m.error = ""
        }.keyboardShortcut(.cancelAction)
        Button("保存") {
          d.pin = p
          d.weight = String(Int(d.weight) ?? 90)
          m.save(d, code)
        }.keyboardShortcut(.defaultAction).disabled(!valid)
      }
    }.padding(24).frame(width: 455).onAppear { focus = true }
  }
  var GridForm: some View {
    VStack(alignment: .leading, spacing: 12) {
      TextField("输入汉字", text: $d.word).focused($focus).onChange(of: d.word) { _, v in
        d.pin = guess(v)
      }
      TextField("全拼，用空格分隔音节", text: $d.pin)
      Text("小鹤双拼    " + (code.isEmpty ? "请检查全拼，每字一个音节" : code)).font(.callout).foregroundStyle(
        .secondary)
      HStack {
        Text("词库")
        TextField("输入新词库名", text: $d.category)
        Menu("选择") { ForEach(m.managed, id: \.self) { s in Button(s) { d.category = s } } }.frame(
          width: 75)
      }
      HStack {
        Text("权重")
        TextField("1–999", text: $d.weight).frame(width: 80)
        Text("个人词默认 90，地名默认 1").font(.caption).foregroundStyle(.secondary)
      }
    }.textFieldStyle(.roundedBorder).controlSize(.large)
  }
}
struct Panel: View {
  @StateObject var m = Model()
  @FocusState var search: Bool
  var sidebar: some View {
    VStack {
      Label("管理词库", systemImage: "tablecells").font(.system(size: 14, weight: .medium))
        .foregroundStyle(Color.primary).padding(.vertical, 8).frame(maxWidth: .infinity).background(
          .teal.opacity(0.17), in: RoundedRectangle(cornerRadius: 7))
      Spacer()
    }.padding(.horizontal, 10).padding(.top, 20).frame(width: 144).background(.thinMaterial)
  }
  var toolbar: some View {
    HStack(spacing: 9) {
      Picker("词库", selection: $m.scope) {
        ForEach(m.categories, id: \.self) { s in Text(s).tag(s) }
      }.labelsHidden().frame(width: 165).onChange(of: m.scope) { m.query() }
      Picker("字数", selection: $m.length) {
        ForEach(0...8, id: \.self) { i in
          Text(i == 0 ? "全部字数" : i == 8 ? "8 字及以上" : "\(i) 字").tag(i)
        }
      }.labelsHidden().frame(width: 103).onChange(of: m.length) { m.query() }
      HStack {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField("搜索汉字、全拼、双拼或首字母", text: $m.q).textFieldStyle(.plain).focused($search).onChange(
          of: m.q
        ) { m.query(delay: 0.18) }
        if !m.q.isEmpty {
          Button {
            m.q = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }.buttonStyle(.plain)
        }
      }.padding(.horizontal, 9).frame(height: 28).background(
        .background, in: RoundedRectangle(cornerRadius: 6)
      ).overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
      Button {
        m.scope = "全部词库"
        m.q = ""
        m.length = 0
        m.col = -1
        m.query()
        m.rev += 1
        resetID += 1
      } label: {
        Image(systemName: "arrow.counterclockwise")
      }.help("清除筛选与排序")
      Button {
        m.refresh()
      } label: {
        Image(systemName: "arrow.clockwise")
      }.help("重新读取本机词库和学习记录").disabled(m.busy)
    }.controlSize(.large)
  }
  @State var resetID = 0
  var header: some View {
    HStack(spacing: 10) {
      Text("词条").font(.system(size: 23, weight: .semibold))
      if m.busy {
        ProgressView().controlSize(.small)
      } else {
        Text(m.count.formatted() + " 条").foregroundStyle(.secondary)
      }
      Spacer()
      Button("编辑") { m.edit() }.disabled(!m.editable || m.selected.count != 1 || m.scope == "回收站")
      Button(m.scope == "回收站" ? "恢复" : "移入回收站") { m.toggle() }.disabled(!m.editable)
      Button {
        m.draft = Draft(category: m.managed.contains(m.scope) ? m.scope : "手动添加")
      } label: {
        Label("添加词语", systemImage: "plus")
      }.buttonStyle(.borderedProminent).tint(.teal).keyboardShortcut("n").disabled(m.busy)
    }.controlSize(.large)
  }
  var footer: some View {
    HStack {
      Text(
        !m.note.isEmpty
          ? m.note
          : m.selected.isEmpty
            ? "点击列名排序，双击词条编辑或另存" : "已选 \(m.selected.count) 条" + (m.editable ? "" : "  ·  含只读词条")
      ).foregroundStyle(.secondary).lineLimit(1)
      Spacer()
      Button {
        m.page = 0
        m.query(false)
      } label: {
        Image(systemName: "backward.end")
      }.disabled(m.page == 0 || m.busy)
      Button {
        m.page -= 1
        m.query(false)
      } label: {
        Image(systemName: "chevron.left")
      }.disabled(m.page == 0 || m.busy)
      Text("\(m.page+1) / \(max(1,(m.count+batch-1)/batch)) 页").monospacedDigit()
      Button {
        m.page += 1
        m.query(false)
      } label: {
        Image(systemName: "chevron.right")
      }.disabled((m.page + 1) * batch >= m.count || m.busy)
      Button {
        m.page = max(0, (m.count - 1) / batch)
        m.query(false)
      } label: {
        Image(systemName: "forward.end")
      }.disabled((m.page + 1) * batch >= m.count || m.busy)
    }.font(.callout)
  }
  var body: some View {
    HStack(spacing: 0) {
      sidebar
      Divider()
      VStack(spacing: 13) {
        header
        toolbar
        Grid(m: m).id(resetID).overlay {
          if m.data.isEmpty && !m.busy { Text("没有符合条件的词条").foregroundStyle(.secondary) }
        }
        footer
      }.padding(18)
    }.frame(minWidth: 985, idealWidth: 1110, minHeight: 530, idealHeight: 680)
      .sheet(item: $m.draft) { d in Editor(m: m, d: d) }
      .alert(
        "补词",
        isPresented: Binding(
          get: { !m.error.isEmpty && m.draft == nil }, set: { if !$0 { m.error = "" } })
      ) {
        Button("好") { m.error = "" }
      } message: {
        Text(m.error)
      }
      .onAppear { NSApp.activate(ignoringOtherApps: true) }
      .background { Button("搜索") { search = true }.keyboardShortcut("f").hidden() }
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Menu {
            Button("更新桌面上的补词") {
              do { try m.install() } catch { m.error = error.localizedDescription }
            }
            Button("重新部署鼠须管") { do { try reload() } catch { m.error = error.localizedDescription } }
          } label: {
            Image(systemName: "ellipsis.circle")
          }
        }
      }
  }
}
final class Delegate: NSObject, NSApplicationDelegate {
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
@main struct BuCi: App {
  @NSApplicationDelegateAdaptor(Delegate.self) var delegate
  init() {
    if CommandLine.arguments.contains("--test") {
      do {
        let s = Store()
        try s.read()
        print("managed", s.items.count, "skipped", loadBase())
        updateUser(s.body)
        for (src, cat, q) in [
          (0, "", ""), (100, "北京", "btpz"), (100, "广州", ""), (100, "佛山", ""), (100, "", "dewddajp"),
          (0, "", "因果涌现"),
        ] {
          let n = searchIndex(Int32(src), cat, q, 0, -1, 0)
          print(cat, q, n)
          if n > 0 { print(String(cString: resultAt(0)!)) }
        }
        exit(0)
      } catch {
        print(error)
        exit(1)
      }
    }
  }
  var body: some Scene { Window("补词", id: "main") { Panel() }.windowResizability(.contentMinSize) }
}

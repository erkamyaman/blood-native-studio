import SwiftUI
import UniformTypeIdentifiers

struct Item: Codable, Equatable {
  var kind, caption: String
  var size, tint: Int
}
struct Layout: Codable, Equatable {
  var items: [Item]
  var selected: Int
}
struct Workspace: Decodable {
  let title: String
  let tabs, controls, palette: [String]
  let layout: Layout
}
struct Edit: Encodable {
  let state: Layout
  let action: String
  let index: Int
  let text: String
  let size, tint: Int
}
struct Draft: Codable {
  var layout: Layout
  var code: String
  var name: String
}
struct PreviewState: Codable {
  var active: [Int] = []
  var done = 0
  var taps = 0
}
struct Touch: Encodable {
  let kinds: [String]
  let index: Int
  let preview: PreviewState
}
extension UTType {
  static let bloodSource = UTType(importedAs:"dev.bloodnative.source", conformingTo:.plainText)
}
struct Source: FileDocument {
  static let readableContentTypes: [UTType] = [.bloodSource,.plainText]
  var text: String
  init(_ text: String) { self.text = text }
  init(configuration: ReadConfiguration) throws {
    guard let data = configuration.file.regularFileContents,
          let s = String(data: data, encoding: .utf8) else { throw CocoaError(.fileReadCorruptFile) }
    text = s
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: Data(text.utf8))
  }
}
extension Color {
  init(rgb: Int) {
    self.init(red: Double(rgb >> 16 & 255)/255, green: Double(rgb >> 8 & 255)/255, blue: Double(rgb & 255)/255)
  }
}
let coral = Color(rgb:0xff5369)
let muted = Color(rgb:0xa6adbf)

@MainActor final class Model: ObservableObject {
  let ui: Workspace
  @Published var draft: Draft
  @Published var issue: String?
  @Published var history: [Layout] = []
  @Published var future: [Layout] = []
  let file = URL.documentsDirectory.appending(path:"workspace.json")
  var autoSave = true
  init() throws {
    let config: Workspace = try Blood.mobile.decode([String]())
    ui = config
    draft = Draft(layout:config.layout,code:try Blood.design.string(config.layout.items),name:"main.blood")
    if FileManager.default.fileExists(atPath:file.path) {
      do {
        let previous = try JSONDecoder().decode(Draft.self,from:Data(contentsOf:file))
        guard previous.layout.items.indices.contains(previous.layout.selected),
              previous.layout.items.allSatisfy({config.controls.contains($0.kind) && config.palette.indices.contains($0.tint) && (12...40).contains($0.size)}) else { throw CocoaError(.fileReadCorruptFile) }
        draft = previous
      } catch {
        autoSave = false
        issue = "The saved draft could not be opened. Autosave is off to protect it. Export your work with Files."
      }
    }
  }
  func save() {
    guard autoSave else { return }
    do { try JSONEncoder().encode(draft).write(to:file,options:.atomic) }
    catch { issue = error.localizedDescription }
  }
  var generated: String { (try? Blood.design.string(draft.layout.items)) ?? "" }
  func apply(_ next: Layout) {
    let linked = draft.code == generated
    draft.layout = next
    if linked { draft.code = generated }
    save()
  }
  func edit(_ action: String, _ index:Int = 0, caption:String = "", size:Int = 16, tint:Int = 0) {
    do {
      let next: Layout = try Blood.compose.decode(Edit(state:draft.layout,action:action,index:index,text:caption,size:size,tint:tint))
      if next.items != draft.layout.items {
        history = Array((history + [draft.layout]).suffix(40))
        future.removeAll()
      }
      apply(next)
    } catch { issue = "Could not apply this edit." }
  }
  func undo() { if let old = history.popLast() { future.append(draft.layout); apply(old) } }
  func redo() { if let next = future.popLast() { history.append(draft.layout); apply(next) } }
}

@main struct Studio: App {
  private let model = try? Model()
  var body: some Scene {
    WindowGroup {
      if let model { Workbench(m:model).preferredColorScheme(.dark).tint(coral) }
      else { Text("Unable to load the Blood workspace.") }
    }
  }
}

struct Workbench: View {
  @ObservedObject var m: Model
  @State private var tab=1
  @State private var settings=false
  @State private var inspector=false
  @State private var importing=false
  @State private var exporting=false
  @State private var replacement: Draft?
  @State private var preview = PreviewState()
  private var checked: [Int] { preview.active }
  @AppStorage("fontSize") private var fontSize=15
  @AppStorage("theme") private var theme=0
  @AppStorage("panelRight") private var panelRight=false
  @FocusState private var editing: Bool
  @Environment(\.scenePhase) private var phase
  private let backgrounds=[0x101115,0x0b182b,0x000000]
  private var base: Color { Color(rgb:backgrounds.indices.contains(theme) ? backgrounds[theme] : backgrounds[0]) }
  private var layout: Layout { m.draft.layout }
  private var selection: Item { layout.items[layout.selected] }
  private var done: Int { preview.done }
  private func color(_ item:Item) -> Color { Color(rgb:Int(m.ui.palette[item.tint].dropFirst(),radix:16) ?? 0xffffff) }
  private func changeTab(_ n:Int) {
    preview=PreviewState(); tab=n
  }
  var body: some View {
    GeometryReader { geo in
      let wide=geo.size.width >= 720
      VStack(spacing:0) {
        HStack(spacing:12) {
          Image(systemName:"drop.fill").foregroundStyle(coral)
          Text(m.ui.title).font(.title2.bold())
          Spacer()
          if tab==1 {
            Button(action:m.undo) { Image(systemName:"arrow.uturn.backward") }.disabled(m.history.isEmpty).accessibilityLabel("Undo")
            Button(action:m.redo) { Image(systemName:"arrow.uturn.forward") }.disabled(m.future.isEmpty).accessibilityLabel("Redo")
          }
          Menu {
            Button("Open a copy",systemImage:"folder") { importing=true }
            Button("Export source",systemImage:"square.and.arrow.up") { exporting=true }
            Button("Workspace settings",systemImage:"slider.horizontal.3") { settings=true }
          } label: { Image(systemName:"ellipsis.circle").font(.title2) }.accessibilityLabel("File and settings")
        }.foregroundStyle(.white).padding(.horizontal,18).frame(height:52)
        Picker("Mode",selection:Binding(get:{tab},set:changeTab)) {
          ForEach(m.ui.tabs.indices,id:\.self) { i in Text(m.ui.tabs[i]).tag(i) }
        }.pickerStyle(.segmented).padding(.horizontal,16).padding(.bottom,12)
        Divider()
        if tab==0 { code }
        else {
          HStack(spacing:0) {
            if wide && !panelRight && tab==1 { layers; Divider() }
            canvas(wide)
            if wide && panelRight && tab==1 { Divider(); layers }
          }
          if tab==1 {
            Divider()
            HStack {
              Button { inspector=true } label: {
                Label(selection.kind,systemImage:"slider.horizontal.3").lineLimit(1)
              }.foregroundStyle(.white)
              Spacer()
              Menu {
                ForEach(m.ui.controls.indices,id:\.self) { i in
                  Button(m.ui.controls[i]) { m.edit("add",i); inspector=true }
                }
              } label: { Label("Add layer",systemImage:"plus").font(.subheadline.bold()).padding(.horizontal,16).frame(height:42).background(coral,in:Capsule()).foregroundStyle(.black) }
            }.padding(.horizontal,20).padding(.vertical,9)
          }
        }
      }.background(base.ignoresSafeArea())
    }
    .onChange(of:tab) { _, _ in editing=false }
    .sheet(isPresented:$inspector) { Inspector(m:m).presentationDetents([.medium,.large]) }
    .sheet(isPresented:$settings) { preferences.presentationDetents([.medium,.large]) }
    .fileExporter(isPresented:$exporting,document:Source(m.draft.code),contentType:.bloodSource,defaultFilename:m.draft.name) {
      if case .failure(let e)=$0 { m.issue=e.localizedDescription }
    }
    .fileImporter(isPresented:$importing,allowedContentTypes:[.item]) { result in
      do {
        let url=try result.get()
        let scoped=url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard url.pathExtension=="blood", (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max)<=524288 else {
          m.issue="Choose a .blood file up to 512 KB."; return
        }
        replacement=Draft(layout:layout,code:try String(contentsOf:url,encoding:.utf8),name:url.lastPathComponent)
      } catch { m.issue=error.localizedDescription }
    }
    .confirmationDialog("Replace the current source draft? Export first to keep it.",isPresented:Binding(get:{replacement != nil},set:{if !$0 {replacement=nil}}),titleVisibility:.visible) {
      Button("Replace source",role:.destructive) { if let next=replacement { m.draft=next; m.save(); changeTab(0) } }
    }
    .alert("Studio",isPresented:Binding(get:{m.issue != nil},set:{if !$0 {m.issue=nil}})) { Button("OK") {} } message:{Text(m.issue ?? "")}
    .onChange(of:phase) { _,v in if v != .active {m.save()} }
    .task(id:m.draft.code) { try? await Task.sleep(for:.milliseconds(300)); if !Task.isCancelled {m.save()} }
  }
  var code: some View {
    VStack(spacing:0) {
      HStack {
        Image(systemName:"doc.text").foregroundStyle(coral)
        Text(m.draft.name).font(.subheadline.monospaced()).lineLimit(1)
        Spacer()
        if editing { Button("Done") {editing=false} }
        else { Button("Export") {exporting=true} }
      }.padding(.horizontal).frame(height:46)
      TextEditor(text:$m.draft.code)
        .font(.system(size:CGFloat(fontSize),design:.monospaced)).foregroundStyle(Color(rgb:0xdce5fa))
        .autocorrectionDisabled().textInputAutocapitalization(.never).scrollContentBackground(.hidden)
        .focused($editing).padding(.horizontal,12).background(Color.black.opacity(0.22))
      HStack {
        Text("\(m.draft.code.utf8.count) bytes").font(.caption.monospacedDigit())
        Spacer()
        if m.draft.code==m.generated { Label("Linked to design",systemImage:"link").font(.caption) }
        else { Button("Use design code") {replacement=Draft(layout:layout,code:m.generated,name:"main.blood")} }
      }.foregroundStyle(muted).padding()
    }
  }
  var preferences: some View {
    NavigationStack {
      Form {
        Picker("Theme",selection:$theme) {
          Text("Graphite").tag(0); Text("Midnight").tag(1); Text("Ink").tag(2)
        }
        Stepper("Code size   \(fontSize) pt",value:$fontSize,in:11...26)
        Toggle("Layers on right for iPad",isOn:$panelRight)
        Button("Reset appearance") { theme=0; fontSize=15; panelRight=false }
        Text("Design and Try use the visual layout. Custom code stays separate. Export to run or verify on a development machine.").font(.footnote).foregroundStyle(.secondary)
      }.navigationTitle("Workspace").navigationBarTitleDisplayMode(.inline)
      .toolbar {Button("Done") {settings=false}}
    }
  }
  var layers: some View {
    ScrollView {
      VStack(alignment:.leading,spacing:4) {
        Text("Layers").font(.headline).padding(12)
        ForEach(layout.items.indices,id:\.self) { i in
          let item=layout.items[i]
          Button {m.edit("select",i); inspector=true} label:{
            HStack {
              Image(systemName:icon(item.kind)).foregroundStyle(color(item)).frame(width:20)
              Text(item.caption).lineLimit(1)
              Spacer()
            }.padding(12).background(layout.selected==i ? Color.white.opacity(0.1):.clear,in:RoundedRectangle(cornerRadius:10))
          }.foregroundStyle(.white).accessibilityAddTraits(layout.selected==i ? .isSelected:[])
        }
      }.padding(12)
    }.frame(width:240)
  }
  func icon(_ kind:String) -> String {
    switch kind {
    case "Task": return "checkmark.circle"
    case "Reset": return "arrow.counterclockwise"
    case "Section": return "rectangle.stack"
    case "Button": return "capsule"
    case "Switch": return "switch.2"
    case "Progress": return "chart.bar"
    default: return "textformat"
    }
  }
  func canvas(_ wide:Bool) -> some View {
    ScrollView {
      VStack(alignment:.leading,spacing:10) {
        HStack {
          Label(tab==1 ? "DESIGN" : "INTERACTIVE PREVIEW",systemImage:tab==1 ? "square.on.square":"play.fill")
          Spacer()
          Text(tab==1 ? "\(layout.items.count) layers" : "Layout only")
        }.font(.caption.monospaced().weight(.medium)).foregroundStyle(muted).padding(.bottom,10)
        ForEach(layout.items.indices,id:\.self) { i in
          let item=layout.items[i]
          Button {
            if tab==1 {m.edit("select",i); inspector=true}
            else {
              do { preview = try Blood.interact.decode(Touch(kinds:layout.items.map(\.kind),index:i,preview:preview)) }
              catch { m.issue="Could not preview this action." }
            }
          } label: {
            element(item,i).frame(maxWidth:.infinity,alignment:.leading)
              .padding(.horizontal,12).frame(minHeight:44)
              .background(tile(item),in:RoundedRectangle(cornerRadius:13))
              .overlay(RoundedRectangle(cornerRadius:13).stroke(tab==1 && i==layout.selected ? coral : .clear,lineWidth:1.5))
              .contentShape(Rectangle())
          }.buttonStyle(.plain)
          .accessibilityLabel(item.caption)
          .accessibilityValue(accessibilityValue(item,i))
          .accessibilityAddTraits((tab==1 && layout.selected==i) || (tab==2 && item.kind=="Task" && checked.contains(i)) ? .isSelected:[])
          .accessibilityIdentifier(item.kind=="Progress" ? "progress-\(done)" : "layer-\(i)")
          .accessibilityRemoveTraits(tab==2 && !["Switch","Task","Reset","Button"].contains(item.kind) ? .isButton:[])
        }
        if layout.items.contains(where:{$0.kind=="Button"}) {Text("Taps  \(preview.taps)").foregroundStyle(muted)}
      }.padding(18).frame(maxWidth:wide ? 510:.infinity).frame(maxWidth:.infinity)
    }
  }
  func accessibilityValue(_ item:Item,_ i:Int) -> String {
    if tab==1 {return item.kind}
    if item.kind=="Switch" {return checked.contains(i) ? "Off":"On"}
    if item.kind=="Task" {return checked.contains(i) ? "Checked":"Unchecked"}
    if item.kind=="Progress" {return "\(done) of \(layout.items.filter{$0.kind=="Task"}.count)"}
    return ""
  }
  func tile(_ item:Item) -> Color {
    if item.kind=="Button" || item.kind=="Reset" {return color(item)}
    if item.kind=="Task" || item.kind=="Switch" {return Color.white.opacity(0.065)}
    return .clear
  }
  @ViewBuilder func element(_ item:Item,_ i:Int) -> some View {
    let tone=color(item)
    let size=CGFloat(item.size)
    let pressed=["Button","Reset"].contains(item.kind)
    HStack(spacing:12) {
      if item.kind=="Task" {
        Image(systemName:checked.contains(i) ? "checkmark.circle.fill":"circle").font(.title2).foregroundStyle(tone)
      }
      if pressed {Spacer(minLength:0)}
      Text(item.caption).font(.system(size:size,weight:item.kind=="Text" ? .regular:.semibold))
        .foregroundStyle(pressed ? Color.black : item.kind=="Task" ? .white:tone)
        .multilineTextAlignment(.leading).padding(.vertical,6)
      if pressed {Spacer(minLength:0)}
      if item.kind=="Switch" {Spacer(); Toggle(item.caption,isOn:.constant(!checked.contains(i))).labelsHidden().tint(tone).allowsHitTesting(false).accessibilityHidden(true)}
      if item.kind=="Progress" {
        let total=layout.items.filter{$0.kind=="Task"}.count
        ProgressView(value:Double(done),total:Double(max(total,1))).tint(tone)
        Text("\(done)/\(total)").monospacedDigit().foregroundStyle(tone)
      }
    }
  }
}

struct Inspector: View {
  @ObservedObject var m: Model
  @Environment(\.dismiss) var dismiss
  @State var caption=""
  @State var size=16
  @State var tint=0
  var body: some View {
    let item=m.draft.layout.items[m.draft.layout.selected]
    NavigationStack {
      Form {
        TextField("Caption",text:$caption)
        Stepper("Text size   \(size)",value:$size,in:12...40)
        HStack {
          ForEach(m.ui.palette.indices,id:\.self) { i in
            Button {
              tint=i
            } label:{
              Circle().fill(Color(rgb:Int(m.ui.palette[i].dropFirst(),radix:16)!))
                .frame(width:28,height:28).padding(4)
                .overlay(Circle().stroke(tint==i ? Color.white:.clear,lineWidth:2))
                .frame(maxWidth:.infinity,minHeight:44)
            }.buttonStyle(.plain).accessibilityLabel(["Red","Mint","Blue","White","Gray"][i])
            .accessibilityAddTraits(tint==i ? .isSelected:[])
          }
        }
        HStack {
          Button("Up") {move(0)}.disabled(m.draft.layout.selected==0)
          Spacer()
          Button("Down") {move(1)}.disabled(m.draft.layout.selected+1==m.draft.layout.items.count)
          Spacer()
          Button("Duplicate") {commit(); m.edit("duplicate"); dismiss()}
          Spacer()
          Button("Delete",role:.destructive) {m.edit("arrange",2); dismiss()}.disabled(m.draft.layout.items.count==1)
        }.buttonStyle(.borderless)
      }.navigationTitle(item.kind).navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement:.cancellationAction) {Button("Cancel") {dismiss()}}
        ToolbarItem(placement:.confirmationAction) {Button("Done") {commit(); dismiss()}}
      }
      .onAppear {caption=item.caption; size=item.size; tint=item.tint}
    }
  }
  func move(_ index:Int) {commit(); m.edit("arrange",index); dismiss()}
  func commit() {
    m.edit("caption",caption:caption)
    m.edit("style",size:size,tint:tint)
  }
}

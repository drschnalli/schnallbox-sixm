import AppKit
import SwiftUI

struct Server: Codable, Identifiable {
  let id, name, version, reason: String
  let players, capacity: Int
  let mode, fp: String
  var key: String { id + "|" + mode + "|" + fp }
}
func run(_ args: [String]) throws -> Data {
  let p = Process()
  let pipe = Pipe()
  p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
  p.arguments = ["-B", Bundle.main.resourceURL!.appendingPathComponent("catalog.py").path]
  if !args.isEmpty {
    p.arguments = ["-B", Bundle.main.resourceURL!.appendingPathComponent("launch.py").path] + args
  }
  p.standardOutput = pipe
  p.standardError = pipe
  try p.run()
  let data = pipe.fileHandleForReading.readDataToEndOfFile()
  p.waitUntilExit()
  if p.terminationStatus != 0 {
    let msg = String(decoding: data, as: UTF8.self)
    throw NSError(
      domain: "SchnallboxSixM", code: 1,
      userInfo: [NSLocalizedDescriptionKey: String(msg.suffix(300))])
  }
  return data
}
struct Browser: View {
  @State private var servers: [Server] = []
  @State private var search = ""
  @State private var filter = 0
  @State private var status = "Serverliste wird geladen …"
  @State private var loading = false
  @State private var joining = false
  @State private var failure = false
  @State private var message = ""
  @State private var chosen: Server?
  @AppStorage("favorites") var stars = ""
  var saved: Set<String> { Set(stars.split(separator: ",").map(String.init)) }
  var visible: [Server] {
    servers.filter { s in
      (filter == 0 || (filter == 1 && s.reason.isEmpty) || (filter == 2 && saved.contains(s.id)))
        && (search.isEmpty
          || [s.name, s.id, s.version, s.mode].contains {
            $0.localizedCaseInsensitiveContains(search)
          })
    }.sorted { a, b in
      if saved.contains(a.id) != saved.contains(b.id) { return saved.contains(a.id) }
      if a.players != b.players { return a.players > b.players }
      return a.name < b.name
    }
  }
  func refresh() {
    guard !loading && !joining else { return }
    loading = true
    DispatchQueue.global().async {
      do {
        let list = try JSONDecoder().decode([Server].self, from: run([]))
        DispatchQueue.main.async {
          servers = list
          loading = false
          failure = false
          status =
            "Aktualisiert um " + Date().formatted(date: .omitted, time: .standard)
            + "  ·  alle 30 s"
        }
      } catch {
        DispatchQueue.main.async {
          loading = false
          failure = true
          status = "Liste nicht erreichbar · Daten veraltet"
        }
      }
    }
  }
  func copyJoin(_ s: Server) {
    let board = NSPasteboard.general
    board.clearContents()
    board.setString("join " + s.id + " " + s.fp, forType: .string)
    message = "Join-Befehl kopiert · F9 im Spiel → einfügen → Enter"
  }
  func play(_ s: Server?) {
    joining = true
    message = "Prüfe VODKA und SixM …"
    DispatchQueue.global().async {
      do {
        _ = try run(s.map { ["--server", $0.id, $0.fp] } ?? ["--play"])
        DispatchQueue.main.async {
          joining = false
          if let target = s { copyJoin(target) }
          message =
            "VODKA gestartet · F8 für Server und Modus"
            + (s == nil ? "" : " · F9 zum Einfügen des Join-Befehls")
        }
      } catch {
        DispatchQueue.main.async {
          joining = false
          message = error.localizedDescription
        }
      }
    }
  }
  func row(_ s: Server) -> some View {
    HStack(spacing: 14) {
      Button {
        var f = saved
        if !f.insert(s.id).inserted { f.remove(s.id) }
        stars = f.sorted().joined(separator: ",")
      } label: {
        Image(systemName: saved.contains(s.id) ? "star.fill" : "star").foregroundStyle(
          saved.contains(s.id) ? Color.yellow : Color.secondary)
      }.buttonStyle(.plain).help("Favorit umschalten")
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: s.name).font(.headline).lineLimit(1)
        Text((s.mode) + "  ·  " + s.id).font(.caption).foregroundStyle(.secondary).textSelection(
          .enabled)
      }
      Spacer()
      Text("\(s.players) / \(s.capacity)").monospacedDigit().foregroundStyle(
        s.players > 0 ? Color.mint : Color.secondary
      ).frame(width: 82)
      Text(verbatim: s.version).font(.system(.caption, design: .monospaced)).frame(width: 115)
      if s.reason.isEmpty {
        Button {
          copyJoin(s)
        } label: {
          Image(systemName: "doc.on.doc")
        }.help("Join-Befehl mit Zertifikatsfingerabdruck kopieren").disabled(failure)
        Button("Starten") { chosen = s }.buttonStyle(.borderedProminent).tint(.teal).disabled(
          joining || failure
        ).frame(width: 90)
      } else {
        Text(s.reason).foregroundStyle(.secondary).frame(width: 120)
      }
    }.padding(.vertical, 8).padding(.horizontal, 12)
  }
  var body: some View {
    VStack(spacing: 16) {
      HStack(spacing: 14) {
        Image(systemName: "steeringwheel").font(.largeTitle).foregroundStyle(.mint)
        VStack(alignment: .leading) {
          Text("SixM").foregroundStyle(.mint).font(.title.bold())
          Text("VODKA   •   Series S   •   1080p   •   FG 2×").foregroundStyle(.secondary)
        }
        Spacer()
        Button("SixM öffnen") { play(nil) }.disabled(joining).help(
          "VODKA mit SixM ohne Server starten")
        VStack(alignment: .trailing) {
          Text(
            "\(servers.count) Einträge   ·   \(servers.reduce(0){$0+$1.players}) Spieler gemeldet"
          ).bold()
          Text(status).font(.caption).foregroundStyle(failure ? Color.orange : Color.secondary)
        }
        Button {
          refresh()
        } label: {
          Image(systemName: "arrow.clockwise")
        }.disabled(loading || joining).keyboardShortcut("r")
      }
      HStack {
        TextField("Server, Adresse oder Version", text: $search).textFieldStyle(.roundedBorder)
        Picker("", selection: $filter) {
          Text("Alle").tag(0)
          Text("Frei").tag(1)
          Text("★ Favoriten").tag(2)
        }.labelsHidden().pickerStyle(.segmented).frame(width: 310)
      }
      ScrollView {
        LazyVStack(spacing: 0) {
          if visible.isEmpty { Text(loading ? "Suche Server …" : "Keine Treffer").padding(32) }
          ForEach(visible, id: \.key) { s in
            row(s)
            Divider()
          }
        }
      }.background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
      HStack {
        Text(
          message.isEmpty
            ? "Protokoll 11   ·   F8 Serverwahl   ·   F9 Konsole   ·   T Chat   ·   H Mitfahren"
            : message
        ).font(.callout).textSelection(.enabled)
        Spacer()
      }
    }.padding(22).frame(minWidth: 900, minHeight: 520).preferredColorScheme(.dark)
      .onAppear {
        NSApp.activate(ignoringOtherApps: true)
        refresh()
      }
      .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { _ in refresh() }
      .alert(
        "SixM starten und Join-Befehl kopieren?",
        isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }),
        presenting: chosen
      ) { s in
        Button("Abbrechen", role: .cancel) {}
        Button("VODKA starten") { play(s) }
      } message: { s in
        Text(
          verbatim: s.name + "\n" + s.id + " · " + s.mode
            + "\n\nIm Spiel über F8 den Server und Modus wählen oder über F9 den kopierten Befehl einfügen. Beim ersten Start zuerst einen Namen wählen."
        )
      }
  }
}
@main struct SchnallboxSixM: App {
  var body: some Scene {
    Window("Schnallbox • SixM", id: "browser") { Browser() }.defaultSize(width: 1010, height: 680)
  }
}

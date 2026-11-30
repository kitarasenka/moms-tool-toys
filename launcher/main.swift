// Mom's Tool Toys.app — общий запуск инструментов. Ничего не знает об их коде: ищет приложения
// по bundle id через LaunchServices, открывает их и следит, какие сейчас запущены.
// Релизный лаунчер (scripts/release.sh) несёт все инструменты в Contents/Helpers: каждый можно запустить
// прямо оттуда, поставить в «Программы» (и убрать), сохранить отдельную копию в любую папку.
// Иконки и картинка в шапке копируются в Resources при сборке (install.sh).
import AppKit
import SwiftUI

struct Tool: Identifiable {
  let id: String     // bundle id
  let name: String
  let app: String    // имя бандла в «Программах» и в Contents/Helpers
  let blurb: String
  let icon: String   // PNG в Resources
}

let tools = [
  Tool(id: "local.wifimom", name: "Wifi", app: "WifiMom.app",
       blurb: "Домашний Wi-Fi: отличает сбои Wi-Fi от сбоев провайдера, карта покрытия, устройства в сети, замер скорости.",
       icon: "wifimom"),
  Tool(id: "local.perfmon.app" /* bundle id с тех пор, как приложение звалось PerfMon */, name: "Perf", app: "PerfMom.app",
       blurb: "Производительность Mac: процессы и их дерево, автозагрузка, проверка безопасности, история нагрузки.",
       icon: "perfmom"),
  Tool(id: "local.cleanermom", name: "Cleaner", app: "CleanerMom.app",
       blurb: "Уборка Mac: кэши, журналы, временные файлы и Корзина одной кнопкой, крупные файлы, удаление приложений.",
       icon: "cleanermom"),
  Tool(id: "local.diskmom", name: "Disk", app: "DiskMom.app",
       blurb: "Диски: карта того, что занимает место, поиск дубликатов, состояние и извлечение дисков.",
       icon: "diskmom"),
  Tool(id: "local.privacymom", name: "Privacy", app: "PrivacyMom.app",
       blurb: "Приватность: кто имеет доступ к камере, микрофону и файлам, история браузеров, сохранённые сети Wi-Fi.",
       icon: "privacymom"),
  Tool(id: "local.batterymom", name: "Battery", app: "BatteryMom.app",
       blurb: "Батарея: здоровье и циклы, история заряда, кто тратит энергию, заряд мыши и наушников.",
       icon: "batterymom"),
  Tool(id: "local.clipmom", name: "Clip", app: "ClipMom.app",
       blurb: "История буфера обмена: всё скопированное под рукой, поиск, закрепление, быстрая панель ⇧⌘V.",
       icon: "clipmom"),
  Tool(id: "local.helpmom", name: "Help", app: "HelpMom.app",
       blurb: "Позвать на помощь: отчёт о Mac одной кнопкой, звонок или сообщение близким, шпаргалки по частым бедам.",
       icon: "helpmom"),
  Tool(id: "local.safetymom", name: "Safety", app: "SafetyMom.app",
       blurb: "Проверка Mac: защита включена ли, резервные копии, расширения и спам-уведомления браузеров, прокси и DNS.",
       icon: "safetymom"),
  Tool(id: "local.keymom", name: "Key", app: "KeyMom.app",
       blurb: "Раскладка: исправить «ghbdtn» на «привет» одним сочетанием, язык и Caps Lock видно у курсора.",
       icon: "keymom"),
  Tool(id: "local.desktopmom", name: "Desktop", app: "DesktopMom.app",
       blurb: "Порядок на Рабочем столе: снимки экрана — по папкам месяцев, старые установщики из Загрузок — в Корзину.",
       icon: "desktopmom"),
  Tool(id: "local.timemom", name: "Time", app: "TimeMom.app",
       blurb: "Время работы: счётчик поверх окон, полоска до цели дня из зелёного в фиолетовый, Mac не засыпает, история по дням.",
       icon: "timemom"),
]

/// ⌘1…⌘9, ⌘0 — для первых десяти инструментов.
func shortcutKey(_ index: Int) -> String? { index < 9 ? String(index + 1) : index == 9 ? "0" : nil }

enum LauncherLanguage: String, CaseIterable {
  case automatic = "auto"
  case russian = "ru", english = "en", chinese = "zh-Hans", german = "de", french = "fr", arabic = "ar"

  var name: String {
    switch self {
    case .automatic: "Как в macOS"
    case .russian: "Русский" // l10n:skip — название языка на нём самом
    case .english: "English"
    case .chinese: "简体中文"
    case .german: "Deutsch"
    case .french: "Français"
    case .arabic: "العربية"
    }
  }
}

struct LauncherLocalization {
  let bundle: Bundle
  let locale: Locale
  let layoutDirection: LayoutDirection

  init(language: LauncherLanguage) {
    let code = language == .automatic ? Bundle.main.preferredLocalizations.first ?? "ru" : language.rawValue
    bundle = Bundle.main.url(forResource: code, withExtension: "lproj").flatMap(Bundle.init(url:)) ?? .main
    locale = Locale(identifier: code + (Locale.current.region.map { "_" + $0.identifier } ?? ""))
    layoutDirection = Locale.Language(identifier: code).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
  }

  func callAsFunction(_ key: String) -> String {
    bundle.localizedString(forKey: key, value: key, table: nil)
  }
}

private struct LauncherLocalizationKey: EnvironmentKey {
  static let defaultValue = LauncherLocalization(language: .automatic)
}

extension EnvironmentValues {
  var launcherLocalization: LauncherLocalization {
    get { self[LauncherLocalizationKey.self] }
    set { self[LauncherLocalizationKey.self] = newValue }
  }
}

func resourceImage(_ name: String) -> NSImage? {
  Bundle.main.url(forResource: name, withExtension: "png").flatMap(NSImage.init(contentsOf:))
}

let fm = FileManager.default
/// «Программы»: общая папка и папка пользователя (если в общую нет прав записи).
let applicationsDirs = [URL(fileURLWithPath: "/Applications"),
                        fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]
/// Встроенные копии инструментов — их кладёт scripts/release.sh. В сборке для разработки папки нет.
let embeddedDir = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers")

func isInside(_ url: URL, _ dir: URL) -> Bool {
  url.standardizedFileURL.path.hasPrefix(dir.standardizedFileURL.path + "/")
}

/// Info.plist читаем сами: Bundle(url:) кэширует бандл и после обновления отдал бы старую версию.
func appInfo(_ url: URL) -> [String: Any]? {
  NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist")) as? [String: Any]
}

func appVersion(_ url: URL) -> String { appInfo(url)?["CFBundleShortVersionString"] as? String ?? "0" }

func isApp(_ url: URL, id: String) -> Bool { appInfo(url)?["CFBundleIdentifier"] as? String == id }

/// Папка «Программ», куда можно писать: обычно /Applications, без прав администратора — ~/Applications.
func writableApplicationsDir() -> URL {
  applicationsDirs.first { fm.isWritableFile(atPath: $0.path) } ?? applicationsDirs[1]
}

/// Копирует бандл. Копия из скачанного лаунчера унаследовала бы пометку «загружено из интернета», и macOS
/// переспросила бы про каждую программу отдельно. Лаунчер эту проверку уже прошёл, а программы внутри него
/// подписаны и нотаризованы вместе с ним — пометку с копии снимаем.
func copyApp(from src: URL, to dest: URL) throws {
  try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
  try fm.copyItem(at: src, to: dest)
  removexattr(dest.path, "com.apple.quarantine", XATTR_NOFOLLOW)
  if let all = fm.enumerator(at: dest, includingPropertiesForKeys: nil) {
    for case let u as URL in all { removexattr(u.path, "com.apple.quarantine", XATTR_NOFOLLOW) }
  }
  LSRegisterURL(dest as CFURL, true)
}

@MainActor
final class Store: ObservableObject {
  /// Встроенная копия в Contents/Helpers.
  @Published var embedded: [String: URL] = [:]
  /// Копия вне лаунчера: в «Программах» или отдельная, в любой другой папке.
  @Published var installed: [String: URL] = [:]
  @Published var running: Set<String> = []
  /// Идёт копирование или удаление — переключатель ждёт.
  @Published var busy: Set<String> = []
  private var observers: [NSObjectProtocol] = []

  var hasEmbedded: Bool { !embedded.isEmpty }
  var launcherInApplications: Bool { applicationsDirs.contains { isInside(Bundle.main.bundleURL, $0) } }

  init() {
    refresh()
    let ws = NSWorkspace.shared.notificationCenter
    for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
      observers.append(ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        Task { @MainActor in self?.refresh() }
      })
    }
    // Вернулись в окно — могли переустановить инструмент.
    observers.append(NotificationCenter.default.addObserver(
      forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
        Task { @MainActor in self?.refresh() }
      })
  }

  func refresh() {
    var emb: [String: URL] = [:], inst: [String: URL] = [:]
    for t in tools {
      let e = embeddedDir.appendingPathComponent(t.app)
      if isApp(e, id: t.id) { emb[t.id] = e }
      // Сначала «Программы», потом любая другая копия, о которой знает LaunchServices (не наша встроенная
      // и не из Корзины).
      inst[t.id] = applicationsDirs.map { $0.appendingPathComponent(t.app) }.first { isApp($0, id: t.id) }
        ?? NSWorkspace.shared.urlsForApplications(withBundleIdentifier: t.id).first {
          !isInside($0, Bundle.main.bundleURL) && !$0.path.contains("/.Trash/") && isApp($0, id: t.id)
        }
    }
    embedded = emb
    installed = inst
    let ids = Set(tools.map(\.id))
    running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)).intersection(ids)
  }

  /// Что запускать: установленную копию, а если её нет — встроенную, прямо из лаунчера.
  func launchURL(_ t: Tool) -> URL? { installed[t.id] ?? embedded[t.id] }

  func inApplications(_ t: Tool) -> Bool {
    guard let url = installed[t.id] else { return false }
    return applicationsDirs.contains { url.deletingLastPathComponent().standardizedFileURL == $0.standardizedFileURL }
  }

  /// В «Программах» лежит версия старее встроенной (лаунчер обновили).
  func updateAvailable(_ t: Tool) -> Bool {
    guard inApplications(t), let e = embedded[t.id], let i = installed[t.id] else { return false }
    return appVersion(e).compare(appVersion(i), options: .numeric) == .orderedDescending
  }

  func open(_ t: Tool) {
    guard let url = launchURL(t) else { return }
    let cfg = NSWorkspace.OpenConfiguration()
    cfg.activates = true
    NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, error in
      guard let error else { return }
      Task { @MainActor in NSAlert(error: error).runModal() }
    }
  }

  func quit(_ t: Tool) {
    NSRunningApplication.runningApplications(withBundleIdentifier: t.id).forEach { $0.terminate() }
  }

  func reveal(_ t: Tool) {
    if let url = launchURL(t) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
  }

  // MARK: Установка

  func setInApplications(_ t: Tool, _ on: Bool) {
    if on { install(t) } else { removeFromApplications(t) }
  }

  /// Встроенную копию — в «Программы»; если там уже есть (старая версия), она уходит в Корзину.
  func install(_ t: Tool) {
    guard let src = embedded[t.id] else { return }
    let dest = inApplications(t) ? installed[t.id]! : writableApplicationsDir().appendingPathComponent(t.app)
    put(t, from: src, to: dest)
  }

  func installAll() {
    for t in tools where embedded[t.id] != nil && !inApplications(t) { install(t) }
  }

  /// Убрать из «Программ» в Корзину. Только когда есть встроенная копия — программа остаётся доступной.
  func removeFromApplications(_ t: Tool) {
    guard embedded[t.id] != nil, inApplications(t), let url = installed[t.id] else { return }
    run(t) {
      await self.quit(t, at: url)
      _ = try await NSWorkspace.shared.recycle([url])
    }
  }

  /// Отдельная копия в выбранной папке — дальше живёт сама, без лаунчера.
  func saveCopy(_ t: Tool) {
    guard let src = embedded[t.id] ?? installed[t.id] else { return }
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.prompt = text("Сохранить")
    panel.message = text("Куда сохранить копию программы? Её можно будет запускать оттуда без Mom's Tool Toys.")
    panel.directoryURL = fm.urls(for: .desktopDirectory, in: .userDomainMask).first
    guard panel.runModal() == .OK, let dir = panel.url else { return }
    let dest = dir.appendingPathComponent(t.app)
    guard dest.standardizedFileURL != src.standardizedFileURL else { return }
    put(t, from: src, to: dest, reveal: true)
  }

  /// Лаунчер запущен из Загрузок или с диска — переложить себя в «Программы» и перезапуститься оттуда.
  func moveLauncherToApplications() {
    let me = Bundle.main.bundleURL
    let dest = writableApplicationsDir().appendingPathComponent(me.lastPathComponent)
    Task {
      do {
        if fm.fileExists(atPath: dest.path) { _ = try await NSWorkspace.shared.recycle([dest]) }
        try await Task.detached { try copyApp(from: me, to: dest) }.value
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.createsNewApplicationInstance = true
        _ = try await NSWorkspace.shared.openApplication(at: dest, configuration: cfg)
        // Скачанный лаунчер macOS запускает из временной копии (AppTranslocation) — оригинал не найти, остаётся в Загрузках.
        if !me.path.contains("/AppTranslocation/") { _ = try? await NSWorkspace.shared.recycle([me]) }
        NSApp.terminate(nil)
      } catch {
        NSAlert(error: error).runModal()
      }
    }
  }

  private func put(_ t: Tool, from src: URL, to dest: URL, reveal: Bool = false) {
    run(t) {
      if fm.fileExists(atPath: dest.path) {
        await self.quit(t, at: dest)
        _ = try await NSWorkspace.shared.recycle([dest])
      }
      try await Task.detached { try copyApp(from: src, to: dest) }.value
      if reveal { NSWorkspace.shared.activateFileViewerSelecting([dest]) }
    }
  }

  private func run(_ t: Tool, _ work: @escaping @MainActor () async throws -> Void) {
    guard !busy.contains(t.id) else { return }
    busy.insert(t.id)
    Task {
      do { try await work() } catch { NSAlert(error: error).runModal() }
      busy.remove(t.id)
      refresh()
    }
  }

  /// Закрыть копию, запущенную именно из `url`, и подождать до 5 с.
  private func quit(_ t: Tool, at url: URL) async {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: t.id)
      .filter { $0.bundleURL?.standardizedFileURL == url.standardizedFileURL }
    apps.forEach { $0.terminate() }
    var waited = 0
    while apps.contains(where: { !$0.isTerminated }), waited < 50 {
      try? await Task.sleep(for: .milliseconds(100))
      waited += 1
    }
  }

  /// Язык окна для панелей AppKit (выбор папки).
  private var text: LauncherLocalization {
    LauncherLocalization(language: LauncherLanguage(rawValue: UserDefaults.standard.string(forKey: "LauncherLanguage") ?? "") ?? .automatic)
  }
}

struct ContentView: View {
  @AppStorage("LauncherLanguage") private var language = LauncherLanguage.automatic
  @EnvironmentObject var store: Store

  var body: some View {
    let text = LauncherLocalization(language: language)
    VStack(spacing: 0) {
      header(text)
      if store.hasEmbedded && !store.launcherInApplications { moveBanner(text) }
      // Три колонки: инструментов много, в одну-две колонки окно не помещается на экран ноутбука.
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3),
                spacing: 12) {
        ForEach(Array(tools.enumerated()), id: \.element.id) { i, t in ToolRow(tool: t, index: i) }
      }
      .padding(20)
    }
    .frame(width: 1180)
    .fixedSize(horizontal: false, vertical: true)
    .environment(\.launcherLocalization, text)
    .environment(\.locale, text.locale)
    .environment(\.layoutDirection, text.layoutDirection)
  }

  private func header(_ text: LauncherLocalization) -> some View {
    HStack(spacing: 18) {
      if let hero = resourceImage("hero") {
        Image(nsImage: hero).resizable().interpolation(.high).frame(width: 128, height: 128)
      }
      VStack(alignment: .leading, spacing: 6) {
        Text("Mom's Tool Toys").font(.system(size: 30, weight: .bold, design: .rounded))
          .foregroundStyle(dark ? .white : Color(red: 0.16, green: 0.10, blue: 0.20))
        Text(text("Маленькие инструменты для домашнего Mac")).font(.title3)
          .foregroundStyle(dark ? Color.white.opacity(0.78) : Color(red: 0.36, green: 0.30, blue: 0.42))
        HStack(spacing: 16) {
          Link(destination: URL(string: "https://github.com/kitarasenka/moms-tool-toys")!) {
            Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
          }
          Link(destination: URL(string: "https://t.me/marstut")!) {
            Label(text("Telegram разработчика @marstut"), systemImage: "paperplane.fill")
          }
        }
        .font(.callout.weight(.medium))
        // Розовый в тон бантику на картинке: системный синий на сливовом фоне терялся.
        .foregroundStyle(dark ? Color(red: 1, green: 0.72, blue: 0.84) : Color(red: 0.76, green: 0.15, blue: 0.42))
        .padding(.top, 4)
      }
      Spacer(minLength: 12)
      if tools.contains(where: { store.embedded[$0.id] != nil && !store.inApplications($0) }) {
        Button(text("Все в «Программы»")) { store.installAll() }
          .help(text("Поставить в «Программы» все программы, которых там ещё нет"))
      }
      Picker(selection: $language) {
        ForEach(LauncherLanguage.allCases, id: \.self) { option in
          Text(option == .automatic ? text(option.name) : option.name).tag(option)
        }
      } label: {
        Label(text("Язык"), systemImage: "globe")
      }
      .pickerStyle(.menu)
      .fixedSize()
    }
    .padding(.horizontal, 24)
    .padding(.top, 4)
    .padding(.bottom, 12)
    .frame(maxWidth: .infinity)
    .background(LinearGradient(colors: dark
                                 ? [Color(red: 0.33, green: 0.13, blue: 0.27), Color(red: 0.15, green: 0.12, blue: 0.33)]
                                 : [Color(red: 1, green: 0.89, blue: 0.93), Color(red: 0.89, green: 0.87, blue: 1)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
      .ignoresSafeArea(edges: .top)) // фон уходит под скрытую строку заголовка
  }

  private func moveBanner(_ text: LauncherLocalization) -> some View {
    HStack(spacing: 12) {
      Image(systemName: "arrow.down.app.fill").font(.title2).foregroundStyle(.blue)
      VStack(alignment: .leading, spacing: 2) {
        Text(text("Mom's Tool Toys запущен не из «Программ»")).font(.headline)
        Text(text("Переместите его туда — тогда он всегда будет под рукой в Launchpad и Spotlight."))
          .font(.callout).foregroundStyle(.secondary)
      }
      Spacer()
      Button(text("Переместить в «Программы»")) { store.moveLauncherToApplications() }
        .buttonStyle(.borderedProminent).controlSize(.large)
    }
    .padding(.horizontal, 24).padding(.vertical, 12)
    .background(Color.blue.opacity(0.08))
  }

  @Environment(\.colorScheme) private var scheme
  private var dark: Bool { scheme == .dark }
}

struct ToolRow: View {
  @EnvironmentObject var store: Store
  @Environment(\.launcherLocalization) private var text
  let tool: Tool
  let index: Int

  var available: Bool { store.launchURL(tool) != nil }
  var running: Bool { store.running.contains(tool.id) }
  var busy: Bool { store.busy.contains(tool.id) }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .center, spacing: 16) {
        Group {
          if let img = resourceImage(tool.icon) {
            Image(nsImage: img).resizable().interpolation(.high)
          } else {
            Image(systemName: "app.dashed").resizable().scaledToFit().foregroundStyle(.secondary)
          }
        }
        .frame(width: 72, height: 72)
        .opacity(available ? 1 : 0.45)

        VStack(alignment: .leading, spacing: 4) {
          Text(tool.name).font(.title2.weight(.semibold)).lineLimit(1)
          status
          Text(text(tool.blurb)).font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }

        Spacer(minLength: 8)

        Button(text(running ? "Открыть" : "Запустить")) { store.open(tool) }
          .buttonStyle(.borderedProminent)
          .tint(running ? .blue : .green)
          .controlSize(.large)
          .disabled(!available)
          .modifier(ToolShortcut(key: shortcutKey(index)))
      }
      .frame(maxHeight: .infinity, alignment: .center)

      HStack(spacing: 8) {
        // Только у релизного лаунчера: без встроенной копии убрать из «Программ» было бы нечего вернуть.
        if store.embedded[tool.id] != nil {
          Toggle(text("В «Программах»"), isOn: Binding(
            get: { store.inApplications(tool) },
            set: { store.setInApplications(tool, $0) }))
            .toggleStyle(.switch).controlSize(.small)
            .disabled(busy)
            .help(text("Включено — программа лежит в «Программах» и запускается оттуда. Выключено — запускается прямо из Mom's Tool Toys."))
        }
        if busy { ProgressView().controlSize(.small) }
        Spacer()
        if store.updateAvailable(tool) && !busy {
          Button(text("Обновить")) { store.install(tool) }
            .controlSize(.small)
            .help(text("В «Программах» старая версия — заменить новой из Mom's Tool Toys"))
        }
        Menu {
          menuItems
        } label: {
          Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .disabled(!available)
      }
      .font(.callout)
    }
    .padding(14)
    .frame(maxHeight: .infinity, alignment: .center)
    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator))
    .contextMenu { menuItems }
  }

  @ViewBuilder var menuItems: some View {
    Button(text(running ? "Открыть" : "Запустить")) { store.open(tool) }.disabled(!available)
    Button(text("Завершить")) { store.quit(tool) }.disabled(!running)
    Divider()
    Button(text("Сохранить копию…")) { store.saveCopy(tool) }.disabled(!available || busy)
    Button(text("Показать в Finder")) { store.reveal(tool) }.disabled(!available)
  }

  @ViewBuilder var status: some View {
    if !available {
      Label(text("не установлено"), systemImage: "exclamationmark.triangle.fill")
        .font(.caption).foregroundStyle(.orange)
        .help(text("Скачайте Mom's Tool Toys с сайта — в нём есть все программы"))
    } else {
      // Строка статуса есть всегда и одной высоты: иначе карточка вместе со всем рядом сетки
      // росла бы по вертикали при каждом запуске/выходе инструмента.
      HStack(spacing: 4) {
        if running {
          Circle().fill(.green).frame(width: 7, height: 7)
          Text(text("запущено"))
          Text(verbatim: "·")
        }
        Text(text(placeKey))
      }
      .font(.caption).foregroundStyle(.secondary).lineLimit(1)
      .help(store.launchURL(tool)?.deletingLastPathComponent().path ?? "")
    }
  }

  /// Откуда запускается программа.
  private var placeKey: String {
    if store.inApplications(tool) { return "в «Программах»" }
    if store.installed[tool.id] != nil { return "отдельная копия" }
    return "запуск из Mom's Tool Toys"
  }
}

struct ToolShortcut: ViewModifier {
  let key: String?
  func body(content: Content) -> some View {
    if let key, let ch = key.first {
      content.keyboardShortcut(KeyEquivalent(ch), modifiers: .command).help("⌘\(key)")
    } else {
      content
    }
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
}

@main
struct LauncherApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
  @StateObject private var store = Store()

  var body: some Scene {
    Window("Mom's Tool Toys", id: "main") {
      ContentView().environmentObject(store)
    }
    .windowStyle(.hiddenTitleBar)
    .windowResizability(.contentSize)
  }
}

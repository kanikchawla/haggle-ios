import HaggleCore
import SwiftUI
import UserNotifications

@main struct HaggleApp: App {
  @UIApplicationDelegateAdaptor private var delegate: AppDelegate
  var body: some Scene { WindowGroup { Root() } }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
  /// Tapped before Haggle had started
  @MainActor static var link: String?
  @MainActor static weak var model: Model?

  func application(_: UIApplication, didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return true
  }
  func userNotificationCenter(_: UNUserNotificationCenter, willPresent _: UNNotification) async -> UNNotificationPresentationOptions {
    [.banner, .sound]
  }
  func userNotificationCenter(_: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
    let link = response.notification.request.content.userInfo["link"] as? String
    await MainActor.run {
      if let link, let model = Self.model { model.open(link: link) } else { Self.link = link }
    }
  }
}

@MainActor private func makeModel() throws -> Model {
  var folder = URL.applicationSupportDirectory.appending(path: "Haggle")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  // Like the Android app: what is in here stays on this phone
  var values = URLResourceValues()
  values.isExcludedFromBackup = true
  try folder.setResourceValues(values)
  let store = try Store(SQLiteDb(path: folder.appending(path: "haggle.db").path))
  let address = (Bundle.main.object(forInfoDictionaryKey: "SolURL") as? String ?? "").trimmed
  #if DEBUG
    let standIns = true
  #else
    let standIns = false
  #endif
  let sol = Sol(server: address.isEmpty ? nil : URL(string: address), standIns: standIns)
  #if targetEnvironment(simulator)
    let phone = SimulatorPhone()
  #else
    let phone = ScreenTimePhone()
  #endif
  let model = Model(store: store, phone: phone, sol: sol)
  AppDelegate.model = model
  return model
}

struct Root: View {
  @State private var model: Model?
  @State private var tried = false
  @State private var bars: EdgeInsets?
  @Environment(\.scenePhase) private var phase

  var body: some View {
    ZStack {
      Color.white.ignoresSafeArea()
      if let bars {
        Group {
          if let model { Shell(model: model) } else if tried { broken }
        }
        .environment(\.bars, bars)
      }
    }
    .background {
      // Measured apart from the screens, so the keyboard changes nothing here
      GeometryReader { room in
        Color.clear.onChange(of: room.size, initial: true) {
          let insets = room.safeAreaInsets
          Frame.k = fitScale(room.size.width, room.size.height + insets.top + insets.bottom)
          bars = insets
        }
      }
      .ignoresSafeArea(.keyboard)
    }
    .onAppear(perform: load)
    .onChange(of: phase, initial: true) {
      if phase == .active { model?.arrive() } else if phase == .background { model?.rest() }
    }
    .onOpenURL { model?.open(link: $0.absoluteString) }
  }

  private func load() {
    guard model == nil else { return }
    do { model = try makeModel() } catch { log(error) }
    tried = true
    if phase == .active { model?.arrive() }
    if let link = AppDelegate.link { model?.open(link: link) }
    AppDelegate.link = nil
  }

  /// A database that can't be read ends up here, so the help numbers must too.
  private var broken: some View {
    ScrollView {
      VStack(spacing: 12.u) {
        Text("Haggle couldn’t load.").type(.sans, 17)
        Pill("Try again", .quiet, action: load)
        HelpPanel()
      }
      .padding(.vertical, 48.u)
    }
    .foregroundStyle(Color.ink)
  }
}

struct Shell: View {
  @Bindable var model: Model
  var body: some View {
    NavigationStack(path: $model.path) {
      Group { if model.settings.setupDone { Tabs() } else { Welcome() } }
        .environment(\.isTop, model.path.isEmpty)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: Page.self) { page in
          screen(page.route)
            .toolbar(.hidden, for: .navigationBar)
            .environment(\.page, page).environment(\.isTop, model.isTop(page))
            .modifier(Melt(on: page.route.fades))
        }
    }
    .environment(model)
    .preferredColorScheme(model.darkSky ? .dark : .light)
    .alert(
      model.notice?.title ?? "", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } }), presenting: model.notice
    ) { notice in
      ForEach(Array(notice.choices.enumerated()), id: \.offset) { _, choice in Button(choice.title, role: choice.role, action: choice.action) }
    } message: { Text($0.text) }
  }

  @ViewBuilder private func screen(_ route: Route) -> some View {
    switch route {
    case .welcome: Welcome()
    case .apps: PickApps()
    case .goal: Goal()
    case .permissions: PermissionsScreen()
    case .ready: Ready()
    case .limits(let i, let add, let set): SetLimit(i: i, add: add, set: set)
    case .meet(let preview): MeetSol(preview: preview)
    case .app(let id): AppDetail(id: id)
    case .settings: SettingsScreen()
    case .hours: Hours()
    case .deals: DealsScreen()
    case .memory: Memory()
    case .privacy: Privacy()
    case .solStyle: HowSolTalks()
    case .blockingOff: BlockingOff()
    case .help: HelpScreen()
    case .missing: Missing()
    case .ask(let id): AskStart(id: id)
    case .chat(let id): Chat(id: id)
    case .closed(let id): Closed(id: id)
    case .deal(let id): DealScreen(id: id)
    case .notNow(let id): NotNow(id: id)
    case .urgent(let id): Urgent(id: id)
    case .kept(let off, let day): KeptScreen(off: off, day: day)
    case .offline(let id, let asked, let reason, let typed): Offline(id: id, asked: asked, reason: reason, typed: typed)
    case .sell(let id): Sell(id: id)
    case .sold(let id): Sold(id: id)
    case .fiveLeft(let id): FiveLeft(id: id)
    case .round: RoundScreen()
    case .quit: FocusQuit()
    }
  }
}

private struct Melt: ViewModifier {
  let on: Bool
  func body(content: Content) -> some View {
    if on, #available(iOS 27.0, *) { content.navigationTransition(.crossFade) } else { content }
  }
}

/// A later tab lies on top of an earlier one: it glides in over it, and away again.
struct Tabs: View {
  @Environment(Model.self) private var model
  @Environment(\.isTop) private var isTop
  @Environment(\.accessibilityReduceMotion) private var reduced
  var body: some View {
    let now = Tab.allCases.firstIndex(of: model.tab) ?? 0
    ZStack(alignment: .bottom) {
      ForEach(Array(Tab.allCases.enumerated()), id: \.element) { i, tab in
        Group {
          switch tab {
          case .today: TodayScreen()
          case .focus: FocusScreen()
          case .sol: SolScreen()
          case .week: WeekScreen()
          }
        }
        .environment(\.isTop, isTop && i == now)
        .offset(x: i <= now ? 0 : 56).opacity(i <= now ? 1 : 0)
        .allowsHitTesting(i == now).accessibilityHidden(i != now).zIndex(Double(i))
      }
      TabBar(current: model.tab).zIndex(9)
    }
    .ignoresSafeArea(.container)
    .animation(reduced ? nil : .easeOut(duration: 0.24), value: model.tab)
    .ignoresSafeArea(.keyboard)
  }
}

/// Swiping back works without iOS's own bar on top, except over edited block hours.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
  open override func viewDidLoad() {
    super.viewDidLoad()
    interactivePopGestureRecognizer?.delegate = self
    interactiveContentPopGestureRecognizer?.delegate = self
  }
  public func gestureRecognizerShouldBegin(_: UIGestureRecognizer) -> Bool {
    viewControllers.count > 1 && AppDelegate.model?.keepPage != true
  }
}

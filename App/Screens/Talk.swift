import HaggleCore
import SwiftUI

/// A chat with Sol: about more time, or about selling what is left of today. The rules about when an answer
/// still counts live here, and the screens only draw.
@MainActor @Observable class Talk {
  let id: String
  @ObservationIgnored let model: Model
  @ObservationIgnored let page: Page?
  var messages: [SolRequest.Turn] = []
  var draft = ""
  private(set) var busy = false
  /// Danger was seen: from then on there is only help
  private(set) var danger = false
  /// A tap on Take is being worked on
  @ObservationIgnored fileprivate var taking = false
  @ObservationIgnored fileprivate var changedAt = 0

  init(_ id: String, _ model: Model, _ page: Page?) { (self.id, self.model, self.page) = (id, model, page) }

  var isPractice: Bool { id == practice }
  var name: String { isPractice ? "Practice" : model.limited(id)?.label ?? "" }
  fileprivate var alive: Bool { model.path.contains { $0.id == page?.id } }
  fileprivate var inFront: Bool { model.isTop(page) }

  fileprivate func say(_ text: String) {
    messages.append(.init(from: .sol, text: text))
    announce(danger ? "\(text) \(helpLine)" : text)
  }

  // For each kind of chat
  fileprivate var ready: Bool { false }
  fileprivate func request(_ message: String, _ history: [SolRequest.Turn]) async throws -> SolReply { throw CancellationError() }
  fileprivate func answered(_ reply: SolReply) async {}
  fileprivate func unanswered() {}
  fileprivate func dropCard() {}

  fileprivate func flag(_ reply: SolReply) {
    danger = true
    let unlocked = isPractice || model.openForDanger(id)
    // Acted on even after they moved on: bring the help to them
    if !inFront {
      model.handoff.hand(id, Opening(danger: true))
      return model.push(.chat(id))
    }
    dropCard()
    if !reply.text.isEmpty { say(reply.text) }
    if !unlocked { say(openFailed) }
  }
  fileprivate func startInDanger() {
    danger = true
    messages = [.init(from: .sol, text: dangerReply.text)]
  }

  func send(_ text: String) {
    let message = text.trimmed
    if message.isEmpty { return }
    // Checked on the phone, before any request and whatever else is going on
    if isDanger(message) {
      draft = ""
      messages.append(.init(from: .you, text: message))
      return flag(dangerReply)
    }
    guard !busy, !danger, ready, model.settings.solOn else { return }
    busy = true
    draft = ""
    let history = messages
    messages.append(.init(from: .you, text: message))
    Task {
      defer { busy = false }
      do {
        let reply = try await request(message, history)
        if reply.kind == .danger { return flag(reply) }
        // Nothing is offered or recorded after a danger flag, or once they have left
        if danger || !alive { return }
        await answered(reply)
      } catch {
        log(error)
        if !danger, alive, inFront { unanswered() }
      }
    }
  }

  /// Before taking an offer: nil when it may go on, after a fresh total of today's use.
  fileprivate func mayTake() async -> Bool {
    // Terms that just changed under a finger have not been read yet
    guard !taking, !danger, nowMs() - changedAt >= 1000 else { return false }
    taking = true
    let problem = await model.usageProblem()
    // Left, or something worse came up, while the total was read
    if !inFront || danger {
      taking = false
      return false
    }
    if let problem {
      taking = false
      say(problem)
      return false
    }
    return true
  }
  func open() async { if await !model.openApp(id) { say(openFailed) } }
}

// MARK: More time

@MainActor @Observable final class AskTalk: Talk {
  struct Card {
    var offer: RawOffer
    /// What had been asked for when this was offered, so later words cannot reprice it
    var asked: Int
    var terms: Terms
  }
  private(set) var card: Card?
  let reason: String
  @ObservationIgnored private(set) var asked: Int?
  @ObservationIgnored private var typed: Bool
  private static let practiceLimit = 30
  /// When no number of minutes was said, Sol may offer up to this
  private static let unsaid = 15
  let off: Bool

  override init(_ id: String, _ model: Model, _ page: Page?) {
    let opening = model.handoff.peek(id)
    model.handoff.drop()
    asked = opening.asked.flatMap { Int($0) }
    reason = opening.reason ?? ""
    typed = opening.typed
    let settings = model.settings
    off = id == practice && !settings.solOn
    super.init(id, model, page)
    if opening.danger { startInDanger() } else if off { messages = [.init(from: .sol, text: "Sol is switched off.")] } else if let message = opening.message {
      send(message)
      typed = opening.typed
    } else {
      messages = [.init(from: .sol, text: HaggleCore.opening(settings.manner, settings.name))]
    }
  }

  fileprivate override var ready: Bool {
    if isPractice { return true }
    guard let app = model.limited(id) else { return false }
    return app.extraUntil == nil && app.waitUntil == nil && app.sold == nil
  }
  fileprivate override func dropCard() { card = nil }

  override func send(_ text: String) {
    if !busy, !danger { asked = minutesIn(text) ?? asked }
    typed = true
    super.send(text)
  }

  fileprivate override func request(_ message: String, _ history: [SolRequest.Turn]) async throws -> SolReply {
    let app = model.limited(id)
    return try await model.askSol(message, history, .init(name: name, limit: isPractice ? Self.practiceLimit : app?.set ?? app?.today ?? 0))
  }

  /// The offer after the deal rules. Nothing is shown that they have not priced.
  private func price(_ offer: RawOffer, _ asked: Int) -> Quote {
    if !isPractice { return model.read { try $0.quote(id, .raw(offer), asked, $1) } ?? .no(.offer) }
    guard let checked = checkOffer(offer, asked, model.settings.firmness, Self.practiceLimit) else { return .no(.offer) }
    return .yes(
      Terms(minutes: checked.minutes, price: checked.price, until: 0, tomorrow: Self.practiceLimit - checked.price, was: Self.practiceLimit))
  }

  fileprivate override func answered(_ reply: SolReply) async {
    if reply.kind == .notNow {
      say(reply.text)
      card = nil
      if isPractice { return }
      model.save { store, now in _ = try store.recordNotNow(id, asked ?? 0, reason, reply.text, now) }
      if inFront { model.replace(.notNow(id)) }
    } else if let offer = reply.offer {
      // A quote needs a fresh total
      if !isPractice, let problem = await model.usageProblem() {
        card = nil
        return say(problem)
      }
      if danger || !alive { return }
      let most = asked ?? Self.unsaid
      switch price(offer, most) {
      case .yes(let terms):
        card = Card(offer: offer, asked: most, terms: terms)
        say(wordsFor(reply.text, offer, Offer(minutes: terms.minutes, price: terms.price)))
      case .no(let why):
        card = nil
        say(noDeal(why))
      }
    } else {
      say(reply.text)
    }
  }
  fileprivate override func unanswered() {
    if isPractice { say("I can’t be reached right now.") } else {
      model.replace(.offline(id, asked: asked ?? 0, reason: reason, typed: typed))
    }
  }

  func leave() { isPractice ? model.back() : model.leave(id, asked ?? 0, reason) }

  func take() async {
    guard let card else { return }
    if isPractice { return model.back() }
    guard await mayTake() else { return }
    defer { taking = false }
    // Priced again: closing time or midnight may have passed since the card appeared
    guard case .yes(let fresh) = price(card.offer, card.asked), fresh.sameCard(card.terms) else {
      changedAt = nowMs()
      switch price(card.offer, card.asked) {
      case .yes(let terms):
        self.card?.terms = terms
        say(termsChanged)
      case .no(let why):
        self.card = nil
        say(noDeal(why))
      }
      return
    }
    switch model.take(id, .raw(card.offer), card.asked, reason) {
    case .yes: model.replace(.deal(id))
    // The card stays, to try again
    case .blocker: say(notOpened)
    case .no(let why):
      self.card = nil
      say(noDeal(why))
    }
  }
}

extension Model {
  func take(_ id: String, _ offer: OfferInput, _ asked: Int, _ reason: String) -> DealResult {
    defer { save { _, _ in } }
    do {
      let result = try takeDeal(store, { try sync.send() }, id, offer, asked, reason, nowMs())
      if case .yes = result { Haptic.confirm() }
      return result
    } catch {
      log(error)
      return .blocker
    }
  }
}

/// The messages, then the card or the help, always scrolled to the end.
struct TalkFrame<Card: View, Under: View>: View {
  @Bindable var talk: Talk
  let subtitle: String
  let hint: String?
  let onClose: () -> Void
  var onUrgent: (() -> Void)?
  @FocusState.Binding var typing: Bool
  @ViewBuilder var card: Card
  @ViewBuilder var under: Under
  @Environment(\.bars) private var bars
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    VStack(spacing: 0) {
      SolHeader(subtitle: subtitle, onClose: onClose, onUrgent: onUrgent).padding(.top, max(66.u, bars.top + 10))
      ScrollView {
        VStack(spacing: 0) {
          VStack(spacing: 16.u) {
            ForEach(Array(talk.messages.enumerated()), id: \.offset) { _, message in
              Bubble(from: message.from, text: message.text)
                // The danger reply is never faded in
                .transition(talk.danger || reduced ? .identity : .opacity.combined(with: .offset(y: 8)))
            }
            if talk.busy { Bubble(from: .sol, text: "…") }
          }
          .padding(.horizontal, 22.u).padding(.top, 16.u).padding(.bottom, 18.u)
          if talk.danger {
            HelpPanel {
              Pill(talk.isPractice ? "Close" : "Open \(talk.name)") {
                if talk.isPractice { talk.model.back() } else { Task { await talk.open() } }
              }
            }
          } else {
            card.transition(reduced ? .identity : .opacity.combined(with: .offset(y: 8)))
          }
        }
        .padding(.bottom, 14.u)
      }
      .defaultScrollAnchor(.bottom).defaultScrollAnchor(.bottom, for: .sizeChanges)
      .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively).scrollClipDisabled()
      Group {
        if let hint, !talk.danger {
          Composer(text: $talk.draft, hint: hint, busy: talk.busy && !isDanger(talk.draft), typing: $typing) { talk.send(talk.draft) }
        }
        under
      }
      .padding(.bottom, typing ? 10.u : max(30.u, bars.bottom + 2))
    }
    .animation(.easeOut(duration: 0.25), value: talk.messages.count)
    .ignoresSafeArea(.container).background { Sky(.chat) }.foregroundStyle(Color.ink)
  }
}

struct Chat: View {
  @Environment(Model.self) private var model
  @Environment(\.page) private var page
  let id: String
  @State private var talk: AskTalk?
  @FocusState private var typing: Bool

  var body: some View {
    Group {
      if let talk {
        TalkFrame(
          talk: talk, subtitle: talk.isPractice ? "Practice, nothing is saved" : "\(talk.name), limit reached",
          hint: talk.off ? nil : talk.card == nil ? "Message Sol" : "Make another offer",
          onClose: { talk.danger ? model.back() : talk.leave() }, onUrgent: talk.isPractice ? nil : { model.push(.urgent(id)) },
          typing: $typing
        ) {
          if let card = talk.card {
            OfferCard(
              minutes: card.terms.minutes, busy: talk.busy, compact: typing, decline: ("No thanks", { talk.leave() }),
              accept: ("Take \(card.terms.minutes)", { Task { await talk.take() } })
            ) {
              Cost(label: "Tomorrow", value: "\(card.terms.tomorrow) min, not \(card.terms.was)")
              // Only words short enough to be a label
              if !talk.reason.isEmpty, talk.reason.count <= 24 { Cost(label: "For", value: talk.reason, trailing: true) }
            }
          }
        } under: { EmptyView() }
      } else {
        Sky(.chat)
      }
    }
    .onAppear { if talk == nil { talk = AskTalk(id, model, page) } }
  }
}

// MARK: Selling

@MainActor @Observable final class SellTalk: Talk {
  /// Nothing to sell: say so, and leave a way out
  private(set) var over = false
  private(set) var card: Sale?

  func start() async {
    let problem = await model.usageProblem()
    if danger || card != nil { return }
    if let problem { return finish(problem) }
    switch quote(nil) {
    case .yes(let sale):
      card = sale
      say("Stop now and I’ll give you \(sale.bonus) extra tomorrow.")
    case .no(let why): finish(noSale(why))
    }
  }
  private func finish(_ text: String) {
    (card, over) = (nil, true)
    say(text)
  }
  private func quote(_ bonus: Int?) -> SaleQuote { model.read { try $0.quoteSale(id, bonus, $1) } ?? .no(.short) }

  fileprivate override var ready: Bool { card != nil }
  fileprivate override func dropCard() { card = nil }
  fileprivate override func request(_ message: String, _ history: [SolRequest.Turn]) async throws -> SolReply {
    let (app, sale) = (model.limited(id), card)
    return try await model.askSol(
      message, history, .init(name: name, limit: app?.set ?? app?.today ?? 0),
      selling: sale.map { .init(left: $0.minutes, cap: $0.cap, current: $0.bonus) })
  }
  fileprivate override func answered(_ reply: SolReply) async {
    guard let bonus = reply.bonus, bonus > 0, let card else { return say(reply.text) }
    if let problem = await model.usageProblem() { return say(problem) }
    if danger || !alive { return }
    // Never lower than what is already on the card
    switch quote(max(card.bonus, bonus)) {
    case .no(let why): finish(noSale(why))
    case .yes(let sale):
      self.card = sale
      // The rules may have paid less than Sol said: then the words follow the card
      say(sale.bonus == bonus ? reply.text : "\(sale.bonus) extra tomorrow. That’s my offer.")
    }
  }
  fileprivate override func unanswered() { say("I can’t be reached right now. My offer still stands.") }

  func take() async {
    guard let card, await mayTake() else { return }
    defer { taking = false }
    // Priced again: minutes go by, and closing time comes nearer
    switch quote(card.bonus) {
    case .no(let why):
      changedAt = nowMs()
      return finish(noSale(why))
    // Everything the card says, so nobody sells on terms they were not shown
    case .yes(let fresh) where (fresh.minutes, fresh.bonus, fresh.tomorrow, fresh.was) != (card.minutes, card.bonus, card.tomorrow, card.was):
      changedAt = nowMs()
      self.card = fresh
      return say(termsChanged)
    case .yes: break
    }
    let result = (try? takeSale(model.store, { try model.sync.send() }, id, card.bonus, nowMs())) ?? .blocker
    model.save { _, _ in }
    switch result {
    case .yes:
      Haptic.confirm()
      model.replace(.sold(id))
    // The card stays, to try again
    case .blocker: say(notSold)
    case .no(let why): finish(noSale(why))
    }
  }
}

struct Sell: View {
  @Environment(Model.self) private var model
  @Environment(\.page) private var page
  let id: String
  @State private var talk: SellTalk?
  @FocusState private var typing: Bool

  var body: some View {
    Group {
      if let talk {
        let on = model.settings.solOn
        TalkFrame(
          talk: talk, subtitle: talk.card.map { "\(talk.name), \($0.minutes) \(minutesWord($0.minutes)) left" } ?? talk.name,
          hint: talk.card != nil && on ? "Make another offer" : nil,
          onClose: {
            if talk.danger { model.back() } else if talk.card != nil { Task { await talk.open() } } else { model.home() }
          }, typing: $typing
        ) {
          if let card = talk.card {
            OfferCard(
              minutes: card.bonus, sign: "+", unit: "tomorrow", busy: talk.busy, compact: typing,
              decline: ("Keep my time", { Task { await talk.open() } }), accept: ("Sell for \(card.bonus)", { Task { await talk.take() } })
            ) {
              Cost(label: "You give up", value: "\(card.minutes) min today")
              Cost(label: "Tomorrow", value: "\(card.tomorrow) min, not \(card.was)", trailing: true)
            }
          }
        } under: {
          if talk.over, !talk.danger { Pill("Back to today") { model.home() }.padding(.horizontal, 20.u) }
        }
      } else {
        Sky(.chat)
      }
    }
    .task {
      if talk != nil { return }
      if model.limited(id)?.sold != nil { return model.replace(.sold(id)) }
      let new = SellTalk(id, model, page)
      talk = new
      await new.start()
    }
  }
}

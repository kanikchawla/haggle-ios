import HaggleCore
import SwiftUI

private let words = ["", "one", "two", "three", "four"]
private let ordinals = ["", "First", "Second", "Third", "Fourth"]

struct FocusScreen: View {
  @Environment(Model.self) private var model
  @State private var minutes = 25
  @State private var rounds = 2
  @State private var failed = false

  var body: some View {
    let apps = model.read { try $0.apps($1) } ?? []
    // Only the sky while a round runs, so Start never flashes
    if model.focus(nowMs())?.session.running == true { Sky(.day) } else {
      Screen(.day, top: 76, bottom: underMenu) {
        Headline(lead: "Close things", italic: "for a while", size: 40).multilineTextAlignment(.center)
          .foregroundStyle(.white).padding(.horizontal, 20.u)
        Spacer(minLength: 26.u)
        HStack(spacing: 18.u) {
          StepButton(glyph: .minus, label: "Five minutes less") { change(-5) }.disabled(minutes <= 5)
          Dial(
            progress: Double(minutes) / 60, size: 236, label: "Each round", value: String(minutes), caption: "minutes",
            captionSize: 17, valueSize: 88, bounce: true, spoken: "Each round, \(minutes) minutes of up to 60")
          StepButton(glyph: .plus, label: "Five minutes more") { change(5) }.disabled(minutes >= 60)
        }
        HStack(spacing: 8.u) {
          ForEach([1, 2, 4], id: \.self) { n in
            Choice(label: n == 1 ? "1 round" : "\(n) rounds", selected: rounds == n, onSky: true, wide: true) { rounds = n }
          }
        }
        .padding(.horizontal, 20.u).padding(.top, 30.u)
        TimelineView(.everyMinute) { _ in
          let done = clockAt(nowMs() + (rounds * minutes + (rounds - 1) * 5) * minuteMs)
          Text(rounds == 1 ? "Done at \(done)" : "5 minute break in between, done at \(done)").type(.serif, 16, 21)
            .foregroundStyle(.white).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20.u).padding(.top, 14.u)
        Spacer(minLength: 16.u)
        AppsCard(
          apps: apps, text: apps.isEmpty ? "No apps chosen yet" : "\(apps.count) \(apps.count == 1 ? "app" : "apps") will close"
        ) { model.push(.apps) }
        .padding(.bottom, 10.u)
        if failed { Text("Focus could not start. Try again.").type(.sans, 15).padding(.bottom, 8.u) }
        Pill("Start", .white) {
          // Nothing to close: choose apps first
          if apps.isEmpty { return model.push(.apps) }
          failed = !model.change { store, now in try store.startFocus(minutes, rounds, now) }
          if !failed { model.push(.round) }
        }
        .padding(.horizontal, 20.u)
      }
    }
  }
  private func change(_ by: Int) {
    minutes += by
    announce("\(minutes) minutes")
  }
}

/// The round, the break or the end, whichever it is now.
struct RoundScreen: View {
  @Environment(Model.self) private var model
  @Environment(\.isTop) private var isTop
  var body: some View {
    Clocked { now in
      if let (session, state) = model.focus(now) {
        Group {
          switch state.phase {
          case .round: round(session, state)
          case .break: pause(state)
          case .done: FocusDone(session: session)
          }
        }
        .onChange(of: state.phase) { _, phase in
          // A round ended this moment, not a while ago
          if phase == .break || (phase == .done && !session.endedEarly) { Haptic.confirm() }
          do { try model.sync.send() } catch { log(error) }
        }
      } else {
        Sky(.day).onAppear { model.home(.focus) }
      }
    }
  }

  private func spoken(_ state: RoundState) -> String { "\(state.left / 60_000) minutes \(state.left / 1000 % 60) seconds" }

  private func round(_ session: Focus, _ state: RoundState) -> some View {
    let rounds = session.windows.count
    let which = rounds == 1 ? "One round" : "\(ordinals[safe: state.round] ?? "") of \(words[safe: rounds] ?? "") rounds"
    let apps = model.read { try $0.apps($1) } ?? []
    return Screen(.day, top: 80, bottom: 34) {
      Text("Focus").type(.medium, 17, 22).foregroundStyle(.white).accessibilityAddTraits(.isHeader).padding(.bottom, 64.u)
      Dial(
        progress: state.share, size: 332, label: "Until \(clockAt(state.endsAt))", labelSize: 19, value: countdown(state.left),
        caption: which, captionSize: 17, valueSize: 100,
        spoken: "\(spoken(state)) left, until \(clockAt(state.endsAt)). \(which)")
      // One bar a round, with a short one for each break
      HStack(spacing: 6.u) {
        ForEach(0..<(rounds * 2 - 1), id: \.self) { i in
          Capsule().fill(.white.opacity(i < state.round * 2 - 1 ? 1 : 0.45)).frame(maxWidth: i % 2 == 1 ? 18.u : 64.u).frame(height: 8.u)
        }
      }
      .padding(.horizontal, 20.u).padding(.top, 38.u).accessibilityHidden(true)
      Spacer(minLength: 16.u)
      if !apps.isEmpty { AppsCard(apps: apps, text: "Closed until you’re done").padding(.bottom, 14.u) }
      Pill("End early") { model.push(.quit) }.padding(.horizontal, 20.u)
    }
  }

  private func pause(_ state: RoundState) -> some View {
    let next = words[safe: state.round + 1] ?? "\(state.round + 1)"
    return Screen(.garden, top: 92, bottom: 28) {
      VStack(spacing: 10.u) {
        Headline(lead: "Look up,", italic: "stretch a bit", size: 38, inline: true)
        Text("Your apps are open until the break ends.").type(.serif, 17, 22)
      }
      .multilineTextAlignment(.center).foregroundStyle(.white).padding(.horizontal, 20.u).padding(.bottom, 52.u)
      Dial(
        progress: state.share, size: 300, color: Color(0xD9FFE9), label: "Break", labelSize: 19, value: countdown(state.left),
        caption: "Round \(next) starts by itself", captionSize: 17, valueSize: 98,
        spoken: "Break, \(spoken(state)) left. Round \(next) starts by itself")
      Spacer(minLength: 16.u)
      VStack(spacing: 4.u) {
        Pill("Start round \(next) now") { model.change { store, now in try store.skipBreak(now) } }
        Pill("Stop here", .quiet) { model.change { store, now in try store.endFocus(now) } }
      }
      .padding(.horizontal, 20.u)
    }
  }
}

struct FocusQuit: View {
  @Environment(Model.self) private var model
  var body: some View {
    Clocked { now in
      let live = model.focus(now)
      let state = live?.state ?? RoundState(phase: .done)
      let minutes = live?.session.minutes ?? 0
      let place = "in round \(words[safe: state.round] ?? "")"
      Screen(.day, top: 96) {
        Dial(
          progress: state.share, size: 290, label: "Still to go", labelSize: 18, value: countdown(state.left), caption: place,
          captionSize: 17, valueSize: 92,
          spoken: "Still to go: \(state.left / 60_000) minutes \(state.left / 1000 % 60) seconds \(place)")
        Spacer(minLength: 16.u)
        Sheet(gap: 4, side: 20, top: 30, bottom: 28) {
          VStack(spacing: 10.u) {
            Headline(lead: "Stop", italic: "here?", size: 40, inline: true)
            Text(
              (minutes == 0 ? "" : minutes == 1 ? "The 1 minute you’ve done still counts. " : "The \(minutes) minutes you’ve done still count. ")
                + "Your apps go back to their normal limits."
            ).type(.sans, 17, 22).foregroundStyle(Color.slate)
          }
          .multilineTextAlignment(.center).padding(.horizontal, 10.u).padding(.bottom, 24.u)
          Pill("Keep going") { model.back() }
          Pill("End focus", .quiet) {
            model.change { store, now in try store.endFocus(now) }
            model.home()
          }
        }
      }
      .onChange(of: state.phase, initial: true) { _, phase in
        // Ending it here has already gone home
        if phase != .round, model.path.last?.route == .quit { model.replace(.round) }
      }
    }
  }
}

struct FocusDone: View {
  @Environment(Model.self) private var model
  let session: Focus
  @State private var note = ""
  @State private var failed = false
  @FocusState private var typing: Bool

  var body: some View {
    let rounds = session.windows.count
    let count = "\(words[safe: rounds] ?? "\(rounds)") \(rounds == 1 ? "round" : "rounds")"
    Screen(.done, top: 78, bottom: 28) {
      Orb(size: 210, color: Color(0x14976A), breathe: true) { Icon(.tick, 72, stroke: 1.4) }
      VStack(spacing: 12.u) {
        Headline(lead: "\(session.minutes) \(minutesWord(session.minutes)),", italic: "all yours", size: 48)
        Text(count.prefix(1).uppercased() + count.dropFirst() + (session.endedEarly ? ", and you stopped at the break." : ", and you didn’t end early."))
          .type(.sans, 17, 22).foregroundStyle(Color.slate)
      }
      .multilineTextAlignment(.center).padding(.horizontal, 24.u)
      VStack(alignment: .leading, spacing: 8.u) {
        Text("What did you get done?").type(.sans, 16, 21).foregroundStyle(Color.slate)
        TextField("", text: $note, prompt: Text("Optional").foregroundStyle(Color.slate), axis: .vertical)
          .lineLimit(3...6).type(.serif, 18, 25).tint(.brand).focused($typing)
          .padding(.horizontal, 20.u).padding(.vertical, 16.u).background(Color.mist, in: .rect(cornerRadius: 26.u))
          .accessibilityLabel("What did you get done?")
          .onChange(of: note) { if note.count > 500 { note = String(note.prefix(500)) } }
      }
      .padding(.horizontal, 20.u).padding(.top, 36.u)
      Spacer(minLength: 16.u)
      VStack(spacing: 4.u) {
        if failed { Text("That could not be saved. Try again.").type(.sans, 15).foregroundStyle(Color.failure).padding(.bottom, 8.u) }
        Pill("Save") { leave(.week) }
        Pill("Go again", .quiet) { leave(.focus) }
      }
      .padding(.horizontal, 20.u)
    }
    .onAppear {
      note = session.note
      // The last round's end tells sessions apart even after "delete my data"
      if let end = session.windows.last?.end { model.save { store, _ in try store.saveSettings { $0.focusSeen = end } } }
    }
    // Leaving by any way keeps what was typed
    .onDisappear { if note != session.note { model.save { store, _ in try store.saveFocusNote(session.id, note) } } }
  }
  private func leave(_ tab: Tab) {
    typing = false
    failed = note != session.note && !model.save { store, _ in try store.saveFocusNote(session.id, note) }
    if !failed { model.home(tab) }
  }
}

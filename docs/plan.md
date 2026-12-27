# Build plan

1. `HaggleCore` rules, store, Sol, danger. Proof: the Android app's own `lib/*.test.ts` run unmodified
   against the Swift code (`Tools/parity`).
2. Engine, cover words, timer planning. Proof: Swift ports of the Kotlin `EngineTest`, `ChangesAtTest`,
   `WordsTest`, plus tests for the iPhone-only timer planning.
3. Screen Time layer and the three extensions. Proof: typecheck against Apple's SDK; then a real iPhone.
4. `HaggleUI`, all screens. Proof: renders compared with `docs/design/screens`.
5. Xcode project, signing settings, README with iPhone steps. Proof: a build in Xcode.

Most likely to bite: a threshold firing before the minutes total catches up; the phone asleep across a
deal's end; midnight with a deal running; permission withdrawn; more than 20 timers. Each has a test in 2.

# Swift and SwiftUI conventions

Read when writing Swift. Adapted from Paul Hudson's SwiftAgents guide, cut to what Ovra needs.

## Project
- iOS 18 minimum, Swift 6 language mode, strict concurrency. No third-party packages without asking.
- `ios/Ovra/` uses synchronized folders: create files on disk in the right folder and Xcode picks them
  up. Never edit `project.pbxproj`; if a target, capability or build setting must change, ask Ishar.
- Feature code lives in `ios/Ovra/Features/<Feature>/`; shared UI in `ios/Ovra/Shared/`.
- `ios/OvraCore` holds every calculation and rule. It imports Foundation only: no SwiftUI, UIKit,
  HealthKit or networking. Views never do arithmetic beyond layout.

## State and concurrency
- Shared state: `@Observable` classes marked `@MainActor`, owned with `@State`, passed with
  `@Environment` or `@Bindable`. No `ObservableObject`, `@Published`, `@StateObject`.
- async/await only. No `DispatchQueue`, no completion handlers where an async API exists.
- No force unwraps or `try!` outside tests.
- Time is injected: pass a `Clock`/`now` and `TimeZone`; never call `Date()` inside OvraCore logic.

## Numbers, units and text
- Weights stored as kilograms in `Double`; convert with `Measurement<UnitMass>` at the edges.
- Format with `FormatStyle` (`.number.precision(...)`, `Measurement.FormatStyle`, `Date.FormatStyle`);
  never `String(format:)` or `DateFormatter`.
- Parse user input with the user's locale (`82,5` in `de_DE`).
- User-facing strings go in `Localizable.xcstrings`.
- Search filtering uses `localizedStandardContains()`.

## SwiftUI
- `NavigationStack` + `navigationDestination(for:)`; `Tab` API for tabs.
- `foregroundStyle()`, `clipShape(.rect(cornerRadius:))`, `Button` instead of `onTapGesture` for taps.
- Two-parameter or zero-parameter `onChange`. `Task.sleep(for:)`.
- Split views into new `View` structs, not computed properties. Avoid `AnyView` and `GeometryReader`
  where `containerRelativeFrame` or `visualEffect` works.
- Dynamic Type everywhere; no fixed font sizes. Every interactive element gets an
  `accessibilityIdentifier` (`<screen>.<element>`) so UI tests and qa-ios can find it.

## Tests
- Swift Testing: `@Suite`, `@Test func behaviourInPlainWords()`, `#expect`, `#require`.
- Parameterised tests (`@Test(arguments:)`) for unit and locale tables.
- XCUITest only for flows a unit test can't prove; find elements by accessibility identifier.

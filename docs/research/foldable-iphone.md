# What iOS 27 gives apps on the foldable iPhone (iPhone Duo)

Research for #136, a child of the map #135 (Grimoire for iPhone v1, designed for the foldable iPhone). Checked on 2026-12-04 against Xcode 27.2 (27B52), the iPhoneOS 27.2 SDK, and Apple's iPhone Duo documentation and tech talks.

## Answer in brief

- **Folding or unfolding the device resizes the scene. It does not relaunch the app.** The process, the scene, and the view and view-controller instances all stay the same. Text input, scroll position, and the keyboard editing session carry over. Treat it as a size-class and trait change ([group lab summary][lab-summary]; [Lab 10/13][lab1013] at 39:26).
- **Size classes:** the outer display is compact width (regular height in portrait, compact height in landscape), like other iPhones. The full-screen inner display is **regular × regular** ([Prepare your app for iPhone Duo][tt-prepare], 2:46).
- **Fold state for layout** comes from **reserved regions** (`.division` for the fold, `.occlusion` for cameras) and **`ArrangementView`**. **Hinge state** (`onHingeChange`, `UIHingeInteraction`) is only for input and effects. Apple says not to drive layout from it. All of these are iOS 27.1+.
- **Vertical bars:** if you build with the iOS 27.1+ SDK, the toolbar, navigation bar, and tab bar move to a **vertical bar on the side** on the outer display and on the inner display in landscape. On the inner display in portrait, the bars stay horizontal.
- **Simulator:** Xcode 27.1+ ships an **iPhone Duo** device type, which is installed here. Device Hub has buttons to open, close, rotate, and fold the device. `simctl` has no command to fold or unfold it.

## 1. APIs that expose fold and hinge state

Everything below is new in **iOS 27.1** (`@available(anyAppleOS 27.1, *)`, `API_AVAILABLE(ios(27.1))`). Grimoire's iOS deployment target is `27.0` (`project.yml`). Each use therefore needs `if #available(iOS 27.1, *)`, or we raise the target to 27.1.

### Hinge (input and effects only)

| SwiftUI (SwiftUICore) | UIKit |
| --- | --- |
| `View.onHingeChange(isEnabled:_:)` with `(old: DeviceHingeContext, new: DeviceHingeContext)` | `UIHingeInteraction(updateHandler:)` added to a view |
| `DeviceHingeContext.hinge: DeviceHinge?` (`nil` means the device has no hinge) | `UIHingeInteractionUpdate.hinge: UIHinge?` |
| `DeviceHinge.status` (`.closed`, `.partiallyOpen`, `.fullyOpen`) and `.angle: Angle` | `UIHinge.status` (`UIHinge.Status`) and `.angle` (radians) |

The [UIHingeInteraction docs][uihinge] say: *"Don't use hinge updates for layout. To adapt your layout to the fold, use `UIArrangementViewController` or `UIView.ReservedRegion` instead."* Hinge updates arrive at whatever rate the system chooses. Reserved-region updates arrive during a layout pass, which may be animated. The [scenes tech talk][tt-scenes] (2:35) says the same thing. Sources: SDK headers `UIKit.framework/Headers/UIHinge.h` and `UIHingeInteraction.h`, and the SwiftUICore swiftinterface.

### Reserved regions (layout around the fold and cameras)

- SwiftUI: `GeometryProxy.reservedRegions(kind:options:layoutDirectionBehavior:) -> [ReservedRegion]`.
- UIKit: `UIView.reservedRegions(kind:options:)` (`UIViewReservedRegion`).
- `ReservedRegion` exposes `kind`, `frame`, `margins`, and `isActive`, and has a stable `id`.
  - `frame` is in the view's own coordinate space and includes the margins. The margins are padding for interactive content.
- There are two kinds:
  - **`.division`**: *"a region where an element should divide into two separate regions"*. This is the fold.
  - **`.occlusion`**: a hardware element covers the content. The outer camera always occludes. The inner camera occludes only while it is active.
- **Active or inactive:** the fold region is **active only when the device is partially open**. When the device is fully open, the region still exists but is inactive.
  - Pass `.includeInactive` to see inactive regions as well.
- Sources: the header `UIViewReservedRegion.h` and [Preparing your app for iPhone Duo][overview] ("Adapt to reserved regions in your views").
- System components adapt to the fold on their own: alerts, context menus, sheets, and split views. Split views adjust their column widths to match the symmetry of the inner display ([HIG: Designing for iPhone Duo][hig]).

### Arrangement views (containers that adapt to the fold)

- SwiftUI: `ArrangementView { primary } secondary: { … }` with `.arrangementViewStyle(.automatic | .split | .overlay)`.
  - Tuning modifiers: `.split.axes(_:)`, `.splitArrangementLayoutRatio(_:)`, `.splitArrangementLayoutSize(...)`, and `.overlayArrangementEdge(_:)`.
  - Environment values: `splitArrangementAxis` and `overlayArrangementZIndex`.
- UIKit: `UIArrangementViewController`, with primary and secondary placements and `updateArrangement(_:animated:)`.
- **Split** puts the two views side by side when the container is wider than it is tall, and stacks them when it is taller than it is wide. Either way, it adjusts the split to avoid the fold.
- **Overlay** layers the primary view on top of the secondary view. When the device is partially open, the two views move to either side of the fold.
- Keep navigation containers (`NavigationSplitView`, `TabView`) **outside** arrangement views, not inside them ([HIG][hig]; [ArrangementView docs][arrangementview]).

### Vertical bars (affects every toolbar)

- To get vertical bars, build with the 27.1+ SDK and use system containers: `NavigationStack`, `NavigationSplitView`, or `TabView` with `.toolbar`.
  - Custom `UIToolbar` / `UINavigationBar` / `UITabBar` instances are ignored.
  - In a split view, only the detail column's bar goes vertical ([Raise the bar with iPhone Duo][tt-bars]).
- The system decides each item's axis. Items with a symbol go vertical; text-only items stay horizontal.
- Related SwiftUI APIs (27.0/27.1):
  - `ToolbarItem.axisBehavior(.horizontalOnly | .verticalPreferred)`
  - `.visibilityPriority`, `ToolbarOverflowMenu`, `.topBarPinnedTrailing`
  - `.toolbarVerticalCompressionBehavior(_:)`
  - `@Environment(\.toolbarVerticalEdge)` (in UIKit: `traitCollection.verticalBarEdge`)
- Opt out with `.toolbarVerticalBehavior(.disabled)` (UIKit: `preferredVerticalBarBehavior`). Apple reserves this for bottom-heavy single-page UIs, such as Calculator, and says to treat it as a stable choice.
- **Keyboard accessory bars stay attached to the keyboard. They never go vertical.**

## 2. Size classes and scene sizes

| State | Size classes | Physical display (from the simulator profile) |
| --- | --- | --- |
| Folded, outer display, portrait | compact width, regular height | 1398×2034 px @3x ≈ **466×678 pt** |
| Folded, outer display, landscape | compact × compact | same panel, rotated |
| Unfolded, inner display, full screen | **regular × regular** | 2007×2853 px @3x ≈ **669×951 pt** |
| Inner display, Split View multitasking | depends on the width you get | a fraction of the inner display |

- Source for the size classes: [Prepare your app for iPhone Duo][tt-prepare] (2:46–3:57).
- The pixel sizes come from `/Library/Developer/CoreSimulator/Profiles/DeviceTypes/iPhone Duo.simdevicetype/Contents/Resources/capabilities.plist` (`displays`: `LCD` and `LCD-1`, both at scale 3). The point sizes are my own arithmetic. Apple does not publish them, so measure the real scene size instead of hard-coding it.
- The outer display is **wider and shorter** than other iPhones. That is why the bars move to the side.
- The scene is **not** the screen.
  - It shrinks for Split View multitasking, and for a new "stacked video plus app" layout on the inner display.
  - Bars and the status bar sit outside the safe area, so safe areas are **asymmetric**.
  - The inner display **ignores the app's supported interface orientations**. Apple says never to make layout decisions from orientation or idiom ([tt-prepare][tt-prepare]; [Prepare page][prepare]).
- Results by SDK ([Prepare page][prepare]):
  - Built with the iOS 26 SDK: letterboxed.
  - Built with the iOS 27 SDK: fills most of the inner display, but avoids the status bar.
  - Built with the iOS 27.1+ SDK: full screen, with vertical bars.

## 3. What happens to a running app when the device folds or unfolds

- **The same process, scene, and view instances continue.** The app gets a resize plus trait and size-class changes. It does not get a scene disconnect or a relaunch.
  - `onAppear` / `onDisappear` are not expected to fire again ([Lab 10/13][lab1013], 39:26).
- **What the system preserves by itself:** in-memory state, text input, scroll position, and **the active keyboard editing session**. Closing the device while typing keeps the same scene and editing session ([group lab summary][lab-summary]).
  - `UITextView` and other scroll views keep the visible position anchored while the text reflows ([Lab 10/13][lab1013], 51:56).
  - Apple's News app adds its own "text anchor" for its custom text rendering ([Lab 10/15][lab1015]).
- **Where state is lost:**
  - A root-level `if compact { … } else { … }` that swaps whole hierarchies destroys the view state underneath it. Use navigation containers or `ArrangementView` instead, or keep shared state above the branch ([Lab 10/13][lab1013]).
- **When the scene phase does change:** with two apps in Split View, closing the device moves the most recently used app to the outer display and backgrounds the other one.
  - For scenes that really do disconnect, implement `stateRestorationActivity(for:)` ([group lab summary][lab-summary]).
- **`UIRequiresFullScreen`** is honoured, but the app still resizes when the device opens or closes ([tt-prepare][tt-prepare]).
- **Multiple windows:** iPhone Duo is the first iPhone to support multiple scenes, but **only on the inner display**. Requests to open a new scene can fail on the outer display, so handle the error, or use `UIWindowSceneActivationAction`, which hides itself when new windows aren't available ([tt-scenes][tt-scenes], 3:38).

## 4. Simulating folded and unfolded states

- Xcode 27.1+ includes the **iPhone Duo** simulator (`com.apple.CoreSimulator.SimDeviceType.iPhone-Duo`, model `iPhone19,4`, minimum runtime 27.1).
  - It is installed on this Mac with a device-specific runtime, `iOS 27.2 … SimRuntime.iOS-27-2-iPhone19-4`, and one device is already booted.
  - `xcrun simctl list devicetypes | grep Duo` lists it.
- Run the app in **Device Hub**. The buttons at the bottom open, close, rotate, and **fold** (partially open) the device ([tt-prepare][tt-prepare], 1:17).
  - For Split View, drag the app by its home indicator to one side of the inner display.
- `xcrun simctl ui` only offers appearance, contrast, and content size. **There is no CLI command to fold or unfold the device**, so automated UI tests can't change the pose from `simctl`.
- Other resize test beds:
  - The iOS resizable simulator in Device Hub.
  - iPhone Mirroring on macOS 27, where the window can be resized to extreme sizes ([Prepare page][prepare]).
- Xcode 27.1 also ships Apple's **App Resizability** skill, which now covers SwiftUI and iPhone Duo ([tt-prepare][tt-prepare], 9:12).

## What this means for Grimoire

- The editor is a `UITextView`/TextKit 2 view (or a wrapper around one). Reading position and the keyboard session should survive a fold. The one thing to check in the simulator is how our TextKit 2 viewport handles a large reflow.
- Use a `NavigationSplitView` for the file list and the editor. It collapses on the outer display, expands on the inner display, and adapts to the fold by itself. Don't branch on size class at the root.
- Every editor toolbar item needs a symbol and a title, and the keyboard accessory bar stays horizontal. We need to choose what to do with `visibilityPriority` and the overflow menu.
- A side-by-side editor and preview on the inner display maps directly onto `ArrangementView(.split)`. Overlay is the alternative. It needs iOS 27.1.

## Sources

- [Prepare – iPhone Duo (developer.apple.com/iphone-duo/prepare)][prepare]
- [Preparing your app for iPhone Duo (Technology Overview)][overview]
- [HIG: Designing for iPhone Duo][hig]
- [Tech talk 111461: Prepare your app for iPhone Duo][tt-prepare]
- [Tech talk 111462: Raise the bar with iPhone Duo][tt-bars]
- [Tech talk 111463: Strike a pose with adaptive layouts on iPhone Duo][tt-pose] (not watched; the deep dive on reserved regions and arrangements, worth watching before #142)
- [Tech talk 111464: Leverage multiple displays and scenes on iPhone Duo][tt-scenes]
- [UIHingeInteraction][uihinge], [ArrangementView][arrangementview]
- [Forums: A Summary of the iPhone Duo Group Lab][lab-summary]. The page sits behind a bot check, so the quotes were read from its forum-tag listing.
- Meet with Apple, iPhone Duo Group Lab: [10/13/26][lab1013], [10/15/26][lab1015]
- Local: the iPhoneOS 27.2 SDK headers `UIHinge.h`, `UIHingeInteraction.h`, `UIViewReservedRegion.h`, `UIArrangementViewController.h`, and `UIBarButtonItem.h`; the `SwiftUICore`/`SwiftUI` `.swiftinterface` files; and the iPhone Duo `.simdevicetype` profile and capabilities plists.

[prepare]: https://developer.apple.com/iphone-duo/prepare/
[overview]: https://developer.apple.com/documentation/technologyoverviews/preparing-your-app-for-iphone-duo
[hig]: https://developer.apple.com/design/human-interface-guidelines/designing-for-iphone-duo
[tt-prepare]: https://developer.apple.com/videos/play/tech-talks/111461/
[tt-bars]: https://developer.apple.com/videos/play/tech-talks/111462/
[tt-pose]: https://developer.apple.com/videos/play/tech-talks/111463/
[tt-scenes]: https://developer.apple.com/videos/play/tech-talks/111464/
[uihinge]: https://developer.apple.com/documentation/uikit/uihingeinteraction
[arrangementview]: https://developer.apple.com/documentation/swiftui/arrangementview
[lab-summary]: https://developer.apple.com/forums/thread/847644
[lab1013]: https://www.youtube.com/watch?v=GWz8siwQk8M
[lab1015]: https://www.youtube.com/watch?v=kmf3gkQMex4

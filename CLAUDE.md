# IosEffects: working notes

- Start each session by reading `FEATURES.md`; continue from the first unchecked item, in order.
- The owner is on Windows with no Mac. Swift can't be compiled locally: push, then read the GitHub Actions run
  (`gh run watch`, `gh run view --log-failed`) and fix until green before starting the next phase.
- Never commit an `.xcodeproj`; edit `project.yml` (XcodeGen).
- iPhone only, iOS 17+, SwiftUI + Metal / Core Image / AVFoundation / Vision. No paid SDKs.
- One effect per file in `IosEffects/Effects`: a definition in Swift, its shader in a `.metal` file beside it, then a line
  in `EffectLibrary`. Parameters reach the shader as `p[0]`, `p[1]`… in order. Keep files small.
- `EffectTests` draws every effect and preset into `fx-*.png` in the `screenshots` artifact. Look at them after changes.
- Text: `TextLayout` places characters. Still text is one picture; text with animators is drawn letter by letter in
  `Renderer+Text`. Animators, selectors and effects are all `ParameterOwner`s, so they share controls and keyframes.
  `TextRenderTests` draws every style, animator and preset into `fx-text-*.png`.
- Outlines: `PathShape` is an `AnimatableValue` that blends as one piece. Masks (`Engine/Masks`) cut a layer before its
  effects; mattes apply after them. Shape layers are a tree of `ShapeItem`s, worked out into a `ShapeDrawing` each frame.
- Footage: files are copied to `Media/` in the project package. `FootageStore` decodes on the main thread while rendering.
- Tracking: `MotionAnalyzer` runs off the main thread on small gray frames. `TestVideo` makes clips with known motion.
  Use explicit RGB in tests; `CGColor(gray:)` has its own gamma.
- All colors come from `Theme` via `@Environment(\.theme)`. No hardcoded colors in views.
- Every edit must be undoable. Every numeric, color and point property is an `AnimatableProperty`.
- Unit test interpolation, easing and the expression parser.
- Original look and wording: no Adobe names, logos, icons or copied art in the app. Some names in `FEATURES.md`
  describe behavior only; give those features original names in the UI.
- Can't be done on iPhone? Mark the item ⚠️ in `FEATURES.md` with the reason and build the closest version.
- Saved projects must keep opening: new model fields need a default when missing from older JSON.
- CI uploads simulator screenshots (`screenshots` artifact). Look at them after UI changes; `DemoProject.swift` sets the scene.
- After each phase: commit, push, get CI green, then summarize what's new and what to test on the phone.

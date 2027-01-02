# IosEffects feature checklist

Work top to bottom, starting at the first unchecked item. `⚠️` marks an item iPhone can't match exactly; the note says why and what was built instead.

Names here describe behavior. Inside the app, every feature uses IosEffects' own artwork, and trademarked names get original ones.

## Phases 1–9

### Phase 1: Skeleton + CI

- [x] XcodeGen project and app launch
- [x] Workflow produces an unsigned IPA artifact
- [x] Unit tests run in CI on a simulator
- [x] Home screen: project list and New Project
- [x] Composition presets: 9:16 1080×1920, 16:9 1920×1080, 1:1, custom
- [x] Save and load `.iefx` JSON packages in Documents, visible in Files
- [x] Animatable properties: keyframes, linear/bezier/hold, temporal easing, spatial tangents
- [x] Original app icon

### Phase 2: Editor layout

- [x] Viewer: comp frame, pinch to zoom, two-finger pan
- [x] Viewer: tap to select a layer, drag handles to move/scale/rotate
- [x] Viewer: safe-area guides, transparency grid, Full/Half/Quarter resolution
- [x] Metal layer-tree renderer: parenting, precomps, blend modes, 3D perspective and depth sorting, motion blur
- [x] Layer types: solid, shape, text, null, precomp, camera
- [x] Layer basics: in/out, start offset, parent, blend mode, opacity, transform, 3D toggle, visibility/solo/lock, motion blur, label color
- [x] Transport: play/pause, frame step, jump to start/end, timecode, loop
- [x] RAM preview
- [x] Timeline: resizable split, layer rows, colored bars, drag to trim and slide
- [x] Timeline: playhead scrubbing, zoomable ruler, keyframe diamonds, twirl-down properties
- [x] Inspector: scrubbable number fields and a stopwatch per property
- [x] Undo/redo for every edit
- [x] Adjustment layers affect the image below (built with Phase 4)
- [x] Still open from Phase 2, built with the phase that needs it: mask and matte rendering (Phase 6), image and video layers (Phase 8)

### Phase 3: Keyframes + Graph Editor

- [x] Stopwatch and automatic keyframes on value change
- [x] Multi-select, copy/paste, delete, drag to retime
- [x] Easy Ease, Easy Ease In, Easy Ease Out
- [x] Graph Editor: value and speed graphs, draggable handles, influence %, fit-to-view, snapping
- [x] Motion path in the viewer with draggable spatial handles
- [x] Interpolation menu: linear, bezier, hold, auto-bezier, continuous bezier
- [x] Expressions-lite: wiggle, time, value, loopOut, index, math, own parser

### Phase 4: Effects

- [x] Effect stack: animatable parameters, fx toggle, drag to reorder
- [x] Blur & Sharpen: Gaussian, Directional, Radial (spin/zoom), Camera Lens Blur, Sharpen
- [x] Stylize: Glow, multi-pass deep glow, Find Edges, Mosaic, Posterize, Emboss, Scatter
- [x] Distort: Transform, Turbulent Displace, Wave Warp, Twirl, Bulge, Mirror, Polar Coordinates, Displacement Map, Optics Compensation
- [x] Color: Curves, Levels, Hue/Saturation, Tint, Tritone, Exposure, Brightness/Contrast, Vibrance, Fill, Invert, Change to Color, gradient map
- [x] Motion: Shake, Directional and pixel Motion Blur, Echo, Posterize Time, Time Remap, speed ramp presets
- [x] Generate: Gradient Ramp, 4-Color Gradient, Fractal Noise, Lens Flare, Light Rays, Stroke, Checkerboard, Grid
- [x] Keying & matte: chroma key (screen color, despill, clip black/white), Luma Key, Simple Choker, Matte Choker
- [x] Transitions: Linear Wipe, Radial Wipe, Venetian Blinds, Block Dissolve, Gradient Wipe
- [x] Utility: Drop Shadow, Bevel, Force Motion Blur, Set Matte, Fill
- [x] Save/load effect presets and ship about 15 built-in edit presets

### Phase 5: Text animation

- [x] Text layers: system and imported fonts, size, tracking, leading, fill, stroke, alignment, paragraph box
- [x] Text Animators: position, scale, rotation, opacity, fill color, tracking, blur
- [x] Range Selector: start/end/offset, characters/words/lines, all shapes, randomize order
- [x] Wiggly Selector
- [x] Per-character 3D
- [x] 20+ built-in text animation presets

### Phase 6: Masks + motion tracking

- [x] Pen, rectangle and ellipse mask tools
- [x] Mask modes, feather, opacity, expansion, invert, animatable path
- [x] Track mattes: Alpha, Alpha Inverted, Luma, Luma Inverted
- [x] Shape layers: rectangle, ellipse, polystar, pen path, fill, stroke, gradient fill
- [x] Shape operators: Trim Paths, Repeater, Offset Paths, Round Corners, Wiggle Paths
- [x] Point and region tracking; apply to layer or null
- [x] Stabilizer-lite
- [x] Automatic person matte from video

### Phase 7: Themes

- [ ] Single `Theme` object in the environment, no hardcoded colors
- [ ] Dark Pro (default)
- [ ] Neon
- [ ] Light
- [ ] Custom Theme Maker: colors, corner radius, font size, live preview, multiple saved themes
- [ ] Export/import themes as JSON

### Phase 8: Import + export

- [ ] Import video, images, audio and fonts from Photos and Files (video, images and fonts done; audio open)
- [ ] Audio layers: waveform and volume keyframes
- [ ] Export MP4 H.264/HEVC with resolution, fps and quality options
- [ ] Export ProRes 4444 with alpha where supported
- [ ] Export zipped PNG sequence and GIF
- [ ] Progress bar, background-safe export, save to Photos or Files
- [ ] Export presets: YouTube Shorts 1080×1920 60fps, TikTok, 1080p 30fps

### Phase 9: Polish

- [ ] Onboarding tutorial
- [ ] Haptics on keyframe add and snap
- [ ] Render cache, half-res scrubbing, texture pooling (target 30fps, 1080×1920, 10 layers, iPhone 12)
- [ ] Autosave every 30 seconds and crash recovery

## Phase 10: Full parity

### Effects by category

#### 3D Channel

- [ ] 3D Channel Extract
- [ ] Depth Matte
- [ ] Depth of Field
- [ ] Fog 3D
- [ ] ID Matte
- [ ] Extractor

#### Audio

- [ ] Backwards
- [ ] Bass & Treble
- [ ] Delay
- [ ] Flange & Chorus
- [ ] High-Low Pass
- [ ] Modulator
- [ ] Parametric EQ
- [ ] Reverb
- [ ] Stereo Mixer
- [ ] Tone

#### Blur & Sharpen

- [ ] Bilateral Blur
- [ ] Box Blur
- [ ] Camera Lens Blur
- [ ] Camera-Shake Deblur
- [ ] Channel Blur
- [ ] Compound Blur
- [ ] Directional Blur
- [ ] Fast Box Blur
- [ ] Gaussian Blur
- [ ] Radial Blur
- [ ] Reduce Interlace Flicker
- [ ] Sharpen
- [ ] Smart Blur
- [ ] Unsharp Mask

#### Channel

- [ ] Arithmetic
- [ ] Blend
- [ ] Calculations
- [ ] Channel Combiner
- [ ] Compound Arithmetic
- [ ] Invert
- [ ] Minimax
- [ ] Remove Color Matting
- [ ] Set Channels
- [ ] Set Matte
- [ ] Shift Channels
- [ ] Solid Composite

#### Color Correction

- [ ] Auto Color
- [ ] Auto Contrast
- [ ] Auto Levels
- [ ] Black & White
- [ ] Brightness & Contrast
- [ ] Broadcast Colors
- [ ] Change Color
- [ ] Change to Color
- [ ] Channel Mixer
- [ ] Color Balance
- [ ] Color Balance (HLS)
- [ ] Color Link
- [ ] Color Stabilizer
- [ ] Colorama
- [ ] Curves
- [ ] Equalize
- [ ] Exposure
- [ ] Gamma/Pedestal/Gain
- [ ] Hue/Saturation
- [ ] Leave Color
- [ ] Levels
- [ ] Levels (Individual Controls)
- [ ] Lumetri Color: Basic
- [ ] Lumetri Color: Creative
- [ ] Lumetri Color: Curves
- [ ] Lumetri Color: Color Wheels
- [ ] Lumetri Color: HSL Secondary
- [ ] Lumetri Color: Vignette
- [ ] Lumetri Color: LUT import (.cube)
- [ ] Photo Filter
- [ ] PS Arbitrary Map
- [ ] Selective Color
- [ ] Shadow/Highlight
- [ ] Tint
- [ ] Tritone
- [ ] Vibrance

#### Distort

- [ ] Bend
- [ ] Bezier Warp
- [ ] Bulge
- [ ] Corner Pin
- [ ] Detail-preserving Upscale
- [ ] Displacement Map
- [ ] Liquify
- [ ] Magnify
- [ ] Mesh Warp
- [ ] Mirror
- [ ] Offset
- [ ] Optics Compensation
- [ ] Polar Coordinates
- [ ] Puppet-style warp
- [ ] Reshape
- [ ] Ripple
- [ ] Rolling Shutter Repair
- [ ] Smear
- [ ] Spherize
- [ ] Transform
- [ ] Turbulent Displace
- [ ] Twirl
- [ ] Warp
- [ ] Warp Stabilizer
- [ ] Wave Warp

#### Expression Controls

- [ ] Slider
- [ ] Angle
- [ ] Checkbox
- [ ] Color
- [ ] Layer
- [ ] Point
- [ ] 3D Point
- [ ] Dropdown Menu

#### Generate

- [ ] 4-Color Gradient
- [ ] Advanced Lightning
- [ ] Audio Spectrum
- [ ] Audio Waveform
- [ ] Beam
- [ ] Cell Pattern
- [ ] Checkerboard
- [ ] Circle
- [ ] Ellipse
- [ ] Eyedropper Fill
- [ ] Fill
- [ ] Fractal
- [ ] Gradient Ramp
- [ ] Grid
- [ ] Lens Flare
- [ ] Paint Bucket
- [ ] Radio Waves
- [ ] Scribble
- [ ] Stroke
- [ ] Vegas
- [ ] Write-on

#### Immersive Video (VR)

- [ ] VR Blur
- [ ] VR Chromatic Aberrations
- [ ] VR Color Gradients
- [ ] VR Converter
- [ ] VR De-Noise
- [ ] VR Digital Glitch
- [ ] VR Fractal Noise
- [ ] VR Glow
- [ ] VR Plane to Sphere
- [ ] VR Rotate Sphere
- [ ] VR Sharpen

#### Keying

- [ ] Advanced Spill Suppressor
- [ ] Color Difference Key
- [ ] Color Range
- [ ] Difference Matte
- [ ] Extract
- [ ] Inner/Outer Key
- [ ] Key Cleaner
- [ ] Keylight-equivalent
- [ ] Linear Color Key
- [ ] Luma Key
- [ ] Spill Suppressor

#### Matte

- [ ] Matte Choker
- [ ] Refine Hard Matte
- [ ] Refine Soft Matte
- [ ] Simple Choker

#### Noise & Grain

- [ ] Add Grain
- [ ] Dust & Scratches
- [ ] Fractal Noise
- [ ] Match Grain
- [ ] Median
- [ ] Noise
- [ ] Noise Alpha
- [ ] Noise HLS
- [ ] Noise HLS Auto
- [ ] Remove Grain
- [ ] Turbulent Noise

#### Obsolete-category equivalents

- [ ] Basic 3D
- [ ] Basic Text
- [ ] Lightning
- [ ] Path Text

#### Perspective

- [ ] 3D Camera Tracker
- [ ] 3D Glasses
- [ ] Bevel Alpha
- [ ] Bevel Edges
- [ ] Drop Shadow
- [ ] Radial Shadow

#### Simulation

- [ ] Card Dance
- [ ] Caustics
- [ ] Foam
- [ ] Particle Playground
- [ ] Shatter
- [ ] Wave World
- [ ] Particle World-style 3D particle system

#### Stylize

- [ ] Brush Strokes
- [ ] Cartoon
- [ ] Color Emboss
- [ ] Emboss
- [ ] Find Edges
- [ ] Glow
- [ ] Mosaic
- [ ] Motion Tile
- [ ] Posterize
- [ ] Roughen Edges
- [ ] Scatter
- [ ] Strobe Light
- [ ] Texturize
- [ ] Threshold

#### Text

- [ ] Numbers
- [ ] Timecode

#### Time

- [ ] Echo
- [ ] Pixel Motion Blur
- [ ] Posterize Time
- [ ] Time Difference
- [ ] Time Displacement
- [ ] Timewarp
- [ ] Frame Blending (frame mix + pixel motion)

#### Transition

- [ ] Block Dissolve
- [ ] Card Wipe
- [ ] Gradient Wipe
- [ ] Iris Wipe
- [ ] Linear Wipe
- [ ] Radial Wipe
- [ ] Venetian Blinds

#### Utility

- [ ] Apply Color LUT
- [ ] Cineon Converter
- [ ] Color Profile Converter
- [ ] Grow Bounds
- [ ] HDR Compander
- [ ] HDR Highlight Compression

#### Originals of common "CC" effects

- [ ] Ball Action
- [ ] Bend It
- [ ] Blobbylize
- [ ] Bubbles
- [ ] Cylinder
- [ ] Drizzle
- [ ] Flo Motion
- [ ] Force Motion Blur
- [ ] Glass
- [ ] Hair
- [ ] Kaleida
- [ ] Lens
- [ ] Light Burst
- [ ] Light Rays
- [ ] Light Sweep
- [ ] Mr. Mercury
- [ ] Page Turn
- [ ] Power Pin
- [ ] Radial Fast Blur
- [ ] Rainfall
- [ ] Ripple Pulse
- [ ] Scatterize
- [ ] Simple Wire Removal
- [ ] Snowfall
- [ ] Sphere
- [ ] Spotlight
- [ ] Star Burst
- [ ] Threshold RGB
- [ ] Tiler
- [ ] Toner
- [ ] Twister
- [ ] Vector Blur
- [ ] Wide Time

### Layer types

- [x] Solid
- [x] Shape
- [x] Text
- [x] Null
- [ ] Camera (one-node and two-node, depth of field, all lens presets)
- [ ] Lights (parallel, spot, point, ambient, shadows)
- [x] Adjustment
- [x] Precomp
- [x] Footage
- [ ] Audio
- [ ] Guide layers
- [ ] Environment layers

### Layer styles

- [ ] Drop Shadow
- [ ] Inner Shadow
- [ ] Outer Glow
- [ ] Inner Glow
- [ ] Bevel and Emboss
- [ ] Satin
- [ ] Color Overlay
- [ ] Gradient Overlay
- [ ] Pattern Overlay
- [ ] Stroke

### Layer features

- [ ] Every blend mode
- [ ] Preserve Underlying Transparency
- [ ] Collapse Transformations / Continuously Rasterize
- [ ] Quality and sampling switches
- [ ] Frame blending switch
- [ ] 3D layer switch with material options (cast/accept shadows, accepts lights, ambient, diffuse, specular, shininess, metal)
- [ ] Shy layers
- [ ] Auto-Orient
- [ ] Layer and comp markers (comments, chapters, durations)
- [ ] Sequence Layers
- [ ] Time Reverse
- [ ] Time Stretch
- [ ] Freeze Frame
- [ ] Split Layer
- [ ] Trim Comp to Work Area
- [ ] Pre-compose (move all attributes / leave attributes)

### Shape layers

- [x] Rectangle
- [x] Rounded Rectangle
- [x] Ellipse
- [x] Polygon
- [x] Star
- [x] Pen
- [x] Groups
- [x] Fill
- [ ] Stroke (dashes, taper, wave) (dashes done)
- [x] Gradient Fill and Stroke (linear/radial)
- [ ] Merge Paths
- [x] Offset Paths
- [ ] Pucker & Bloat
- [x] Repeater
- [x] Round Corners
- [x] Trim Paths
- [ ] Twist
- [x] Wiggle Paths
- [ ] Wiggle Transform
- [ ] Zig Zag
- [ ] Create Shapes from Text
- [ ] Create Shapes from Vector Layer (SVG import)

### Animation

- [ ] Graph Editor: value graph
- [ ] Graph Editor: speed graph
- [ ] Graph Editor: reference graph
- [ ] Graph Editor: separate dimensions
- [ ] Graph Editor: snap and auto-zoom
- [ ] Graph Editor: audio waveforms
- [ ] Graph Editor: expression graph
- [ ] Roving keyframes
- [ ] Keyframe velocity dialog
- [ ] Assistant: Easy Ease variants
- [ ] Assistant: Exponential Scale
- [ ] Assistant: Sequence Layers
- [ ] Assistant: Time-Reverse Keyframes
- [ ] Assistant: Convert Audio to Keyframes
- [ ] Assistant: Convert Expression to Keyframes
- [ ] Motion sketch
- [ ] The smoother
- [ ] The wiggler
- [ ] Puppet position pins
- [ ] Puppet advanced pins
- [ ] Puppet bend pins
- [ ] Puppet starch pins
- [ ] Puppet overlap pins
- [ ] Record puppet animation
- [ ] Auto-trace
- [ ] Create Nulls from Paths

### Expressions

- [ ] Sandboxed JavaScriptCore engine
- [ ] Wiggle
- [ ] LoopIn/loopOut (cycle, pingpong, offset, continue)
- [ ] ValueAtTime
- [ ] Velocity and speed
- [ ] Linear/ease/easeIn/easeOut
- [ ] Random/gaussRandom/seedRandom
- [ ] Noise
- [ ] ToComp/fromComp/toWorld/fromWorld
- [ ] LookAt
- [ ] SourceRectAtTime
- [ ] ThisComp/thisLayer/thisProperty
- [ ] Layer/effect/marker references
- [ ] Text.sourceText styles
- [ ] PosterizeTime
- [ ] CreatePath
- [ ] Pick-whip linking between properties
- [ ] Expression error display
- [ ] Expression library

### Text

- [x] Point and paragraph text
- [x] Character: font and style
- [ ] Character: size/leading/kerning/tracking
- [ ] Character: vertical/horizontal scale and baseline shift
- [ ] Character: tsume
- [ ] Character: faux bold/italic
- [ ] Character: all caps/small caps
- [ ] Character: super/subscript
- [x] Character: fill and stroke order
- [x] Paragraph: alignment and justify
- [ ] Paragraph: indents and spacing
- [ ] Paragraph: hanging punctuation
- [ ] Text on a path
- [x] Per-character 3D
- [ ] All animator properties
- [x] Range selector
- [x] Wiggly selector
- [ ] Expression selector
- [ ] Full text animation preset library equivalent
- [ ] Vertical text
- [x] Right-to-left text
- [ ] Source text keyframes

### Masks, mattes, roto and tracking

- [x] Mask modes
- [x] Mask feather
- [ ] Variable-width mask feather tool
- [x] Mask expansion
- [x] Mask Tracker
- [ ] Roto brush: segmentation + manual brush correction
- [ ] Roto brush: propagation across frames
- [ ] Roto brush: Refine Edge
- [ ] Content-Aware Fill for video
- [x] Tracker: one-point
- [ ] Tracker: two-point
- [ ] Tracker: perspective corner pin
- [ ] Tracker: planar-style
- [ ] 3D Camera Tracker that creates a camera and track points
- [ ] Stabilizer (smooth motion / no motion, crop, synthesize edges)
- [ ] Face Tracking (outline and detailed features)
- [x] Track mattes on any layer

### Paint and drawing

- [ ] Brush
- [ ] Clone Stamp
- [ ] Eraser
- [ ] Brush tips
- [ ] Per-stroke duration
- [ ] Write-on mode
- [ ] Stroke transform

### Panels and workspaces

- [ ] Project panel: folders/search/labels
- [ ] Project panel: footage interpretation (alpha, frame rate, fields, loop, pixel aspect)
- [ ] Composition panel: grids/guides/rulers/safe zones
- [ ] Composition panel: channels view
- [ ] Composition panel: region of interest
- [ ] Composition panel: exposure
- [ ] Composition panel: multiple 3D views (Front/Top/Left/Right/Custom/Active Camera)
- [ ] Composition panel: 3D renderer choice
- [ ] Layer panel
- [ ] Footage panel
- [ ] Timeline: A/V features and label and # columns
- [ ] Timeline: source/layer name and switches and modes columns
- [ ] Timeline: parent & link column
- [ ] Timeline: in/out/duration/stretch and keys columns
- [ ] Effects & Presets with search
- [ ] Effect Controls
- [ ] Info
- [ ] Audio
- [ ] Preview
- [ ] Character
- [ ] Paragraph
- [ ] Align
- [ ] Tracker
- [ ] Wiggler
- [ ] Smoother
- [ ] Motion Sketch
- [ ] Paint
- [ ] Brushes
- [ ] Mask Interpolation
- [ ] Content-Aware Fill
- [ ] Essential Graphics (templates with exposed properties)
- [ ] Properties
- [ ] Learn
- [ ] Local asset library
- [ ] Flowchart
- [ ] Composition Navigator
- [ ] Render Queue
- [ ] Swipe or tab between panels
- [ ] Build and save custom workspaces

### Project, comp and output

- [ ] Comp settings: all presets
- [ ] Comp settings: pixel aspect ratios
- [ ] Comp settings: resolution
- [ ] Comp settings: start timecode
- [ ] Comp settings: motion blur shutter angle/phase/samples
- [ ] Comp settings: 3D renderer
- [ ] Comp settings: background color
- [ ] Work area
- [ ] Reduce Project
- [ ] Collect Files
- [ ] Remove Unused Footage
- [ ] Consolidate Footage
- [ ] Proxies
- [ ] Interpret Footage
- [ ] Color management (working space, linearize)
- [ ] 8/16/32 bpc switch
- [ ] HDR
- [ ] Render Queue with multiple items
- [ ] Output: H.264
- [ ] Output: HEVC
- [ ] Output: ProRes 422/4444
- [ ] Output: animated GIF
- [ ] Output: PNG/JPG/TIFF/EXR sequences
- [ ] Output: WAV/AAC audio
- [ ] Render templates
- [ ] Save Frame As
- [ ] Media-encoder-style queue
- [ ] Background rendering
- [ ] Multi-frame rendering on all CPU cores and GPU

### Commands and keyboard

- [ ] Command palette: search any command by name
- [ ] Every menu command reachable by touch
- [ ] Bluetooth keyboard: I O J K U UU
- [ ] Bluetooth keyboard: P S R T A E M
- [ ] Bluetooth keyboard: Space Alt-[ Alt-]
- [ ] Bluetooth keyboard: Ctrl+D Ctrl+Shift+D Ctrl+Shift+C F9
- [ ] Bluetooth keyboard: remaining standard shortcuts

### Import and interop

- [ ] Import PSD (layers as composition)
- [ ] Import AI/PDF/SVG vectors
- [ ] Import image sequences
- [ ] Lottie JSON import
- [ ] Lottie JSON export
- [ ] Export project as JSON

### Known iPhone limits (build the closest version, mark ⚠️)

- [ ] Third-party plugins
- [ ] Cinema 4D renderer
- [ ] Dynamic Link to Premiere
- [ ] Creative Cloud libraries (use the local asset library)
- [ ] Vendor AI models (use Apple Vision / Core ML)

<div align="center">

# ToolBar Animations

**The strip at the top of your Mac is 2,000 points wide and does almost nothing.<br>Plant a meadow in it.**

![The menu bar as a meadow, an ocean, a city, a reef, northern lights and a cat on a fence](docs/images/header.webp)

16 animations · more than 100 themes · 120 frames a second · about 3% of one CPU core

</div>

ToolBar Animations plays behind the text and icons of your menu bar. Clicks pass straight through, your menus keep working, and most scenes notice your pointer: grass parts, fish turn their heads, and the cat decides you are prey.

## Pick a world

| | |
| --- | --- |
| **Garden**<br>Flowers in the wind, butterflies, bees | ![Garden](docs/images/garden.webp) |
| **Leaves**<br>Autumn woods, cherry blossom, sudden gusts | ![Leaves](docs/images/leaves.webp) |
| **Fireflies**<br>A misty forest where the owl keeps watch | ![Fireflies](docs/images/fireflies.webp) |
| **Snow**<br>Flakes that settle into drifts by a cabin | ![Snow](docs/images/snow.webp) |
| **Rain**<br>Wet streets, storms, drops on a window you can wipe | ![Rain](docs/images/rain.webp) |
| **Ocean**<br>From tropical noon to the arctic | ![Ocean](docs/images/ocean.webp) |
| **Aquarium**<br>Reefs, koi and the deep sea | ![Aquarium](docs/images/aquarium.webp) |
| **Aurora**<br>Northern lights over snowy mountains | ![Aurora](docs/images/aurora.webp) |
| **Space**<br>Ringed planets, a black hole, warp speed | ![Space](docs/images/space.webp) |
| **Fireworks**<br>Peonies, willows and a proper finale | ![Fireworks](docs/images/fireworks.webp) |
| **Fire**<br>Campfire, embers, gas burner, candles | ![Fire](docs/images/fire.webp) |
| **Lava**<br>Wax, molten rock, mercury, soap film | ![Lava](docs/images/lava.webp) |
| **Matrix**<br>Digital rain that spells words now and then | ![Matrix](docs/images/matrix.webp) |
| **City**<br>A skyline that lives from dawn to neon | ![City](docs/images/city.webp) |
| **Cat**<br>Strolls, naps, washes, hunts your pointer | ![Cat](docs/images/cat.webp) |
| **Sound**<br>Bars, waves and ribbons that follow your music | ![Sound](docs/images/sound.webp) |

## Make it yours

Click the icon in the menu bar. Every card in the gallery is the real animation, running. Choose one, start from a theme, then change whatever you like: how tall the grass grows, which coat the cat wears, how hard it rains.

<p align="center">
  <img src="docs/images/panel-gallery.webp" width="380" alt="The gallery with a live card for every animation">
  &nbsp;&nbsp;
  <img src="docs/images/panel-customize.webp" width="380" alt="Themes and controls of the Garden animation">
</p>

## Install

You need macOS 14.4 or later. Building takes Xcode 26 or later.

```sh
git clone https://github.com/tarakanillius/ToolBarAnimations.git
cd ToolBarAnimations
xcodebuild -scheme ToolBarAnimations -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build/DerivedData \
  build CODE_SIGN_IDENTITY=-
open build/DerivedData/Build/Products/Release
```

Drag `ToolBarAnimations.app` into Applications and open it. Or open the project in Xcode and press Run.

Only **Sound** needs a permission: macOS asks before an app may listen to what your Mac plays. The sound is analyzed in memory and never stored or sent anywhere. The app makes no network connections.

## How 120 fps fits into 3%

The obvious way to animate at 120 fps is to wake up 120 times a second. The first version did that, and spent more time waking up than drawing.

This one works like a film projector. **The app wakes 15 times a second, the GPU paints the next handful of frames, and the app goes back to sleep.** The window server then plays those frames at full speed on its own.

```mermaid
sequenceDiagram
    autonumber
    participant E as Engine
    participant P as ScenePlayer
    participant S as Scene
    participant G as GPU
    participant W as Window server
    loop 15 times a second (30 with sound)
        E->>P: update(until the next wake-up)
        loop for each of about 8 frames
            P->>S: step(1/120 s)
            Note right of S: Move things.<br>A few microseconds.
            P->>S: draw(in: frame)
            S->>G: shapes, sprites, shaders
        end
        P->>W: queue the frames as one clip
        Note over E,S: asleep
        G-->>W: pictures in shared memory
        W->>W: show one every 8.3 ms
    end
```

Three things make this cheap on Apple silicon:

- **Nothing is copied.** The GPU paints into memory that the window server shows directly.
- **The CPU never touches a pixel.** It moves a few hundred things and describes them. Blades of grass, raindrops and stars move entirely inside shaders.
- **What stands still is painted once.** Mountains, trees and skylines are baked into a texture when the scene starts.

### What it costs

Measured in a real menu bar (2056 × 39 points, 120 Hz) on a MacBook Pro with M1 Pro, while other work was running:

| Scene | CPU, share of one core | Memory |
| --- | --- | --- |
| Ocean | 2.4% | 45–51 MB |
| Cat | 3.0% | 48 MB |
| Garden | 3.4% | 45–51 MB |
| Snow, Sound | 3.8% | 45–51 MB |

Two honest footnotes. An open panel plays every visible card and needs about 9%. And any window that changes 120 times a second makes macOS itself work: the window server takes roughly 20% of a core more, whichever app does it. If that matters more to you than smoothness, choose 60 or 30 fps in Settings. Low Power Mode does it for you, and the animation can pause on battery.

## Inside

```mermaid
flowchart LR
    subgraph App
        Stage[MenuBarStage<br>one window per screen]
        Item[StatusItemController]
    end
    subgraph UI
        Panel[Gallery and<br>customization]
    end
    Store[(SettingsStore)]
    Engine
    Catalog[[Catalog<br>16 animations]]
    Audio[SystemAudioTap<br>SignalAnalyzer]
    Player[ScenePlayer]
    GPU[GPU and Frame]

    Item --> Panel --> Store
    Store --> Engine
    Catalog --> Panel
    Audio --> Engine
    Engine --> Player --> GPU
    Stage --> Player
    Catalog --> Player
```

Every animation is one class behind one protocol. It describes its own themes and controls, and the panel builds the customization page from that. No animation has any interface code.

```mermaid
classDiagram
    class ToolbarScene {
        <<protocol>>
        +info: SceneInfo
        +themes: Theme[]
        +controls: ControlGroup[]
        +init(settings, layout)
        +step(dt, input)
        +draw(frame)
        +apply(settings) Bool
        +isAtRest: Bool
    }
    class SceneSettings {
        <<protocol>>
        Codable, Equatable
    }
    class SceneKind {
        hides the settings type
        +make(settings, layout)
    }
    class ScenePlayer {
        +layer: CALayer
        +configure(kind, settings)
        +update(batch, now, horizon)
    }
    class Frame {
        +shader()
        +shapes()
        +sprites()
        +instances()
    }
    class Engine {
        +isPlaying: Bool
        +settingsChanged()
        +wake()
    }
    ToolbarScene <|.. GardenScene
    ToolbarScene <|.. OceanScene
    ToolbarScene <|.. CatScene
    ToolbarScene --> SceneSettings
    ToolbarScene ..> Frame : draws in
    SceneKind o-- ToolbarScene
    ScenePlayer --> SceneKind
    ScenePlayer *-- ToolbarScene : runs one
    Engine o-- ScenePlayer : feeds
```

### The secret life of the cat

The cat is a small state machine with a skeleton. Its body has no pictures: every pixel sends a ray at nearly thirty soft limbs and a sculpted head, then grows fur where it lands. That is why it can turn, stretch and curl up without a single hand-drawn frame.

```mermaid
stateDiagram-v2
    [*] --> Strolling
    Strolling --> Sitting
    Sitting --> Grooming
    Sitting --> Loafing
    Loafing --> Sleeping
    Sleeping --> Stretching
    Stretching --> Strolling
    Grooming --> Strolling
    Strolling --> Stalking : pointer or toy nearby
    Stalking --> Leaping : close enough
    Leaping --> Batting : got it
    Batting --> Sitting
```

*The usual day. As with any cat, exceptions apply.*

## Find your way around

```
ToolBarAnimations/
├── App/            launch, menu bar window, status item
├── Engine/         the clock, the player, the scene protocol, the catalog
├── Rendering/      Metal: frames, shapes, sprites, shared shader helpers
├── Audio/          system sound capture and spectrum
├── Settings/       what you chose, saved
├── UI/             gallery, customization, settings
└── Animations/     one folder per animation, code next to its shaders
ToolBarAnimationsTests/   rendering, scenes, settings, audio
Tools/                    previews, timing and the pictures on this page
docs/                     guide and images
```

## Add your own

Make a folder in `Animations`, write one class, and add one line to `Engine/Catalog.swift`. The gallery card, the customization page and saving come for free. [Writing an animation](docs/writing-an-animation.md) walks you through it.

Then look at it and time it without starting the app:

```sh
Tools/preview.sh garden all
# Garden / Spring meadow: CPU 19 µs, GPU 178 µs per frame, setup 28 ms  OK
```

Run the tests with `xcodebuild test -scheme ToolBarAnimations -destination 'platform=macOS'`. They render every theme of every animation.

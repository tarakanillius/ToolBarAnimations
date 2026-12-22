# Writing an animation

An animation is one folder in `ToolBarAnimations/Animations`:

```
Animations/Snow/
├── SnowScene.swift   settings, themes, controls, movement
└── Snow.metal        its shaders
```

Files join the Xcode project by themselves. The last step is one line in `Engine/Catalog.swift`.

## The three parts

1. **Settings**: a `SceneSettings` struct. Every property has a default, and the defaults are the first-launch look.
2. **Themes and controls**: `Theme` is a named set of settings. `ControlGroup` and `Control` describe the customization page, which the panel builds for you.
3. **The scene**: a `ToolbarScene` class. `init` prepares, `step` moves, `draw` describes the frame.

## Drawing

Everything is painted by the GPU. A `Frame` offers four tools, and later calls cover earlier ones:

| Tool | Good for |
| --- | --- |
| `frame.shader` | One fragment shader over the whole bar: skies, water, hills, light, fog |
| `frame.shapes` | Many discs, capsules, boxes, rings and glows with soft edges |
| `frame.sprites` | Pictures drawn once with Core Graphics: letters, leaves, wing beats |
| `frame.instances` | Your own vertex shader over a fixed buffer: a lawn of bending blades |

`Rendering/Common.h` has the shared shader helpers: hashes, noise, `windAt`, `cover`, `over`, `dithered`.

- Positions are pixels, y points down, and a point is `layout.scale` pixels.
- In a fragment shader, get the pixel with `pixelAt(in.position, info)`, never from `in.position` directly: several frames share one picture. A test checks this.
- Colors are premultiplied. With alpha 0 a color adds light.
- Swift structs that go to a shader must match the Metal struct. Order the largest members first (`SIMD4`, `SIMD2`, `Float`).
- Shader and struct names share one namespace, so start them with the name of the scene.

## The budget

At 120 frames a second there is no room for waste. `Tools/preview.sh <id> all` measures every theme:

- CPU: at most 35 µs per frame. Hold a few hundred moving things at most; anything that only depends on time belongs in a shader.
- GPU: at most 200 µs per frame. Keep full-width shaders to a few noise lookups per pixel, and leave early where nothing is visible.
- `init` under 30 ms.

It also writes pictures to `build/previews`, so you can judge the look without starting the app.

## Looking good in a menu bar

- The bar is about 39 points tall and 2056 wide. Design for a panorama, not a square.
- Menu text sits on top. Keep the middle of the bar calm and dark enough on a dark menu bar.
- The camera housing hides the middle; do not put the star of the show there.
- Paint a sky or background only when it makes the scene. Otherwise leave it clear.
- Start in a steady state, and move at a pace people can work under.

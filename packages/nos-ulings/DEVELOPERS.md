# Ulings for programmers

Ulings are the little 3D creatures people make in Uling Studio. Programs on nOS can show them with the
`Nos.Ulings` QML module (Qt Quick 3D). Game engines and 3D programs can use them as glTF models.

This is version 1 of the module. Later versions keep everything written here working.

Installed with the `nos-ulings` package. Your program needs `qt6-quick3d` and `qt6-svg` at run time, which that
package brings.

## The rule

Programs **read** the collection. Only Uling Studio changes it. `save`, `remove`, `setMe` and `pictureSaved` exist
for Uling Studio; other programs must not call them. Send people to Uling Studio (`nos-uling-studio`) to make or change
a Uling.

## Showing a Uling

```qml
import QtQuick
import Nos.Ulings

Window {
    width: 400; height: 400; visible: true
    // Their own Uling, or a surprise one when they haven't made any yet.
    UlingView {
        anchors.fill: parent
        uling: Ulings.me !== "" ? Ulings.get(Ulings.me) : Ulings.random()
    }
}
```

`UlingView` is a ready-made `View3D`: a camera that frames the whole Uling, soft lights and a shadow underneath.

| Property | | |
|---|---|---|
| `uling` | map | The Uling to show (see "What a Uling is made of" below) |
| `still` | bool | No breathing, swaying or blinking. Use it for pictures |
| `action` | string | Play a move: `"wave"`, `"hop"`, `"spin"` or `"walk"`. It goes back to `""` when the move ends; set it again to repeat |
| `turnable` | bool | Let people drag sideways to turn it round. On by default |
| `turn` | real | Degrees round the vertical; 0 faces the viewer |
| `tilt` | real | Camera angle in degrees, -8 by default (looking down a little) |
| `zoom` | real | 1 frames the whole Uling; larger is closer |
| `background` | color | Transparent by default |
| `figure` | Uling | The `Uling` inside, for `actionDone` and `exportModel` |

### In your own scene

`Uling` is a `Node` for your own `View3D`. It stands on y = 0, faces +z, and is about 120 units tall (centimetres,
as in the rest of Qt Quick 3D). Bring your own camera and lights.

```qml
import QtQuick3D
import Nos.Ulings

View3D {
    PerspectiveCamera { y: 70; z: 300 }
    DirectionalLight { eulerRotation.x: -30 }
    Uling {
        id: buddy
        uling: Ulings.get(Ulings.me)
        x: -80
        onActionDone: console.log("done")
    }
}
```

| | | |
|---|---|---|
| `uling`, `still`, `action` | | As on `UlingView` |
| `actionDone()` | signal | A move finished |
| `reach` | real, read only | How high it reaches, hat and ears included |
| `w`, `h`, `d` | real, read only | Width, height and depth of the body |

Moving a Uling round your scene is up to you. Set `action: "walk"` while you move it, and turn it with
`eulerRotation.y` to face where it's going.

## The collection: `Ulings`

A singleton. It notices when Uling Studio changes anything and updates by itself.

| | | |
|---|---|---|
| `list` | list of maps | Every saved Uling, oldest first |
| `me` | string | The id of the Uling that is "me", or `""` |
| `revision` | int | Goes up whenever anything changes, pictures too. Bind to it to refresh |
| `get(id)` | map | One Uling, or an empty map |
| `picture(id)` | url | A 320 x 320 PNG of it, front on, with a clear background. Empty when it has none yet |
| `random()` | map | A new Uling with a surprise look. It isn't saved |
| `exportModel(figure, file)` | bool | Write a `Uling` (its `figure`) as a glTF binary. See below |
| `folder` | string | Where the collection lives: `~/.local/share/nos/ulings` |

## What a Uling is made of

A Uling is a plain map, saved as JSON. Every key is optional: missing keys take the default. New keys may be added
later, so keep any keys you don't know when you pass a map along.

| Key | Values | |
|---|---|---|
| `id` | string | Eight letters and numbers, set when saved |
| `name` | string | Up to 24 characters |
| `body` | 0–5 | Round, bean, block, gumdrop, pear, tower |
| `wide`, `tall` | 0–1 | Width and height, 0.5 by default |
| `color`, `second` | color | The body, and its pattern and feet |
| `pattern` | 0–5 | Plain, belly, spots, stripes, top, patches |
| `eyes` | 0–7 | Dots, big and shiny, tall, sleepy, happy, calm, small, lashes |
| `eyeHeight`, `eyeGap`, `eyeSize` | -1–1 | Moving and sizing the eyes, 0 by default |
| `mouth` | 0–7 | Smile, grin, oh, straight, little smile, tongue, wavy, none |
| `mouthHeight`, `mouthSize` | -1–1 | Moving and sizing the mouth |
| `brows` | 0–5 | None, straight, arched, worried, cross, thick |
| `blush` | bool | Rosy cheeks |
| `glasses` | 0–4 | None, round, square, big, dark. `glassColor` for the frames |
| `hair` | 0–5 | Facial hair: none, curly moustache, little moustache, beard, whiskers, tuft. `hairColor` |
| `top` | 0–6 | Nothing, round ears, long ears, horns, antennae, sprout, crest |
| `hat` | 0–4 | None, beanie, tall hat, flowers, bow |
| `neck` | 0–3 | Nothing, scarf, bow tie, beads |
| `wear` | color | Hats, scarves and the rest |
| `arms` | 0–3 | None, nubs, long, wings |
| `legs` | 0–3 | None, stubby, long, four feet |
| `tail` | 0–4 | None, bobble, curl, long, fin |
| `mood` | 0–3 | Bouncy, calm, wiggly, sleepy: how lively it is standing around |

## For game engines: glTF

Uling Studio's **Save as 3D model** writes `~/Documents/Ulings/<name>.glb`. Programs can do the same:

```qml
UlingView { id: v; still: true; uling: Ulings.get(Ulings.me) }
// later, once it has been shown for a moment:
Ulings.exportModel(v.figure, "/path/to/buddy.glb")
```

The file is glTF 2.0 binary, so Godot, Blender, Unity (with a glTF importer) and others open it. Inside:

- One node per part, under a top node named after the Uling, in metres (about 1.2 m tall), standing on y = 0 and
  facing +z.
- Smooth meshes with normals and texture coordinates.
- Metal-free PBR materials. The body's colors, pattern and face are one embedded PNG.
- The still pose only: no animation and no bones yet. Animate the nodes yourself, or play moves with the QML module.

## Your picture

A person's "me" Uling can be their picture at sign-in and in nOS. Programs that want it can read
`Ulings.picture(Ulings.me)`.

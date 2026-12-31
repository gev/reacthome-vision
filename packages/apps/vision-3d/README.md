# Vision 3D

The `vision_3d` package provides geometry, Flutter renderers and Glue bindings. The macOS entry point lives in `apps/vision-3d/macos`. Set `GLUE_PATH` to the directory containing the Glue source files.

## Modules

- `vision.scene` builds meshes, positions objects and displays them with `scene-3d`. See `glue/` and `examples/` for examples.
- `vision.images` supplies `texture-asset` for local JPEG and PNG files under the Glue root. The local app decodes them at startup and shares the decoded images across the gallery. Restart the app after replacing a file.
- `vision.sections` extrudes profiles along X or Z and revolves them around Z. The solids can carry vector artwork. The resulting Dart value is a `SectionScene`. For these scenes, `scene-3d` draws an orthographic projection on a Flutter Canvas.
- `vision.drawing` provides `drawing-2d`, a flat vector view that follows the same projection rules as `Vision.Svg.renderSvg`.

Glue defines the interface. The `scene-3d` function takes a `:solid`, camera angles `:yaw` and `:pitch` in degrees, and a camera distance `:distance`. Both 3D renderers use the same orbit and zoom controls.

## Flat views in an editor

Register `sectionModule` and `drawingModule` from `package:vision_3d/sections/module.dart`. The flat view accepts the same `:solid` as the 3D scene.

```glue
(sized-box :width 180 :height 150
    :child (drawing-2d :solid model))
```

The renderer projects visible faces onto the XY plane from +Z and accounts for rotation and repeated artwork. Paths use millimeters measured from the top left. The widget preserves the aspect ratio. The editor controls zoom, selection and panning.

To draw directly on a Flutter Canvas, call `Drawing2d.front(model)` whenever the model changes. The result exposes `size`, the flat vector `paths`, and `draw(canvas, destination)`, where `destination` is a `Rect`.

## Example profile

```glue
(extrude-x :width 6 :color "#202020"
    :profile (
        (edge-yz :y 0 :z 0 :color "#223344")
        (edge-yz :y 4 :z 0 :color "#334455")
        (edge-yz :y 4 :z 2 :color "#445566"
            :drawing (("#112233" ((0 0) (2 0) (0 2)))))
        (edge-yz :y 0 :z 2 :color "#556677")))
```

List vertices counterclockwise in the YZ plane. The last vertex connects to the first. Each vertex defines the color and artwork for its outgoing edge. The `:pitch` parameter sets the repeat interval along X. The renderer draws the `:marking` layer once.

Use `place-part` to position a solid or assembly. With `:reverse true`, it rotates the part 180° around Z before translating it by `:x`, `:y` and `:z`. Use `assemble-parts` to combine solids into one scene.

The 3D renderer splits groups along planes perpendicular to the X, Y and Z axes and draws them from back to front. For Z extrusions in the same layer, it orders overlapping walls by their depth at the same horizontal screen position, then draws the visible caps. It also tries diagonal cuts in the XY plane to separate parts beside a sloped edge. If no cut separates a group, the renderer uses center depth as an approximation.

## Tests

```sh
flutter test test/sections_test.dart
```

The tests build a profile in memory and check artwork, transforms, drawing order and Canvas output.

## Rounded vertical edges

An extrusion edge can display an image with `:image (texture-asset "screens/home.jpg")`. The optional `:inset (left top right bottom)` values use millimeters. Both the flat drawing and the orbit view center the image, preserve its aspect ratio and apply the same face transform as the vector artwork.

A rectangular `extrude-x` profile accepts `:radius-z` in millimeters. Start at the lower left of the YZ plane and move counterclockwise. The radius must be positive and smaller than half the width and half the depth. Omitting the radius or passing zero keeps square corners.

Use `extrude-z` for a solid with a shaped perimeter and through holes. Supply an XY `:outline`, a positive `:height` and a wall `:color`. Each entry in the optional `:holes` list, like the outline, can be a polygon or a circle such as `(:center (0 0) :radius 2)`. Keep each hole strictly inside the outline and separate from the others. Coordinates are in millimeters, with Y pointing up. The extrusion starts at Z = 0. The optional `:top` and `:bottom` colors default to the wall color. The top `:marking` starts at minimum X and maximum Y, with V pointing down. The underside `:bottom-marking` starts at minimum X and minimum Y, with V pointing up. U follows X on both faces.

For drawing and marking layers, use `#RRGGBB` or `#RRGGBBAA` with the alpha byte last. Translucent ink blends over the face color. Solids remain opaque.

For a polished metal finish, set `:metallic true` on `revolve-z`. Flutter shades the cap and rim as the camera moves. GLB uses a metallic material with low roughness. The flat projection keeps the original colors.

On an `extrude-x` face, `:reflection` accepts a drawing in the same coordinates as `:marking`. It sits above the other artwork. Extend it beyond the face so it can move within the clip. Flat projections show the layer at normal incidence. Flutter shifts it with the viewing direction and boosts it at grazing angles. GLB assigns a low-roughness material to the extrusion and leaves the reflection out of the texture so the viewer can light it.

For a rectangular extrusion, pair `:openings-z` with `:inside`. Each opening is a polygon in the top face's coordinates. The same pattern cuts through the opposite face. The inner assembly uses local coordinates and moves with the enclosure. The flat drawing clips its paths to the openings. The orbit view projects the inner parts at their own depths.

The rounding follows the four vertical edges. Drawings and labels keep their original face coordinates. Both the flat renderer and the orbit view clip artwork at the rounded boundary.

## Solids of revolution

`revolve-z` takes a list of `edge-yz` values. Y is the radius. Start at the rear center, move to the rear rim at the same Z, then follow the outside in order of increasing Z. Changes in radius at a fixed height form flat rings. The final edge closes the front disc automatically.

```glue
(revolve-z :profile (
    (edge-yz :y 0 :z 0 :color "#303030")
    (edge-yz :y 12 :z 0 :color "#808080")
    (edge-yz :y 12 :z 4 :color "#707070")
    (edge-yz :y 9 :z 8 :color "#F0F0F0")))
```

The first and last edges accept drawings and markings in millimeters from the top left of each disc's bounding square. The flat view draws circles directly. The orbit view projects the visible arcs and discs onto the canvas.

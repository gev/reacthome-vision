# Vision 3D

The `vision_3d` package provides geometry, Flutter renderers and Glue bindings. The macOS entry point lives in `apps/vision-3d/macos`. Set `GLUE_PATH` to the directory containing the Glue source files.

## Modules

- `vision.scene` builds meshes, positions objects and displays them with `scene-3d`. See `glue/` and `examples/` for examples.
- `vision.images` supplies `texture-asset` for local JPEG and PNG files under the Glue root. The local app decodes them at startup and shares the decoded images across the gallery. Restart the app after replacing a file.
- `vision.sections` extrudes profiles along X or Z and revolves them around Z. The solids can carry vector artwork. The resulting Dart value is a `SectionScene`. The `scene-3d` widget draws sections with Flutter GPU through Impeller.
- `vision.drawing` provides `drawing-2d`, a flat vector view that follows the same projection rules as `Vision.Svg.renderSvg`.

Glue defines the interface. The `scene-3d` function takes a `:solid`, camera angles `:yaw` and `:pitch` in degrees, and a camera distance `:distance`. Mesh and section scenes share the same orbit and zoom controls. Section scenes also accept `:center-y`, the vertical position of the orbit pivot as a fraction of the window height measured from the top (default `0.5`). They use a fixed lens during rotation. A scroll or pinch changes the zoom.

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

## GPU rendering

`SectionGeometry` triangulates the profiles, including through holes, when the model changes. It groups triangles by material and packs face artwork into one texture atlas. The viewport retains the buffers while the user rotates or zooms. The GPU handles perspective, depth testing, lighting, reflections and shadow maps. The 2D preview keeps its vector paths.

Glass is an opaque polished finish. Its faces draw first so the depth buffer can reject covered surfaces. All models use the full viewport during motion and at rest.

Use the macOS app's `run.sh` to enable Impeller and Flutter GPU. The section view registers only the Impeller backend. If it cannot start, the view reports the device error. A successful launch logs `[vision-3d] backend: Impeller`.

## Tests

```sh
flutter test test/sections_test.dart
```

The tests build a profile in memory and check artwork, transforms, mesh winding, depth and camera framing.

## Rounded vertical edges

An extrusion edge can display an image with `:image (texture-asset "screens/home.jpg")`. The optional `:inset (left top right bottom)` values use millimeters. Both the flat drawing and the orbit view center the image, preserve its aspect ratio and apply the same face transform as the vector artwork.

A rectangular `extrude-x` profile accepts `:radius-z` in millimeters. Start at the lower left of the YZ plane and move counterclockwise. The radius must be positive and smaller than half the width and half the depth. Omitting the radius or passing zero keeps square corners.

On an `extrude-x` face, `edge-yz` accepts a `:relief` list of recessed contours. Each contour has a circular or polygonal `:outline`, a `:depth` in millimeters and a `:color`. The optional `:wall` color defaults to the face color of the contour. Use `:metallic true` for metal inserts. U runs along X from the left edge and V follows the profile edge. The same `:pitch` repeats the artwork and geometry.

Nested contours measure depth from the original surface. A smaller depth raises an insert within a recess. Keep sibling contours disjoint and inside their parent. On rounded boxes, use the straight part of a vertical side. The 3D mesh includes the walls and floors. Flat previews and SVG project the contours in order.

Use `extrude-z` for a solid with a shaped perimeter and through holes. Supply an XY `:outline`, a positive `:height` and a wall `:color`. Each entry in the optional `:holes` list, like the outline, can be a polygon or a circle such as `(:center (0 0) :radius 2)`. Keep each hole strictly inside the outline and separate from the others. Coordinates are in millimeters, with Y pointing up. The extrusion starts at Z = 0. The optional `:top` and `:bottom` colors default to the wall color. The top `:marking` starts at minimum X and maximum Y, with V pointing down. The underside `:bottom-marking` starts at minimum X and minimum Y, with V pointing up. U follows X on both faces.

For drawing and marking layers, use `#RRGGBB` or `#RRGGBBAA` with the alpha byte last. Translucent ink blends over the face color. Solids remain opaque.

For a polished metal finish, set `:metallic true` on `revolve-z`. Flutter shades the cap and rim as the camera moves. GLB uses a metallic material with low roughness. The flat projection keeps the original colors.

Set `:material "glass"` on an `edge-yz` of an `extrude-x` profile for a polished face. The default is `"matte"`. Flutter computes the highlight from the light direction, surface normal and camera position. GLB assigns a low roughness to the glass face. SVG and flat previews contain only the original artwork.

Use `:material "anodized-aluminum"` for a colored finish or `:material "aluminum"` for exposed metal. On `edge-yz` the finish covers the outgoing face of an `extrude-x` profile or the outgoing band of a `revolve-z` profile. The last band covers the front disc. Use `:end-material` on `extrude-x` for its two end caps and rounded corners. On `extrude-z` it covers both caps and all walls, including the walls of holes. Set `:top-material` to override the upper cap independently of its `:top` color.

The `"plastic"`, `"copper"` and `"steel"` finishes also work on nested relief contours. The wall inherits the contact material unless `:wall-material` specifies a separate finish. For example, a copper contact inside an insulating recess can use `:material "copper" :wall-material "matte"`. Each finish uses the same metallic and roughness factors in Flutter and GLB. The flat projection keeps the declared colors.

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

The first and last edges accept drawings and markings in millimeters from the top left of each disc's bounding square. The flat view draws circles directly. The orbit view uses 96 sectors per revolution with smooth radial normals.

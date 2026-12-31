# Vision 3D

The `vision_3d` package renders parametric Glue models in Flutter. Pass one section model to `drawing-2d` for a flat front view and to `scene-3d` for an interactive perspective view. The host app supplies the models, layout and selection state. The macOS launcher lives in `apps/vision-3d/macos`.

## Modules

- `vision.scene` builds meshes, positions objects and displays them with `scene-3d`. See `glue/` and `examples/` for examples.
- `vision.images` supplies `texture-asset` for local JPEG and PNG files under the Glue root. The local app decodes them at startup and shares the decoded images across the gallery. Restart the app after replacing a file.
- `vision.sections` extrudes profiles along X or Z and revolves them around Z. The solids can carry vector artwork. The resulting Dart value is a `SectionScene`. The `scene-3d` widget draws sections with Flutter GPU through Impeller.
- `vision.drawing` provides `drawing-2d`, a flat vector view that follows the same projection rules as `Vision.Svg.renderSvg`.

## Interactive view

```glue
(scene-3d :solid model :yaw 26 :pitch 32 :distance 6.2 :center-y 0.39)
```

`:yaw` and `:pitch` are angles in degrees. The camera distance defaults to `5`. For section models, `:center-y` sets the pivot position as a fraction of the view height measured from the top. It accepts values from `0` to `1` and defaults to `0.5`.

Drag to orbit, scroll or pinch to zoom, and double-click to reset. Rotating a section model keeps the lens and distance fixed. To switch models, change `:solid` on the existing view. The orbit controls retain the current angles and zoom.

## Flat views in an editor

Register `sectionModule` and `drawingModule` from `package:vision_3d/sections/module.dart`. For a model that uses `texture-asset`, also register the module returned by `loadImageModule(root)` from `sections/assets.dart`.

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

## GPU rendering and model changes

The macOS launcher enables Impeller and Flutter GPU. The section view registers only the Impeller backend. A successful launch logs `[vision-3d] backend: Impeller`. If the device cannot start, the view reports the error.

`SectionGeometry` triangulates the model, groups triangles by material and packs the face artwork into one texture atlas. `SectionModel.replace` uploads the meshes under a detached scene node. The current model and framing stay in place while the replacement loads.

Once the replacement is ready, the view detaches the old node, attaches the new one and updates the projection before the next draw. The camera, lights and renderer stay in the scene. The renderer releases the old buffers and texture after outstanding frames finish. If the selection changes during an upload, the view discards the outdated result.

The view draws on demand. Orbiting and zooming reuse the uploaded geometry and atlas. The GPU handles perspective, depth testing, lighting, reflections and shadows. Polished glass draws first and writes depth so covered parts can be skipped.

The full viewport stays visible during interaction. While the camera moves, the renderer caps the total pixel count at 2,073,600, preserving the aspect ratio. It returns to native resolution 160 ms after the last movement.

## Surface artwork

An extrusion edge can display an image with `:image (texture-asset "screens/home.jpg")`. The optional `:inset (left top right bottom)` values use millimeters. Both the flat drawing and the orbit view center the image, preserve its aspect ratio and apply the same face transform as the vector artwork.

For drawing and marking layers, use `#RRGGBB` or `#RRGGBBAA` with the alpha byte last. Translucent ink blends over the face color. Solids remain opaque.

## Rounded boxes and openings

A rectangular `extrude-x` profile accepts `:radius-z` in millimeters. Start at the lower left of the YZ plane and move counterclockwise. The radius must be positive and smaller than half the width and half the depth. Omitting the radius or passing zero keeps square corners.

The rounding follows the four vertical edges. Drawings and labels keep their original face coordinates. Both the flat renderer and the orbit view clip artwork at the rounded boundary.

For a rectangular extrusion, pair `:openings-z` with `:inside`. Each opening is a polygon in the top face's coordinates. The same pattern cuts through the opposite face. The inner assembly uses local coordinates and moves with the enclosure. The flat drawing clips its paths to the openings. The orbit view projects the inner parts at their own depths.

## Recesses and inserts

On an `extrude-x` face, `edge-yz` accepts a `:relief` list of recessed contours. Each contour has a circular or polygonal `:outline`, a `:depth` in millimeters and a `:color`. The optional `:wall` color defaults to the face color of the contour. Use `:metallic true` for metal inserts. U runs along X from the left edge and V follows the profile edge. The same `:pitch` repeats the artwork and geometry.

Nested contours measure depth from the original surface. A smaller depth raises an insert within a recess. Keep sibling contours disjoint and inside their parent. On rounded boxes, use the straight part of a vertical side. The 3D mesh includes the walls and floors. Flat previews and SVG project the contours in order.

## Plates and through holes

Use `extrude-z` for a solid with a shaped perimeter and through holes. Supply an XY `:outline`, a positive `:height` and a wall `:color`. Each entry in the optional `:holes` list, like the outline, can be a polygon or a circle such as `(:center (0 0) :radius 2)`. Keep each hole strictly inside the outline and separate from the others. Coordinates are in millimeters, with Y pointing up. The extrusion starts at Z = 0. The optional `:top` and `:bottom` colors default to the wall color. The top `:marking` starts at minimum X and maximum Y, with V pointing down. The underside `:bottom-marking` starts at minimum X and minimum Y, with V pointing up. U follows X on both faces.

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

## Materials

For a polished metal finish, set `:metallic true` on `revolve-z`. Flutter shades the cap and rim as the camera moves. GLB uses a metallic material with low roughness. The flat projection keeps the original colors.

Set `:material "glass"` on an `edge-yz` of an `extrude-x` profile for a polished face. The default is `"matte"`. Flutter computes the highlight from the light direction, surface normal and camera position. GLB assigns a low roughness to the glass face. SVG and flat previews contain only the original artwork.

Use `:material "anodized-aluminum"` for a colored finish or `:material "aluminum"` for exposed metal. The parameter that selects a finish depends on the surface.

| Surface | Parameter | Applies to |
| --- | --- | --- |
| `edge-yz` | `:material` | The outgoing face of `extrude-x` or band of `revolve-z`. The last band closes the front disc. |
| `extrude-x` | `:end-material` | Both end caps and rounded corners |
| `extrude-z` | `:material` | Both caps and all walls, including the walls of holes |
| `extrude-z` | `:top-material` | The upper cap only, independent of the `:top` color |
| Relief contour | `:material`, `:wall-material` | The floor and an optional override for the walls |

The `"plastic"`, `"copper"` and `"steel"` finishes also work on nested contours. For a recessed copper contact in a plastic housing, use `:material "copper" :wall-material "plastic"`. The walls inherit the floor material if you omit `:wall-material`. Flutter and GLB use the same metallic and roughness factors. Flat previews and SVG preserve the declared colors.

## Tests

Run the section tests from `packages/apps/vision-3d`.

```sh
flutter test test/sections_test.dart
```

The tests cover flat projection, artwork, geometry, material assignments, camera framing and model replacement. The replacement test uses a small software rendering device to check the scene before each draw. The interactive section view uses Flutter GPU.

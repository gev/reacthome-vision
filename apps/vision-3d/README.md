# Vision 3D · macOS

Run from the repository root on macOS.

```sh
cd apps/vision-3d/macos
./run.sh
```

The default project is the Korolab cabinet. To view the HVAC building or logo
from the same macOS directory, select a different Glue directory.

```sh
GLUE_PATH="$PWD/../../../packages/apps/vision-3d/examples/hvac" ./run.sh
GLUE_PATH="$PWD/../../../packages/apps/vision-3d/glue" ./run.sh
```

## Korolab cabinet

The example lives under `packages/apps/vision-3d/examples/korolab`.
It runs locally
from Glue primitives. The cabinet starts open with covers removed. Use the
two buttons to change these states independently.

- `main.glue` defines the view and controls. `model.glue` assembles the cabinet
  and sets the opening angle in degrees.
- `equipment.glue` places the rows on the 11 axes in `shared/layout.glue`.
  Coordinates are in millimetres. Y is up and Z points toward the door.
- `cabinet/` contains the shell, door, frame, plinth, upright, DIN rail and
  removable covers. The open frame represents transparent glazing.
- `protection/`, `power/`, `automation/`, `metering/` and `terminals/` hold
  the reusable device models. Each type has its own file. For example,
  `protection/c16.glue` selects a rating for a shared breaker body and
  `protection/rows.glue` sets its positions.
- `wiring/` draws illustrative harnesses and ducts. The wires carry no
  electrical connectivity information. This model is for visualization only.
- `shared/` holds primitives, the palette, legends and rail positions.

## HVAC cutaway

The example uses metres with Y up. The overview in `main.glue` looks down
at two wings joined by a service block. `model.glue` assembles the layers and
scales the whole site into the viewport. Remove a layer call there to hide it.

- `grid.glue` places four bays on the south side and five on the north.
- `kit.glue` places boxes and round sections along the three axes.
- `building.glue` builds the shell, partitions, facade and entrance.
- `plant.glue` places the air handler and outdoor unit.
- `air.glue` builds rectangular trunks, branches, collars and ceiling outlets.
  `supply.glue` sets the blue supply network and `exhaust.glue` the pink extract.
- `cooling.glue` connects nine cassettes with teal gas and orange liquid lines.

This is a schematic model. Duct sizes and routes are illustrative.

## Scene bindings

`group-3d` batches solids and nested groups for rendering without a boolean union.
`place-3d` takes `:solid`, optional local scale factors `:sx :sy :sz`,
rotations in degrees `:roll :pitch :yaw` applied around Z, X and Y in that order,
translation `:x :y :z` and an optional hex `:color` override.
`scene-3d` accepts a solid or assembly and optional camera angles `:yaw :pitch`
in degrees. Drag to orbit, scroll to zoom, double click to reset.

## Logo

Edit `model.glue` while the window is open. Try changing the logo depth
from 1 to 1.5.
The entry point follows Flow's main module and index route convention.
Keep the exported part function in the model module for live updates.

The runtime always watches an external directory. The launcher supplies GLUE_PATH when omitted.

The logo is the convex hull of five circles, extruded along Z. Edit
ridge-radius, left-eave-radius, right-eave-radius, left-base-radius and
right-base-radius in model.glue. Use 0 for a sharp corner. Keep nonzero
radii larger than the bevel and adjacent corners clear of each other.
The vision_3d package supplies circle-2d, hull-2d, extrude-3d, box-3d, cylinder-3d, sphere-3d, translate-3d,
difference-3d, union-3d, intersection-3d and scene-3d. They are available directly in the Glue environment. Boolean operations
take :a and :b. Translation takes :solid and optional :x, :y, :z.
CSG runs on the Dart isolate for small models. Flutter3D draws the mesh.
Empty boolean results are reported as evaluation errors.

Run `cd packages/apps/vision-3d && flutter test` to exercise the runtime
and live model update without a GPU.

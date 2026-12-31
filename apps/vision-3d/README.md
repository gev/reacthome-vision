# Vision 3D · macOS

From the `reacthome-vision` root on macOS, run the gallery with Impeller and Flutter GPU enabled.

```sh
cd apps/vision-3d/macos
./run.sh
```

The launcher defaults `GLUE_PATH` to `examples/korolab-equipment` inside the macOS app. This relative link expects `korolab-equipment` and `reacthome-vision` in the same parent directory. For another checkout location, set `GLUE_PATH` to its `glue/` directory.

## Model gallery

The gallery opens DIM12. Scroll the translucent strip along the bottom and click a flat preview to switch models. Drag the 3D view to orbit, scroll or pinch to zoom, and double-click to reset the camera.

The current model stays visible until the replacement is ready. The viewer swaps the model in the existing scene and keeps the viewing angle and zoom. Each preview uses `drawing-2d` and stays fixed as the camera moves.

- `catalog.glue` defines the same 24 models in the same order for the gallery and the Haskell exporter.
- `main.glue` defines the layout, selection and colors. It follows the system theme and keeps the selected model by name.
- The app watches the Glue directory for source changes. Restart it after replacing a JPEG or PNG asset.

Run the gallery tests from `apps/vision-3d/macos` with the equipment checkout in place.

```sh
flutter test test/dins_test.dart
```

## Other examples

These examples ship with `reacthome-vision` and work without the equipment checkout. Run one of the following commands from `apps/vision-3d/macos`.

```sh
GLUE_PATH="$PWD/../../../packages/apps/vision-3d/examples/korolab" ./run.sh
GLUE_PATH="$PWD/../../../packages/apps/vision-3d/examples/hvac" ./run.sh
GLUE_PATH="$PWD/../../../packages/apps/vision-3d/glue" ./run.sh
```

### Korolab cabinet

The example lives under `packages/apps/vision-3d/examples/korolab`.
The cabinet starts open with the covers removed. The two buttons control the door and covers independently.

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

### HVAC cutaway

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

### Logo

The logo in `packages/apps/vision-3d/glue` is the convex hull of five circles extruded along Z. Edit `depth` in `model.glue` while the window is open to see live updates. Keep the exported `part` function as the entry point for the model.

The five radius parameters control the ridge, eaves and base corners. Set a radius to zero for a sharp corner. Keep nonzero radii larger than the bevel and leave space between adjacent corners.

## Scene bindings

`scene-3d` accepts a `:solid`, the camera angles `:yaw` and `:pitch` in degrees, and a camera `:distance`. Section models also accept `:center-y`, the vertical position of the pivot as a fraction of the view height. The gallery uses `0.39` to leave space for the previews.

For mesh examples, `group-3d` batches solids and nested groups. `place-3d` applies local scale factors `:sx`, `:sy`, `:sz`, then `:roll`, `:pitch`, `:yaw` around Z, X and Y in degrees, then translation by `:x`, `:y`, `:z`. It also accepts a hex `:color` override.

The Glue environment supplies `circle-2d`, `hull-2d`, `extrude-3d`, `box-3d`, `cylinder-3d`, `sphere-3d` and `translate-3d`. The boolean operations `difference-3d`, `union-3d` and `intersection-3d` take `:a` and `:b`. Dart computes the result and Flutter3D draws the mesh. An empty result raises an evaluation error.

From the repository root, run `cd packages/apps/vision-3d && flutter test` to test the bindings, projection and model replacement without the equipment checkout.

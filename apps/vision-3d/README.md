# Vision 3D · macOS

From the repository root run `./apps/vision-3d/macos/run.sh`. The launcher watches
`packages/apps/vision-3d/glue` by default. To use your own trusted project,
run `GLUE_PATH=/absolute/path/to/glue ./apps/vision-3d/macos/run.sh`.
For a standalone build, export GLUE_PATH before starting the executable.

Edit `model.glue` while the window is open. Try changing the logo depth
from 0.46 to 0.7. Drag to orbit, scroll to zoom, double click to reset.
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

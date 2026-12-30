# Graphics benchmark

1. Load into the world and open the pause menu.
2. Select **Display & Camera**, then **Run graphics benchmark**.
3. Watch the approximately 36-second tour. Press Pause or Back to cancel.
4. The Display & Camera page returns with the result and local report path. Cancellation produces an incomplete report when the tour has started.

The tour pauses the simulation and game clock. It moves a separate camera through the coast, Downtown, storm chase, Highlands, night storm and Edge. Downtown and chase traffic are scripted visual activity, without a live pursuit or physics simulation. The camera moves independently of the player, so district props streamed around the player may be absent from distant views. The current world and previously loaded scenery affect results. First-use loading is included. Results are useful for comparing runs under similar conditions.

Reports are JSON files under `user://benchmarks`. On a standard Windows installation this is usually `%APPDATA%\Godot\app_userdata\FreeRoam Base World\benchmarks`. An isolated profile or custom Godot user directory changes that location. The result page shows the actual path. Reports stay local and include CPU and graphics adapter names, so review them before sharing.

The report records completion and reason, UTC date, preset, output resolution, render scale, hardware, frame count, average FPS, 1% low FPS, mean and 95th-percentile frame times, and per-scene summaries. GPU timing is currently unavailable and recorded as null. Frame times include first-use work. The benchmark does not write gameplay saves or change graphics settings.

## Verification

Run the benchmark twice with the same preset, resolution and scene conditions and compare the JSON reports. Cancel a separate run with Pause or Back and confirm the result is incomplete, the original camera and pause page return, and gameplay resumes normally when the menu closes. A missing report path indicates a local write failure. The private acceptance harnesses remain unrun here.

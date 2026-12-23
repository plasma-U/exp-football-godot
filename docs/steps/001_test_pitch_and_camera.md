# Step 001: Compact Test Pitch & Side Broadcast Camera

## Micro-Goal
Create a minimal test scene with a flat 40m x 25m green pitch, crisp white reference boundary markings, basic lighting, and a high-angle side broadcast camera that clearly frames the whole pitch.

## Primitive Test Setup
- Green `PlaneMesh` (40m along X, 25m along Z) positioned at `y = 0` with a flat green `StandardMaterial3D` and simple floor collider so later objects can rest on it.
- Thin flat white `BoxMesh` strips slightly above `y = 0` marking:
  - Outer pitch perimeter (40m x 25m touchlines and goal lines)
  - Center halfway line along Z
  - Small center dot/marker at `(0, 0, 0)`
  - Simple penalty reference box outline on the right end (`+X`)
- One neutral directional light and plain sky/background color so shapes have clear contrast without shadows cluttering readability.
- One `Camera3D` placed on the `+Z` side, elevated and angled downward toward `(0, 0, 0)`, framing the full 40m x 25m pitch with small margin (classic side broadcast perspective).

## Acceptance Criteria
- [ ] Running the test scene shows the entire 40m x 25m green pitch with all four outer white boundary lines visible and centered.
- [ ] Center line, center marker, and right-side penalty box outline are clearly distinguishable from the green surface with no z-fighting/flickering.
- [ ] Camera angle reads clearly as a high-angle side broadcast view looking across the Z axis toward `-Z`.
- [ ] Scene contains no player, ball, goalposts, scripts with movement logic, or copyrighted/trademarked references.

## Old Tests to Clean Up
Check for any obsolete temporary/automated tests from earlier steps and remove them (none expected on Step 001).

## Strict Non-Goals
- Do NOT add a player capsule, ball, goalposts, rebound wall, or target blocks yet.
- Do NOT add camera movement/tracking scripts, input actions, shaders, textures, grass, menus, or audio.
- Do NOT refactor unrelated project settings beyond setting or documenting how to launch this test scene cleanly.

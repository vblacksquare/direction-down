class_name NetConst
## Shared network constants.

## Input frame: [seq, move_x, move_y, yaw, pitch, buttons, abilities]
## `abilities` lists the indices (Abilities.table()) pressed this frame (held down, for AbilityDef.hold).
## Weapons are abilities too.
const F_ABILITIES := 6
const FRAME_SIZE := 7
const BTN_JUMP := 1
const BTN_SPRINT := 2
## Held down: crouch (slower, no weapon attacks). See PlayerMotor.crouching.
const BTN_CROUCH := 4
const BTN_INTERACT := 16
## "Pressed this frame" bits: never repeated when the server reuses the last frame.
const EDGE_BITS := BTN_JUMP | BTN_INTERACT

const PHYS_DT := 1.0 / 60.0
## Server sends a snapshot every N physics ticks (60 / 2 = 30 per second).
const SNAPSHOT_EVERY := 2
## Enemy AI runs every N physics ticks (30 per second).
const ENEMY_TICK_EVERY := 2
## Remote objects are drawn this far in the past, between two received snapshots.
const INTERP_DELAY := 0.1

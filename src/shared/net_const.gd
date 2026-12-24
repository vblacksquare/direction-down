class_name NetConst
## Shared network constants.

## Input frame: [seq, move_x, move_y, yaw, pitch, buttons, abilities, view]
## `abilities` lists the indices (Abilities.table()) pressed this frame (held down, for AbilityDef.hold).
## Weapons are abilities too.
## `view` is the server tick of the enemies the client was drawing (EnemyView.view_tick, LagCompensation).
const F_BUTTONS := 5
const F_ABILITIES := 6
const F_VIEW := 7
## The ninth element of a frame, only while there are moving platforms or "move." hooks: the server's time the input is
## run at, as the client has it (Platforms.input_time).
const F_TIME := 8
const FRAME_SIZE := 8
const BTN_JUMP := 1
const BTN_SPRINT := 2
## Held: crouch; landing with it held slides (PlayerMotor).
const BTN_CROUCH := 4
## Reload the weapons that have a magazine (WeaponDef).
const BTN_RELOAD := 8
const BTN_INTERACT := 16
## Held: the interact key is down, for what takes time (Revival).
const BTN_INTERACT_HELD := 32
## Held: the jump key is down, for a body that flies (PlayerMotor, the "flight" stat).
const BTN_JUMP_HELD := 64
# From ActionDef.FIRST_BIT on: the keys of mods.
## "Pressed this frame" bits: never repeated when the server reuses the last frame. The mods' ones are in
## ActionDef.edge_bits().
const EDGE_BITS := BTN_JUMP | BTN_INTERACT | BTN_RELOAD

const PHYS_DT := 1.0 / 60.0
## Server sends a snapshot every N physics ticks (60 / 2 = 30 per second).
const SNAPSHOT_EVERY := 2
## Enemy AI runs every N physics ticks (30 per second).
const ENEMY_TICK_EVERY := 2
## Remote objects are drawn this far in the past, between two received snapshots.
const INTERP_DELAY := 0.1

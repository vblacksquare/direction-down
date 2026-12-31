extends RefCounted
## Where things are on the Threshold (planet_threshold.gd): the same for every seed, so that its land, its sky, its boss
## and its finale agree without asking each other. Metres; the way leads from the dock (south) to the anchor (north).

const ID := "threshold"
const BOSS := "threshold_holder"
## The middle of the dock where the party comes down and the ship waits at the end (Layout.spawn_rect), x and z.
const DOCK := Vector2(0.0, 150.0)
## The middle of the round deck where the Holder stands (Layout.target_rect, the boss point), and its radius.
const ANCHOR := Vector2(0.0, -130.0)
const ANCHOR_RADIUS := 46.0
## The way from the station to the black hole: past the anchor, a little over the horizon.
const HOLE_DIR := Vector3(0.0, 0.29, -1.0)
## Half the angle its shadow takes in the sky, radians.
const HOLE_RADIUS := 0.22

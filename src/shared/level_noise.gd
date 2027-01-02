class_name LevelNoise
## Seeded value noise for the level, the same on the server and on every client. It uses only integer
## hashing and + - * / (no sin, exp, pow: those can differ in the last bit between platforms), so the terrain
## it shapes comes out bit for bit alike everywhere.

## Cos and sin of 0.5 and 0.9 radians: octaves are turned against each other so no feature lines up with the axes
## (and so with the 10 m block grid).
const ROT_A := Vector2(0.8775825618903728, 0.479425538604203)
const ROT_B := Vector2(0.6216099682706644, 0.7833269096274834)


## A hash of an integer lattice point and a seed, in [0, 1).
static func hash2(ix: int, iz: int, s: int) -> float:
	var h := ix * 374761393 + iz * 668265263 + s * 1274126177
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


## Smooth value noise in [0, 1] at (x, z), one lattice cell per unit.
static func value(x: float, z: float, s: int) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - ix
	var fz := z - iz
	var ux := fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
	var uz := fz * fz * fz * (fz * (fz * 6.0 - 15.0) + 10.0)
	var a := hash2(ix, iz, s)
	var b := hash2(ix + 1, iz, s)
	var c := hash2(ix, iz + 1, s)
	var d := hash2(ix + 1, iz + 1, s)
	return a + (b - a) * ux + (c - a) * uz + (a - b - c + d) * ux * uz


## Fractal noise in [0, 1]: `octaves` layers of value noise, each at twice the frequency and half the
## strength of the last, each turned a bit. `wavelength` is metres of the first layer.
static func fbm(x: float, z: float, wavelength: float, octaves: int, s: int) -> float:
	var f := 1.0 / wavelength
	var amp := 1.0
	var sum := 0.0
	var norm := 0.0
	var px := x
	var pz := z
	for k in octaves:
		sum += amp * value(px * f + k * 17.0, pz * f - k * 31.0, s + k * 101)
		norm += amp
		amp *= 0.5
		f *= 2.0
		var rot := ROT_A if (k & 1) == 0 else ROT_B
		var nx := px * rot.x - pz * rot.y
		pz = px * rot.y + pz * rot.x
		px = nx
	return sum / norm


## 0 below e0, 1 above e1, smooth in between.
static func smooth(e0: float, e1: float, x: float) -> float:
	var t := clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

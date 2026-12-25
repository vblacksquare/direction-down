extends ModBase
## Example mod: a look of its own for things (docs/modding.md, "Looks of your own").
## - an enemy drawn from an ordinary animated, textured .glb (beast.glb, tools/blender/example_beast.py), no baking;
## - one enemy in ten is gilded: the server puts a look on it, every client draws it;
## - another sky over every level.

const BEAST := "example_looks_beast"
const GILDED := "example_looks_gilded"
const EVERY := 10

const SKY := """
shader_type sky;

uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 low : source_color = vec3(0.10, 0.05, 0.14);
uniform vec3 high : source_color = vec3(0.01, 0.02, 0.07);
uniform vec3 ribbon : source_color = vec3(0.15, 0.85, 0.60);

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	float wave = sin(EYEDIR.x * 7.0 + TIME * 0.11) + sin(EYEDIR.z * 11.0 - TIME * 0.07);
	float band = exp(-pow((up - 0.34 - wave * 0.05) * 11.0, 2.0));
	COLOR = mix(low, high, sqrt(up)) + ribbon * band * (0.35 + 0.25 * sin(EYEDIR.x * 19.0 + wave));
	COLOR += vec3(1.0, 0.85, 0.6) * pow(max(dot(EYEDIR, sun_dir), 0.0), 900.0) * 4.0;
}
"""

var _sky: ShaderMaterial
## Its own, so that the run's draws stay as they are without the mod.
var _rng := RandomNumberGenerator.new()


func _mod_init() -> void:
	api.enemy({"id": BEAST, "health": 40.0, "speed": 4.5, "damage": 6.0, "radius": 0.45, "height": 0.9,
		"cost": 6.0, "gold": 3.0, "color": Color(0.85, 0.4, 0.2),
		# The same file twice: `view` draws the animated one, `model` what is drawn beyond its limit and in the menus.
		"model": "beast.glb", "view": api.model_view("beast.glb"), "view_limit": 32})
	api.look({"id": GILDED, "tint": Color(1.6, 1.15, 0.35), "glow": Color(1.0, 0.7, 0.15), "scale": 1.12})
	api.on("enemy.spawned", _on_enemy_spawned)
	api.on("level.dressed", _on_level_dressed)


func _on_enemy_spawned(ctx: Dictionary) -> void:
	if _rng.randi() % EVERY == 0:
		var world: World = ctx.world
		world.set_look({"kind": "enemy", "id": ctx.enemy}, GILDED)


func _on_level_dressed(ctx: Dictionary) -> void:
	if _sky == null:
		var shader := Shader.new()
		shader.code = SKY
		_sky = ShaderMaterial.new()
		_sky.shader = shader
	ctx.materials.sky = _sky

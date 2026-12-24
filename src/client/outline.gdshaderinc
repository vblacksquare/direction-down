// Anime-style ink outline: the back faces of the model, pushed out along the normal by a few pixels on
// screen, drawn flat dark. Used as a material overlay, so it covers every surface of a mesh in one pass.
// The width is in pixels, so the line stays crisp near and far; it thins with distance so a crowd far
// away doesn't turn into black blobs.
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(0.02, 0.012, 0.02, 1.0);
uniform float width = 3.6;  // pixels, close up
uniform float far_width = 1.4;  // pixels, far away
uniform float far_distance = 45.0;  // metres from the camera where the line is thinnest
// Push along the normals smoothed across hard edges (CUSTOM0, see Models.with_outline_normals); without
// them the hull would split open at every sharp edge.
uniform bool use_custom_normals = false;
// Animated enemies: the hull follows the same pose as the model, pushed along the baked smooth normals.
uniform bool use_vat = false;
#include "res://src/client/vat.gdshaderinc"
// Only enemies can be elite (EnemyView): a wider line in the modifier's colour.
uniform bool use_elite = false;
uniform float elite_width = 2.0;  // times the ordinary width
#include "res://src/client/elite_glow.gdshaderinc"
// Defined by outline_burn.gdshader: the line burns away with the dead body it goes round, and is as see-through as a
// living one that hides the hero.
#ifdef BURNS
#include "res://src/client/paper_burn.gdshaderinc"
#include "res://src/client/veil.gdshaderinc"
#endif
#ifdef CLEARS
#include "res://src/client/giant_clearing.gdshaderinc"
#endif

void vertex() {
	vec3 position = VERTEX;
	vec3 n = use_custom_normals ? CUSTOM0.xyz : NORMAL;
	if (use_vat) {
		vec3 surface_normal;
		vec4 frames = INSTANCE_CUSTOM;
		vec4 back = vec4(0.0);
		if (horde) {
			horde_sample(INSTANCE_CUSTOM, frames, back);
		}
		vat_sample(UV.x, frames, position, surface_normal, n);
		if (horde) {
			position = horde_place(position, back, MODEL_MATRIX);
			n = horde_turn(n, back, MODEL_MATRIX);
		}
	}
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(position, 1.0));
	vec3 view_normal = normalize(mat3(MODELVIEW_MATRIX) * n);
	vec2 dir = (PROJECTION_MATRIX * vec4(view_normal, 0.0)).xy;
	float len = length(dir);
	dir = len > 1e-5 ? dir / len : vec2(0.0);
	float px = mix(width, far_width, smoothstep(4.0, far_distance, clip.w));
	elite_kind = use_elite ? int(INSTANCE_CUSTOM.a + 0.5) : 0;
	if (elite_kind > 0) {
		px *= elite_width;
	}
	clip.xy += dir * px * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;
#ifdef BURNS
	veil_shown = veil_share(COLOR.a);
	burnt = burn_share(INSTANCE_CUSTOM.a);
	burn_kind = burn_seed(MODEL_MATRIX);
	burn_at = burn_place(position, MODEL_MATRIX);
#endif
#ifdef CLEARS
	vec2 giant = giant_stands(MODEL_MATRIX, CAMERA_POSITION_WORLD);
	giant_outside = giant.x;
	giant_before = giant.y;
#endif
}

void fragment() {
#ifdef BURNS
	if ((burnt > 0.0 && burn_left(burn_at, burnt, burn_kind) < 0.0) || veiled(FRAGCOORD.xy, IN_SHADOW_PASS)) {
		discard;
	}
#endif
#ifdef CLEARS
	if (giant_ink_cut(VERTEX, FRAGCOORD.xy, VIEW_MATRIX)) {
		discard;
	}
#endif
	ALBEDO = elite_kind > 0 ? elite_colors[elite_kind].rgb : color.rgb;
}

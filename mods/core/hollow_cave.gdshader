shader_type spatial;
// The stone of the Hollow: its floor, its walls and the vault overhead are one rock, laid on it from three sides so
// that a steep wall is not stretched, and the root that grows through it shows as veins of cold light that swell and
// fade together. Its textures are made by tools/textures/hollow.py and tools/hollow_textures.py.
render_mode cull_disabled;

uniform sampler2D stone_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D vein_tex : filter_linear_mipmap_anisotropic, repeat_enable;
// What lies on the floor: stone dust, drifts of broken stone, thin pale growth. Only the ground has it (`strewn`).
uniform sampler2D floor_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float strewn = 0.0;
// What stands on the floor goes into it: a finger or two of its foot is drawn as the floor, unevenly, and over that it
// is darker for a hand's breadth or two, as where little light gets in. (A foot lit as the floor all round, or higher,
// makes a stone look transparent.) The height of the ground is given by GroundBlend (ground_blend.gdshaderinc has
// the same for other planets); `stands` 1: this is such a thing, with the colours of the floor beside its own.
uniform sampler2D ground_height : filter_linear, repeat_disable;
uniform float ground_origin = 0.5;
uniform float ground_size = 0.0;
uniform float stands = 0.0;
uniform vec3 floor_rock : source_color = vec3(0.28, 0.275, 0.285);
uniform vec3 floor_warm : source_color = vec3(0.33, 0.28, 0.25);
uniform vec3 floor_dust : source_color = vec3(0.3, 0.3, 0.305);

uniform vec3 rock : source_color = vec3(0.28, 0.275, 0.285);
uniform vec3 rock_warm : source_color = vec3(0.33, 0.28, 0.25);
uniform vec3 dust : source_color = vec3(0.3, 0.3, 0.305);
uniform vec3 root_color : source_color = vec3(0.2, 0.145, 0.12);
uniform vec3 vein_color : source_color = vec3(0.42, 0.6, 0.76);
uniform vec3 vein_hot : source_color = vec3(0.95, 0.34, 0.22);
uniform float vein_energy = 0.75;
// The little light that comes off the walls of a hall: warm from one side of the cave, cold from the other, so that
// its shape is read at one look.
uniform vec3 side_warm : source_color = vec3(0.66, 0.44, 0.28);
uniform vec3 side_cold : source_color = vec3(0.3, 0.46, 0.66);
uniform float side_light = 2.6;
// Where the great roots run, over the map seen from above: the veins of the stone show only near them.
uniform sampler2D trail : filter_linear, repeat_disable, hint_default_black;
uniform float trail_half = 256.0;
// 0: bare stone, as the pieces that stand about are made of.
uniform float veined = 1.0;
// 1: the colours of the mesh's corners shade the stone, as the carved pieces have them; the ground has none.
uniform float painted = 0.0;
// 0 the run has just begun, 1 it is at its worst: the root beats faster and reddens.
uniform float threat = 0.0;
// The beat's phase, in turns, kept by the script so that a change of pace does not make it jump.
uniform float beat = 0.0;
// Water runs down the walls and stands on the floor.
uniform float wet = 0.0;

varying vec3 at;
varying vec3 facing;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(facing) * (FRONT_FACING ? 1.0 : -1.0);
	// By the face itself, not by the smoothed normal: on a steep face of the ground that lays the picture from above
	// and draws it out in streaks.
	vec3 flat_face = normalize(cross(dFdy(at), dFdx(at)));
	vec3 share = pow(abs(flat_face), vec3(4.0));
	share /= share.x + share.y + share.z;
	float lain = 0.0;
	float near_floor = 0.0;
	float shut = 0.0;
	if (stands > 0.0 && ground_size > 0.0) {
		vec2 under = (at.xz + vec2(ground_origin)) / ground_size;
		float h = texture(ground_height, under).r;
		float run = at.x + at.z * 1.31;
		float mounds = texture(stone_tex, vec2(run * 0.05, 0.37)).r;
		float flecks = texture(stone_tex, vec2(run * 0.37, at.y * 0.41 + (at.x - at.z) * 0.29)).g - 0.5;
		// A thin crust that lies flat goes under more of it than a side does, or its rim is seen as cut out.
		float high = mix(mix(0.01, 0.05, smoothstep(0.25, 0.75, mounds)), mix(0.02, 0.04, smoothstep(0.25, 0.75, mounds)),
				smoothstep(0.75, 0.95, n.y));
		float above = at.y - h;
		lain = (1.0 - smoothstep(0.4, 1.1, above / high + flecks * 0.7)) * stands;
		near_floor = (1.0 - smoothstep(0.0, 0.5, above)) * stands;
		float one = 1.0 / ground_size;
		vec3 lies = normalize(vec3(h - texture(ground_height, under + vec2(one, 0.0)).r, 1.0,
				h - texture(ground_height, under + vec2(0.0, one)).r));
		n = normalize(mix(n, lies + vec3(n.x, 0.0, n.z) * 0.8, lain * 0.7));
		shut = (1.0 - smoothstep(0.0, 0.3, above)) * (1.0 - smoothstep(0.35, 0.9, n.y)) * stands;
		share = mix(share, vec3(0.0, 1.0, 0.0), lain);
	}
	vec3 own_rock = mix(rock, floor_rock, lain);
	vec3 own_warm = mix(rock_warm, floor_warm, lain);
	vec3 own_dust = mix(dust, floor_dust, max(lain, near_floor * 0.25));
	vec2 ux = vec2(at.z, -at.y);
	// Aslant on what goes up from the floor, or its side is drawn out in streaks.
	vec2 uy = at.xz + at.y * vec2(0.83, -0.71) * stands;
	vec2 uz = vec2(at.x, -at.y);

	const float TILE = 1.0 / 7.0;
	vec4 sx = texture(stone_tex, ux * TILE);
	vec4 sy = texture(stone_tex, uy * TILE);
	vec4 sz = texture(stone_tex, uz * TILE);
	vec4 s = sx * share.x + sy * share.y + sz * share.z;
	// The same again, far coarser, so that no tile is seen to repeat. From one side only: blended by the face, it
	// would change tone from one triangle to the next.
	float wide = texture(stone_tex, (uy + vec2(at.y * 0.8)) * 0.024).r;

	float floored = smoothstep(0.6, 0.86, n.y);
	float overhead = smoothstep(0.2, 0.7, -n.y);
	float wall = 1.0 - floored - overhead;
	// Beds of the rock, level round the walls, broken by the stone.
	float bed = sin(at.y * 2.1 + s.r * 4.0 + wide * 7.0) * 0.5 + 0.5;
	vec3 color = mix(own_rock, own_warm, smoothstep(0.35, 0.75, wide));
	color *= 0.62 + 0.55 * s.r + 0.3 * s.g;
	color *= 1.0 - wall * 0.22 * smoothstep(0.45, 0.95, bed);
	color *= 1.0 - 0.45 * s.b * (1.0 - floored);
	color *= 1.0 - 0.22 * overhead;
	// Grit and dust lie where they can, and water stands where it cannot run off.
	float grit = floored * smoothstep(0.34, 0.66, texture(stone_tex, uy * 0.09).a + (s.g - 0.5) * 0.4);
	color = mix(color, own_dust * (0.7 + 0.6 * s.g), grit * 0.75);
	// Laid out a little crooked, so that the tile does not stand in rows.
	vec2 strew = uy / 6.0 + vec2(wide - 0.5, 0.5 - wide) * 0.6;
	// Only where the ground is near level by its own face: laid from above it would be drawn out in streaks.
	float cover = floored * max(smoothstep(0.8, 0.95, abs(flat_face.y)), lain) * max(strewn, lain);
	vec3 lying = texture(floor_tex, strew).rgb / max(textureLod(floor_tex, vec2(0.5), 12.0).rgb, vec3(0.001));
	color *= mix(vec3(1.0), clamp(lying, 0.5, 1.8), cover * 0.75);
	// The floor is a step paler than the walls: who stands on it stands out.
	color *= 1.0 + 0.2 * floored;
	float pool = floored * (1.0 - stands) * smoothstep(0.66, 0.73, texture(stone_tex, uy * 0.031 + 0.37).r + (s.a - 0.5) * 0.12);
	color *= 1.0 - 0.42 * pool;
	color *= 1.0 - 0.5 * shut;

	// The bumps, blended as they lie on each side (whiteout).
	vec3 nx = texture(stone_normal, ux * TILE).xyz * 2.0 - 1.0;
	vec3 ny = texture(stone_normal, uy * TILE).xyz * 2.0 - 1.0;
	vec3 nz = texture(stone_normal, uz * TILE).xyz * 2.0 - 1.0;
	// Underfoot the beds of the rock would lie in stripes: the floor has its own bumps.
	float bump = mix(1.0, 0.45, grit) * (1.0 - pool) * (1.0 - 0.45 * floored) * (1.0 - 0.75 * floored * max(strewn, lain));
	vec3 bent = n
		+ vec3(0.0, nx.y, nx.x) * share.x * bump
		+ vec3(ny.x, 0.0, -ny.y) * share.y * bump
		+ vec3(nz.x, nz.y, 0.0) * share.z * bump;
	vec2 nf = texture(floor_normal, strew).xy * 2.0 - 1.0;
	bent += vec3(nf.x, 0.0, -nf.y) * cover * (1.0 - pool) * 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(bent), 0.0)).xyz);

	// The root: a dark body through the stone with a thread of light in it, thick on the walls and the vault and
	// hardly there underfoot.
	const float ROOT = 1.0 / 16.0;
	vec3 vx = texture(vein_tex, ux * ROOT + 0.13).rgb;
	vec3 vy = texture(vein_tex, uy * ROOT).rgb;
	vec3 vz = texture(vein_tex, uz * ROOT + 0.51).rgb;
	// It comes through in places: where it does not, the rock is bare.
	float near = texture(trail, uy / (trail_half * 2.0) + 0.5).r;
	float patchy = smoothstep(0.58, 0.72, textureLod(stone_tex, (uy + vec2(at.y)) * 0.011, 2.0).r) * veined * near;
	float lie = wall * 0.18 + overhead * 0.1 + floored * 0.05;
	float thread = dot(vec3(vx.r, vy.r, vz.r), share) * lie * patchy;
	float body = dot(vec3(vx.b, vy.b, vz.b), share) * (wall * 0.55 + overhead * 0.3 + floored * 0.2) * smoothstep(0.02, 0.4, patchy);
	float along = dot(vec3(vx.g, vy.g, vz.g), share);
	// One slow beat for the whole cave, running out along each root.
	float pulse = pow(max(0.5 + 0.5 * cos(6.28318 * (beat - along * 2.0)), 0.0), 3.0);
	float life = 0.3 + 0.7 * pulse;
	vec3 light = mix(vein_color, vein_hot, smoothstep(0.35, 1.0, threat));

	color = mix(color, root_color * (0.7 + 0.6 * s.r), clamp(body, 0.0, 1.0));
	ALBEDO = color * mix(vec3(1.0), COLOR.rgb, painted * (1.0 - lain));
	// Less light gets in low down.
	ALBEDO *= 1.0 - 0.28 * near_floor * near_floor * (1.0 - 0.6 * lain);
	// The body glows faintly from within round the thread.
	float turned = dot(normalize(bent).xz, vec2(0.8, 0.6));
	vec3 side = mix(side_cold, side_warm, smoothstep(-0.6, 0.6, turned)) * (wall + overhead * 0.55) * side_light;
	EMISSION = light * (thread + body * patchy * 0.035) * life * vein_energy + ALBEDO * side * abs(turned);
	ROUGHNESS = clamp(0.86 - 0.34 * smoothstep(0.55, 0.85, wide) - 0.2 * body - 0.45 * wet * (1.0 - grit), 0.22, 1.0);
	// Dust is matte.
	ROUGHNESS = mix(ROUGHNESS, 0.92, cover * (1.0 - wet));
	ROUGHNESS = mix(ROUGHNESS, 0.1, pool);
	SPECULAR = 0.32 + 0.18 * wet + 0.25 * pool;
}

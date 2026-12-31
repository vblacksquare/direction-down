shader_type spatial;
// A chain of those who hold (EndingHold): old iron with the warmth of what pulls on its edges, so that it reads against
// the dark as against the light; it trembles while those who hold it live, and turns to stone from their hands outwards.

render_mode world_vertex_coords, cull_back, diffuse_lambert;

uniform vec3 iron : source_color = vec3(0.24, 0.22, 0.2);
uniform vec3 rock : source_color = vec3(0.36, 0.34, 0.3);
uniform vec3 warm : source_color = vec3(1.0, 0.72, 0.42);
uniform float stone = 0.0;
// 0 dead still to 1, and the clock of it: the picture's own, not TIME, so that a paused game holds it still.
uniform float tremble = 1.0;
uniform float beat = 0.0;
uniform float phase = 0.0;
// Level and across the chain.
uniform vec3 side = vec3(1.0, 0.0, 0.0);

// Metres from the hands, and how large the link is against one in the hand.
varying float along;

void vertex() {
	along = INSTANCE_CUSTOM.x;
	float size = INSTANCE_CUSTOM.y;
	// Still in the hands, shaking more the further out.
	float reach = smoothstep(0.2, 3.0, along);
	float over = sin(along * 0.9 - beat * 23.0 + phase) + 0.5 * sin(along * 2.3 - beat * 37.0 + phase * 3.0);
	float aside = sin(along * 1.1 - beat * 29.0 + phase * 2.0) + 0.5 * sin(along * 2.9 - beat * 41.0);
	VERTEX += (vec3(0.0, 1.0, 0.0) * over + side * aside) * 0.011 * size * reach * tremble;
}

void fragment() {
	float taken = smoothstep(0.0, 0.3, stone * 1.6 - along / 150.0) * step(0.001, stone);
	// The dark has the far end of it.
	float gone = smoothstep(60.0, 520.0, along);
	ALBEDO = mix(iron, rock, taken) * (1.0 - gone);
	METALLIC = 0.5 * (1.0 - taken);
	ROUGHNESS = mix(0.42, 1.0, taken);
	float rim = pow(clamp(1.0 - abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	EMISSION = warm * rim * mix(0.34, 0.07, taken) * (1.0 - gone);
}

// Elite enemies, shared by the enemy body shader and the outline: INSTANCE_CUSTOM.a of an instance is its
// elite index (EliteDef.table() + 1, 0 for an ordinary enemy) and elite_colors its colour.

uniform vec4 elite_colors[32] : source_color;
varying flat int elite_kind;

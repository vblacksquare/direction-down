shader_type spatial;
// toon.gdshader for the time the hero is coming into being (hero_forming.gdshaderinc). Models.set_formed puts it on
// and takes it off, so that nothing else in the world pays for it.
#define FORMING
#include "res://src/client/toon_light.gdshaderinc"
#include "res://src/client/hero_space.gdshaderinc"
#include "res://src/client/hero_forming.gdshaderinc"
#include "res://src/client/toon_surface.gdshaderinc"

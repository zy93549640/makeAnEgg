shader_type canvas_item;
render_mode unshaded;

// Controls the density of a shared ink wash without moving its droplets.
uniform float density : hint_range(0.25, 2.0) = 1.0;

void fragment() {
	COLOR.a = 1.0 - pow(1.0 - COLOR.a, density);
}

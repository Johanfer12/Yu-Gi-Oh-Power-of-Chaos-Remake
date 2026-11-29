shader_type canvas_item;
render_mode unshaded;

uniform sampler2D panel : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec4 upper;
uniform vec4 lower;
uniform float strength;
varying vec2 panel_position;

void vertex() {
	panel_position = VERTEX;
}

void fragment() {
	int row = clamp(int(floor(panel_position.y)), 0, 7);
	float shift = row < 4 ? upper[row] : lower[row - 4];
	vec2 unit_x = dFdx(SCREEN_UV) / max(abs(dFdx(panel_position.x)), 0.001);
	vec3 color = textureLod(panel, SCREEN_UV - unit_x * shift, 0.0).rgb;
	COLOR = vec4(color, strength);
}

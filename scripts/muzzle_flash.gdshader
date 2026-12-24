shader_type spatial;
// AssaultCube 1.3.0.2 renderparticles.cpp PT_HUDFLASH:
//   glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_COLOR)  ->  out = src + dst * (1 - src)
// The HUD weapon draws in its own transparent SubViewport, so the main-scene colour buffer
// can not be sampled here. Normal alpha blending gives the same screen blend when the
// texture luminance is used as alpha: out = src + dst * (1 - lum). Black texels then add
// nothing (alpha 0) instead of drawing an opaque black square over the weapon.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D flash_tex : source_color, filter_linear, repeat_disable;
uniform float brightness = 1.35;

void fragment() {
	vec3 src = texture(flash_tex, UV).rgb;
	float lum = max(src.r, max(src.g, src.b));
	ALBEDO = min(src * brightness, vec3(1.0));
	ALPHA = clamp(lum * brightness, 0.0, 1.0);
}

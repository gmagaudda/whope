shader_type canvas_item;
// The phosphor CRT glass over the whole game (CONTEXT.md, style of 2026-12-07): the
// window's grey interface is lit in its phosphor, glowing; saturated colour (creatures,
// alarm red) stays as it is. Then curved glass, scanlines, a dark rim.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec3 phosphor = vec3(1.0, 0.62, 0.25);
uniform float curve = 0.025;  // keep equal to Crt.CURVE (the mouse follows it)
uniform float glow = 0.55;
uniform float scan = 0.22;
// Seconds since the scene came on: the picture opens out of a bright line.
uniform float on_time = 10.0;
// 0 most of the time; for a blink, a band of rows slips sideways around glitch_y.
uniform float glitch = 0.0;
uniform float glitch_y = 0.5;

vec3 lit(vec3 c) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	float sat = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
	// Bright text runs hot: its core goes toward white, like a real phosphor.
	vec3 tinted = phosphor * smoothstep(0.0, 0.85, l) * 1.15 + vec3(pow(l, 5.0) * 0.45);
	return mix(tinted, c, smoothstep(0.2, 0.4, sat));
}

void fragment() {
	vec2 uv = SCREEN_UV - 0.5;
	uv *= 1.0 + curve * dot(uv, uv) * 4.0;
	uv += 0.5;
	float on = smoothstep(0.0, 0.35, on_time);
	// Power-on: the picture grows from a horizontal line.
	bool off = abs(uv.y - 0.5) > max(on, 0.004) * 0.5;
	uv.y = 0.5 + (uv.y - 0.5) / max(on, 0.004);
	uv.x += glitch * 0.012 * sin(uv.y * 900.0) * step(abs(uv.y - glitch_y), 0.04);
	if (off || uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		vec3 c = lit(texture(screen_tex, uv).rgb);
		// Glow: a cheap blur of the lit image around the pixel.
		vec3 g = vec3(0.0);
		vec2 px = SCREEN_PIXEL_SIZE;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398;
			for (int r = 1; r <= 2; r++) {
				g += lit(texture(screen_tex, uv + vec2(cos(a), sin(a)) * px * 3.0 * float(r)).rgb);
			}
		}
		c += g / 16.0 * glow;
		// Scanlines every other pixel row, and a dark rim toward the curved edges.
		c *= 1.0 - scan * (0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159));
		vec2 e = uv * (1.0 - uv);
		c *= pow(clamp(e.x * e.y * 18.0, 0.0, 1.0), 0.3);
		c *= 0.985 + 0.015 * sin(TIME * 60.0);
		// A faint brighter band rolling down the glass, like an unsynced CRT.
		c *= 1.0 + 0.07 * smoothstep(0.92, 1.0, 1.0 - fract(uv.y * 0.6 - TIME * 0.08));
		c += vec3(1.0 - on) * phosphor * 1.5;
		COLOR = vec4(c, 1.0);
	}
}

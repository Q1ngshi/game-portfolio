shader_type canvas_item;
render_mode blend_mix;

// v293：三界面切换的"轨道切入"——不是黑场淡入淡出，而是一道弯曲的暗边（带肢体亮边）
//   从右侧扫进来 → 全遮（换画）→ 继续向右侧退出（露出新画面）。
//   方向始终一致（从左到右扫过），所以看起来像天体沿轨道掠过，而不是"闪一下"。

uniform float prog : hint_range(0.0, 1.0) = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float bend : hint_range(0.0, 0.5) = 0.18;
uniform float rim_w : hint_range(0.004, 0.08) = 0.03;
uniform float glow : hint_range(0.0, 2.0) = 1.0;
uniform vec4 dark_col : source_color = vec4(0.02, 0.03, 0.06, 1.0);
uniform vec4 limb_col : source_color = vec4(0.45, 0.72, 1.0, 1.0);

void fragment() {
	float q = clamp(prog, 0.0, 1.0);
	float y = UV.y - 0.5;
	// 边界：前半程从 1.25 扫到 -0.25（全遮），后半程继续扫到 1.25（全开）
	float edge;
	if (q < 0.5) {
		edge = mix(1.25, -0.25, smoothstep(0.0, 0.5, q));
	} else {
		edge = mix(-0.25, 1.25, smoothstep(0.5, 1.0, q));
	}
	// 弯曲 + 二次项，让边缘像球体边缘而不是直尺
	float x_eff = UV.x + bend * y * 2.0 * sin(3.14159 * q + 0.5) + 0.06 * y * y;
	float cov = step(edge, x_eff);
	float d = abs(x_eff - edge);
	float rim = (1.0 - smoothstep(0.0, rim_w, d)) * sin(3.14159 * q);
	vec3 c = mix(dark_col.rgb, limb_col.rgb, clamp(rim * glow, 0.0, 1.0));
	COLOR = vec4(c, cov * strength);
}

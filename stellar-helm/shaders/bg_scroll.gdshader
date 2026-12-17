shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

// 背景长卷：两张纹理交叉淡化 + 横向平移
// 为什么用 spatial 而不是 canvas_item：
//   它必须活在第 3D 世界里，才会被星球正确遮挡。

uniform sampler2D tex_a : source_color, filter_nearest, repeat_disable;
uniform sampler2D tex_b : source_color, filter_nearest, repeat_disable;
uniform float off_a : hint_range(0.0, 1.0) = 0.0;   // 归一化平移量
uniform float off_b : hint_range(0.0, 1.0) = 0.0;
uniform float mixv : hint_range(0.0, 1.0) = 0.0;    // 0=a, 1=b
uniform float win_w : hint_range(64.0, 2048.0) = 320.0;
// v244：长秀推近与曝光
uniform float zoom : hint_range(1.0, 1.2) = 1.0;
uniform float lift : hint_range(0.0, 1.0) = 0.0;
// v247：常态星空微闪（特殊场景传 0，不要闪）
uniform float twinkle : hint_range(0.0, 1.0) = 0.0;
// v292：轨道切入。wipe=0 时完全走原来的交叉淡化，老行为不变。
//   seam 从右向左扫过，新画面从右侧像天体一样滑进来；缝上带一条肢体亮边。
uniform float wipe : hint_range(0.0, 1.0) = 0.0;
uniform float wipe_soft : hint_range(0.01, 0.50) = 0.14;
uniform float wipe_bend : hint_range(0.0, 0.40) = 0.16;
uniform float wipe_glow : hint_range(0.0, 2.0) = 0.9;

// 采样时把"窗口宽 / 纹理宽"算进 UV，保证 1 像素 = 屏幕 1 像素
vec4 sample_scroll(sampler2D t, float off, vec2 uv_in) {
	vec2 sz = vec2(textureSize(t, 0));
	float u_span = win_w / sz.x;                 // 视窗占纹理宽的比例
	float u0 = off * (1.0 - u_span);             // 平移范围
	float u = u0 + uv_in.x * u_span;
	// 长卷高度可能大于视窗：按底部对齐裁切
	float v_span = min(1.0, sz.y / sz.y);
	float v = uv_in.y * v_span;
	return texture(t, vec2(u, v));
}

void fragment() {
	// 过渡：轻微推近 + 亮度抬升 → 新画面"亮起来"而不是单纯叠化
	float k = smoothstep(0.0, 1.0, mixv);
	vec2 uv = (UV - 0.5) / max(1.0, (1.0 - 0.045 * k) * zoom) + 0.5;
	vec4 a = sample_scroll(tex_a, off_a, UV);
	vec4 b = sample_scroll(tex_b, off_b, uv);
	vec3 c = mix(a.rgb, b.rgb, k);
	if (wipe > 0.0001) {
		float p = smoothstep(0.0, 1.0, wipe);
		// 缝从右侧 1.15 扫到左侧 -0.15；随进度轻微摆动，像天体沿轨道切入
		float sx = mix(1.15, -0.15, p);
		float d = UV.x + wipe_bend * (UV.y - 0.5) * 2.0 * sin(3.14159 * p + 0.6);
		// 新画面从右往左滑入（内容左移 = 从右侧掠入）
		vec4 bslide = sample_scroll(tex_b, off_b, UV + vec2((1.0 - p) * 0.12, 0.0));
		float m = smoothstep(sx - wipe_soft, sx + wipe_soft, d);
		c = mix(a.rgb, bslide.rgb, m);
		// 缝上的肢体亮边：只在过渡中段亮，收尾归零
		float band = 1.0 - smoothstep(0.0, wipe_soft * 1.35, abs(d - sx));
		c += vec3(0.42, 0.62, 1.0) * band * wipe_glow * sin(3.14159 * p);
	}
	// 淡化中段给一点"曝光感"，收尾回到 1.0
	float flash = 0.16 * sin(3.14159 * k);
	// 微闪：高频、幅度 ≤6%，只作用于常态（twinkle 由 CPU 按 phase 传）
	float tw = 1.0 + 0.06 * twinkle * sin(TIME * 2.1 + UV.x * 311.0 + UV.y * 179.0);
	ALBEDO = c * (1.0 + flash + 0.06 * lift) * tw;
}

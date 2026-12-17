shader_type spatial;
// ============================================================================
// planet_cel_lit — v7 星球「cel 分级着色」材质（2–3 色带硬边 + 暗面边缘光）
// ----------------------------------------------------------------------------
// 两处共用一份：galaxy_view（有程序噪声贴图）与 planet_view（战斗/经营纯色球，无贴图）。
// 无贴图时不赋 albedo_tex 即可 —— hint_default_white 让它采到纯白，base_color 就是球色。
//
// 为什么不用 render_mode unshaded：本构建 reject（踩坑档）。所以走同一条老路
//   **ALBEDO = 0 + EMISSION = 成品色** —— 场景里的 KeyLight/OmniLight 对结果零影响，
//   色带完全由这个文件决定，也就不会出现「emission 与平滑漫反射叠在一起」的糊面。
//
// 为什么光向是视空间常量：spatial 的 fragment 里 NORMAL / VIEW 都是**视空间**。
//   光向必须同空间，且不能跟着模型转 —— 否则明暗随自转一起转，看着像贴图在转而不是球。
//   方向对齐 v5 KeyLight（左上偏前，见 galaxy_view._build_light）：(−0.42, 0.55, 0.72)。
//
// 色带是 floor 以外的写法：用两个阈值 + 三档增益（而不是 floor(n*bands)），
//   因为阈值得能单独调 —— 暗面要够宽（夜面面积是自转可见性的主要载体），亮面要够窄。
// ============================================================================

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable, hint_default_white;
uniform vec3 base_color : source_color = vec3(1.0, 1.0, 1.0);
// v50：连续混色——五种物质的颜色 + 权重，**任意比例**都成立（19/28/36/55/64/73 都是同一套）
uniform vec3 c_rock  : source_color = vec3(0.42, 0.35, 0.28);
uniform vec3 c_water : source_color = vec3(0.18, 0.44, 0.69);
uniform vec3 c_metal : source_color = vec3(0.55, 0.56, 0.59);
uniform vec3 c_core  : source_color = vec3(0.71, 0.33, 0.18);
uniform vec3 c_ice   : source_color = vec3(0.66, 0.85, 0.91);
uniform float w_rock  : hint_range(0.0, 1.0) = 0.0;
uniform float w_water : hint_range(0.0, 1.0) = 0.0;
uniform float w_metal : hint_range(0.0, 1.0) = 0.0;
uniform float w_core  : hint_range(0.0, 1.0) = 0.0;
uniform float w_ice   : hint_range(0.0, 1.0) = 0.0;
uniform vec3 light_dir = vec3(-0.42, 0.55, 0.72);
uniform float band_lo : hint_range(-1.0, 1.0) = 0.26;
uniform float band_hi : hint_range(-1.0, 1.0) = 0.62;
uniform vec3 band_gain = vec3(0.44, 0.72, 1.0);
uniform vec3 rim_color : source_color = vec3(0.42, 0.62, 0.95);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.20;
uniform float rim_power : hint_range(0.5, 12.0) = 3.4;
// v240：表面细节（程序化，不需要贴图也能有纹理）
uniform float detail_strength : hint_range(0.0, 1.0) = 0.72;
uniform float detail_scale : hint_range(0.5, 40.0) = 6.0;
// v243：极冠与云带
uniform float cap_strength : hint_range(0.0, 1.0) = 0.92;
uniform float cap_edge : hint_range(0.4, 0.98) = 0.78;
uniform float cloud_strength : hint_range(0.0, 1.0) = 0.20;
// v250：夜面城市灯（星图星球才开；战斗裸岩不开）
uniform float city_lights : hint_range(0.0, 1.0) = 1.0;

float _hash21(vec2 p) {
	return fract(sin(dot(p, vec2(41.31, 289.17))) * 43758.5453);
}

float _vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = _hash21(i);
	float b = _hash21(i + vec2(1.0, 0.0));
	float c = _hash21(i + vec2(0.0, 1.0));
	float d = _hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float _fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * _vnoise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float ndl = dot(n, normalize(light_dir));
	// 三档硬边：暗面 / 中间调 / 亮面。不插值 —— 卡通感来自**跳变**，不是渐变。
	float gain = band_gain.y;
	if (ndl < band_lo) {
		gain = band_gain.x;
	} else if (ndl >= band_hi) {
		gain = band_gain.z;
	}
	// 权重归一化后混色：全 0 时退回 base_color（老行为不变）
	vec3 mixc = base_color;
	float wsum = w_rock + w_water + w_metal + w_core + w_ice;
	if (wsum > 0.0001) {
		// 在**线性空间**里混，避免棕+蓝直接搅成灰泥
		vec3 lin = c_rock * w_rock + c_water * w_water + c_metal * w_metal
			+ c_core * w_core + c_ice * w_ice;
		lin /= wsum;
		mixc = pow(lin, vec3(1.0 / 2.2));
	}
	vec3 albedo = texture(albedo_tex, UV).rgb * mixc;
	// 纬向条带（气态行星感）+ 斑驳（岩质行星感），两者按细节强度混合
	// 域扭曲：让条带弯曲，否则会像木板纹
	vec2 warp = vec2(_fbm(UV * 3.1 + 3.0), _fbm(UV * 3.1 + 11.0)) - 0.5;
	vec2 q = vec2(UV.x * 2.2, UV.y * detail_scale * 0.8) + warp * 1.4;
	float band = _fbm(q);
	float mott = _fbm(UV * vec2(detail_scale * 1.6, detail_scale * 1.1) + 17.0);
	float detail = 0.55 + 0.80 * band + 0.26 * mott;
	detail = mix(1.0, detail, detail_strength);
	albedo *= detail;
	// v279: pure-color mode must not keep a band-based hue shift (detail_strength=0 => no change)
	float band_tint_k = step(0.001, detail_strength);
	albedo *= mix(vec3(1.0), mix(vec3(0.92, 0.96, 1.06), vec3(1.08, 1.02, 0.94), clamp(band * 1.4, 0.0, 1.0)), band_tint_k);

	// 纬度用**世界法线**算（比 UV 可靠：球怎么转、纹理怎么贴，极都在 y 轴）
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float lat = abs(wn.y);                            // 0 赤道，1 极点

	// 云带：沿纬向拉长的细条带，薄一层（v243c：成团会像白斑/大陆）
	float cl = _fbm(vec2(UV.x * 2.2 + warp.x * 2.0, UV.y * 22.0 + warp.y));
	float cmask = _fbm(UV * vec2(1.6, 1.2) + 7.0);
	float cloud = smoothstep(0.52, 0.90, cl * (0.7 + 0.5 * cmask));
	cloud *= 1.0 - smoothstep(0.60, 0.90, lat);       // 极区少云
	albedo = mix(albedo, vec3(0.92, 0.95, 1.0), cloud * cloud_strength);

	// 极冠：世界法线 y 分量 + 噪声碎边
	float cap_noise = (_fbm(wn.xz * 6.0 + 3.0) - 0.5) * 0.10;
	float cap = smoothstep(cap_edge + cap_noise, 1.0, lat);
	albedo = mix(albedo, vec3(0.90, 0.95, 1.0), clamp(cap, 0.0, 1.0) * cap_strength);
	// 边缘光只加在**暗面剪影**上（step 到第 0 档）：亮面也加就整颗球泛白，像素画立刻糊。
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), rim_power);
	edge *= step(ndl, band_lo);
	// 城市灯：只在暗面、稀疏网格（约 1.2% 的格子亮），暖黄
	vec3 city = vec3(0.0);
	if (city_lights > 0.5) {
		float dark = 1.0 - smoothstep(band_lo - 0.08, band_lo + 0.30, ndl);
		// 陆地遮罩：低频噪声高处长“大陆”，其余当海面不点灯
		float land = smoothstep(0.46, 0.62, _fbm(UV * 3.2 + 21.0));
		vec2 gp = floor(UV * vec2(220.0, 110.0));
		float r = _hash21(gp);
		float lit = step(0.982, r) * dark * land;
		// 每个亮格再抖一下亮度，避免一样亮
		city = vec3(1.0, 0.80, 0.48) * lit * (0.55 + 0.45 * _hash21(gp + 7.0));
	}
	ALBEDO = vec3(0.0);
	EMISSION = albedo * gain + rim_color * edge * rim_strength + city;
}

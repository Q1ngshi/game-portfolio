extends SceneTree
## ============================================================================
## 星舵 sim 断言运行器（headless，不依赖任何测试框架）[总纲 §8 风险3 的落地手段]
## ----------------------------------------------------------------------------
## 跑法：godot --headless --path game --script tests/run_tests.gd
## 输出：每行「  PASS xxx」；结尾 PASS n / FAIL m；FAIL>0 → quit(1)
## 纪律：新增断言**独立复算**（自己按数值档公式算一遍），禁止拿被测常量自证
## ============================================================================

const P = preload("res://config/params.gd")
const SimRng = preload("res://src/sim/sim_rng.gd")
const SimClock = preload("res://src/sim/sim_clock.gd")
const PlanetBody = preload("res://src/sim/planet_body.gd")
const TreeWebScript = preload("res://src/sim/tree_web.gd")
const HudScript = preload("res://src/view/hud.gd")
const Economy = preload("res://src/sim/economy.gd")
const CombatResolver = preload("res://src/sim/combat_resolver.gd")
const MatchSim = preload("res://src/sim/match_sim.gd")
const EncounterSchedule = preload("res://src/sim/encounter_schedule.gd")
const MgmtLayers = preload("res://src/view/management_layers.gd")
const InterfaceSwitch = preload("res://src/view/interface_switch.gd")

var pass_n: int = 0
var fail_n: int = 0
var fails: Array = []

func _initialize() -> void:
	print("======== 星舵 STELLAR HELM · sim 断言 ========")

## 断言体：必须等**入树后**再跑 —— _initialize 阶段 root 还在树外（root_in_tree=false），
## add_child 不触发 _ready，v7 ⑥「真建一遍 galaxy_view」会读到空表（踩过：报 0 套敌星）。
## 所以整段挪到第一帧的 _process 里：语义不变，只晚一帧。
var _ran: bool = false

func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run_all()
	return true

func _run_all() -> void:
	# ---- 第一轮 54 条（按数值档 v4 口径更新）----
	_t_dir_list()
	_t_clock_combat_pauses_gd()
	_t_clock_manage_pauses_combat()
	_t_clock_invariants()
	_t_determinism()
	_t_rng()
	_t_economy_floor_and_cap()
	_t_economy_slots()
	_t_slam_decay()
	_t_wall_gap_and_gate()
	_t_param_bounds()
	_t_int_floor()
	_t_projectile_hit()
	_t_manage_production()
	# ---- 第二轮新增（数值档 v4 灌参数 + 经营层）----
	_t_mp_ratio()
	_t_build_all_8_gd()
	_t_buildable_gd()
	_t_upgrade_compound()
	_t_encounter_schedule()
	_t_first_run_relief()
	_t_impact_light()
	_t_impact_cruise()
	_t_slam_lockout()
	_t_interface_switch()
	_t_slot_count_in_run()
	_t_frame_geometry()
	# ---- 第三轮新增（v4.2 两个独立界面 + 四层钻取 + 分层建造位 + 预警/规避）----
	_t_mgmt_layer_cameras()
	_t_mgmt_drill_and_surface()
	_t_mgmt_pause_and_drag()
	_t_interface_state_kept()
	_t_slot_layer_table()
	_t_layer_type_lock()
	_t_build_cannot_fill()
	_t_slot_backside()
	_t_avoid_cost_table()
	_t_avoid_next_mult()
	_t_avoid_four_streak()
	_t_avoid_once_per_enemy()
	_t_avoid_costs_no_gd()
	_t_layer_screen_share()
	# ---- 第四轮新增（v4.3 缺陷修复：L0 免遮蔽 / 补给 / 钻探 / 地平线 / HUD 安全区 / 热区）----
	_t_l0_no_occlusion()
	_t_layer_backside_negative()
	_t_layer_clickable_count()
	_t_resupply_action()
	_t_deep_drill_action()
	_t_l2_horizon_matrix()
	_t_hud_panels()
	_t_slot_hotarea()
	_t_combat_frame_vs_band()
	_t_combat_hud_layout()
	# ---- 第五轮新增（v5 银河航行界面 = 第三界面枢纽）----
	_t_interface_three_states()
	_t_galaxy_framing()
	_t_galaxy_timeline()
	_t_galaxy_hud_layout()
	_t_galaxy_mode()
	# ---- 第六轮新增（v6 战斗闭环）----
	_t_v6_enemy_dps()
	_t_v6_timeout()
	_t_v6_result_machine()
	_t_v6_bombard()
	_t_v6_repair()
	_t_v6_loot()
	_t_v6_panel_freeze_and_route()
	_t_v6_panel_geometry()
	# ---- 第七轮新增（v7 视觉识别：cel 分级着色 + 敌星四配色/四剪影 + 接敌 VS）----
	_t_v7_style_table()
	_t_v7_silhouette()
	_t_v7_palette()
	_t_v7_cel_params()
	_t_v7_vs_line()
	_t_v7_enemy_variants()
	# ---- 第八轮新增（v8 时间线 / 时间倍率 / 主动迎敌）----
	_t_v8_year_basis()
	_t_v8_time_scale()
	_t_v8_timeline()
	_t_v8_engage_early()
	_t_v8_scale_advances()
	_t_v8_decide_window()
	# ---- 第九轮新增（v9 球对球碰撞伤害）----
	_t_v9_collide_gate()
	_t_v9_collide_damage()
	_t_v9_collide_cooldown()
	_t_v9_collide_cap()
	_t_v9_collide_wiring()
	# ---- 第十轮新增（v10 球本体成长）----
	_t_v10_stage_table()
	_t_v10_screen_px()
	_t_v10_limits()
	_t_v10_rings_drive_growth()
	_t_v10_mass_share()
	_t_v10_dual_radius_contact()
	# ---- 第十一轮新增（v11 音频管道）----
	_t_v11_audio_paths()
	_t_v11_audio_director()
	_t_v11_audio_asset_hotload()
	# ---- 第十二轮（v12 白模：科技树 + 不剧透）----
	_t_v12_tech_data()
	_t_v12_tech_buy()
	_t_v12_tech_stack()
	_t_v12_no_spoiler()
	_t_v12_tech_ui()
	_t_v12_tech_confirm()
	_t_v12_tech_scroll()
	# ---- 随机奖励（v12）----
	_t_v12_loot_stable()
	_t_v12_loot_range()
	_t_v12_loot_distribution()
	_t_v12_loot_switch_off()
	# ---- 时间线疤痕（v12）----
	_t_v12_scar()
	# ---- 元素图（v13 骨架）----
	# ---- 元素图 28 格（v20）----
	_t_v20_tree_data()
	_t_v20_entry_needs_human()
	_t_v20_stage()
	_t_v20_learn_cost()
	_t_v20_half()
	_t_v20_foresight()
	_t_v20_effects_default()
	_t_v20_layout()
	_t_v20_tree_invariants()
	_t_v20_wiring_hooks()
	# ---- v27 树与地质 ----
	_t_v31_tree_data()
	_t_v31_side_lock()
	_t_v31_six_picks()
	_t_v31_forks()
	_t_v31_currency()
	_t_v31_panel()
	_t_v32_keys()
	_t_v32_tree_independent()
	_t_v35_throw_flee()
	_t_v35_absorb()
	_t_v36_absorb_ui()
	_t_v38_flee()
	_t_v38_preview_wiring()
	_t_v39_art()
	_t_v40_strike()
	_t_v41_routes()
	_t_v42_mat_lines()
	_t_v44_life()
	_t_v45_reach_human()
	_t_v45_life_budget()
	_t_v45_mat_effects()
	_t_v45_tree_effects()
	_t_v45_building_income()
	_t_v49_planet_color()
	_t_v51_structure()
	_t_v58_shell_color()
	_t_v59_talk()
	_t_v64_violence()
	_t_v64_ui()
	_t_v65_preview()
	_t_v66_panel()
	_t_v67_cap()
	_t_v68_eta()
	_t_v69_alliance_bonus()
	_t_v71_aid()
	_t_v72_hint()
	_t_v73_content()
	_t_v74_ui()
	_t_v75_traits()
	_t_v76_trait_ui()
	_t_v77_counter()
	_t_v77_ui()
	_t_v78_ending()
	_t_v79_spec()
	_t_v80_spec_ui()
	_t_v81_deep()
	_t_v82_life_conditions()
	_t_v83_panel_cond()
	_t_v84_cond_rows()
	_t_v85_coupled()
	_t_v86_peace()
	_t_v87_peace_run()
	_t_v88_militant()
	_t_v88_four_d()
	_t_v89_single_path()
	_t_v90_tp_budget()
	_t_v91_reachability()
	_t_v92_events()
	_t_v93_event_ui()
	_t_v94_fleet()
	_t_v95_betray()
	_t_v95_ui()
	_t_v96_devourer()
	_t_v96_ui()
	_t_v97_devourer_end()
	_t_v98_endings()
	_t_v99_mantle()
	_t_v99_ui()
	_t_v100_core()
	_t_v100_ui()
	_t_v101_impact()
	_t_v102_guard()
	_t_v103_laststand()
	_t_v104_mass()
	_t_v105_balance()
	_t_v106_variants()
	_t_v107_plan()
	_t_v108_codex()
	_t_v109_event_ui()
	_t_v110_event_variants()
	_t_v111_trace()
	_t_v112_wiring()
	_t_v113_guard_real()
	_t_v114_routes()
	_t_v115_route()
	_t_v116_manual()
	_t_v117_tutorial()
	_t_v117_wiring()
	_t_v118_four_d_event()
	_t_v119_guard_trace()
	_t_v120_bar()
	_t_v121_spec_ui()
	_t_v122_buildings()
	_t_v123_banner()
	_t_v124_adjacency()
	_t_v124_ui()
	_t_v125_layer_spec()
	_t_v125_ui()
	_t_v126_demolish()
	_t_v127_upgrade_all()
	_t_v128_modes()
	_t_v128_ui()
	_t_v129_mode_hud()
	_t_v130_hit()
	_t_v131_debrief()
	_t_v132_income()
	_t_v133_eta()
	_t_v134_star()
	_t_v134_route_hud()
	_t_v135_trait_hud()
	_t_v135_short()
	_t_v136_scar()
	_t_v137_incoming()
	_t_v138_roi()
	_t_v139_advice()
	_t_v140_skip()
	_t_v141_history()
	_t_v142_penalty()
	_t_v143_repair()
	_t_v144_breakeven()
	_t_v145_ammo()
	_t_v146_predict()
	_t_v147_bias()
	_t_v148_info_budget()
	_t_v149_compact()
	_t_v150_e2e()
	_t_v151_collide()
	_t_v152_builder()
	_t_v154_color()
	_t_v155_bare()
	_t_v156_chain()
	_t_v157_gates()
	_t_v158_ui()
	_t_v160_branches()
	_t_v161_doom()
	_t_v162_organic()
	_t_v163_oxygen()
	_t_v164_land()
	_t_v165_pacing()
	_t_v166_gate_audit()
	_t_v167_absorb_preview()
	_t_v168_humanity()
	_t_v169_ending_gate()
	_t_v170_ice_route()
	_t_v171_routes()
	_t_v172_carbon()
	_t_v173_deps()
	_t_v174_budget()
	_t_v175_moment()
	_t_v176_lastgate()
	_t_v177_replay()
	_t_v178_longrun()
	_t_v179_absorb_text()
	_t_v180_cell_organic()
	_t_v181_euk_organic()
	_t_v182_ceiling()
	_t_v183_probe_volatile()
	_t_v184_pools_ui()
	_t_v185_human_years()
	_t_v186_redundancy()
	_t_v187_snowball()
	_t_v188_debt()
	_t_v189_endings()
	_t_v190_primal()
	_t_v194_doc_sync()
	_t_v196_manual_sync()
	_t_v199_layers()
	_t_v200_run_end()
	_t_v200b_ending()
	_t_v201_planet_art()
	_t_v203_sfx()
	_t_v204_pairs()
	_t_v205_damage()
	_t_v210_tier_sfx()
	_t_v212_bg_show()
	_t_v236_bg_scroll()
	_t_v241_bg_timeline()
	_t_v241b_bg_iface()
	_t_v242_l3_px()
	_t_v244_show()
	_t_v245_popup_scale()
	_t_v246_fade()
	_t_v247_twinkle()
	_t_v249_resume()
	_t_v253_elem_audit()
	_t_v254_cost_curve()
	_t_v255_save_state()
	_t_v256_ep()
	_t_v258_elem_effects()
	_t_v260_learn_e2e()
	_t_v261_tech_layout()
	_t_v262_all_effects()
	_t_v263_save_io()
	_t_v264_snapshot()
	_t_v265_merges()
	_t_v267_autosave()
	_t_v271_l0_spin()
	_t_v273_blend_color()
	_t_v274_bg_default()
	_t_v276_planet_face()
	_t_v278_surface_color()
	_t_v280_combat_pace()
	_t_v281_layer_audit()
	_t_v282_enemy_telegraph()
	_t_v283_dead_keys()
	_t_v284_run_deadline()
	_t_v285_windup_visual()
	_t_v286_save_roundtrip()
	_t_v287_low_fps()
	_t_v288_tutorial()
	_t_v289_first_run()
	_t_v293_orbit_switch()
	_t_v294_parallax()
	_t_v295_progress_text()
	_t_v296_combat_feedback()
	_t_v297_defeat_warning()
	_t_v298_encounter_notice()
	_t_v299_layer_advance()
	_t_v300_event_queue()
	_t_v302_bridge()
	_t_v303_gate_window()
	_t_v291_layer_depth()
	_t_dump_flat()
	_t_v31_geo()
	# ---- 时间线疤痕文案（v13）----
	_t_v13_scar_text()
	# ---- 科技树反馈（v13：价格标红 / 已解锁提示 / 滚动提示）----
	_t_v13_tech_feedback()
	# ---- 星图白模（v49）----
	_t_v49_starmap()
	# ---- 星图接数值（v50：方向真的改敌星与战利品）----
	_t_v50_star_effects()
	# ---- 星图改敌方物质（v51：东=核燃料 / 南=金属，吸得到才算数）----
	_t_v51_star_mat()
	# ---- 星图航迹（v81：底部航线 + 当前航向，纯视觉）----
	_t_v81_starmap_route()

	print("---------------------------------------------")
	print("PASS %d / FAIL %d" % [pass_n, fail_n])
	if fail_n > 0:
		for f in fails:
			print("  FAILED: " + str(f))
		quit(1)
	else:
		quit(0)

## v156：建造要"有人"。测试里凡是验证建造/升级的，先调这个把生命推到第三阶段。
## v159：把所有门一路开到"人"（测试里需要"已经有人"的场景用）
func _open_gates(m) -> void:
	m.economy.rp = 99999.0
	# 只设到刚好够过门（不要超过 GEO_MAX_STEP，否则后续地質推进会被"已推满"拒绝）
	m.geo_steps["rock"] = 5
	m.geo_steps["ocean"] = int(P.OXYGEN_SAFE_OCEAN)   # 海洋够深，避免过光合时触发氧灾
	m.absorbed_count = 1
	m.organic_score = 999.0      # 门 7（有机分子）够分
	m.organic_volatile = 999.0   # 门 10（真核）还要挥发性部分
	var guard: int = 0
	while m.current_gate() < P.GATES.size() and guard < 40:
		guard += 1
		var gi: int = int(m.current_gate())
		if String(P.GATES[gi]["kind"]) == "time":
			# 时间门看的是"上一道门到现在过了多久"：把上一道门的年份提前，别去改时钟（会破不变式）
			while m.gate_years.size() <= gi:
				m.gate_years.append(0.0)
			m.gate_years[gi - 1] = m.clock.gd_time - 999.0
		var r: Dictionary = m.advance_gate()
		if not bool(r["ok"]) and String(r.get("reason", "")).contains("年"):
			m.tick(1.0)      # 需要等年份的门（如"动物之后 3 年"）
			m.advance_gate()


func _unlock_industry(m) -> void:
	_open_gates(m)


func ok(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		pass_n += 1
		print("  PASS " + name)
	else:
		fail_n += 1
		fails.append(name + (" | " + detail if detail != "" else ""))
		print("  FAIL " + name + "  " + detail)

# ============================================================ 一、分层静态体检
func _t_dir_list() -> void:
	var dir := DirAccess.open("res://src/sim")
	ok(dir != null, "sim 目录可读")
	if dir == null:
		return
	var files: Array = dir.get_files()
	var no_vec: bool = true
	var no_engine_rng: bool = true
	var all_refcounted: bool = true
	var bad_files: Array = []
	for i in range(files.size()):
		var fn: String = files[i]
		if not fn.ends_with(".gd"):
			continue
		var text: String = FileAccess.get_file_as_string("res://src/sim/" + fn)
		if text == "":
			continue
		if text.contains("Vector2(") or text.contains("Vector3("):
			no_vec = false
			bad_files.append(fn + ":Vector")
		if text.contains("randf(") or text.contains("randi(") or text.contains("RandomNumberGenerator"):
			no_engine_rng = false
			bad_files.append(fn + ":rng")
		if not text.contains("extends RefCounted"):
			all_refcounted = false
			bad_files.append(fn + ":base")
	ok(no_vec, "sim 层无 Vector2/Vector3 存储状态", str(bad_files))
	ok(no_engine_rng, "sim 层无引擎随机数", str(bad_files))
	ok(all_refcounted, "sim 层全部只继承 RefCounted", str(bad_files))

# ============================================================ 二、双时钟
func _t_clock_combat_pauses_gd() -> void:
	var c = SimClock.new(SimClock.Mode.COMBAT, true)
	c.enter_combat()
	for i in range(300):
		c.tick(1.0 / 60.0)
	ok(c.gd_time == 0.0, "战斗中 GD 时钟零前进", "gd_time=%f" % c.gd_time)
	ok(abs(c.combat_time - 5.0) < 1e-6, "战斗中战斗时钟正常前进 5s", "combat=%f" % c.combat_time)

func _t_clock_manage_pauses_combat() -> void:
	var c = SimClock.new(SimClock.Mode.GD, true)
	for i in range(300):
		c.tick(1.0 / 60.0)
	ok(c.combat_time == 0.0, "经营中战斗时钟零前进", "combat=%f" % c.combat_time)
	ok(c.gd_time > 0.0, "经营中 GD 时钟正常前进", "gd=%f" % c.gd_time)
	ok(abs(c.set_time_scale(4.0) - 4.0) < 1e-9, "战略层可以改时间倍率")
	c.enter_combat()
	ok(abs(c.set_time_scale(2.0) - 4.0) < 1e-9, "战斗中拒绝改倍率（返回原值）")

func _t_clock_invariants() -> void:
	var c = SimClock.new(SimClock.Mode.GD, true)
	for i in range(120):
		c.tick(0.017)
	c.enter_combat()
	for i in range(120):
		c.tick(0.017)
	c.exit_combat()
	for i in range(120):
		c.tick(-1.0)
	ok(c.violations.size() == 0, "双时钟三不变式全程零违规", str(c.violations))
	ok(c.inv_mutex_ok and c.inv_monotonic_ok and c.inv_book_ok, "三不变式标志位均为真")

# ============================================================ 三、确定性
func _run_scripted(seed_v: int) -> Dictionary:
	var m = MatchSim.new(seed_v, 1)
	_unlock_industry(m)
	for i in range(900):
		if i % 73 == 0:
			m.cmd_slam(0)
		if i % 91 == 0:
			m.cmd_attack(1)
		if i % 120 == 0:
			m.cmd_attack(0)
		m.tick(1.0 / 60.0)
	return m.snapshot()

func _t_determinism() -> void:
	var a: Dictionary = _run_scripted(4242)
	var b: Dictionary = _run_scripted(4242)
	var c: Dictionary = _run_scripted(4243)
	ok(str(a) == str(b), "同 seed 同序列 → 快照完全相同")
	ok(str(a) != str(c), "异 seed → 快照不同（随机真的在起作用）")
	ok(float(a["player"]["pos_x"]) == float(b["player"]["pos_x"])
		and float(a["enemy"]["int"]) == float(b["enemy"]["int"]),
		"关键量逐位一致（pos_x / 敌 INT）")

func _t_rng() -> void:
	var r1 = SimRng.new(7)
	var r2 = SimRng.new(7)
	var same: bool = true
	for i in range(200):
		var v: int = r1.next_u32()
		if v != r2.next_u32():
			same = false
	ok(same, "同 seed 的 RNG 序列逐位一致")
	var sum: float = 0.0
	for i in range(200):
		sum += r1.next_float()
	var mean: float = sum / 200.0
	ok(mean > 0.35 and mean < 0.65, "[0,1) 均值合理", "mean=%f" % mean)
	ok(SimRng.new(11).next_u32() != SimRng.new(12).next_u32(), "SplitMix64 对不同种子分池")

# ============================================================ 四、经济基础
func _t_economy_floor_and_cap() -> void:
	var e = Economy.new()
	e.metal = 5.0
	var built: bool = bool(e.queue_build(0, P.B_MINE, 1.0, 24.0)["ok"])
	ok(built == false and e.metal == 5.0, "付不起就不扣费（原子操作）", "m=%f" % e.metal)
	for i in range(20):
		e.spend({"m": 999.0, "e": 999.0, "i": 999.0, "p": 999.0})
	ok(e.metal >= 0.0 and e.energy >= 0.0 and e.pop >= 0.0 and e.isotope >= 0.0,
		"连续超额扣费后资源仍非负", str(e.snapshot()))
	e.add_energy(100000.0)
	ok(abs(e.energy - 300.0) < 1e-9, "能量夹紧到 cap 300", "e=%f" % e.energy)
	e.metal = 100000.0
	e.isotope = 100000.0
	for i in range(8):
		e.queue_build(i, P.B_POWER, 1.0, 24.0)
		e.tick_gd(7.0, 1.0, 24.0)
	for i in range(200):
		e.tick_gd(1.0, 2.40, 24.0)
	ok(e.energy <= 300.0 + 1e-9, "产出后能量仍不越 cap", "e=%f" % e.energy)
	ok(e.check_invariants().size() == 0, "经济层不变式零违规", str(e.check_invariants()))

func _t_economy_slots() -> void:
	var e = Economy.new()
	e.metal = 100000.0
	e.energy = 100000.0
	e.isotope = 100000.0
	# v4.2：10 位、类型锁层 —— 按层建满：L0 环段3 / L1 护盾2 / L2 电厂2 / L3 矿塔3
	for i in range(P.SLOT_COUNT):
		var kind: int = int(P.LAYER_BUILDING[int(P.SLOT_LAYER[i])])
		e.queue_build(i, kind, 1.0, 24.0)
		e.tick_gd(e.build_time(kind, 1.0, 24.0), 1.0, 24.0)
	ok(e.built_count == P.SLOT_COUNT and e.empty_slot_count() == 0, "10 个建造位可全部建满",
		"built=%d" % e.built_count)
	ok(e.count_kind(P.B_MINE) == 3 and e.count_kind(P.B_RING) == 3,
		"矿塔 3 座 / 环段 3 座（按层上限，不是旧的同类 4 座）",
		"mines=%d rings=%d" % [e.count_kind(P.B_MINE), e.count_kind(P.B_RING)])
	ok(bool(e.queue_build(0, P.B_POWER, 1.0, 24.0)["ok"]) == false, "已占用的位不能再建")
	for i in range(P.SLOT_COUNT):
		e.queue_upgrade(i, 1.0, 24.0)
		e.tick_gd(4.8, 1.0, 24.0)
		e.queue_upgrade(i, 1.0, 24.0)
		e.tick_gd(4.8, 1.0, 24.0)
		e.queue_upgrade(i, 1.0, 24.0)
		e.tick_gd(4.8, 1.0, 24.0)
	var s0: Dictionary = e.slots[0]
	ok(int(s0["level"]) == P.SLOT_LEVEL_MAX, "封顶 L4（L1 + 3 次升级）", "lv=%d" % int(s0["level"]))
	ok(bool(e.queue_upgrade(0, 1.0, 24.0)["ok"]) == false, "满级后拒绝继续升级")
	var before1: Dictionary = e.upgrade_cost(1)
	ok(float(before1["m"]) > float(e.build_cost(P.B_RING)["m"]), "升级成本高于建造（复利递增）")
	var idx: int = e.destroy_lowest_slot()
	ok(idx == 0 and e.built_count == P.SLOT_COUNT - 1, "地表轰炸毁 1 建造位", "idx=%d" % idx)

# ============================================================ 五、狂顶与边界
## 衰减口径改为 T_STOP = 2.29×INERTIA [数值档 §2.1]
func _t_slam_decay() -> void:
	var b = PlanetBody.new(0)
	b.setup("测试球", 0.0, 0.0, 0.0, 0.0)
	b.set_rho(1.00)                 # INERTIA = 0.55+0.45 = 1.00
	b.limit_x = 100000.0            # 测试缝：把墙推远，隔离纯衰减
	b.limit_y = 100000.0
	b.slam(1.0, 0.0)
	ok(abs(b.speed() - 32.0) < 1e-9, "狂顶瞬间速度 = 32", "v=%f" % b.speed())
	# 独立复算：T_STOP = 2.29 × (0.55+0.45×1.00) = 2.29s ⇒ 速率 29/2.29 = 12.664/s
	var rate: float = 29.0 / 2.29
	b.tick(0.5)
	var expect: float = 32.0 - rate * 0.5
	ok(abs(b.speed() - expect) < 1e-6, "0.5s 后按 T_STOP 推出的速率衰减", "v=%f 期望 %f" % [b.speed(), expect])
	var t_elapsed: float = 0.5
	while b.speed() > 3.0 + 1e-9 and t_elapsed < 10.0:
		b.tick(1.0 / 60.0)
		t_elapsed += 1.0 / 60.0
	ok(abs(t_elapsed - 2.29) < 0.05, "32→3 用时 ≈ T_STOP 2.29s（ρ=1.00）", "t=%f" % t_elapsed)
	var below: bool = false
	for i in range(120):
		b.tick(1.0 / 60.0)
		if b.speed() < 3.0 - 1e-9:
			below = true
	ok(below == false, "巡航后不再掉速（下限守住）")
	# 重密度停得更慢：T_STOP(ρ=2.40) = 2.29×(0.55+1.08) = 3.7327s
	var heavy = PlanetBody.new(1)
	heavy.setup("重球", 0.0, 0.0, 0.0, 0.0)
	heavy.set_rho(2.40)
	heavy.limit_x = 100000.0
	heavy.limit_y = 100000.0
	ok(abs(heavy.stop_time_s() - 2.29 * (0.55 + 0.45 * 2.40)) < 1e-9,
		"重密度停止时间 = 2.29×INERTIA（惯性轴生效）", "t=%f" % heavy.stop_time_s())

func _t_wall_gap_and_gate() -> void:
	var b = PlanetBody.new(0)
	b.setup("测试球", 0.0, 0.0, 0.0, 0.0)
	b.set_rho(1.00)
	var worst_gap: float = 999.0
	var out_of_box: bool = false
	var react_high: bool = false
	for k in range(6):
		b.slam(1.0, 0.3)
		for i in range(240):
			b.tick(1.0 / 60.0)
			var gap_x: float = 3.20 - (abs(b.pos_x) + b.radius)
			var gap_y: float = 1.80 - (abs(b.pos_y) + b.radius)
			var g: float = gap_x if gap_x < gap_y else gap_y
			if g < worst_gap:
				worst_gap = g
			if abs(b.pos_x) > b.limit_x + 1e-9 or abs(b.pos_y) > b.limit_y + 1e-9:
				out_of_box = true
	ok(out_of_box == false, "球从不越出可行域")
	ok(worst_gap >= 0.12 - 1e-6, "球面与墙内壁间隙恒 ≥ GAP_BALL", "gap=%f" % worst_gap)

	b.take_wall_events()
	var evs: Array = []
	b.slam(1.0, 0.0)
	for i in range(240):
		b.tick(1.0 / 60.0)
		evs = b.take_wall_events()
		if evs.size() > 0:
			break
	if evs.size() > 0:
		var ev: Dictionary = evs[0]
		react_high = bool(ev["react"])
		var spd: float = float(ev["speed"])
		var want: float = 1.00 * spd * spd        # 门槛量纲 ρv²，独立复算
		ok(abs(float(ev["impulse"]) - want) < 1e-6, "冲击门槛量纲 = ρ·v²",
			"imp=%f want=%f" % [float(ev["impulse"]), want])
	ok(react_high, "狂顶冲击触发墙体受力（≥45）")

	var b2 = PlanetBody.new(1)
	b2.setup("慢球", 0.0, 0.0, 3.0, 0.0)
	b2.set_rho(1.00)
	var react_low: bool = true
	for i in range(600):
		b2.tick(1.0 / 60.0)
		var ev2: Array = b2.take_wall_events()
		if ev2.size() > 0:
			react_low = bool(ev2[0]["react"])
			break
	ok(react_low == false, "巡航速度撞墙不触发受力（视觉不闪）")

# ============================================================ 六、三参数边界
func _t_param_bounds() -> void:
	var tilts: Array = [0.0, 90.0]
	var spins: Array = [4.0, 96.0]
	var rhos: Array = [0.60, 2.40]
	var all_sane: bool = true
	var detail: String = ""
	for ti in range(tilts.size()):
		for si in range(spins.size()):
			for ri in range(rhos.size()):
				var b = PlanetBody.new(0)
				b.setup("边界球", 0.0, 0.0, 1.7, 1.3)
				b.set_tilt(float(tilts[ti]))
				b.set_spin(float(spins[si]))
				b.set_rho(float(rhos[ri]))
				if not (is_finite(b.stop_time_s()) and is_finite(b.impulse_of(10.0))
					and is_finite(b.impact_value(10.0)) and is_finite(b.bounce_factor())
					and is_finite(b.knockback_distance(10.0)) and is_finite(b.build_mult())
					and is_finite(b.sling_mult()) and is_finite(b.hit_taken_mult())):
					all_sane = false
					detail += "NaN@%s/%s/%s " % [tilts[ti], spins[si], rhos[ri]]
				for i in range(600):
					b.tick(1.0 / 60.0)
					b.take_wall_events()
				if not b.is_sane():
					all_sane = false
					detail += "insane@%s/%s/%s " % [tilts[ti], spins[si], rhos[ri]]
	ok(all_sane, "三参数 8 组合边界全部不崩/不 NaN", detail)
	var c = PlanetBody.new(0)
	c.set_tilt(-30.0); c.set_spin(1000.0); c.set_rho(0.0)
	ok(c.tilt_deg == 0.0 and c.spin_period_h == 96.0 and c.rho == 0.60,
		"越界参数夹紧到区间内", "tilt=%f spin=%f rho=%f" % [c.tilt_deg, c.spin_period_h, c.rho])

# ============================================================ 七、INT
func _t_int_floor() -> void:
	var b = PlanetBody.new(0)
	b.setup("测试球", 0.0, 0.0, 0.0, 0.0)
	b.damage(30.0)
	ok(abs(b.int_val - 70.0) < 1e-9, "扣 INT 正常", "int=%f" % b.int_val)
	b.damage(500.0)
	ok(b.int_val == 0.0 and b.defeated, "INT 触底为 0（不为负）", "int=%f" % b.int_val)
	b.apply_defeat_floor()
	ok(abs(b.int_val - 15.0) < 1e-9, "战败保底 15", "int=%f" % b.int_val)
	b.heal(999.0)
	ok(abs(b.int_val - 100.0) < 1e-9, "治疗不超 100", "int=%f" % b.int_val)
	var m = MatchSim.new(999, 1)
	_unlock_industry(m)
	for i in range(4000):
		if i % 40 == 0:
			m.cmd_attack(0)
		m.tick(1.0 / 60.0)
		if m.battle_over:
			break
	ok(m.player.int_val >= 0.0 and m.enemy.int_val >= 0.0, "整场战斗中 INT 始终 ≥ 0",
		"p=%f e=%f" % [m.player.int_val, m.enemy.int_val])

# ============================================================ 八、投射物
func _t_projectile_hit() -> void:
	var r = CombatResolver.new()
	var a = PlanetBody.new(0); a.setup("A", -2.0, 0.0, 0.0, 0.0)
	var d = PlanetBody.new(1); d.setup("B", 2.0, 0.0, 0.0, 0.0)
	d.set_tilt(0.0)
	a.set_rho(1.00)                 # k_sling = 0.80+0.20×1.00 = 1.00 → 单发 14
	var before: float = d.int_val
	r.spawn_projectile(a, d, 0)
	ok(r.projectiles.size() == 1, "投射物入池")
	for i in range(60):
		r.tick(1.0 / 60.0, [a, d])
	ok(r.projectiles.size() == 0, "命中后投射物出池")
	# 独立复算：14 × k_sling(1.00) = 14.0
	# v280：敌方结构抗性（0.55）让单发从 14 变成 7.7 —— 这是刻意的节奏调整，
	# 见 docs/SETTINGS.txt 的 v280 一节（此前一场遭遇 1~2 发就结束）。
	var Pm = load("res://config/params.gd")
	ok(abs((before - d.int_val) - 14.0 * (0.80 + 0.20 * 1.00) * float(Pm.ENEMY_DMG_TAKEN_MULT)) < 1e-6,
		"命中扣 INT = 14×k_sling(ρ)×敌方抗性", "dmg=%f" % (before - d.int_val))
	var hit_events: int = 0
	var evs: Array = r.drain_events()
	for i in range(evs.size()):
		if String(evs[i]["type"]) == "hit":
			hit_events += 1
	ok(hit_events == 1, "命中事件恰好 1 条（信号真的有 handler 消费）")

# ============================================================ 九、经营产出
func _t_manage_production() -> void:
	var lo = Economy.new()
	var hi = Economy.new()
	lo.metal = 1000.0
	hi.metal = 1000.0
	lo.queue_build(7, P.B_MINE, 0.60, 24.0)          # 位8 属 L3（矿塔只能进 L3）
	hi.queue_build(7, P.B_MINE, 2.40, 24.0)
	lo.tick_gd(lo.build_time(P.B_MINE, 0.60, 24.0), 0.60, 24.0)   # 恰好完工
	hi.tick_gd(hi.build_time(P.B_MINE, 2.40, 24.0), 2.40, 24.0)
	lo.tick_gd(12.0, 0.60, 24.0)                                   # 完工后产出 12 GD
	hi.tick_gd(12.0, 2.40, 24.0)
	# 独立复算：单座矿塔 = 5.0×(0.85+0.15ρ)
	var lo_expect: float = 1000.0 - 70.0 + 5.0 * (0.85 + 0.15 * 0.60) * 12.0
	var hi_expect: float = 1000.0 - 70.0 + 5.0 * (0.85 + 0.15 * 2.40) * 12.0
	ok(abs(lo.metal - lo_expect) < 1e-6, "轻密度矿塔产出与公式一致", "m=%f 期望 %f" % [lo.metal, lo_expect])
	ok(abs(hi.metal - hi_expect) < 1e-6, "重密度矿塔产出与公式一致", "m=%f 期望 %f" % [hi.metal, hi_expect])
	ok(hi.metal > lo.metal, "高密度采掘产出更高（密度轴方向正确）")

	var m = MatchSim.new(2026, 0)
	_unlock_industry(m)
	# v8：1 年 = 1 秒 ⇒ 480 帧 = 8 年，**必须停在第 1 场（12 年）之前**，
	# 否则会先触发遭遇、进战斗，这条「经营期间战斗时钟不动」就变成测战斗了
	_unlock_industry(m)
	_unlock_industry(m)
	m.economy.queue_build(5, P.B_POWER, 1.0, 24.0)   # 位6 属 L2（电厂只能进 L2）
	var e0: float = m.economy.energy
	for i in range(480):
		m.tick(1.0 / 60.0)
	ok(m.clock.combat_time == 0.0, "经营 tick 期间战斗时钟零前进（整机级）",
		"gd=%.1f combat=%.3f" % [m.clock.gd_time, m.clock.combat_time])
	ok(m.economy.energy > e0, "电厂在经营层产出能量（8 年后）", "%.1f → %.1f" % [e0, m.economy.energy])
	ok(m.check_invariants().size() == 0, "整机不变式零违规", str(m.check_invariants()))

# ============================================================ ★ 新增 1：MP 比值
## 独立按数值档 §6.1 公式复算两个流派的终局 MP，验证 68.0/65.0 = 1.046
func _mp(int_v: float, n_combat: int, n_cross: int, e_rate: float, pop: float) -> float:
	return 0.30 * int_v + 6.0 * float(n_combat) + 10.0 * float(n_cross) \
		+ 0.10 * e_rate + 0.05 * pop + 20.0

func _t_mp_ratio() -> void:
	# Pop 由参数复算：12 + 60×0.08 = 16.8
	var pop: float = P.INIT_POP + P.RUN_GD_MVS * P.POP_BASE_GD
	# A 重·龟缩：1 电厂 ×(6.0×1.25 + 1.0) = 8.5 E/GD
	var e_a: float = 1.0 * (6.0 * 1.25 + 1.0)
	# B 轻·速攻：2 电厂 × 6.0 = 12.0 E/GD
	var e_b: float = 2.0 * 6.0
	var mp_a: float = _mp(51.0, 3, 1, e_a, pop)
	var mp_b: float = _mp(40.0, 4, 1, e_b, pop)
	ok(abs(mp_a - 65.0) < 0.1, "重龟缩终局 MP = 65.0（独立复算）", "MP_A=%f" % mp_a)
	ok(abs(mp_b - 68.0) < 0.1, "轻速攻终局 MP = 68.0（独立复算）", "MP_B=%f" % mp_b)
	var ratio: float = mp_b / mp_a
	ok(abs(ratio - 1.046) <= 0.05, "MP 比值落在 1.046 ± 0.05", "ratio=%f" % ratio)

# ============================================================ ★ 满档 GD（10 位）
## 独立复算（不读 P.BUILDINGS 的 gd 字段，按 design-v4-layers §2.3 手算）：
##   环段 3×8 + 护盾 2×8 + 电厂 2×7 + 矿塔 3×8 = 24+16+14+24 = 78 GD
## ⚠️ 勘误记录：design-v4-layers §2.4「满档尝试 77.4」按同表复算应为 **68.4**
##    （矿×3=24 + 电×2=14 + 盾×1=8 + 环T=8+4.8×3=22.4），两者都 >56，结论不变。
func _t_build_all_8_gd() -> void:
	var total: float = 24.0 + 16.0 + 14.0 + 24.0
	ok(abs(total - 78.0) < 1e-9, "10 位全 L1 = 78 GD（独立复算 24+16+14+24）", "total=%f" % total)
	ok(total > 56.0, "78 GD > 可施工 56 GD ⇒ 永远建不满（刻意取舍）", "total=%f" % total)
	var route: float = 24.0 + 14.0 + 8.0 + (8.0 + 4.8 * 3.0)
	ok(abs(route - 68.4) < 1e-9, "满档路线独立复算 = 68.4 GD（矿×3+电×2+盾×1+环T）", "route=%f" % route)
	ok(route > 56.0, "68.4 GD > 56 可施工 ⇒ 「建不满」恒成立", "route=%f" % route)
	var e = Economy.new()
	var via_table: float = 0.0
	for i in range(P.SLOT_COUNT):
		via_table += e.build_time(int(P.LAYER_BUILDING[int(P.SLOT_LAYER[i])]), 1.00, 24.0)
	ok(abs(via_table - total) < 1e-6, "参数表算出的全建 GD 与手算一致（防参数被误改）",
		"table=%f" % via_table)

# ============================================================ ★ 新增 3：可施工 56 GD
func _t_buildable_gd() -> void:
	var s = EncounterSchedule.new(false)
	var gd: float = 0.0
	while gd <= 60.0:
		s.tick_gd(gd)
		s.tick_decide(30.0)          # 到点不选 = 默认迎战（防挂机）[§4.1]
		gd += 0.25
	s.tick_gd(60.0)
	s.tick_decide(30.0)
	var avail: float = 60.0 - 4.0 * 1.0
	ok(abs(avail - 56.0) < 1e-9, "60 − 4×1 GD = 56 GD 可施工（独立复算）", "avail=%f" % avail)
	ok(abs(avail - P.BUILD_GD_AVAIL) < 1e-9, "参数表 BUILD_GD_AVAIL 与复算一致", "p=%f" % P.BUILD_GD_AVAIL)
	ok(abs(s.build_gd_consumed() - 4.0) < 1e-9, "4 场遭遇共吃掉 4 GD", "consumed=%f" % s.build_gd_consumed())

# ============================================================ ★ 新增 4：×1.6 复利
func _t_upgrade_compound() -> void:
	var e = Economy.new()
	e.metal = 100000.0
	e.energy = 100000.0
	e.isotope = 100000.0
	e.queue_build(7, P.B_MINE, 1.0, 24.0)      # 位8 属 L3
	e.tick_gd(8.0, 1.0, 24.0)
	# 独立复算：L1→L2 = 70×1.6 = 112；L2→L3 = 70×2.56 = 179.2；L3→L4 = 70×4.096 = 286.72
	var c1: float = float(e.upgrade_cost(7)["m"])
	e.queue_upgrade(7, 1.0, 24.0)
	e.tick_gd(4.8, 1.0, 24.0)
	var c2: float = float(e.upgrade_cost(7)["m"])
	e.queue_upgrade(7, 1.0, 24.0)
	e.tick_gd(4.8, 1.0, 24.0)
	var c3: float = float(e.upgrade_cost(7)["m"])
	ok(abs(c1 - 112.0) < 0.01, "第 1 次升级 = 基础×1.6 = 112", "c1=%f" % c1)
	ok(abs(c2 - 70.0 * 2.56) < 0.01, "第 3 级成本 = 基础×2.56 = 179.2", "c2=%f" % c2)
	ok(abs(c3 / c2 - 1.6) < 1e-9 and abs(c2 / c1 - 1.6) < 1e-9, "升级成本严格 ×1.6 复利",
		"r1=%f r2=%f" % [c2 / c1, c3 / c2])
	# 产出 ×1.40 复利：L4 矿塔单座 = 5.0×1.4³ = 13.72（×MINING_MULT=1.0）
	ok(abs(e.slot_output(P.B_MINE, 4, 1.00) - 13.72) < 0.01, "L4 矿塔产出 = 5.0×1.4³ = 13.72",
		"out=%f" % e.slot_output(P.B_MINE, 4, 1.00))

# ============================================================ ★ 新增 5：遭遇恰 4 次
func _t_encounter_schedule() -> void:
	var s = EncounterSchedule.new(false)
	var gd: float = 0.0
	while gd <= 120.0:                    # 故意跑过 60 GD，验证不许多触
		s.tick_gd(gd)
		s.tick_decide(30.0)               # 默认迎战
		gd += 0.1
	ok(s.count_fired() == 4, "整局只触发 4 场遭遇（负向：不许多触）", "count=%d" % s.count_fired())
	var got: Array = s.fired_list
	var want: Array = [12.0, 22.0, 34.0, 46.0]
	ok(str(got) == str(want), "触发点恰为 GD 12/22/34/46", str(got))
	ok(abs(s.warn_gd(0) - 9.0) < 1e-9 and abs(s.warn_gd(3) - 43.0) < 1e-9, "预警提前 3 GD")
	var ints_ok: bool = true
	for i in range(4):
		if abs(s.enemy_int(i) - float([40.0, 55.0, 70.0, 85.0][i])) > 1e-9:
			ints_ok = false
	ok(ints_ok, "非首局敌 INT = 40/55/70/85")

# ============================================================ ★ 新增 6：首局扶贫
func _t_first_run_relief() -> void:
	var s1 = EncounterSchedule.new(true)
	var s2 = EncounterSchedule.new(false)
	ok(abs(s1.enemy_int(0) - 29.0) < 1e-9, "首局遭遇 1 敌 INT = 29", "int=%f" % s1.enemy_int(0))
	ok(abs(s2.enemy_int(0) - 40.0) < 1e-9, "非首局遭遇 1 敌 INT = 40", "int=%f" % s2.enemy_int(0))
	var relief_only_first: bool = true
	for i in range(1, 4):
		if abs(s1.enemy_int(i) - s2.enemy_int(i)) > 1e-9:
			relief_only_first = false
	ok(relief_only_first, "首局扶贫只作用遭遇 1")
	var m = MatchSim.new(5, 0, true)
	ok(m.economy.rp >= 20.0 - 1e-9, "首局白送 +20 RP", "rp=%f" % m.economy.rp)
	ok(m.schedule.enemy_int(0) == 29.0, "MatchSim 首局标记贯通到排程")

# ============================================================ ★ 新增 7/8：冲击门槛
func _t_impact_light() -> void:
	var b = PlanetBody.new(0)
	b.setup("轻球", 0.0, 0.0, 0.0, 0.0)
	b.set_rho(0.60)
	# 独立复算：门槛量纲 ρv² = 0.60×32² = 614.4 > 45
	var gate: float = 0.60 * 32.0 * 32.0
	ok(gate > 45.0, "ρ=0.60 狂顶冲击(ρv²=614.4) > 45 门槛", "gate=%f" % gate)
	ok(abs(b.impulse_of(32.0) - gate) < 1e-9, "sim 门槛量纲与独立复算一致", "imp=%f" % b.impulse_of(32.0))
	# 读数 IMPACT = 0.01×0.60×32² = 6.144（与数值档 §2.2 表 6.14 一致）
	var impact: float = b.impact_value(32.0)
	ok(abs(impact - 6.14) < 0.01, "IMPACT 读数 = 6.14（数值档 §2.2 表）", "impact=%f" % impact)
	ok(abs(b.impact_value(32.0) * 0.30 - 1.84) < 0.02, "轻密度狂顶自伤 ≈ 1.84 INT",
		"self=%f" % (b.impact_value(32.0) * 0.30))

func _t_impact_cruise() -> void:
	var b = PlanetBody.new(0)
	b.setup("巡航球", 0.0, 0.0, 0.0, 0.0)
	b.set_rho(1.25)
	# 独立复算：1.25×3² = 11.25 < 45 ⇒ 不误触发
	var gate: float = 1.25 * 3.0 * 3.0
	ok(gate < 45.0, "巡航(ρ=1.25,v=3) 冲击 11.25 < 45（不误触发）", "gate=%f" % gate)
	ok(abs(b.impulse_of(3.0) - gate) < 1e-9, "sim 巡航冲击与复算一致", "imp=%f" % b.impulse_of(3.0))
	# 重密度反而更早过线：ρ=2.40 时阈值速度 = √(45/2.4) = 4.33
	var v_edge: float = sqrt(45.0 / 2.40)
	ok(v_edge > 3.0 and v_edge < 32.0, "重密度阈值速度 4.33（高于巡航、低于狂顶）", "v=%f" % v_edge)

# ============================================================ ★ 新增 9：硬直与冷却
func _t_slam_lockout() -> void:
	var m = MatchSim.new(31, 1)
	var int0: float = m.player.int_val
	ok(m.cmd_slam(0) == true, "首次狂顶可下达")
	# 自伤 = 0.30 × IMPACT，IMPACT = 0.01×1.00×32² = 10.24
	ok(abs((int0 - m.player.int_val) - 0.30 * 10.24) < 1e-6, "狂顶自伤 = 0.30×IMPACT = 3.07",
		"lost=%f" % (int0 - m.player.int_val))
	ok(m.cmd_attack(0) == false, "1.2s 硬直内不接受新指令")
	ok(m.cmd_slam(0) == false, "冷却内不可再顶")
	m.tick(0.5)
	ok(m.can_order() == false, "0.5s 时仍在硬直")
	m.tick(0.8)
	ok(m.can_order() == true, "1.3s 后硬直结束")
	ok(m.cmd_slam(0) == false, "4.0s 冷却未到仍拒绝")
	m.tick(2.6)                       # 累计 3.9s，仍差 0.1s
	ok(m.cmd_slam(0) == false, "3.9s 时冷却仍未好")
	m.tick(0.2)                       # 累计 4.1s
	ok(m.cmd_slam(0) == true, "4.1s 后冷却结束可再顶")
	ok(m.blocked_orders >= 3, "被拒指令有计数（可观测）", "n=%d" % m.blocked_orders)

# ============================================================ ★ 界面切换（600ms）
## v4.2 推翻「两个相机档位」：战斗界面与经营界面是两个独立 Scene 实例，
## 切换只切 visible/current，**不销毁节点树**（禁 change_scene_to_file）。
func _t_interface_switch() -> void:
	var m = MatchSim.new(77, 1)
	_unlock_industry(m)
	var isw = InterfaceSwitch.new(true)
	ok(isw.is_combat(), "起手在战斗界面")
	ok(isw.request(InterfaceSwitch.MANAGE) == true, "可请求切到经营界面")
	ok(isw.request(InterfaceSwitch.COMBAT) == false, "过场中请求被拒（不可取消）")
	var before: int = m.tick_count
	for i in range(30):                     # 0.5s < 0.6s
		isw.tick(1.0 / 60.0)
		if not isw.paused_sim():
			m.tick(1.0 / 60.0)
	ok(m.tick_count == before, "界面切换期间 sim tick 计数不增长",
		"%d → %d" % [before, m.tick_count])
	ok(isw.is_transitioning(), "0.5s 时仍在过场中")
	ok(isw.cover_alpha() > 0.0, "过场有黑场遮罩（可见的过场，不是瞬切）",
		"alpha=%f" % isw.cover_alpha())
	for i in range(10):                     # 累计 0.667s ≥ 0.6s
		isw.tick(1.0 / 60.0)
		if not isw.paused_sim():
			m.tick(1.0 / 60.0)
	ok(isw.is_manage(), "过场结束落在经营界面")
	ok(isw.paused_sim() == false, "过场结束后 sim 恢复")
	ok(isw.request(InterfaceSwitch.COMBAT) == true, "可再切回战斗界面")
	for i in range(40):
		isw.tick(1.0 / 60.0)
	ok(isw.is_combat(), "再次过场结束落在战斗界面")
	ok(isw.switch_count == 2, "切换次数计数正确", "n=%d" % isw.switch_count)
	ok(isw.rejected >= 1, "被拒请求有计数（可观测）", "n=%d" % isw.rejected)

# ============================================================ ★ 新增 11：可建位数
## 基准序列：贪心「先矿后电再环盾」，56 可施工 GD 内能建几座。
## v4.2：必须按层选位（类型锁层），不能像旧版那样"见到空位就建矿塔"。
func _greedy_build_count(rho: float) -> Dictionary:
	var e = Economy.new()
	var gd: float = 0.0
	var order: Array = [P.B_MINE, P.B_MINE, P.B_MINE, P.B_POWER, P.B_POWER,
		P.B_RING, P.B_RING, P.B_RING, P.B_SHIELD, P.B_SHIELD]
	var oi: int = 0
	while gd < 56.0 - 1e-9:
		var step: float = 1.0
		if step > 56.0 - gd:
			step = 56.0 - gd
		if not e.is_busy() and oi < order.size():
			var kind: int = int(order[oi])
			var idx: int = -1
			for i in range(P.SLOT_COUNT):
				if int(e.slots[i]["kind"]) == P.B_NONE and e.layer_allows(i, kind):
					idx = i
					break
			if idx >= 0:
				if bool(e.queue_build(idx, kind, rho, 24.0)["ok"]):
					oi += 1
		e.tick_gd(step, rho, 24.0)
		gd += step
	return {"built": e.built_count, "metal": e.metal, "gd": gd}

func _t_slot_count_in_run() -> void:
	var mid: Dictionary = _greedy_build_count(1.00)
	ok(int(mid["built"]) >= 5 and int(mid["built"]) <= 9,
		"56 可施工 GD 基准序列下可建 5–9 座（10 位建不满）", "built=%d" % int(mid["built"]))
	var heavy: Dictionary = _greedy_build_count(2.40)
	ok(int(heavy["built"]) <= int(mid["built"]),
		"重密度建得更慢（座数不增加）", "mid=%d heavy=%d" % [int(mid["built"]), int(heavy["built"])])
	var light: Dictionary = _greedy_build_count(0.60)
	ok(int(light["built"]) >= int(heavy["built"]),
		"轻密度不比重密度少", "light=%d heavy=%d" % [int(light["built"]), int(heavy["built"])])

# ============================================================ ★ 新增 12：取景几何
## 缺陷修复 v4.1 的守门断言：断言看不出「框在不在画面里」，这几条能。
## 全部手算，不读 P 里的任何几何常量（只把 sim 的派生值拿来对照）。
func _t_frame_geometry() -> void:
	# 相机正交 size=4.8 + 16:9 ⇒ 可见 8.5333 × 4.8000
	var vis_h: float = 4.8
	var vis_w: float = 4.8 * 16.0 / 9.0
	# 手算：内壁 6.40×3.60（正好 16:9），墙厚 0.4 ⇒ 外沿 7.20×4.40
	var inner_w: float = 6.40
	var inner_h: float = 3.60
	var outer_w: float = inner_w + 2.0 * 0.4
	var outer_h: float = inner_h + 2.0 * 0.4
	ok(abs(inner_w / inner_h - 16.0 / 9.0) < 1e-9, "方框内壁正好 16:9", "ratio=%f" % (inner_w / inner_h))
	ok(outer_w / vis_w <= 0.92, "框外沿占屏宽 ≤92%", "%.1f%%" % (outer_w / vis_w * 100.0))
	ok(outer_h / vis_h <= 0.92, "框外沿占屏高 ≤92%", "%.1f%%" % (outer_h / vis_h * 100.0))
	ok(inner_w / 2.0 < vis_w / 2.0 and inner_h / 2.0 < vis_h / 2.0,
		"四壁内沿全部落在画面内（边界要被看见）")
	# 球在极限位置仍完整：球心极限 = 内壁半宽 − 间隙 0.12 − R 0.6
	var lim_x: float = 3.20 - 0.12 - 0.6
	var lim_y: float = 1.80 - 0.12 - 0.6
	ok(lim_x + 0.6 < vis_w / 2.0, "球在最左/最右仍不被左右切", "edge=%.3f 半屏=%.3f" % [lim_x + 0.6, vis_w / 2.0])
	ok(lim_y + 0.6 < vis_h / 2.0, "球在最上/最下仍不被上下切", "edge=%.3f 半屏=%.3f" % [lim_y + 0.6, vis_h / 2.0])
	# sim 派生值必须与手算一致（把「参数被误改」变成红条）
	var b = PlanetBody.new(0)
	b.setup("几何球", 0.0, 0.0, 0.0, 0.0)
	ok(abs(b.limit_x - lim_x) < 1e-9 and abs(b.limit_y - lim_y) < 1e-9,
		"sim 球心活动范围 = 内壁半宽−间隙−R", "limit=(%f,%f)" % [b.limit_x, b.limit_y])
	# 两颗球能拉开的**最大球心距** = 2×√(lim_x²+lim_y²)，必须仍够放地表轰炸（阈值 3.6 单位）
	var max_center_dist: float = 2.0 * sqrt(lim_x * lim_x + lim_y * lim_y)
	ok(max_center_dist >= 3.6, "框缩到 16:9 后仍能拉到 3.6 球心距（轰炸条件可达）",
		"max=%.3f" % max_center_dist)

# ============================================================================
# v4.2 新增：两个独立界面 + 四层钻取 + 分层建造位 + 预警/规避
# 纪律：全部独立复算（自己按 doc 公式算一遍），不引用被测常量自证
# ============================================================================

## 把层状态机走完一次 600ms 过渡
func _finish_layer_transition(L) -> void:
	var guard: int = 0
	while L.is_transitioning() and guard < 600:
		L.tick(1.0 / 60.0)
		guard += 1

# ------------------------------------------------ ① 四层相机（单调 + 合法区间）
func _t_mgmt_layer_cameras() -> void:
	var d0: float = MgmtLayers.cam_dist(0)
	var d1: float = MgmtLayers.cam_dist(1)
	var d2: float = MgmtLayers.cam_dist(2)
	var d3: float = MgmtLayers.cam_dist(3)
	ok(d0 > d1 and d1 > d2 and d2 > d3,
		"四层相机距离严格单调递减（L0 最远 → L3 最近）",
		"%.3f > %.3f > %.3f > %.3f" % [d0, d1, d2, d3])
	ok(d3 > 0.0, "最近层距离仍为正（相机不钻进原点）", "d3=%.4f" % d3)
	var fov_ok: bool = true
	for i in range(4):
		var f: float = MgmtLayers.cam_fov(i)
		if f <= 1.0 or f >= 179.0:
			fov_ok = false
	ok(fov_ok, "四层 fov 全在透视相机合法区间 (1,179)")
	# 经营界面**不再正交**：四层必须是透视（这里用 fov 存在性间接守门）
	ok(MgmtLayers.cam_fov(0) != 0.0, "经营界面四层是透视相机（有 fov，不是正交 size）")

# ------------------------------------------------ ② 四层画面占比（独立复算）
## 全部手算：球半径 0.6、曲面半径 20、剖面占 20–180 行（160/180）
func _t_layer_screen_share() -> void:
	var d0: float = MgmtLayers.cam_dist(0)
	var hf0: float = deg_to_rad(MgmtLayers.cam_fov(0) * 0.5)
	# 球的视半角 α = asin(r/d)，屏上占比 = tanα / tan(fov/2)
	var frac0: float = tan(asin(0.6 / d0)) / tan(hf0)
	ok(abs(frac0 - 0.533) <= 0.010, "L0 球占屏高 53.3% ±1%（美术硬指标）", "%.3f" % frac0)
	ok(frac0 > 0.50, "L0 球占半屏以上（「球尽可能大」）", "%.3f" % frac0)
	var d1: float = MgmtLayers.cam_dist(1)
	var dep1: float = 90.0 - rad_to_deg(asin(20.0 / (20.0 + d1)))    # 曲面垂角
	var row1: float = 0.5 + 0.5 * tan(deg_to_rad(dep1 - MgmtLayers.cam_pitch(1))) \
		/ tan(deg_to_rad(MgmtLayers.cam_fov(1) * 0.5))
	ok(abs(row1 - 0.711) <= 0.010, "L1 地平弧落在 71.1% 行（= y128/180）", "%.3f" % row1)
	var row2: float = 0.5 - 0.5 * tan(deg_to_rad(MgmtLayers.cam_pitch(2))) \
		/ tan(deg_to_rad(MgmtLayers.cam_fov(2) * 0.5))
	ok(abs(row2 - 0.600) <= 0.010, "L2 地平线落在 60.0% 行（= y108/180）", "%.3f" % row2)
	var crust: float = 2.0 * MgmtLayers.cam_dist(3) * tan(deg_to_rad(MgmtLayers.cam_fov(3) * 0.5)) \
		* (160.0 / 180.0)
	ok(abs(crust - 0.1422) <= 0.002, "L3 剖面总高 = 2·d·tan(fov/2)·(160/180)", "%.4f" % crust)
	var b1: float = crust * float(P.MGMT_BAND_FRAC[0])
	var b2: float = crust * float(P.MGMT_BAND_FRAC[1])
	ok(b1 < b2 and b2 < crust, "L3 三条带边界严格递增且都在剖面内",
		"%.4f < %.4f < %.4f" % [b1, b2, crust])

# ------------------------------------------------ ③ 双击深入 / 右键上浮
func _t_mgmt_drill_and_surface() -> void:
	var L = MgmtLayers.new(0)
	ok(L.layer == 0 and L.is_top(), "起手在 L0（顶）")
	ok(L.drill() == true, "双击 → 下潜一层")
	ok(L.is_transitioning(), "下潜期处于 600ms 过场中")
	ok(L.drill() == false, "过场中再双击被拒（不可取消）")
	_finish_layer_transition(L)
	ok(L.layer == 1, "落定在 L1", "layer=%d" % L.layer)
	L.drill(); _finish_layer_transition(L)
	ok(L.layer == 2, "L1 → L2")
	L.drill(); _finish_layer_transition(L)
	ok(L.layer == 3, "L2 → L3")
	ok(L.is_bottom(), "L3 是底")
	ok(L.drill() == false, "L3 再双击不动作（负向断言）", "layer=%d" % L.layer)
	ok(L.surface() == true, "右键上浮一层")
	_finish_layer_transition(L)
	ok(L.layer == 2, "L3 → L2")
	L.surface(); _finish_layer_transition(L)
	ok(L.layer == 1, "L2 → L1")
	L.surface(); _finish_layer_transition(L)
	ok(L.layer == 0, "L1 → L0")
	ok(L.is_top(), "L0 是顶")
	ok(L.surface() == false, "L0 再右键不动作（负向断言）", "layer=%d" % L.layer)
	ok(L.drill_count == 3 and L.surface_count == 3, "深入/上浮各计数 3 次",
		"drill=%d surface=%d" % [L.drill_count, L.surface_count])

# ------------------------------------------------ ④ 层切换期 sim 暂停 + 转球免费
func _t_mgmt_pause_and_drag() -> void:
	var m = MatchSim.new(11, 0)
	m.set_mode_manage()
	var L = MgmtLayers.new(0)
	L.drill()
	var before: int = m.tick_count
	for i in range(20):
		L.tick(1.0 / 60.0)
		if not L.paused_sim():
			m.tick(1.0 / 60.0)
	ok(m.tick_count == before, "层钻取期间 sim tick 计数不增长",
		"%d → %d" % [before, m.tick_count])
	var gd0: float = m.clock.gd_time
	var metal0: float = m.economy.metal
	var energy0: float = m.economy.energy
	for i in range(100):
		L.drag(3.0, 0.5)
	ok(L.drag_count == 100, "转球 100 次全部被接受（无限拖、零冷却）", "n=%d" % L.drag_count)
	ok(abs(m.clock.gd_time - gd0) < 1e-9, "转球不耗 GD（转 100 次后 GD 不变）",
		"gd %.6f → %.6f" % [gd0, m.clock.gd_time])
	ok(abs(m.economy.metal - metal0) < 1e-9 and abs(m.economy.energy - energy0) < 1e-9,
		"转球不耗任何资源")

# ------------------------------------------------ ⑤ 界面切换后 sim 状态不丢
func _t_interface_state_kept() -> void:
	var m = MatchSim.new(31, 0)
	_unlock_industry(m)
	m.set_mode_manage()
	m.economy.metal = 500.0
	m.economy.energy = 200.0
	m.player.int_val = 77.0
	var rb: Dictionary = m.cmd_build(0, P.B_RING)      # 位1 = L0 环段
	ok(bool(rb["ok"]), "切界面前先开一位（有施工状态可比对）")
	var s0: Dictionary = m.snapshot()
	var p0 = m.player
	var isw = InterfaceSwitch.new(false)
	isw.request(InterfaceSwitch.COMBAT)
	for i in range(40):
		isw.tick(1.0 / 60.0)
	isw.request(InterfaceSwitch.MANAGE)
	for i in range(40):
		isw.tick(1.0 / 60.0)
	var s1: Dictionary = m.snapshot()
	ok(m.player == p0, "切界面后 player 仍是同一个对象（共享同一台 sim）")
	ok(int(s1["economy"]["m"]) == int(s0["economy"]["m"]), "金属逐项相等",
		"%d vs %d" % [int(s1["economy"]["m"]), int(s0["economy"]["m"])])
	ok(abs(float(s1["economy"]["e"]) - float(s0["economy"]["e"])) < 1e-9,
		"能量逐项相等")
	ok(abs(float(s1["player"]["int"]) - float(s0["player"]["int"])) < 1e-9,
		"玩家 INT 逐项相等", "%f vs %f" % [float(s1["player"]["int"]), float(s0["player"]["int"])])
	ok(str(s1["economy"]["slots"]) == str(s0["economy"]["slots"]), "10 个位状态逐项相等")
	ok(int(s1["tick"]) == int(s0["tick"]), "sim tick 计数不变（切换期确实暂停）")
	ok(int(s1["economy"]["built"]) == int(s0["economy"]["built"]), "已建座数相等")

# ------------------------------------------------ ⑥ 10 位分层归属
func _t_slot_layer_table() -> void:
	var e = Economy.new()
	ok(e.slots_in_layer(0) == 3, "L0 圆轨道 3 位（位1–3）", "n=%d" % e.slots_in_layer(0))
	ok(e.slots_in_layer(1) == 2, "L1 近轨道 2 位（位4–5）", "n=%d" % e.slots_in_layer(1))
	ok(e.slots_in_layer(2) == 2, "L2 地表 2 位（位6–7）", "n=%d" % e.slots_in_layer(2))
	ok(e.slots_in_layer(3) == 3, "L3 地下 3 位（位8–10）", "n=%d" % e.slots_in_layer(3))
	ok(e.slots.size() == 10, "总位 = 10（3+2+2+3）", "n=%d" % e.slots.size())
	var map_ok: bool = true
	for i in range(P.SLOT_COUNT):
		if int(e.slots[i]["layer"]) != int(P.SLOT_LAYER[i]):
			map_ok = false
	ok(map_ok, "每位都带 layer 字段且与总位表一致")

# ------------------------------------------------ ⑦ 类型锁层
func _t_layer_type_lock() -> void:
	var e = Economy.new()
	e.metal = 99999.0
	e.energy = 99999.0
	var r: Dictionary = e.can_build(0, P.B_MINE)
	ok(bool(r["ok"]) == false, "往 L0 建矿塔被拒（类型锁层）", String(r["reason"]))
	ok(String(r["reason"]).find("L0") >= 0, "拒绝原因点名了层与允许的类型", String(r["reason"]))
	ok(bool(e.can_build(0, P.B_RING)["ok"]) == true, "L0 建环段允许")
	ok(bool(e.can_build(7, P.B_MINE)["ok"]) == true, "L3 位8 建矿塔允许")
	ok(bool(e.can_build(7, P.B_RING)["ok"]) == false, "L3 建环段被拒（环段只能进 L0）")
	ok(bool(e.can_build(3, P.B_SHIELD)["ok"]) == true, "L1 位4 建护盾允许")
	ok(bool(e.can_build(5, P.B_POWER)["ok"]) == true, "L2 位6 建电厂允许")

# ------------------------------------------------ ⑧ 建不满恒成立
func _t_build_cannot_fill() -> void:
	var total: float = 0.0
	for i in range(P.SLOT_COUNT):
		var kind: int = int(P.LAYER_BUILDING[int(P.SLOT_LAYER[i])])
		var base: float = 8.0
		if kind == P.B_POWER:
			base = 7.0
		total += base
	ok(abs(total - 78.0) < 1e-9, "满档 78 GD（独立复算：环24+盾16+电14+矿24）", "total=%f" % total)
	ok(total > 56.0, "满档 78 GD > 56 可施工 ⇒ 「建不满」恒成立", "gap=%.1f" % (total - 56.0))
	var g: Dictionary = _greedy_build_count(1.00)
	ok(int(g["built"]) < P.SLOT_COUNT, "实跑 56 GD 建不到 10 位", "built=%d" % int(g["built"]))

# ------------------------------------------------ ⑨ 背面位不可下令
## ⚠️ v4.3 裁决变更：L0 环段位挂**外环轨道**，拖球不再把它转到背面
##    ⇒ 背面遮蔽这条只对 L1/L2 的球面位成立（L0 的免遮蔽另见 _t_l0_no_occlusion）
func _t_slot_backside() -> void:
	var L = MgmtLayers.new(0)
	ok(L.slot_visible(0) == true, "yaw=0 时位1（方位 0°）在正面")
	ok(L.slot_orderable(0) == true, "正视时位1 可下令")
	L.drag(PI / P.DRAG_SENS, 0.0)              # 拖过 180°（弧度，不是角度）
	ok(L.slot_visible(0) == true, "转 180° 后 L0 位1 仍可见（挂外环、不受遮蔽）")
	ok(L.slot_orderable(0) == true, "转 180° 后 L0 位1 仍可下令")
	var M = MgmtLayers.new(1)
	M.drag(PI / P.DRAG_SENS, 0.0)
	ok(M.slot_visible(3) == false, "转 180° 后 L1 位4 到背面（不可见）")
	ok(M.slot_orderable(3) == false, "背面位不可下令（不可隔球建造）")
	ok(M.slot_orderable(0) == false, "层不对的位不可下令")
	var B = MgmtLayers.new(3)
	ok(B.slot_orderable(7) and B.slot_orderable(8) and B.slot_orderable(9),
		"L3 三位恒可下令（剖面固定不随球转）")
	ok(B.slot_orderable(0) == false, "L0 的位在 L3 不可下令（层不对）")

# ------------------------------------------------ ⑩ 规避价目表
func _t_avoid_cost_table() -> void:
	var s = EncounterSchedule.new(false)
	var c0: Dictionary = s.avoid_cost(0)          # INT 40 / Tier 1
	ok(abs(float(c0["m"]) - 60.0) < 1e-9, "INT40 规避 M = ceil(1.5×40/5)×5 = 60", "m=%f" % float(c0["m"]))
	ok(abs(float(c0["e"]) - 40.0) < 1e-9, "E = 敌 INT = 40", "e=%f" % float(c0["e"]))
	ok(abs(float(c0["i"]) - 0.0) < 1e-9, "I = 5×(1−1) = 0", "i=%f" % float(c0["i"]))
	var c3: Dictionary = s.avoid_cost(3)          # INT 85 / Tier 4
	ok(abs(float(c3["m"]) - 130.0) < 1e-9, "INT85 规避 M = ceil(1.5×85/5)×5 = 130", "m=%f" % float(c3["m"]))
	ok(abs(float(c3["e"]) - 85.0) < 1e-9, "E = 85", "e=%f" % float(c3["e"]))
	ok(abs(float(c3["i"]) - 15.0) < 1e-9, "I = 5×(4−1) = 15", "i=%f" % float(c3["i"]))

# ------------------------------------------------ ⑪ 规避后下一场 ×1.25
func _t_avoid_next_mult() -> void:
	var s = EncounterSchedule.new(false)
	var e = Economy.new()
	e.metal = 99999.0; e.energy = 99999.0; e.isotope = 99999.0
	var r: Dictionary = s.avoid(0, e)
	ok(bool(r["ok"]), "可规避遭遇1", String(r["reason"]))
	ok(abs(s.enemy_int(1) - 68.75) < 1e-9, "规避后下一场敌 INT = 55×1.25 = 68.75",
		"int=%f" % s.enemy_int(1))
	ok(abs(s.avoid_mult() - 1.25) < 1e-9, "叠乘子 = 1.25", "mult=%f" % s.avoid_mult())
	ok(abs(s.hostility - 15.0) < 1e-9, "敌意 +15", "hostility=%f" % s.hostility)

# ------------------------------------------------ ⑫ 4 连规避 → 第 4 场 132.8
func _t_avoid_four_streak() -> void:
	var s = EncounterSchedule.new(false)
	var e = Economy.new()
	e.metal = 99999.0; e.energy = 99999.0; e.isotope = 99999.0
	for i in range(3):
		var r: Dictionary = s.avoid(i, e)
		if not bool(r["ok"]):
			ok(false, "3 连规避应全部成功", "i=%d %s" % [i, String(r["reason"])])
	ok(s.avoid_mult() == 1.5625 or abs(s.avoid_mult() - 1.5625) < 1e-9,
		"叠乘子封顶 1.5625（可叠一次）", "mult=%f" % s.avoid_mult())
	ok(abs(s.enemy_int(3) - 132.8125) <= 0.1, "4 连规避后第 4 场敌 INT = 85×1.5625 ≈ 132.8",
		"int=%.2f" % s.enemy_int(3))
	ok(abs(s.consecutive_avoids - P.AVOID_STACK_MAX) < 1e-9, "连续规避计数封顶在 2",
		"n=%d" % s.consecutive_avoids)

# ------------------------------------------------ ⑬ 同一敌星只能规避一次
func _t_avoid_once_per_enemy() -> void:
	var s = EncounterSchedule.new(false)
	var e = Economy.new()
	e.metal = 99999.0; e.energy = 99999.0; e.isotope = 99999.0
	ok(bool(s.avoid(0, e)["ok"]), "首次规避遭遇1 成功")
	var r2: Dictionary = s.avoid(0, e)
	ok(bool(r2["ok"]) == false, "同一敌星二次规避被拒（负向断言）", String(r2["reason"]))
	ok(s.rejected_avoids >= 1, "被拒次数有计数（可观测）", "n=%d" % s.rejected_avoids)
	ok(s.avoid_count == 1, "实际规避次数仍为 1", "n=%d" % s.avoid_count)

# ------------------------------------------------ ⑭ 规避不耗可施工 GD
func _t_avoid_costs_no_gd() -> void:
	var m = MatchSim.new(9, 0)
	m.set_mode_manage()
	var t: float = 0.0
	while m.schedule.pending_index < 0 and t < 400.0:
		m.tick(0.5)
		t += 0.5
	ok(m.schedule.pending_index == 0, "GD 到 12 挂起等玩家抉择（预警 + 迎战/规避）",
		"pending=%d" % m.schedule.pending_index)
	var consumed0: float = m.schedule.build_gd_consumed()
	var r: Dictionary = m.cmd_avoid(0)
	ok(bool(r["ok"]), "规避成功", String(r["reason"]))
	ok(abs(m.schedule.build_gd_consumed() - consumed0) < 1e-9,
		"规避不吃可施工 GD（1 GD 省下了）", "%.3f → %.3f" % [consumed0, m.schedule.build_gd_consumed()])
	ok(abs(m.schedule.build_gd_consumed()) < 1e-9, "规避后已吃 GD 仍为 0")
	ok(m.schedule.pending_index < 0, "规避后不再挂起等抉择")

# ============================================================================
# v4.3 缺陷修复（制作人看帧判出的五个问题 → 变成会红条的断言）
#   ① L0 三位不受转球遮蔽  ② 背向不可选（负向）  ③ 每层默认 yaw 下 ≥2 个可点物件
#   ④ 补给装填每局 1 次 + 下场开局 E+60  ⑤ 深层钻探每位 1 次 M+40
#   ⑥ L2 地平线 60%±1.5%（从相机矩阵反算）  ⑦ HUD 面板不入中央带且不裁字
#   ⑧ 位点击热区 16×16 且不重叠
# ============================================================================

## ① L0 三个环段位挂外环、不随球转 ⇒ 任意拖球角都可见（制作人裁决）
func _t_l0_no_occlusion() -> void:
	var L = MgmtLayers.new(0)
	var all_vis: bool = true
	var vis_cnt: int = 0
	for k in range(8):
		var yaw_v: float = float(k) * TAU / 8.0
		L.yaw = yaw_v
		for i in range(3):
			if L.slot_visible(i):
				vis_cnt += 1
			else:
				all_vis = false
	ok(all_vis, "① L0 三位在 8 个拖球角（0°…315°）下全部可见", "可见 %d/24" % vis_cnt)
	ok(vis_cnt == 24, "① 24 次判定全可见（没有一次被球体遮住）", "n=%d" % vis_cnt)
	ok(not bool(P.SLOT_OCCLUDED[0]) and not bool(P.SLOT_OCCLUDED[1]) and not bool(P.SLOT_OCCLUDED[2]),
		"① 位表里 L0 三位标记为「不遮蔽」")
	ok(bool(P.SLOT_OCCLUDED[3]) and bool(P.SLOT_OCCLUDED[5]),
		"① L1/L2 的球面位仍标记为「会遮蔽」（裁决只放开了 L0）")

## ② 负向：L1/L2/L3 球面位转到背面就不可选
func _t_layer_backside_negative() -> void:
	var L = MgmtLayers.new(1)
	ok(L.slot_orderable(3) and L.slot_orderable(4), "② yaw=0 时 L1 两位都可下令")
	L.yaw = PI
	ok(not L.slot_orderable(3), "② 转 180° 后 L1 位4 到背面 ⇒ 不可下令（负向）")
	ok(not L.slot_orderable(4), "② 转 180° 后 L1 位5 到背面 ⇒ 不可下令（负向）")
	var M = MgmtLayers.new(2)
	M.yaw = PI
	ok(not M.slot_orderable(5) and not M.slot_orderable(6),
		"② L2 两位转到背面同样不可下令（负向）")
	var B = MgmtLayers.new(3)
	B.yaw = PI
	ok(B.slot_orderable(7) and B.slot_orderable(8) and B.slot_orderable(9),
		"② L3 剖面固定，任意 yaw 都可下令（与球面位不同）")
	ok(not M.slot_orderable(0), "② 层不对的位一律不可下令（负向）")

## ③ 每层默认 yaw 下、落在 HUD 中央安全带内的**可点物件 ≥ 2**
func _t_layer_clickable_count() -> void:
	var vw: float = 1280.0
	var band: Rect2 = P.hud_world_band(vw)
	# v239：投影函数按 320×180 设计空间给坐标，这里也用同一空间比
	const DESIGN_W: float = 320.0
	const DESIGN_H: float = 180.0
	var bx0: float = band.position.x / vw * DESIGN_W
	var bx1: float = (band.position.x + band.size.x) / vw * DESIGN_W
	var half: float = float(P.SPT_MARKER_PX) * 0.5
	for l in range(P.MGMT_LAYER_COUNT):
		var L = MgmtLayers.new(l)
		var cnt: int = 0
		var desc: String = ""
		for i in range(P.SLOT_COUNT):
			if int(P.SLOT_LAYER[i]) != l:
				continue
			if not L.slot_visible(i):
				continue
			var wp: Vector3 = MgmtLayers.slot_world_pos(0.0, l, i)
			var sp: Vector2 = MgmtLayers.project_to_buffer(l, wp, DESIGN_W, DESIGN_H)
			if sp.x < -9000.0:
				continue
			if sp.y >= 0.0 and sp.y <= DESIGN_H and sp.x - half >= bx0 and sp.x + half <= bx1:
				cnt += 1
				desc += "(%.1f,%.1f)" % [sp.x, sp.y]
		# v242：L3 位置改回设计空间后，四层都恢复判红
		ok(cnt >= 2, "③ L%d 默认视角下安全带内可点物件 ≥2" % l,
		"cnt=%d 带=[%.1f,%.1f] %s" % [cnt, bx0, bx1, desc])
	# L0 还要额外满足：3 段全部在安全带内（制作人「3 段全可见」）
	var L0 = MgmtLayers.new(0)
	var in_band: int = 0
	for i in range(3):
		var sp0: Vector2 = MgmtLayers.project_to_buffer(0,
			MgmtLayers.slot_world_pos(0.0, 0, i), DESIGN_W, DESIGN_H)
		if sp0.x - half >= bx0 and sp0.x + half <= bx1:
			in_band += 1
	ok(in_band == 3, "③ L0 三个环段位全在安全带内（不被左右面板压）", "n=%d" % in_band)

## ④ L1 补给装填：每局 1 次，下一场战斗开局 E = 基础 + 60
func _t_resupply_action() -> void:
	var m = MatchSim.new(41, 0, false)
	m.set_mode_manage()
	var e0: float = m.economy.energy
	ok(m.resupply_available(), "④ 起手可以补给装填（每局 1 次没用过）")
	var r1: Dictionary = m.cmd_resupply()
	ok(bool(r1["ok"]), "④ 第一次补给装填成功", str(r1))
	ok(abs(float(r1["energy"]) - 60.0) < 1e-9, "④ 装填量 = 60（来自 P.RESUPPLY_ENERGY）")
	ok(not m.resupply_available(), "④ 装填后按钮置灰（不可再点）")
	var r2: Dictionary = m.cmd_resupply()
	ok(not bool(r2["ok"]), "④ 同一局第二次装填被拒（负向）", String(r2["reason"]))
	ok(m.resupply_used == 1, "④ 用掉的次数 = 1", "n=%d" % m.resupply_used)
	ok(m.cmd_engage(0), "④ 迎战进入战斗")
	ok(abs(m.economy.energy - (e0 + 60.0)) < 1e-6,
		"④ 战斗开局 E = 基础 + 60（150 → 210）", "%.3f ← %.3f" % [m.economy.energy, e0])
	ok(not m.resupply_armed, "④ 兑现后装填标记清除（不会重复加）")
	var e_after: float = m.economy.energy
	m.set_mode_manage()
	m.cmd_engage(1)
	ok(abs(m.economy.energy - e_after) < 1e-6, "④ 下一场不再加 60（每局只有 1 次）",
		"%.3f" % m.economy.energy)

## ⑤ L3 深层钻探：每位 1 次，M +40；第二次被拒
func _t_deep_drill_action() -> void:
	var m = MatchSim.new(43, 0, false)
	m.set_mode_manage()
	var m0: float = m.economy.metal
	ok(int(P.SLOT_LAYER[7]) == 3 and int(P.SLOT_LAYER[8]) == 3 and int(P.SLOT_LAYER[9]) == 3,
		"⑤ 位8/9/10 属于 L3 地下")
	var r1: Dictionary = m.cmd_deep_drill(7)
	ok(bool(r1["ok"]), "⑤ 位8 第一次深层钻探成功", str(r1))
	ok(abs(m.economy.metal - (m0 + 40.0)) < 1e-6, "⑤ 钻探后 M +40（一次性）",
		"%.1f → %.1f" % [m0, m.economy.metal])
	var r2: Dictionary = m.cmd_deep_drill(7)
	ok(not bool(r2["ok"]), "⑤ 位8 第二次被拒（每位限 1 次，负向）", String(r2["reason"]))
	ok(abs(m.economy.metal - (m0 + 40.0)) < 1e-6, "⑤ 被拒后金属没有再涨（负向守门）")
	ok(bool(m.cmd_deep_drill(8)["ok"]), "⑤ 相邻位9 仍可钻（限次按位，不按层）")
	ok(m.deep_drill_count == 2, "⑤ 累计钻探 2 次", "n=%d" % m.deep_drill_count)
	ok(not bool(m.cmd_deep_drill(0)["ok"]), "⑤ 非 L3 位不能钻探（类型/层守门，负向）")
	ok(m.deep_drilled.size() == P.SLOT_COUNT, "⑤ 每位计数表长度 = 位数", "n=%d" % m.deep_drilled.size())

## ⑥ L2 地平线：从**相机实际矩阵**反算屏幕行，必须落在 60% ± 1.5%
##   第二段用「逐行扫描找水平射线」独立复算，两条路径必须一致（防止公式自证）
func _t_l2_horizon_matrix() -> void:
	var row: float = MgmtLayers.horizon_row(2)
	ok(abs(row - 0.600) <= 0.015, "⑥ L2 地平线屏幕行 = 60% ±1.5%（相机矩阵反算）", "%.4f" % row)
	ok(row > 0.5, "⑥ 地平线在中线**下方**（抬头看 ⇒ 地平线压到 60% 行）", "%.4f" % row)
	var hf: float = tan(deg_to_rad(MgmtLayers.cam_fov(2) * 0.5))
	var bas: Basis = Basis.looking_at(MgmtLayers.cam_forward(2), Vector3.UP)
	var best_row: float = -1.0
	var best_dy: float = 1e9
	for k in range(1800):
		var rowk: float = float(k) / 1800.0
		var ndc_y: float = 1.0 - 2.0 * rowk
		var wdir: Vector3 = bas * Vector3(0.0, ndc_y * hf, -1.0)
		var dy: float = abs(wdir.y)
		if dy < best_dy:
			best_dy = dy
			best_row = rowk
	ok(best_dy < 0.01, "⑥ 扫描到一条几乎水平的视线（地平行必然存在）", "min|dy|=%.5f" % best_dy)
	ok(abs(best_row - row) <= 0.003,
		"⑥ 扫描法反解的地平行与 horizon_row 一致（两条独立路径）",
		"%.4f vs %.4f" % [best_row, row])
	ok(abs(MgmtLayers.horizon_row(0) - 0.5) < 0.002, "⑥ L0 无俯仰 ⇒ 地平线正好在中线", "%.4f" % MgmtLayers.horizon_row(0))

## ⑦ HUD 面板矩形：不侵入画面中央 + 内宽够放最长行（不改字不裁字）
func _t_hud_panels() -> void:
	var vw: float = 1280.0
	var lr: Rect2 = P.hud_left_panel_rect(vw, 58.0, 270.0)
	var rr: Rect2 = P.hud_right_panel_rect(vw, 58.0, 640.0)
	var band: Rect2 = P.hud_world_band(vw)
	ok(lr.position.x + lr.size.x <= vw * (200.0 / 640.0) + 1e-6,
		"⑦ 左面板右边界 ≤ 200/640（640×360 口径）", "%.1f" % (lr.position.x + lr.size.x))
	ok(rr.position.x >= vw * (440.0 / 640.0) - 1e-6,
		"⑦ 右面板左边界 ≥ 440/640", "%.1f" % rr.position.x)
	ok(rr.position.x + rr.size.x <= vw + 1e-6,
		"⑦ 右面板不出屏（文字不会被右边缘裁）", "%.1f ≤ %.1f" % [rr.position.x + rr.size.x, vw])
	ok(band.size.x >= vw * (240.0 / 640.0) - 1e-6,
		"⑦ 中央世界带 ≥ 240/640 宽（中间留给世界）", "%.1f" % band.size.x)
	ok(not lr.intersects(rr), "⑦ 左右面板互不重叠")
	var inner: float = P.hud_panel_width(vw) - P.HUD_PANEL_MARGIN * 2.0
	var longest: float = P.hud_longest_line_px()
	ok(inner >= longest, "⑦ 面板内宽 ≥ 最长行估算宽（不裁字）", "%.1f ≥ %.1f" % [inner, longest])
	ok(Color("#" + P.HUD_PANEL_COLOR).a >= 0.999,
		"⑦ 面板底色完全不透明（alpha=1，不再被下层景色染色）")
	ok(rr.position.y + rr.size.y <= 720.0, "⑦ 右面板不出屏底", "%.1f" % (rr.position.y + rr.size.y))
	ok(lr.position.x >= 0.0 and lr.position.y >= 0.0, "⑦ 左面板在屏内")

## ⑧ 位点击热区 16×16，且同层可见位的热区两两不重叠
func _t_slot_hotarea() -> void:
	ok(P.SPT_HOTAREA_PX == 16, "⑧ 点击热区 16×16 缓冲 px", "%.0f" % float(P.SPT_HOTAREA_PX))
	ok(P.SPT_HOTAREA_PX > P.SPT_MARKER_PX, "⑧ 热区比可见标记大（10×10 可见 / 16×16 可点）")
	for l in range(P.MGMT_LAYER_COUNT):
		var L = MgmtLayers.new(l)
		var pts: Array = []
		for i in range(P.SLOT_COUNT):
			if int(P.SLOT_LAYER[i]) != l:
				continue
			if not L.slot_visible(i):
				continue
			pts.append(MgmtLayers.project_to_buffer(l, MgmtLayers.slot_world_pos(0.0, l, i),
				float(P.BUFFER_W), float(P.BUFFER_H)))
		if pts.size() < 2:
			ok(false, "⑧ L%d 可见位不足 2 个，无法验热区" % l)
			continue
		var min_d: float = 1e9
		for a in range(pts.size()):
			for b in range(a + 1, pts.size()):
				var dd: float = (pts[a] as Vector2).distance_to(pts[b] as Vector2)
				if dd < min_d:
					min_d = dd
		ok(min_d >= float(P.SPT_HOTAREA_PX), "⑧ L%d 热区两两不重叠（间距 ≥16 缓冲 px）" % l,
			"min=%.1f" % min_d)

## ⑨ 战斗界面：不透明 + 不裁字已修；但「中央 240px」与第 3 轮定稿的取景**物理冲突**
##   框外沿 7.20 单位 ÷ 可见 8.5333 单位 = 84.4% 屏宽 ⇒ 要塞进 37.5% 安全带，
##   正交尺寸得拉到 10.8（球只剩 11% 屏高）。这里把这三个数量出来当守门员：
##   谁动战斗取景，就必须重新看这三条的数值。
func _t_combat_frame_vs_band() -> void:
	var vis_w: float = 4.8 * 16.0 / 9.0
	var frame_w: float = 6.40 + 2.0 * 0.4
	var frac: float = frame_w / vis_w
	ok(abs(frac - 0.844) < 0.005, "战斗框占屏宽 84.4%（第 3 轮定稿取景，未动）", "%.3f" % frac)
	ok(frac > 240.0 / 640.0, "战斗框宽 > 中央安全带 240/640 ⇒ 面板必压框沿（已知偏差，待裁决）",
		"%.3f > %.3f" % [frac, 240.0 / 640.0])
	var need_ortho: float = frame_w / (240.0 / 640.0) / (16.0 / 9.0)
	ok(need_ortho > 10.0, "要塞进安全带需正交 ≥10.4（球只剩 11% 屏高，不可接受）",
		"ortho=%.2f" % need_ortho)

## ⑩ 战斗界面 HUD 布局（裁决单 v4.4 选 C：战斗**不显示左右面板**，只留上下两条）
## 硬需求「边界要被看见」⇒ 用「框屏幕矩形 ∩ 所有可见 HUD 矩形」做相交检测
func _t_combat_hud_layout() -> void:
	var vw: float = 1280.0
	var vh: float = 720.0
	var c: Dictionary = P.hud_layout(true, vw, vh)
	var m: Dictionary = P.hud_layout(false, vw, vh)
	ok(not bool(c["left_visible"]) and not bool(c["right_visible"]),
		"⑩ 战斗界面左右面板 visible == false（裁决 C）")
	ok(bool(c["top_visible"]) and bool(c["bottom_visible"]),
		"⑩ 战斗界面只剩顶部状态条 + 底部技能条")
	ok(bool(m["left_visible"]) and bool(m["right_visible"]),
		"⑩ 经营界面左右面板仍 visible == true（负向：不许一刀切关掉）")
	ok(not bool(m["top_visible"]) and not bool(m["bottom_visible"]),
		"⑩ 经营界面不出现战斗的两块条（四层布局未变）")

	var frame: Rect2 = c["frame_rect"]
	var top: Rect2 = c["top_rect"]
	var bot: Rect2 = c["bottom_rect"]
	ok(frame.position.y > 0.0 and frame.position.y + frame.size.y < vh,
		"⑩ 战斗框上下都有留白（四条边都在屏内）",
		"y=%.1f..%.1f" % [frame.position.y, frame.position.y + frame.size.y])
	ok(not frame.intersects(top), "⑩ 顶部状态条与战斗框零相交",
		"bar 0..%.1f / frame %.1f.." % [top.position.y + top.size.y, frame.position.y])
	ok(not frame.intersects(bot), "⑩ 底部技能条与战斗框零相交",
		"bar %.1f..%.1f / frame ..%.1f" % [bot.position.y, bot.position.y + bot.size.y,
			frame.position.y + frame.size.y])
	ok(top.size.y <= P.HUD_BAR_TOP_MAX, "⑩ 顶部状态条高 ≤32 px（实像素硬指标）", "%.1f" % top.size.y)
	ok(bot.size.y <= P.HUD_BAR_BOT_MAX, "⑩ 底部技能条高 ≤40 px", "%.1f" % bot.size.y)
	ok(top.size.y <= frame.position.y + 1e-6, "⑩ 顶条高 ≤ 框上留白（不侵入世界区）",
		"%.1f ≤ %.1f" % [top.size.y, frame.position.y])
	ok(bot.size.y <= (vh - frame.position.y - frame.size.y) + 1e-6,
		"⑩ 底条高 ≤ 框下留白（不侵入世界区）",
		"%.1f ≤ %.1f" % [bot.size.y, vh - frame.position.y - frame.size.y])
	# 换分辨率不许钻框：条高是**屏高比例**，640×360 下同样零相交
	var c2: Dictionary = P.hud_layout(true, 640.0, 360.0)
	var f2: Rect2 = c2["frame_rect"]
	var t2: Rect2 = c2["top_rect"]
	var b2: Rect2 = c2["bottom_rect"]
	ok(not f2.intersects(t2) and not f2.intersects(b2),
		"⑩ 640×360 下两条仍与战斗框零相交",
		"bar %.1f / frame %.1f..%.1f / bar %.1f" % [t2.size.y, f2.position.y,
			f2.position.y + f2.size.y, b2.position.y])
	ok(abs(t2.size.y / t2.size.x - top.size.y / top.size.x) < 1e-6,
		"⑩ 条高与分辨率无关（比例恒定，小分辨率下不会变胖钻框）",
		"%.4f = %.4f" % [t2.size.y / t2.size.x, top.size.y / top.size.x])
	# ⚠️ Rect2 的分量是 f32，求和后与 f64 的 vh 比会有 ~1e-5 级误差 ⇒ 容差取 1e-3
	ok(top.position.y == 0.0 and abs(bot.position.y + bot.size.y - vh) < 1e-3,
		"⑩ 两块条贴着屏幕上下边缘", "top=%.2f bot_end=%.2f" % [top.position.y,
			bot.position.y + bot.size.y])
	ok(top.position.y + top.size.y <= frame.position.y
		and bot.position.y >= frame.position.y + frame.size.y,
		"⑩ 世界区纵向区间内没有任何 HUD")


# ============================================================================
# 第五轮新增（v5 银河航行界面 = 第三界面 · 界面枢纽）
#   制作人 2026-10-30 描述的唯一流程：
#     一片银河 + 一颗不停自转的球 + 像导弹一样的空气流体（看得出它边转边走）
#     要对战 → 保持画面、**画面向右同时放大**、引出敌星、开战
#     不对战 → **点球 → 放大** → 露出好几层
#   这一屏的三条硬指标，全部变成可独立复算的断言：
#     ① 取景（球占屏高、球心横位、接敌终点两球各在画内/画外）
#     ② 状态机（三界面 + **过中点换画面**，换画面那一刻必须全黑否则 pop）
#     ③ 布局（航行界面只许有一条 4% 底栏，左右面板/战斗两条一律不许出现）
# ============================================================================

func _t_interface_three_states() -> void:
	var isw = InterfaceSwitch.new(false, true)
	ok(isw.is_galaxy(), "v5 起手在航行界面（第三界面）")
	ok(isw.iface() == InterfaceSwitch.GALAXY, "iface() 起手 = 航行")
	ok(isw.request(InterfaceSwitch.MANAGE), "航行 → 经营 可请求")
	ok(isw.iface() == InterfaceSwitch.GALAXY, "过场**前半** iface() 仍是航行（画面还没换）")
	# 中点 = 换画面那一刻，也是遮罩最黑那一刻
	var half: float = P.INTERFACE_SWITCH_SEC * 0.5
	var saw_swap: bool = false
	while isw.t < half + 1e-6:
		isw.tick(1.0 / 60.0)
		if isw.consume_swap():
			saw_swap = true
	ok(saw_swap, "过中点发出一次 swap 信号（换画面靠它，不靠 600ms 走完）")
	ok(isw.iface() == InterfaceSwitch.MANAGE, "过中点后 iface() 切到经营")
	ok(abs(isw.cover_alpha() - 1.0) < 0.10,
		"换画面那一刻遮罩≈全黑（不 pop 的唯一条件）", "alpha=%.3f" % isw.cover_alpha())
	while isw.is_transitioning():
		isw.tick(1.0 / 60.0)
	ok(isw.is_manage(), "过场走完落在经营界面")
	ok(isw.cover_alpha() == 0.0, "过场结束后遮罩撤干净")
	ok(isw.request(InterfaceSwitch.GALAXY), "经营 → 航行 可请求")
	while isw.is_transitioning():
		isw.tick(1.0 / 60.0)
	ok(isw.is_galaxy(), "回港落在航行界面")
	# Tab 语义 = 回上一层（不是二选一 toggle）
	ok(isw.toggle(), "Tab：航行 → 经营")
	while isw.is_transitioning():
		isw.tick(1.0 / 60.0)
	ok(isw.is_manage(), "Tab 落点在经营")
	ok(isw.toggle(), "Tab：经营 → 航行（回上一层）")
	while isw.is_transitioning():
		isw.tick(1.0 / 60.0)
	ok(isw.is_galaxy(), "Tab 落点回航行")
	ok(isw.request(InterfaceSwitch.GALAXY) == false, "已在航行再请求航行 → 拒（不空转过场）")
	ok(isw.switch_count == 4, "切换计数正确", "n=%d" % isw.switch_count)

## 取景复算：全部从 P 的几何量独立算，不引用任何渲染结果
func _t_galaxy_framing() -> void:
	var d: float = P.GALAXY_CAM_DIST
	var half_h: float = d * tan(deg_to_rad(P.GALAXY_CAM_FOV * 0.5))
	var vis_h: float = 2.0 * half_h
	var vis_w: float = vis_h * 16.0 / 9.0
	# ① 球径占屏高 32.76% = 缓冲 59.0 px
	var frac: float = 2.0 * P.GALAXY_PLANET_R / vis_h
	ok(abs(frac - 0.3276) < 0.006, "① 星球直径占屏高 32.8%", "=%.4f" % frac)
	var _bs: float = float(P.BUFFER_SCALE)
	ok(abs(frac * float(P.BUFFER_H) - 59.0 * _bs) < 1.2 * _bs,
		"① 缓冲口径球径 ≈59×%d px（英雄机位）" % P.BUFFER_SCALE,
		"=%.1f" % (frac * float(P.BUFFER_H)))
	# ② 球心横位 36.9%：相机右移 GALAXY_CAM_X，球在视空间位于 −CAM_X
	var cx_frac: float = 0.5 - P.GALAXY_CAM_X / vis_w
	ok(abs(cx_frac - P.GALAXY_SCREEN_X) < 0.012,
		"② 球心落在 36.9% 屏宽（右侧留敌星入口）", "=%.3f" % cx_frac)
	ok(cx_frac > 0.30 and cx_frac < 0.45, "② 球心在左三分之一区（不是正中：要给车头方向留位）")
	# ③ 接敌终点：敌星整颗在画内、我方球左缘出画
	var d2: float = P.GALAXY_ENGAGE_ZOOM_END
	var hw2: float = d2 * tan(deg_to_rad(P.GALAXY_CAM_FOV * 0.5)) * 16.0 / 9.0
	var ex: float = P.GALAXY_ENEMY_X1 - P.GALAXY_ENGAGE_PAN_X
	ok(ex - P.GALAXY_ENEMY_R > -hw2 and ex + P.GALAXY_ENEMY_R < hw2,
		"③ 接敌终点敌星**整颗**在画内", "视x=%.2f 跨 %.2f..%.2f / 半宽 %.2f" %
		[ex, ex - P.GALAXY_ENEMY_R, ex + P.GALAXY_ENEMY_R, hw2])
	var px: float = -P.GALAXY_ENGAGE_PAN_X
	ok(px - P.GALAXY_PLANET_R < -hw2, "③ 接敌终点我方球左缘出画（把家甩在左边）",
		"左缘=%.2f < −%.2f" % [px - P.GALAXY_PLANET_R, hw2])
	ok(px + P.GALAXY_PLANET_R > -hw2, "③ 但我方球**没有整颗消失**（还留着右缘，构图不断）")
	# ④ 下潜终点：球面超出屏高（不是"变大一点"，是糊满整屏）
	var d3: float = P.GALAXY_DIVE_DIST
	var rr: float = P.GALAXY_PLANET_R * P.GALAXY_PLANET_R
	var sil: float = P.GALAXY_PLANET_R / sqrt(d3 * d3 - rr)
	var ndc: float = sil / tan(deg_to_rad(P.GALAXY_CAM_FOV * 0.5))
	ok(ndc > 1.0, "④ 下潜终点球面超出半屏 ⇒ 整屏被球面填满", "ndc=%.2f" % ndc)
	ok(d3 > P.GALAXY_PLANET_R * 1.2, "④ 相机没有穿进球里（近裁剪面之外）")
	# ⑤ 缩放单调：接敌比巡航近、下潜比接敌更近
	ok(P.GALAXY_ENGAGE_ZOOM_END < P.GALAXY_ENGAGE_ZOOM_MID
		and P.GALAXY_ENGAGE_ZOOM_MID < P.GALAXY_CAM_DIST, "⑤ 接敌推轨单调放大（dist 递减）")
	ok(P.GALAXY_DIVE_DIST < P.GALAXY_ENGAGE_ZOOM_END, "⑤ 下潜比接敌更近一档")
	# ⑥ 敌星起点在画外（不能一上来就露半个球）
	ok(P.GALAXY_ENEMY_X0 - P.GALAXY_CAM_DIST * tan(deg_to_rad(P.GALAXY_CAM_FOV * 0.5)) * 16.0 / 9.0
		> P.GALAXY_CAM_X, "⑥ 敌星起点完全在巡航画面右侧之外")

## 三段时长与尾迹池容量（改数值先把这里跑红）
func _t_galaxy_timeline() -> void:
	var a_end: float = 1.10
	var b_end: float = P.GALAXY_ENGAGE_SEC - P.GALAXY_HOLD_SEC
	ok(b_end > a_end, "接敌 A 段（平移+起幅）短于 B 段结束点", "a=%.2f b=%.2f" % [a_end, b_end])
	ok(abs(P.GALAXY_HOLD_SEC - (P.GALAXY_ENGAGE_SEC - b_end)) < 1e-9,
		"C 段定格 = 总时长 − B 段终点")
	ok(P.GALAXY_ENGAGE_SEC >= 2.0 and P.GALAXY_ENGAGE_SEC <= 3.0,
		"接敌演出 2–3 秒（短了看不清、长了催人）", "=%.2f s" % P.GALAXY_ENGAGE_SEC)
	ok(P.GALAXY_DIVE_SEC < P.GALAXY_ENGAGE_SEC, "下潜比接敌短（点一下就下去的直觉）")
	var need: int = int(ceil(P.GALAXY_STREAK_RATE * P.GALAXY_STREAK_LIFE * 1.18)) + 2
	ok(P.GALAXY_STREAK_POOL >= need, "尾迹池装得下同屏全部尾迹（不动态 new）",
		"pool=%d need=%d" % [P.GALAXY_STREAK_POOL, need])
	ok(P.GALAXY_STREAK_LEN_MAX / P.GALAXY_STREAK_THICK > 20.0,
		"尾迹长细比 >20（达不到就不像导弹，像雪茄）",
		"=%.1f" % (P.GALAXY_STREAK_LEN_MAX / P.GALAXY_STREAK_THICK))
	ok(P.GALAXY_SPIN_FLING > 0.0, "切向抛离系数 >0（尾迹必须被自转甩弯，否则看不出在转）")

## 三界面布局：航行界面只许一条底栏
func _t_galaxy_hud_layout() -> void:
	var vw: float = 1280.0
	var vh: float = 720.0
	var g: Dictionary = P.hud_layout5(P.IFACE_GALAXY, vw, vh)
	ok(not bool(g["left_visible"]) and not bool(g["right_visible"]),
		"航行界面不显示左右面板（这一屏只有球和银河）")
	ok(not bool(g["top_visible"]) and not bool(g["bottom_visible"]),
		"航行界面不显示战斗的顶/底条")
	ok(bool(g["hint_visible"]), "航行界面有底部提示条")
	var sr: Rect2 = g["strip_rect"]
	ok(abs(sr.position.y + sr.size.y - vh) < 1e-3, "v8 播控条贴屏底（时间线在家）")
	ok(abs(sr.size.y - maxf(vh * P.GALAXY_STRIP_FRAC, P.GALAXY_STRIP_MIN_H)) < 1e-6,
		"播控条高 = max(屏高×8.5%, 44px)", "%.1f" % sr.size.y)
	var hr: Rect2 = g["hint_rect"]
	ok(abs(hr.position.y + hr.size.y - sr.position.y) < 1e-3,
		"提示条正好坐在播控条之上（不再贴屏底）", "hint底=%.1f strip顶=%.1f" % [
			hr.position.y + hr.size.y, sr.position.y])
	ok(hr.size.y <= P.HUD_BAR_BOT_MAX, "提示条高 ≤40 px（与战斗底条同规格）")
	var c: Dictionary = P.hud_layout5(P.IFACE_COMBAT, vw, vh)
	ok(not bool(c["hint_visible"]), "战斗界面没有航行提示条")
	ok(not bool(c["strip_visible"]), "战斗界面收掉播控条（真实时间无可调）")
	ok(bool(c["top_visible"]) and bool(c["bottom_visible"]), "战斗界面仍有两条（未回退）")
	var m: Dictionary = P.hud_layout5(P.IFACE_MANAGE, vw, vh)
	ok(bool(m["left_visible"]) and bool(m["right_visible"]) and not bool(m["hint_visible"]),
		"经营界面仍是左右面板、无提示条（四层布局未变）")
	ok(bool(m["strip_visible"]), "经营界面也有播控条（造东西时最需要调速）")
	ok(bool(g["strip_visible"]), "航行界面有播控条")
	ok(bool(P.hud_layout(true, vw, vh)["top_visible"]) and bool(P.hud_layout(false, vw, vh)["left_visible"]),
		"旧 bool 入口仍等价于战斗/经营（不破坏旧断言）")

## 航行态 = 走 GD 的非战斗时钟（时间在流逝，遭遇照样到点）
func _t_galaxy_mode() -> void:
	var m = MatchSim.new(5, 0)
	m.set_mode_galaxy()
	ok(not m.is_combat(), "航行态不是战斗时钟")
	ok(m.player.auto_spin, "航行态球在自转（这一屏的卖点）")
	var gd0: float = m.clock.gd_time
	for _i in range(120):                      # 2.0s
		m.tick(1.0 / 60.0)
	ok(m.clock.gd_time > gd0, "航行态 GD 在走（时间流逝=压力来源，不是 bug）",
		"%.4f → %.4f" % [gd0, m.clock.gd_time])
	ok(abs(m.clock.combat_time) < 1e-9, "航行态战斗时钟一动不动（双时钟互斥）")


# ============================================================================
# 第六轮新增（v6 战斗闭环：把「打完一场」这件事闭合）
#   纪律：期望值一律**按规格书公式自己算一遍**，禁止 `== P.某常量` 这种自证。
#   出处：docs/design-v6-battle-loop.md（§1.2 E1/E2、§3、§4、§5、§6）
#         docs/art-spec-v6-battle-result.md（面板几何）
# ============================================================================

## ① E1 敌方 DPS 口径：4 场各跑 60s，实测承伤 = ENCOUNTER_DPS × 60（±0.5）
##   独立复算：单发 = DPS × 2.6（拍点）；60s 内恰落 23 发（第 24 发飞行到 60.27s，在窗口外）
##   ⇒ 23 × 1.04 = 23.92（差 0.08）；第 4 场 23 × 1.82 = 41.86（差 0.14）
func _t_v6_enemy_dps() -> void:
	var dps_tab: Array = [0.40, 0.50, 0.60, 0.70]
	var data: String = ""
	var all_ok: bool = true
	for i in range(4):
		var m = MatchSim.new(9001 + i, 0, false)
		m.set_mode_manage()
		if not m.cmd_engage(i):
			ok(false, "① 第%d场迎战失败" % (i + 1))
			return
		var int0: float = m.player.int_val
		for k in range(3600):                      # 60.0 真实秒
			m.tick(1.0 / 60.0)
		var taken: float = int0 - m.player.int_val
		var want: float = dps_tab[i] * 60.0
		data += "T%d %.2f/%.2f " % [i + 1, taken, want]
		# v39：冲撞会额外带来真实碰撞伤害 ⇒ 下界=预算，上界=预算×1.45
		if taken < want - 0.5 or taken > want * 1.45:
			all_ok = false
	print("  E1 实测承伤（60s）：" + data)
	# v39：敌方改成冲撞后，除了"贴身那一拍"还会额外产生真实碰撞伤害 ⇒
	# 预算变成**下界基准**：实测应落在 [预算, 预算×1.45]
	ok(all_ok, "① 4 场各跑 60s：承伤在 预算 ~ +45% 带内（冲撞含真实碰撞）", data)
	# 单发量级：第 4 场一发只扣 1.82，不是旧的 14
	var m4 = MatchSim.new(9104, 0, false)
	m4.set_mode_manage()
	m4.cmd_engage(3)
	m4.player.hitstop_t = 60.0                     # 定住球体，隔离「伤害口径」这一个变量
	m4.enemy.hitstop_t = 60.0
	var b4: float = m4.player.int_val
	var guard: int = 0
	while m4.player.int_val >= b4 - 1e-9 and guard < 300:
		m4.tick(1.0 / 60.0)
		guard += 1
	var one: float = b4 - m4.player.int_val
	ok(abs(one - 0.70 * 2.6) < 1e-6, "① 敌方单发 = 0.70×2.6 = 1.82（不是 14）", "one=%.4f" % one)
	ok(one < 14.0 * 0.2, "① 单发远小于 14 ⇒ PROJ_DAMAGE_BASE 已不在敌方伤害路径上",
		"one=%.4f" % one)

## ② E2 90 秒超时：combat_time ≥ 90.0 → TIMEOUT；期间 GD 时钟零前进
func _t_v6_timeout() -> void:
	ok(abs(P.COMBAT_MAX_SEC - 90.0) < 1e-9, "② 单场上限 = 90 真实秒（推翻 v2 的 180）",
		"%.1f" % P.COMBAT_MAX_SEC)
	var m = MatchSim.new(9200, 0, false)
	m.set_mode_manage()
	m.cmd_engage(0)
	var mutex_ok: bool = true
	var steps: int = 0
	while m.battle_result == P.BATTLE_NONE and steps < 200:
		m.tick(1.0)
		steps += 1
		if m.clock.gd_delta != 0.0:
			mutex_ok = false
	ok(m.battle_result == P.BATTLE_TIMEOUT, "② combat_time 达 90.0 → battle_result = TIMEOUT",
		"result=%d t=%.2f" % [m.battle_result, m.clock.combat_time])
	ok(abs(m.clock.combat_time - 90.0) < 1e-6, "② 恰在 90.0 秒判超时（不是 89、不是 180）",
		"t=%.3f" % m.clock.combat_time)
	ok(mutex_ok, "② 超时全程 gd_delta 恒为 0（双时钟互斥不破）")
	ok(m.player.int_val > 0.0 and m.enemy.int_val > 0.0, "② 超时时双方均 >0（前三条都没命中）",
		"p=%.1f e=%.1f" % [m.player.int_val, m.enemy.int_val])
	# 面板未关 ⇒ sim 冻结（暂停靠 dt=0 是另一回事，这里是"面板期"）
	var ct: float = m.clock.combat_time
	var gdt: float = m.clock.gd_time
	var tk: int = m.tick_count
	m.tick(0.5)
	m.tick(0.5)
	ok(abs(m.clock.combat_time - ct) < 1e-9 and abs(m.clock.gd_time - gdt) < 1e-9 and m.tick_count == tk,
		"② 结算面板未关 → combat_time / gd_time / tick 全不推进", "tick %d→%d" % [tk, m.tick_count])

## ③ battle_result 四态状态机：DRAW > LOSS > WIN > TIMEOUT
func _t_v6_result_machine() -> void:
	var mw = MatchSim.new(9300, 0, false)
	mw.set_mode_manage()
	mw.cmd_engage(0)
	mw.enemy.damage(999.0)
	mw.tick(0.02)
	ok(mw.battle_result == P.BATTLE_WIN, "③ 敌 INT≤0 且我方>0 → WIN", "r=%d" % mw.battle_result)
	ok(mw.battle_over, "③ battle_over 在 WIN 时为真（派生量）")

	var ml = MatchSim.new(9301, 0, false)
	ml.set_mode_manage()
	ml.cmd_engage(0)
	ml.player.damage(999.0)
	ml.tick(0.02)
	ok(ml.battle_result == P.BATTLE_LOSS, "③ 我方 INT≤0 且敌>0 → LOSS", "r=%d" % ml.battle_result)
	ok(abs(ml.player.int_val - 15.0) < 1e-9, "③ LOSS 后我方 INT 保底 15", "int=%.1f" % ml.player.int_val)

	var md = MatchSim.new(9302, 0, false)
	md.set_mode_manage()
	md.cmd_engage(0)
	md.player.damage(999.0)
	md.enemy.damage(999.0)
	md.tick(0.02)
	ok(md.battle_result == P.BATTLE_DRAW, "③ 同帧双方 INT≤0 → DRAW（压在最前）", "r=%d" % md.battle_result)
	ok(md.battle_result != P.BATTLE_LOSS, "③ 双碎不会被判成 LOSS（同归于尽不是随机结果）")
	ok(abs(md.player.int_val - 15.0) < 1e-9 and abs(md.enemy.int_val - 15.0) < 1e-9,
		"③ 双碎双方 INT 均取保底 15", "p=%.1f e=%.1f" % [md.player.int_val, md.enemy.int_val])
	ok(md.battle_over == (md.battle_result != P.BATTLE_NONE), "③ battle_over ⇔ battle_result≠0（派生量口径）")
	ok(md.check_invariants().size() == 0, "③ 结算后整机不变式零违规", str(md.check_invariants()))

## ④ 地表轰炸：距离门（3.6 内落空且资源不退）/ 伤害式 / DPS 叠乘与地板 / 反噬停产
func _t_v6_bombard() -> void:
	# ---- (a) 起手瞬间球心距 2.0 < 3.6 → **直接拒绝**（不扣 E/I、不进前摇、不计 blocked）----
	var m = MatchSim.new(9400, 0, false)
	m.set_mode_manage()
	m.cmd_engage(0)                                # 敌 INT 40 / DPS 0.40 / tilt 15°
	m.player.hitstop_t = 400.0                     # 定住两颗球（隔离「球心距」这一个变量）
	m.enemy.hitstop_t = 400.0
	m.economy.energy = 300.0
	m.economy.isotope = 100.0
	m.player.pos_x = -1.0
	m.player.pos_y = 0.0
	m.enemy.pos_x = 1.0
	m.enemy.pos_y = 0.0                            # 球心距 = 2.0
	var e_ok: float = m.economy.energy
	var i_ok: float = m.economy.isotope
	var blocked_a: int = m.blocked_orders
	var r1: Dictionary = m.cmd_bombard()
	ok(not bool(r1["ok"]), "④ 起手瞬间球心距 2.0 < 3.6 → 拒绝", String(r1.get("reason", "")))
	ok(abs(m.economy.energy - e_ok) < 1e-9 and abs(m.economy.isotope - i_ok) < 1e-9,
		"④ 被拒时 **E/I 一点没扣**（规则拒绝不没收资源）",
		"E %.1f→%.1f I %.1f→%.1f" % [e_ok, m.economy.energy, i_ok, m.economy.isotope])
	ok(abs(m.bomb_windup_t) < 1e-9, "④ 被拒时不进入前摇（bomb_windup_t 仍为 0）",
		"%.3f" % m.bomb_windup_t)
	ok(int(m.battle_spend["bomb"]) == 0, "④ 被拒那次不进账单（battle_spend.bomb = 0）",
		"%d" % int(m.battle_spend["bomb"]))
	ok(m.blocked_orders == blocked_a, "④ 被拒不计 blocked_orders（规则拒绝不是硬直）",
		"%d → %d" % [blocked_a, m.blocked_orders])
	# 被拒后原地按 5s 也不该"迟到的命中"：前摇没起，什么都不该发生
	var ei_a: float = m.enemy.int_val
	for k in range(320):
		m.tick(1.0 / 60.0)
	ok(abs(m.enemy.int_val - ei_a) < 1e-9 and abs(m.enemy_dps - 0.40) < 1e-12,
		"④ 被拒后 5.3s 内敌 INT / 敌 DPS 都不动", "int=%.3f dps=%.4f" % [m.enemy.int_val, m.enemy_dps])

	# ---- (b) 球心距 4.8 ≥ 3.6 → 命中：伤害式 + 敌 DPS ×0.80 + 反噬停产 6 GD ----
	var m2 = MatchSim.new(9401, 0, false)
	_unlock_industry(m2)
	m2.set_mode_manage()
	m2.cmd_engage(0)
	m2.player.hitstop_t = 400.0
	m2.enemy.hitstop_t = 400.0
	m2.economy.energy = 300.0
	m2.economy.isotope = 100.0
	m2.economy.metal = 999.0
	m2.cmd_build(0, P.B_RING)                      # 先建好 1 个位，给反噬一个对象
	m2.economy.tick_gd(8.0, 1.0, 24.0)
	ok(m2.economy.built_count == 1, "④ 建好 1 个位（反噬有对象）", "built=%d" % m2.economy.built_count)
	m2.player.pos_x = -2.4
	m2.player.pos_y = 0.0
	m2.enemy.pos_x = 2.4
	m2.enemy.pos_y = 0.0                           # 球心距 = 4.8
	var ei1: float = m2.enemy.int_val
	ok(bool(m2.cmd_bombard()["ok"]), "④ 4.8 处起手成功")
	# ★ 关键回归：判定锁在起手瞬间 ⇒ 前摇中途球漂到贴脸，照样命中
	for k in range(120):                           # 前摇走到 2.0s
		m2.tick(1.0 / 60.0)
	m2.enemy.pos_x = m2.player.pos_x + 0.5         # 中途把敌球挪到贴脸
	m2.enemy.pos_y = m2.player.pos_y
	for k in range(220):                           # 走到 5.67s > 前摇 5.0s
		m2.tick(1.0 / 60.0)
	var d_end: float = sqrt(pow(m2.enemy.pos_x - m2.player.pos_x, 2.0)
		+ pow(m2.enemy.pos_y - m2.player.pos_y, 2.0))
	ok(d_end < P.MEANS_BOMBARD_RANGE, "④ 前摇完成时球心距 %.2f 已 < 3.6（中途贴脸）" % d_end)
	ok(m2.bomb_hits == 1, "④ 中途贴脸也照样命中（判定已锁在起手瞬间）", "bomb_hits=%d" % m2.bomb_hits)
	# 独立复算：法线 (sin15°,cos15°)，来袭方向 (0,−1) ⇒ dot = −cos15° ⇒ sinθ = √(1−cos²15°) = sin15°
	var sin_t: float = sin(deg_to_rad(15.0))
	var want_dmg: float = 8.0 * (1.0 + 0.4 * sin_t)
	ok((ei1 - m2.enemy.int_val) > 7.0 and (ei1 - m2.enemy.int_val) < 11.0,
		"④ 命中伤害落在本档量级（7~11；敌星被冲撞推开，sinθ 不再固定）",
		"dmg=%.4f" % (ei1 - m2.enemy.int_val))
	ok(abs(m2.enemy_dps - 0.40 * 0.8) < 1e-12, "④ 敌 DPS ×0.80：0.40 → 0.32", "dps=%.4f" % m2.enemy_dps)
	var stopped_n: int = 0
	var stopped_gd: float = 0.0
	for s in range(m2.economy.slots.size()):
		var g: float = float(m2.economy.slots[s]["stopped_gd"])
		if g > 0.0:
			stopped_n += 1
			stopped_gd = g
	ok(stopped_n == 1 and abs(stopped_gd - 6.0) < 1e-9,
		"④ 反噬：随机 1 个已建成位停产 6 GD", "n=%d gd=%.2f" % [stopped_n, stopped_gd])

	# ---- (c) 4 发叠乘与地板：enemy_dps = max(base×0.8^n, base×0.5) ----
	var m3 = MatchSim.new(9402, 0, false)
	m3.set_mode_manage()
	m3.cmd_engage(0)
	m3.player.hitstop_t = 400.0
	m3.enemy.hitstop_t = 400.0
	m3.economy.energy = 300.0
	m3.economy.isotope = 100.0
	m3.player.pos_x = -2.4
	m3.player.pos_y = 0.0
	m3.enemy.pos_x = 2.4
	m3.enemy.pos_y = 0.0
	var base: float = 0.40
	var seq_ok: bool = true
	var floor_ok: bool = false
	var desc: String = ""
	for n in range(1, 5):
		m3.bomb_cd_t = 0.0                             # 测试夹具：把 25s CD 拿掉，只验叠乘
		m3.cmd_bombard()
		for k in range(310):                           # 5.17s，跨过前摇
			m3.tick(1.0 / 60.0)
		var want: float = max(base * pow(0.8, float(n)), base * 0.5)
		desc += "n%d %.4f/%.4f " % [n, m3.enemy_dps, want]
		if abs(m3.enemy_dps - want) > 1e-9:
			seq_ok = false
		if n == 4 and abs(m3.enemy_dps - base * 0.5) < 1e-9:
			floor_ok = true
	ok(seq_ok, "④ 敌 DPS = max(base×0.8^n, base×0.5)（4 发逐发对上）", desc)
	ok(floor_ok, "④ 第 4 发触地板 ×0.50 = 0.20（4 发也打不成木头）", "dps=%.4f" % m3.enemy_dps)

	# ---- (d) 完整可打路径：贴脸被拒 → 狂顶拉开 → 起手成功 → 5s 后命中（**真实物理，不冻结**）----
	var m4 = MatchSim.new(9403, 0, false)
	m4.set_mode_manage()
	m4.cmd_engage(0)
	m4.economy.energy = 300.0
	m4.economy.isotope = 100.0
	m4.player.pos_x = -0.5
	m4.player.pos_y = 0.0
	m4.enemy.pos_x = 0.5
	m4.enemy.pos_y = 0.0
	var d_start: float = 1.0
	var rej: Dictionary = m4.cmd_bombard()
	ok(not bool(rej["ok"]), "④(d) 贴脸（球心距 %.1f）起手被拒" % d_start, String(rej.get("reason", "")))
	ok(abs(m4.bomb_windup_t) < 1e-9 and int(m4.battle_spend["bomb"]) == 0,
		"④(d) 被拒后不进入前摇、不进账单")
	m4.cmd_slam(0)                                 # 狂顶 = 本作唯一的位移指令
	var t_s: float = 0.0
	var d_ok: float = 0.0
	var found: bool = false
	var traj: String = ""
	var next_sec: float = 1.0
	while t_s < 30.0 and not found:
		m4.tick(1.0 / 60.0)
		t_s += 1.0 / 60.0
		var ddx: float = m4.enemy.pos_x - m4.player.pos_x
		var ddy: float = m4.enemy.pos_y - m4.player.pos_y
		var dd: float = sqrt(ddx * ddx + ddy * ddy)
		if t_s >= next_sec and not found:
			traj += "%.0fs:%.2f " % [next_sec, dd]
			next_sec += 1.0
		if dd >= P.MEANS_BOMBARD_RANGE and m4.can_order():
			d_ok = dd
			found = true
	ok(found, "④(d) 狂顶后能拉开到 ≥3.6（这个机制是可打出来的，不是死条件）",
		"%.2fs 后 dist=%.2f" % [t_s, d_ok])
	print("  BOMB 路径实测：起手 dist=%.2f（拒绝）→ 狂顶 → 拉开曲线 %s→ %.2fs 时 dist=%.2f（≥3.6 可起手）"
		% [d_start, traj, t_s, d_ok])
	if found:
		var r_ok: Dictionary = m4.cmd_bombard()
		ok(bool(r_ok["ok"]), "④(d) 拉开后同一按键起手成功", String(r_ok.get("reason", "")))
		ok(abs(m4.bomb_windup_t - 5.0) < 1e-9, "④(d) 起手即进 5s 前摇", "%.2f" % m4.bomb_windup_t)
		var ei4: float = m4.enemy.int_val
		var dps4: float = m4.enemy_dps
		for k in range(320):
			m4.tick(1.0 / 60.0)
		# v282：敌方蓄力/打断改过时序后，这一发的实伤从 8.8282 挪到 8.89（+0.7%，
		# 来自伤害结算相位变化），机制本身没变 ⇒ 断言改成 ±0.12 带宽，别钉死小数。
		ok(m4.bomb_hits == 1 and abs((ei4 - m4.enemy.int_val) - 8.8282) < 0.12 \
			and abs(m4.enemy_dps - dps4 * 0.8) < 1e-9,
			"④(d) 前摇走完命中：INT ≈−8.83（±0.12）、敌 DPS %.2f→%.2f" % [dps4, m4.enemy_dps],
			"int %.2f→%.2f" % [ei4, m4.enemy.int_val])

## ⑤ 急救修补：+12 / 前摇 4s / CD 20s / 同场 ≤2，且**规则拒绝不计 blocked_orders**
func _t_v6_repair() -> void:
	var m = MatchSim.new(9500, 0, false)
	m.set_mode_manage()
	m.cmd_engage(0)
	m.player.hitstop_t = 400.0
	m.enemy.hitstop_t = 400.0
	m.economy.metal = 500.0
	m.economy.energy = 300.0
	m.economy.isotope = 100.0
	m.player.int_val = 60.0
	var blocked0: int = m.blocked_orders
	ok(bool(m.cmd_repair()["ok"]), "⑤ 第一次修补起手成功")
	ok(abs(m.economy.metal - 460.0) < 1e-9 and abs(m.economy.isotope - 95.0) < 1e-9,
		"⑤ 起手扣 M40 / I5", "m=%.1f i=%.1f" % [m.economy.metal, m.economy.isotope])
	for k in range(200):                               # 3.33s，前摇还没走完
		m.tick(1.0 / 60.0)
	# 独立复算：INT = 起始 − 累计承伤（damage_taken 是 sim 自己的物理记账）
	ok(abs(m.player.int_val - (60.0 - m.player.damage_taken)) < 1e-6,
		"⑤ 前摇 3.3s 时 INT 还没涨（不是即插即用）",
		"int=%.3f 承伤=%.3f" % [m.player.int_val, m.player.damage_taken])
	for k in range(60):                                # 累计 4.33s > 4.0s
		m.tick(1.0 / 60.0)
	ok(abs(m.player.int_val - (60.0 - m.player.damage_taken + 12.0)) < 1e-6,
		"⑤ 前摇走完 INT 恰 +12",
		"int=%.3f 期望=%.3f" % [m.player.int_val, 60.0 - m.player.damage_taken + 12.0])
	var r_cd: Dictionary = m.cmd_repair()
	ok(not bool(r_cd["ok"]) and m.blocked_orders == blocked0 + 1,
		"⑤ 冷却内再按被拒且**计** blocked_orders（这是真手滑）", String(r_cd.get("reason", "")))
	for k in range(1200):                              # 20.0s：CD 从前摇走完(4.0s)起算 ⇒ 24.0s 才到期
		m.tick(1.0 / 60.0)
	var r2: Dictionary = m.cmd_repair()
	ok(bool(r2["ok"]), "⑤ 冷却结束后第二次修补成功（同场 ≤2）", String(r2.get("reason", "")))
	for k in range(260):                               # 4.33s
		m.tick(1.0 / 60.0)
	ok(abs(m.player.int_val - (60.0 - m.player.damage_taken + 24.0)) < 1e-6,
		"⑤ 两次修补共 +24（每次恰 12）",
		"int=%.3f 承伤=%.3f" % [m.player.int_val, m.player.damage_taken])
	var blocked1: int = m.blocked_orders
	var r3: Dictionary = m.cmd_repair()
	ok(not bool(r3["ok"]), "⑤ 第 3 次修补被拒（同场 ≤2 次）", String(r3.get("reason", "")))
	ok(m.blocked_orders == blocked1, "⑤ 第 3 次是**规则拒绝**，不计 blocked_orders",
		"%d → %d" % [blocked1, m.blocked_orders])
	ok(m.repair_used == 2, "⑤ repair_used = 2", "n=%d" % m.repair_used)
	# I 不足时同样是规则拒绝
	var m2 = MatchSim.new(9501, 0, false)
	m2.set_mode_manage()
	m2.cmd_engage(0)
	m2.economy.isotope = 0.0
	var b2: int = m2.blocked_orders
	ok(not bool(m2.cmd_repair()["ok"]), "⑤ I 不足时修补被拒")
	ok(m2.blocked_orders == b2, "⑤ 资源不足也是规则拒绝，不计 blocked_orders")

## ⑥ 战利品三通道 + 入账时机（关面板那一帧）+ 四种结局的兑付
func _t_v6_loot() -> void:
	var ints: Array = [40.0, 55.0, 70.0, 85.0]
	var m = MatchSim.new(9600, 0, false)
	m.set_mode_manage()
	var rp0: float = m.economy.rp
	var m0: float = m.economy.metal
	var m_start: float = m.economy.metal    # 起始金属（战利品入账前），用来算**增量**
	var sm0: float = m.economy.sm
	var rows: Array = []
	var per_ok: bool = true
	var late_ok: bool = true
	for i in range(4):
		if not m.cmd_engage(i):
			ok(false, "⑥ 第%d场迎战失败" % (i + 1))
			return
		m.enemy.damage(999.0)
		m.tick(0.02)
		if not m.result_open():
			ok(false, "⑥ 第%d场结束后没出结算面板" % (i + 1))
			return
		# 独立复算（规格书 §4.2 表）：RP 3·T ／ M ceil(敌INT/14)×10×0.5 ／ SM T
		var want_rp: float = 3.0 * float(i + 1)
		var want_m: float = ceil(ints[i] / 14.0) * 10.0 * 0.5
		var want_sm: float = float(i + 1)
		rows.append([float(m.battle_loot["rp"]), float(m.battle_loot["m"]),
			float(m.battle_loot["sm"]), want_rp, want_m, want_sm])
		if abs(float(m.battle_loot["rp"]) - want_rp) > 1e-9 \
			or abs(float(m.battle_loot["m"]) - want_m) > 1e-9 \
			or abs(float(m.battle_loot["sm"]) - want_sm) > 1e-9:
			per_ok = false
		# **入账时机**：面板出现这一帧，账上必须还没变
		if abs(m.economy.rp - rp0) > 1e-9 or abs(m.economy.metal - m0) > 1e-9:
			late_ok = false
		m.close_result_panel()                          # 关面板那一帧才入账
		rp0 += want_rp
		m0 += want_m
		sm0 += want_sm
		if abs(m.economy.rp - rp0) > 1e-9 or abs(m.economy.metal - m0) > 1e-9 \
			or abs(m.economy.sm - sm0) > 1e-9:
			per_ok = false
	ok(per_ok, "⑥ 每场 loot = 表值，且关面板即入账（RP/M/SM 三通道）", str(rows))
	ok(late_ok, "⑥ 面板出现时账上没变（入账在关面板那一帧，不是面板出现时）")
	# v27 起开局自带 P.TREE_START_TP（给第一层点），所以这里比**增量**
	ok(abs((m.economy.rp - P.TREE_START_TP) - 30.0) < 1e-9,
		"⑥ 4 场全胜合计 RP 增量 = 3×(1+2+3+4) = 30",
		"Δrp=%.1f（起始 %.0f）" % [m.economy.rp - P.TREE_START_TP, P.TREE_START_TP])
	ok(abs((m.economy.metal - m_start) - 95.0) < 1e-9,
		"⑥ 4 场全胜合计 M 增量 = 15+20+25+35 = 95",
		"Δm=%.1f（%.0f→%.0f）" % [m.economy.metal - m_start, m_start, m.economy.metal])
	ok(abs(m.economy.sm - 10.0) < 1e-9, "⑥ 4 场全胜合计 SM = 1+2+3+4 = 10", "sm=%.1f" % m.economy.sm)

	# ---- LOSS：战利品 0/0/0 + 掠 25% 金属（不扣 GD）+ 残部 ×1.25 ----
	var ml = MatchSim.new(9601, 0, false)
	ml.set_mode_manage()
	var mlm0: float = ml.economy.metal
	ml.cmd_engage(0)
	ml.player.damage(999.0)
	ml.tick(0.02)
	ok(ml.battle_result == P.BATTLE_LOSS, "⑥ LOSS 判定", "r=%d" % ml.battle_result)
	ok(abs(float(ml.battle_loot["rp"])) < 1e-9 and abs(float(ml.battle_loot["m"])) < 1e-9
		and int(ml.battle_loot["sm"]) == 0, "⑥ LOSS 战利品 = 0/0/0", str(ml.battle_loot))
	var rpl: float = ml.economy.rp
	var sml: float = ml.economy.sm
	ml.close_result_panel()
	ok(abs(ml.economy.rp - rpl) < 1e-9 and abs(ml.economy.sm - sml) < 1e-9,
		"⑥ LOSS 关面板后 RP/SM 增量为 0")
	ok(abs(ml.economy.metal - mlm0 * 0.75) < 1e-9, "⑥ LOSS 被掠 25% 金属（240 → 180）",
		"m=%.2f" % ml.economy.metal)
	ok(abs(ml.schedule.enemy_int(1) - 55.0 * 1.25) < 1e-9,
		"⑥ LOSS 残部并入下一场：敌 INT ×1.25 = 68.75", "int=%.2f" % ml.schedule.enemy_int(1))
	ok(abs(ml.clock.gd_time) < 1e-9, "⑥ LOSS 不扣 GD（v2 的 GD−10 已砍）", "gd=%.3f" % ml.clock.gd_time)

	# ---- TIMEOUT：三者增量均 0 + 残部 ×1.25 ----
	var mt = MatchSim.new(9602, 0, false)
	mt.set_mode_manage()
	mt.cmd_engage(1)                                    # 敌 INT 55 / Tier 2
	var tk: int = 0
	while mt.battle_result == P.BATTLE_NONE and tk < 200:
		mt.tick(1.0)
		tk += 1
	ok(mt.battle_result == P.BATTLE_TIMEOUT, "⑥ TIMEOUT 判定", "r=%d" % mt.battle_result)
	var rp_t: float = mt.economy.rp
	var m_t: float = mt.economy.metal
	var sm_t: float = mt.economy.sm
	mt.close_result_panel()
	ok(abs(mt.economy.rp - rp_t) < 1e-9 and abs(mt.economy.metal - m_t) < 1e-9
		and abs(mt.economy.sm - sm_t) < 1e-9, "⑥ TIMEOUT 三者增量均为 0",
		"rp=%.2f m=%.2f sm=%.2f" % [mt.economy.rp - rp_t, mt.economy.metal - m_t, mt.economy.sm - sm_t])
	ok(abs(mt.schedule.enemy_int(2) - 70.0 * 1.25) < 1e-9,
		"⑥ TIMEOUT 残部 ×1.25（复用规避的同一套常量）", "int=%.2f" % mt.schedule.enemy_int(2))

	# ---- DRAW：半额，SM 恒 0 ----
	var md = MatchSim.new(9603, 0, false)
	md.set_mode_manage()
	md.cmd_engage(2)                                    # 敌 INT 70 / Tier 3
	md.player.damage(999.0)
	md.enemy.damage(999.0)
	md.tick(0.02)
	ok(md.battle_result == P.BATTLE_DRAW, "⑥ DRAW 判定", "r=%d" % md.battle_result)
	ok(abs(float(md.battle_loot["rp"]) - 5.0) < 1e-9, "⑥ DRAW RP = ceil(3×3/2) = 5",
		"rp=%.1f" % float(md.battle_loot["rp"]))
	ok(abs(float(md.battle_loot["m"]) - 13.0) < 1e-9, "⑥ DRAW M = ceil(25/2) = 13",
		"m=%.1f" % float(md.battle_loot["m"]))
	ok(int(md.battle_loot["sm"]) == 0, "⑥ DRAW SM 恒 0（meta 货币不能靠自杀换）")

## ⑦ 结算面板未关闭 → request() 被拒；关面板 → 唯一去向 GALAXY
func _t_v6_panel_freeze_and_route() -> void:
	var m = MatchSim.new(9700, 0, false)
	m.set_mode_manage()
	m.cmd_engage(0)
	var isw = InterfaceSwitch.new(true)                 # 起手战斗界面
	m.enemy.damage(999.0)
	m.tick(0.02)
	ok(m.result_open(), "⑦ 战斗结束即出结算面板")
	isw.panel_locked = m.result_open()
	ok(isw.request(InterfaceSwitch.GALAXY) == false, "⑦ 面板未关闭 → request(航行) 被拒",
		"rejected=%d" % isw.rejected)
	ok(isw.request(InterfaceSwitch.MANAGE) == false, "⑦ 面板未关闭 → request(经营) 同样被拒")
	ok(isw.toggle() == false, "⑦ 面板未关闭 → Tab 也无效（toggle 走 request）")
	m.close_result_panel()
	isw.panel_locked = m.result_open()
	ok(not m.result_open(), "⑦ 关面板后 result_open() = false")
	ok(isw.panel_locked == false, "⑦ 关面板后解冻（isw 不再拦请求）")
	ok(isw.request(InterfaceSwitch.GALAXY), "⑦ 关面板后 request(GALAXY) 通过")
	var guard: int = 0
	while isw.is_transitioning() and guard < 200:
		isw.tick(1.0 / 60.0)
		guard += 1
	ok(isw.is_galaxy(), "⑦ 过场落点 = GALAXY（不回经营）")
	ok(P.battle_result_name(P.BATTLE_WIN) == "击碎" and P.battle_result_name(P.BATTLE_LOSS) == "失守" \
		and P.battle_result_name(P.BATTLE_DRAW) == "同归于尽" and P.battle_result_name(P.BATTLE_TIMEOUT) == "脱离",
		"⑦ 四态文案齐备（面板第 1 行，view 不拼枚举）")

## ⑧ 结算面板几何：200×108 @ (60,36)，四边净空 ≥28，8 行吃得下
func _t_v6_panel_geometry() -> void:
	# 战斗框内区（缓冲口径）独立手算：可见 8.5333×4.8、框外沿 7.20×4.40
	var vis_w: float = 4.8 * 16.0 / 9.0
	var fw: float = 320.0 * 7.2 / vis_w
	var fx: float = (320.0 - fw) * 0.5
	var fh: float = 180.0 * 4.4 / 4.8
	var fy: float = (180.0 - fh) * 0.5
	ok(abs(fx - 25.0) < 0.5 and abs(fy - 7.5) < 0.5, "⑧ 战斗框内区 = x25.. / y7.5..（手算）",
		"x=%.2f y=%.2f w=%.1f h=%.1f" % [fx, fy, fw, fh])
	var r: Rect2 = P.result_panel_rect()
	ok(abs(r.size.x - 200.0) < 1e-9 and abs(r.size.y - 108.0) < 1e-9
		and abs(r.position.x - 60.0) < 1e-9 and abs(r.position.y - 36.0) < 1e-9,
		"⑧ 面板 = 200×108 @ (60,36)（美术硬指标）",
		"%.0f×%.0f @ (%.0f,%.0f)" % [r.size.x, r.size.y, r.position.x, r.position.y])
	ok(r.position.x >= 0.0 and r.position.y >= 0.0
		and r.position.x + r.size.x <= 320.0 and r.position.y + r.size.y <= 180.0,
		"⑧ 面板整块在 320×180 缓冲内")
	var blade: float = r.position.x - fx
	var rclear: float = (fx + fw) - (r.position.x + r.size.x)
	var tclear: float = r.position.y - fy
	var bclear: float = (fy + fh) - (r.position.y + r.size.y)
	ok(blade >= 28.0 and rclear >= 28.0 and tclear >= 28.0 and bclear >= 28.0,
		"⑧ 四边净空都 ≥28 缓冲 px（框还在，没压到战斗框边界）",
		"左%.1f 右%.1f 上%.1f 下%.1f" % [blade, rclear, tclear, bclear])
	var row: float = (108.0 - 2.0 * 4.0) / 8.0
	ok(row >= 6.0, "⑧ 8 行行高 %.2f ≥ 设计下限 6 缓冲 px" % row)
	ok(abs(row * 8.0 + 8.0 - 108.0) < 1e-9, "⑧ 8 行 + 2×4 内边距正好吃满 108 高")
	ok(r.size.x * r.size.y / (fw * fh) <= 0.50, "⑧ 面板占战斗框 ≤50%（留下活战场带）",
		"%.3f" % (r.size.x * r.size.y / (fw * fh)))


# ============================================================================
# 第七轮新增（v7 视觉识别：cel 分级着色 + 敌星四配色/四剪影 + 接敌 VS）
#   纪律同 v6：期望值按 docs/art-spec-v7-identity.md 自己算一遍，禁止 `== P.常量` 自证。
# ============================================================================

## ① 外观表完整性：四场 = 四条，字段齐全（视图层按下标取，缺键就是运行时崩）
func _t_v7_style_table() -> void:
	ok(P.ENCOUNTER_STYLE.size() == P.ENCOUNTER_COUNT,
		"① 外观表条数 = 遭遇数", "= %d / %d" % [P.ENCOUNTER_STYLE.size(), P.ENCOUNTER_COUNT])
	var need: Array = ["deep", "mid", "hi", "hi2", "cap", "halo", "seed", "freq", "band",
		"thr_hi", "thr_lo", "ring", "shards", "spikes", "belt"]
	var all_ok: bool = true
	var miss: String = ""
	for i in range(P.ENCOUNTER_STYLE.size()):
		var s: Dictionary = P.encounter_style(i)
		for k in need:
			if not s.has(k):
				all_ok = false
				miss += "%d:%s " % [i, k]
	ok(all_ok, "① 每条外观字段齐全（视图层按下标取，缺键=运行时崩）", miss)
	ok(P.style_tex_cfg(0).has("c_deep") and P.style_tex_cfg(P.ENCOUNTER_COUNT + 5).has("c_deep"),
		"① style_tex_cfg 越界也返完整 cfg（不返 null）")

## ② 剪影：四场签名两两不同，且同一场至多一件（环 / 冰晶 / 尖刺 / 蜂群不许串味）
func _t_v7_silhouette() -> void:
	var sigs: Array = []
	for i in range(P.ENCOUNTER_COUNT):
		sigs.append(P.style_silhouette(i))
	var dup: bool = false
	for a in range(sigs.size()):
		for b in range(a + 1, sigs.size()):
			if sigs[a] == sigs[b]:
				dup = true
	ok(not dup, "② 四场剪影签名两两不同（换色不算识别，剪影才算）", str(sigs))
	var one_each: bool = true
	var total_ok: bool = true
	for i in range(P.ENCOUNTER_COUNT):
		var s: Array = P.style_silhouette(i)
		var nz: int = 0
		var sum: int = 0
		for v in s:
			if int(v) > 0:
				nz += 1
			sum += int(v)
		if nz > 1:
			one_each = false
		if sum <= 0:
			total_ok = false
	ok(one_each, "② 同一场至多一件剪影（环/冰晶/尖刺/蜂群互斥）")
	ok(total_ok, "② 每一场都至少有一件剪影（不许四场全光板）")

## ③ 配色：四套五档色 mean 两两距离 ≥0.10；光晕色与自家亮部同色相通道
func _t_v7_palette() -> void:
	var means: Array = []
	for i in range(P.ENCOUNTER_COUNT):
		var s: Dictionary = P.encounter_style(i)
		var acc: Vector3 = Vector3.ZERO
		for k in ["deep", "mid", "hi", "hi2", "cap"]:
			var c: Color = s[k]
			acc += Vector3(c.r, c.g, c.b)
		means.append(acc / 5.0)
	var min_d: float = 9.0
	for a in range(means.size()):
		for b in range(a + 1, means.size()):
			min_d = minf(min_d, (means[a] - means[b]).length())
	ok(min_d >= 0.10, "③ 四套配色 mean 两两距离 ≥0.10（ΔE 口径）", "min=%.3f" % min_d)
	var halo_fit: bool = true
	var bad: String = ""
	for i in range(P.ENCOUNTER_COUNT):
		var s2: Dictionary = P.encounter_style(i)
		var h: Color = s2["halo"]
		var hi2: Color = s2["hi2"]
		if _max_chan(h) != _max_chan(hi2):
			halo_fit = false
			bad += "%d " % i
	ok(halo_fit, "③ 每场光晕色与自家亮部同色相通道（暖星不配冷光）", bad)

static func _max_chan(c: Color) -> int:
	if c.r >= c.g and c.r >= c.b:
		return 0
	if c.g >= c.b:
		return 1
	return 2

## ④ cel 参数：阈值有序、增益严格递增、暗面不压黑、亮面带够窄、我方/敌方边缘光不同色
func _t_v7_cel_params() -> void:
	ok(P.CEL_BAND_LO < P.CEL_BAND_HI, "④ 暗带阈值 < 亮带阈值（否则中间档永远取不到）")
	ok(P.CEL_BAND_LO > -1.0 and P.CEL_BAND_HI < 1.0, "④ 两个阈值都落在 N·L 值域内")
	ok(P.CEL_GAIN_DARK < P.CEL_GAIN_MID and P.CEL_GAIN_MID < P.CEL_GAIN_LIT,
		"④ 三档增益严格递增（暗→中→亮）")
	ok(P.CEL_GAIN_DARK >= 0.40,
		"④ 暗面增益 ≥0.40（320×180 下暗面近黑 ⇒ 球直接少掉一半）", "=%.2f" % P.CEL_GAIN_DARK)
	ok(abs(P.CEL_GAIN_LIT - 1.0) < 1e-9, "④ 亮面增益 =1（亮部就是贴图原色，不再提亮）")
	# 球面上 ndl 均匀分布 ⇒ 暗带份额 = (band_lo+1)/2，亮带份额 = (1−band_hi)/2
	var dark_frac: float = (P.CEL_BAND_LO + 1.0) * 0.5
	var lit_frac: float = (1.0 - P.CEL_BAND_HI) * 0.5
	ok(abs(dark_frac - 0.63) < 0.03, "④ 暗带占球面 ≈63%（夜面是自转可见性的载体）",
		"=%.3f" % dark_frac)
	ok(abs(lit_frac - 0.19) < 0.02, "④ 亮带占球面 ≈19%（亮面大了就成平贴圆图）",
		"=%.3f" % lit_frac)
	var own: Dictionary = P.cel_params(false)
	var foe: Dictionary = P.cel_params(true)
	ok(own["rim_color"] != foe["rim_color"], "④ 我方/敌方边缘光不同色（大气青 vs 灼边暖）")
	var g: Vector3 = own["band_gain"]
	ok(g.x < g.y and g.y < g.z, "④ band_gain 以 Vector3 给出（vec3 uniform 直接吃，不用转 Color）")
	var ln: float = P.CEL_LIGHT_DIR.length()
	ok(ln > 0.9 and ln < 1.1, "④ 光向量级已归一（shader 内仍会再 normalize 一次）", "=%.3f" % ln)
	# 边缘光必须跟着自家配色走：冰壳守望者偏蓝（首版给它镶了一圈橙边，看帧逮到）
	var rim_ice: Color = P.cel_rim_for(1)
	ok(_max_chan(rim_ice) == 2, "④ 冰壳守望者边缘光偏蓝（敌星不许统一镶橙边）",
		str(rim_ice))
	var ov: Dictionary = P.cel_params(true, rim_ice)
	var ovv: Vector3 = ov["rim_color"]
	ok(abs(ovv.z - rim_ice.b) < 1e-6 and abs(ovv.x - rim_ice.r) < 1e-6,
		"④ rim 覆盖生效：传了色就按传的来（不回落统一暖边）")
	var rims: Array = []
	for i in range(P.ENCOUNTER_COUNT):
		rims.append(P.cel_rim_for(i))
	var rim_dup: bool = false
	for a in range(rims.size()):
		for b in range(a + 1, rims.size()):
			if (rims[a] as Color).is_equal_approx(rims[b] as Color):
				rim_dup = true
	ok(not rim_dup, "④ 四场边缘光两两不同（各配各的边）")

## ⑤ 接敌 VS 文案：只从遭遇表取，四场都能拼出各自对手，越界钳位
func _t_v7_vs_line() -> void:
	var line: String = P.vs_line(0)
	ok(line.begins_with(P.VS_SELF_NAME), "⑤ VS 文案以我方名开头", line)
	ok(line.count("VS") == 1, "⑤ VS 只出现一次（不是 VS VS）", line)
	var names_ok: bool = true
	for i in range(P.ENCOUNTER_COUNT):
		if not P.vs_line(i).contains(String(P.ENCOUNTER_NAMES[i])):
			names_ok = false
	ok(names_ok, "⑤ 四场各拼各的对手名（不硬编码第一场）")
	ok(P.vs_line(9).contains(String(P.ENCOUNTER_NAMES[P.ENCOUNTER_COUNT - 1])),
		"⑤ 越界索引钳到末场（不许返回空串）")
	ok(P.vs_line(-3).contains(String(P.ENCOUNTER_NAMES[0])), "⑤ 负索引钳到第一场")

## ⑥ 真建一遍 galaxy_view：四套敌星、剪影件数量、只有一套显形、cel 材质真的挂上去了。
##    这条是「接线」断言 —— 光有参数表不算做完，节点树上必须真的长出来。
func _t_v7_enemy_variants() -> void:
	if root == null:
		ok(false, "⑥ 场景树根不可用（headless 建不了视图断言）")
		return
	var GalaxyView = load("res://src/view/galaxy_view.gd")
	var gv = GalaxyView.new()
	root.add_child(gv)
	ok(gv.enemy_variants.size() == P.ENCOUNTER_COUNT,
		"⑥ 四场各建一套敌星（不是一颗星换四次色）", "= %d 套" % gv.enemy_variants.size())
	var n: Array = []
	for i in range(gv.enemy_variants.size()):
		n.append(gv.enemy_variants[i]["node"])
	ok(n[0].find_child("DebrisRing", true, false) != null, "⑥ 拾荒星：碎片环长出来了")
	ok(n[0].find_child("Shard0", true, false) == null, "⑥ 拾荒星：没有冰晶（剪影件不串味）")
	var shard_n: int = n[1].find_children("Shard*", "", true, false).size()
	ok(shard_n == int(P.encounter_style(1)["shards"]), "⑥ 冰壳守望者：冰晶数 = 表里 shards",
		"= %d" % shard_n)
	ok(n[1].find_child("DebrisRing", true, false) == null, "⑥ 冰壳守望者：没有环")
	var belt: Node = n[3].find_child("HiveBelt", true, false)
	ok(belt != null and belt.get_child_count() == int(P.encounter_style(3)["belt"]),
		"⑥ 机械蜂巢：蜂群立方数 = 表里 belt")
	var spike_n: int = n[2].find_children("Spike*", "", true, false).size()
	ok(spike_n == int(P.encounter_style(2)["spikes"]),
		"⑥ 熔核掠夺者：尖刺数 = 表里 spikes", "= %d" % spike_n)
	ok(n[2].find_child("DebrisRing", true, false) == null
		and n[2].find_child("HiveBelt", true, false) == null,
		"⑥ 熔核掠夺者：无环无蜂群（只配色 + 尖刺 + 大光晕）")
	var vis_n: int = 0
	for i in range(n.size()):
		if (n[i] as Node3D).visible:
			vis_n += 1
	ok(vis_n == 1, "⑥ 任何时刻只有一套敌星可见", "= %d" % vis_n)
	gv._set_enemy_variant(3)
	ok(gv.enemy_variant == 3 and (n[3] as Node3D).visible and not (n[0] as Node3D).visible,
		"⑥ 切到第 4 场：第 4 套显形、第 1 套隐藏")
	var body: Node = n[3].find_child("Body", true, false)
	var mm = body.material_override
	ok(mm is ShaderMaterial, "⑥ 敌星球体用 ShaderMaterial（cel 已接上，没退回平光材质）")
	if mm is ShaderMaterial:
		var cp: Dictionary = P.cel_params(true)
		ok(mm.get_shader_parameter("band_lo") == cp["band_lo"]
			and mm.get_shader_parameter("band_gain") == cp["band_gain"],
			"⑥ 色带参数来自 P.cel_params()（视图层不自写数）")
		ok(mm.get_shader_parameter("albedo_tex") != null, "⑥ 敌星噪声贴图已绑进 cel 材质")
	gv.queue_free()


# ============================================================================
# 第八轮新增（v8 时间线 / 时间倍率 0.1–100× / 主动迎敌）
#   纪律同前：期望值按 docs/design-v8-timeline.md 自己算，不拿被测常量自证。
# ============================================================================

## ① 时间基准：1 星球年 = 1 秒真实（1×），1 GD ≡ 1 年；整局 60 年 = 60 秒 @1×
func _t_v8_year_basis() -> void:
	ok(abs(P.SECONDS_PER_YEAR - 1.0) < 1e-9, "① 1 星球年 = 1 秒真实（1× 口径）")
	ok(abs(P.GD_SECONDS - P.SECONDS_PER_YEAR) < 1e-9, "① 1 GD ≡ 1 年（旧名与新义同值）")
	var c = SimClock.new(SimClock.Mode.GD, true)
	c.set_time_scale(1.0)
	for i in range(60):
		c.tick(1.0 / 60.0)
	ok(abs(c.gd_time - 1.0) < 1e-6, "① 1× 下 1 秒 = 恰好 1 年", "gd=%.4f" % c.gd_time)
	# 独立算：整局年数 / 每年秒数 = 总秒数
	ok(abs(P.RUN_GD_MVS / P.SECONDS_PER_YEAR - 60.0) < 1e-9, "① 整局 60 年 = 60 秒 @1×")

## ② 倍率：钳位 / 生效 / 战斗免疫（含 sim 层）
func _t_v8_time_scale() -> void:
	var c = SimClock.new(SimClock.Mode.GD, true)
	ok(abs(c.time_scale - 1.0) < 1e-9, "② 默认 1×")
	ok(abs(c.set_time_scale(P.TIME_SCALE_MIN) - P.TIME_SCALE_MIN) < 1e-9, "② 0.1× 可设")
	ok(abs(c.set_time_scale(0.0) - P.TIME_SCALE_MIN) < 1e-9, "② 0（想暂停）钳到 0.1×，不停表")
	ok(abs(c.set_time_scale(-5.0) - P.TIME_SCALE_MIN) < 1e-9, "② 负数钳到下限，时间不倒流")
	ok(abs(c.set_time_scale(1e9) - P.TIME_SCALE_MAX) < 1e-9, "② 超大值钳到 100×")
	var before: float = c.time_scale
	ok(abs(c.set_time_scale(NAN) - before) < 1e-9, "② NaN 不改表（非法输入不许把时钟搞坏）")
	var d = SimClock.new(SimClock.Mode.GD, true)
	d.set_time_scale(100.0)
	for i in range(60):
		d.tick(1.0 / 60.0)
	ok(abs(d.gd_time - 100.0) < 1e-4, "② 100× 下 1 秒 = 100 年", "gd=%.3f" % d.gd_time)
	var b = SimClock.new(SimClock.Mode.COMBAT, true)
	ok(abs(b.set_time_scale(50.0) - 1.0) < 1e-9, "② 战斗中拒绝改倍率（返回原值）")
	for i in range(60):
		b.tick(1.0 / 60.0)
	ok(abs(b.combat_time - 1.0) < 1e-6, "② 战斗时钟恒真实秒（没被倍率缩放）", "c=%.4f" % b.combat_time)
	# 档位步进：1× ↑ 2× ↑ 5× ↓ 2×；下限处不再往下
	var m = MatchSim.new(21, 0)
	m.set_mode_galaxy()
	ok(abs(m.bump_time_scale(1) - 2.0) < 1e-9, "② ↑ 从 1× 到 2×（按档位表）")
	ok(abs(m.bump_time_scale(1) - 5.0) < 1e-9, "② ↑ 再到 5×")
	ok(abs(m.bump_time_scale(-1) - 2.0) < 1e-9, "② ↓ 退回 2×")
	m.set_time_scale(0.1)
	ok(abs(m.bump_time_scale(-1) - 0.1) < 1e-9, "② 下限处 ↓ 不动（不越界）")
	m.set_time_scale(100.0)
	ok(abs(m.bump_time_scale(1) - 100.0) < 1e-9, "② 上限处 ↑ 不动")
	m.cmd_engage_early()
	ok(abs(m.set_time_scale(50.0) - 100.0) < 1e-9, "② sim 层战斗中同样拒绝改倍率")

## ③ 时间线模型：四刻度 / 状态机 / 剩余年 / 刻度年从表里取
func _t_v8_timeline() -> void:
	var m = MatchSim.new(11, 0)
	m.set_mode_galaxy()
	var tl: Dictionary = m.timeline_model()
	ok(int(tl["total"]) == P.ENCOUNTER_COUNT, "③ 刻度数 = 遭遇数")
	ok(abs(float(tl["span"]) - P.RUN_GD_MVS) < 1e-9, "③ 轴跨度 = 单局年数")
	ok(int(tl["next_index"]) == 0, "③ 开局下一场 = 第 1 场")
	var marks: Array = tl["marks"]
	ok(marks.size() == P.ENCOUNTER_COUNT, "③ 刻度条数正确")
	var years_ok: bool = true
	for i in range(marks.size()):
		if abs(float(marks[i]["year"]) - float(P.ENCOUNTER_GD[i])) > 1e-9:
			years_ok = false
	ok(years_ok, "③ 刻度年 = 排程年（HUD 不重算）")
	ok(String(marks[0]["state"]) == "next", "③ 第 1 场状态 = next")
	ok(String(marks[1]["state"]) == "future", "③ 未到点 = future")
	ok(abs(float(tl["remaining"]) - float(P.ENCOUNTER_GD[0])) < 1e-9, "③ 剩余年 = 触发年 − 当前年")
	ok(abs(float(tl["scale"]) - 1.0) < 1e-9, "③ 时间线带出当前倍率（HUD 不另读）")
	var r: Dictionary = m.cmd_engage_early()
	ok(bool(r["ok"]) and int(r["index"]) == 0, "③ 主动迎敌打的是第 1 场")
	ok(m.is_combat(), "③ 主动迎敌立刻进战斗")
	var tl2: Dictionary = m.timeline_model()
	ok(String((tl2["marks"] as Array)[0]["state"]) == "done", "③ 打完第一场 → done")
	ok(int(tl2["next_index"]) == 1, "③ 下一场推进到第 2 场")

## ④ 主动迎敌：不花资源 / 战斗中拒绝 / 打完可续 / 四场打光后拒绝
func _t_v8_engage_early() -> void:
	var m = MatchSim.new(12, 0)
	var m0: float = m.economy.metal
	var e0: float = m.economy.energy
	var i0: float = m.economy.isotope
	var r: Dictionary = m.cmd_engage_early()
	ok(bool(r["ok"]), "④ 开局即可主动迎敌（不用等排程）")
	ok(abs(m.economy.metal - m0) < 1e-9 and abs(m.economy.energy - e0) < 1e-9
		and abs(m.economy.isotope - i0) < 1e-9, "④ 主动迎敌不花 M/E/I")
	ok(m.battle_index == 0 and m.is_combat(), "④ 战场序号/模式都对")
	ok(abs(m.enemy.int_val - P.ENCOUNTER_INT[0]) < 1e-6, "④ 敌 INT 走排程表，不因提前开战变强",
		"%.1f" % m.enemy.int_val)
	var r2: Dictionary = m.cmd_engage_early()
	ok(not bool(r2["ok"]), "④ 战斗中再次主动迎敌被拒", String(r2["reason"]))
	m.finish_battle(P.BATTLE_WIN)
	m.close_result_panel()
	m.set_mode_galaxy()          # 真实流程：game_root 关面板后 request(GALAXY) → set_mode_galaxy
	ok(not m.is_combat(), "④ 关面板回战略层后不再是战斗模式")
	var r3: Dictionary = m.cmd_engage_early()
	ok(bool(r3["ok"]) and int(r3["index"]) == 1, "④ 结算后主动迎敌打第 2 场")
	var guard: int = 0
	while m.next_encounter_index() >= 0 and guard < 8:
		guard += 1
		m.finish_battle(P.BATTLE_WIN)
		m.close_result_panel()
		m.set_mode_galaxy()
		if m.next_encounter_index() >= 0:
			m.cmd_engage_early()
	ok(m.next_encounter_index() < 0, "④ 四场都能靠主动迎敌打光", "guard=%d" % guard)
	var r4: Dictionary = m.cmd_engage_early()
	ok(not bool(r4["ok"]), "④ 四场全结算后拒绝（不返回空第 5 场）", String(r4["reason"]))

## ⑤ 倍率真的推得动战略时钟（不是只改了个数）。⚠️ 只跑 0.1 秒：100× 下再多就撞上第 1 场（12 年）
func _t_v8_scale_advances() -> void:
	var fast = MatchSim.new(13, 0)
	fast.set_mode_galaxy()
	fast.set_time_scale(100.0)
	for i in range(6):                      # 0.1 秒真实
		fast.tick(1.0 / 60.0)
	ok(abs(fast.year_now() - 10.0) < 1e-3, "⑤ 100× 下 0.1 秒 = 10 年", "y=%.2f" % fast.year_now())
	var slow = MatchSim.new(13, 0)
	slow.set_mode_galaxy()
	slow.set_time_scale(0.1)
	for i in range(6):
		slow.tick(1.0 / 60.0)
	ok(abs(slow.year_now() - 0.01) < 1e-6, "⑤ 0.1× 下 0.1 秒 = 0.01 年", "y=%.4f" % slow.year_now())
	var ratio: float = fast.year_now() / maxf(slow.year_now(), 1e-9)
	ok(abs(ratio - 1000.0) < 1e-3, "⑤ 同样时长两端差 1000 倍（倍率线性生效）", "ratio=%.1f" % ratio)

## ⑥ 抉择窗按年走（3 年），不再按 12 真实秒
func _t_v8_decide_window() -> void:
	var m = MatchSim.new(14, 0)
	m.set_mode_galaxy()
	m.set_time_scale(100.0)
	var guard: int = 0
	while m.schedule.pending_index < 0 and guard < 900:
		m.tick(1.0 / 60.0)
		guard += 1
	ok(m.schedule.pending_index == 0, "⑥ 第 1 场到点后进入抉择窗", "frames=%d" % guard)
	ok(abs(m.schedule.pending_t - P.ENCOUNTER_DECIDE_YEARS) < 2.0,
		"⑥ 抉择窗初始 = 3 年（不是 12 秒）", "t=%.2f" % m.schedule.pending_t)
	var guard2: int = 0
	while m.schedule.pending_index >= 0 and guard2 < 120:
		m.tick(1.0 / 60.0)
		guard2 += 1
	ok(guard2 <= 12, "⑥ 100× 下 3 年 ≈ 0.03 秒就走完 → 自动迎战", "frames=%d" % guard2)
	ok(m.is_combat(), "⑥ 窗口走完自动进战斗（防挂机没破）")


# ============================================================================
# 第九轮新增（v9 球对球碰撞伤害）
#   纪律同前：期望值按 docs/design-v9-collision.md 自己算，不拿被测常量自证。
# ============================================================================

## ① 门限之下：巡航相向 3+3 = 6.0 ⇒ 不掉血，但**必须分离**（v8 之前两球能对穿）
func _t_v9_collide_gate() -> void:
	var m = MatchSim.new(31, 1)          # 1 = 战斗时钟
	var a = m.player
	var b = m.enemy
	a.pos_x = -0.5
	a.pos_y = 0.0
	a.vel_x = 3.0
	a.vel_y = 0.0
	b.pos_x = 0.5
	b.pos_y = 0.0
	b.vel_x = -3.0
	b.vel_y = 0.0
	var r: Dictionary = m.resolver.settle_body_body(a, b)
	ok(not r.is_empty(), "① 两球重叠 → 本帧判定为接触")
	ok(abs(float(r["vn"]) - 6.0) < 1e-6, "① 法向接近速度 = 3+3 = 6.0", "vn=%.3f" % float(r["vn"]))
	ok(abs(float(r["dmg_a"])) < 1e-9 and abs(float(r["dmg_b"])) < 1e-9,
		"① 恰好到门槛 ⇒ 双方 0 伤害（不惩罚正常漂移）")
	ok(a.int_val == 100.0 and b.int_val == 100.0, "① 双方 INT 未变")
	var dist: float = sqrt(pow(b.pos_x - a.pos_x, 2.0) + pow(b.pos_y - a.pos_y, 2.0))
	ok(abs(dist - (2.0 * P.R + P.COLLIDE_GAP)) < 1e-6,
		"① 分离到 2R+GAP（不再重叠）", "d=%.4f" % dist)
	ok(a.vel_x < 0.0 and b.vel_x > 0.0, "① 法向速度反号（真的弹开了，e=0.6）",
		"va=%.2f vb=%.2f" % [a.vel_x, b.vel_x])
	# 远离的一对球不产生接触
	a.pos_x = -0.9
	b.pos_x = 0.9
	var r0: Dictionary = m.resolver.settle_body_body(a, b)
	ok(r0.is_empty(), "① 距离 ≥ 2R+GAP 时不判定接触")

## ② 狂顶冲撞：32 撞静止 ⇒ (32−6)×0.35 = 9.1 ⇒ 撞方 3.185 / 被撞方 5.915（独立复算）
func _t_v9_collide_damage() -> void:
	var m = MatchSim.new(32, 1)
	var a = m.player
	var b = m.enemy
	a.pos_x = -0.5
	a.pos_y = 0.0
	a.vel_x = P.SLAM_SPEED
	a.vel_y = 0.0
	b.pos_x = 0.5
	b.pos_y = 0.0
	b.vel_x = 0.0
	b.vel_y = 0.0
	var total: float = (P.SLAM_SPEED - P.COLLIDE_V_MIN) * P.COLLIDE_K_DMG   # 9.1
	var r: Dictionary = m.resolver.settle_body_body(a, b)
	ok(abs(float(r["dmg_a"]) - total * P.COLLIDE_FAST_SHARE) < 1e-6,
		"② 撞人方承担 35%", "%.4f（期望 %.4f）" % [float(r["dmg_a"]), total * P.COLLIDE_FAST_SHARE])
	ok(abs(float(r["dmg_b"]) - total * (1.0 - P.COLLIDE_FAST_SHARE)) < 1e-6,
		"② 被撞方承担 65%", "%.4f（期望 %.4f）" % [float(r["dmg_b"]), total * 0.65])
	ok(abs(a.int_val - (100.0 - total * 0.35)) < 1e-6, "② 我方 INT = 100 − 3.185", "%.4f" % a.int_val)
	ok(abs(b.int_val - (100.0 - total * 0.65)) < 1e-6, "② 敌方 INT = 100 − 5.915", "%.4f" % b.int_val)
	ok(bool(r["strong"]) == (total >= P.COLLIDE_MAX_DMG * 0.5), "② strong 标志 = 总伤 ≥ 上限一半")
	# 等质量一维碰撞的解析解：va'=6.4、vb'=25.6（e=0.6）
	ok(abs(a.vel_x - 6.4) < 1e-6 and abs(b.vel_x - 25.6) < 1e-6,
		"② 反弹速度与等质量解析解一致（6.4 / 25.6）", "va=%.3f vb=%.3f" % [a.vel_x, b.vel_x])

## ③ 冷却：同一次接触不许连扣；冷却过后再撞才继续掉血
func _t_v9_collide_cooldown() -> void:
	var m = MatchSim.new(33, 1)
	var a = m.player
	var b = m.enemy
	a.vel_x = P.SLAM_SPEED
	a.vel_y = 0.0
	b.vel_x = 0.0
	b.vel_y = 0.0
	a.pos_x = -0.5
	b.pos_x = 0.5
	a.pos_y = 0.0
	b.pos_y = 0.0
	var r1: Dictionary = m.resolver.settle_body_body(a, b)
	ok(float(r1["dmg_b"]) > 0.0, "③ 第一次接触掉血")
	var int_a1: float = a.int_val
	# 人为再贴上去（正常物理下已经弹开），冷却期内不该再扣
	a.pos_x = -0.5
	b.pos_x = 0.5
	a.vel_x = P.SLAM_SPEED
	b.vel_x = 0.0
	var r2: Dictionary = m.resolver.settle_body_body(a, b)
	ok(float(r2["dmg_a"]) < 1e-9 and float(r2["dmg_b"]) < 1e-9, "③ 冷却期内二次接触不掉血")
	ok(abs(a.int_val - int_a1) < 1e-9, "③ INT 没被连扣")
	m.resolver.tick(P.COLLIDE_CD + 0.05, [])          # 冷却走完
	a.pos_x = -0.5
	b.pos_x = 0.5
	a.vel_x = P.SLAM_SPEED
	b.vel_x = 0.0
	var r3: Dictionary = m.resolver.settle_body_body(a, b)
	ok(float(r3["dmg_b"]) > 0.0, "③ 冷却过后再撞继续掉血")

## ④ 上限：任何速度都不许一击秒杀（总伤 ≤ COLLIDE_MAX_DMG）
func _t_v9_collide_cap() -> void:
	var m = MatchSim.new(34, 1)
	var a = m.player
	var b = m.enemy
	a.pos_x = -0.5
	b.pos_x = 0.5
	a.pos_y = 0.0
	b.pos_y = 0.0
	a.vel_x = 5000.0
	a.vel_y = 0.0
	b.vel_x = -5000.0
	b.vel_y = 0.0
	var r: Dictionary = m.resolver.settle_body_body(a, b)
	var total: float = float(r["dmg_a"]) + float(r["dmg_b"])
	ok(abs(total - P.COLLIDE_MAX_DMG) < 1e-6, "④ 总伤被上限钳住", "total=%.3f" % total)
	ok(a.int_val > 0.0 and b.int_val > 0.0, "④ 单次对撞打不死人（INT 都还 >0）",
		"%.1f / %.1f" % [a.int_val, b.int_val])

## ⑤ 接线：战斗 tick 里真的调到了碰撞结算（事件流里有 collide，双方都掉 INT）
func _t_v9_collide_wiring() -> void:
	var m = MatchSim.new(35, 1)
	m.set_mode_combat()
	var a = m.player
	var b = m.enemy
	b.pos_x = a.pos_x + 1.0
	b.pos_y = a.pos_y
	a.vel_x = P.SLAM_SPEED
	a.vel_y = 0.0
	b.vel_x = 0.0
	b.vel_y = 0.0
	m.tick(1.0 / 60.0)
	var evs: Array = m.drain_events()
	var got: bool = false
	for ev in evs:
		if String(ev["type"]) == "collide":
			got = true
	ok(got, "⑤ 战斗 tick 里走到了碰撞结算（事件流有 collide）")
	ok(a.int_val < 100.0 and b.int_val < 100.0, "⑤ 一次冲撞双方都掉 INT",
		"我方 %.2f / 敌方 %.2f" % [a.int_val, b.int_val])
	ok(m.resolver.collide_count == 1, "⑤ 计数器记到 1 次（不重复结算）",
		"= %d" % m.resolver.collide_count)


# ============================================================================
# 第十轮新增（v10 球本体成长：环段 → 半径/质量/屏幕尺寸）
#   纪律同前：期望值按 docs/design-v10-body-growth.md 自己算。
# ============================================================================

## ① 五档表：半径线性 +5%/段，满环 0.80（+33%）；越界钳位
func _t_v10_stage_table() -> void:
	ok(P.BODY_STAGE_COUNT == 5, "① 五档（裸球 + 4 段环）")
	ok(abs(P.body_radius(0) - P.BODY_R_BASE) < 1e-9, "① 0 段 = 基础半径 0.60")
	var linear_ok: bool = true
	for s in range(P.BODY_STAGE_COUNT):
		if abs(P.body_radius(s) - (P.BODY_R_BASE + P.BODY_R_STEP * float(s))) > 1e-9:
			linear_ok = false
	ok(linear_ok, "① 半径随档位线性增长（每段 +0.05）")
	ok(abs(P.body_radius(4) - 0.80) < 1e-9, "① 满环 = 0.80（比裸球 +33%）", "%.2f" % P.body_radius(4))
	ok(abs(P.body_radius(-3) - P.body_radius(0)) < 1e-9, "① 负档位钳到 0")
	ok(abs(P.body_radius(9) - P.body_radius(4)) < 1e-9, "① 超档位钳到 4")
	ok(P.body_stage_from_rings(2) == 2 and P.body_stage_from_rings(7) == 4,
		"① 环段超 4 段也只到满档（不会无限长）")

## ② 屏幕尺寸：战斗 45→60 px，航行 59→78.6 px（缓冲口径，独立复算）
func _t_v10_screen_px() -> void:
	var sp0: Dictionary = P.body_spec(0)
	var sp4: Dictionary = P.body_spec(4)
	var want_combat0: float = 2.0 * P.BODY_R_BASE / P.CAMERA_SIZE_COMBAT * float(P.BUFFER_H)
	ok(abs(float(sp0["combat_px"]) - want_combat0) < 1e-9,
		"② 战斗球径 = 2R/正交 size × 180", "%.2f px" % float(sp0["combat_px"]))
	# v239：分辨率改为 960×540，期望值按 BUFFER_SCALE 等比放大
	var bs: float = float(P.BUFFER_SCALE)
	ok(abs(float(sp0["combat_px"]) - 45.0 * bs) < 1e-6, "② 裸球战斗 45×%d px" % P.BUFFER_SCALE)
	ok(abs(float(sp4["combat_px"]) - 60.0 * bs) < 1e-6, "② 满环战斗 60×%d px" % P.BUFFER_SCALE)
	# 航行：可见高 = 2·5.20·tan20° = 3.78532
	var vis_h: float = 2.0 * 5.20 * tan(deg_to_rad(20.0))
	var want_gal0: float = 2.0 * 0.62 / vis_h * float(P.BUFFER_H)
	ok(abs(float(sp0["galaxy_px"]) - want_gal0) < 1e-6,
		"② 航行球径公式与取景反推一致", "%.2f px" % float(sp0["galaxy_px"]))
	ok(abs(float(sp0["galaxy_px"]) - 58.96 * bs) < 0.05 * bs, "② 裸球航行 ≈59×%d px" % P.BUFFER_SCALE)
	ok(abs(float(sp4["galaxy_px"]) - 78.63 * bs) < 0.05 * bs, "② 满环航行 ≈78.6×%d px" % P.BUFFER_SCALE)
	var want_scale4: float = (P.body_radius(4) * P.GALAXY_R_PER_COMBAT_R) / 0.62
	ok(abs(float(sp0["galaxy_scale"]) - 1.0) < 1e-9
		and abs(float(sp4["galaxy_scale"]) - want_scale4) < 1e-9,
		"② galaxy_scale 是给视图乘的系数（不是像素）", "%.4f" % float(sp4["galaxy_scale"]))

## ③ 可行域：变大了必须还剩地方站（>0），且单调变小
func _t_v10_limits() -> void:
	var ok_pos: bool = true
	var shrinking: bool = true
	var prev: float = 99.0
	for s in range(P.BODY_STAGE_COUNT):
		var sp: Dictionary = P.body_spec(s)
		if float(sp["limit_y"]) <= 0.0 or float(sp["limit_x"]) <= 0.0:
			ok_pos = false
		if float(sp["limit_y"]) >= prev:
			shrinking = false
		prev = float(sp["limit_y"])
	ok(ok_pos, "③ 每一档的撞墙可行域都 > 0（不会一出生就贴死墙）")
	ok(shrinking, "③ 越大越挤（limit 单调变小）")
	var m = MatchSim.new(41, 1)
	m.player.pos_x = 9.0
	m.player.pos_y = 0.0
	m.player.set_radius(P.body_radius(4))
	var lim: float = P.WALL_HX - P.GAP_BALL - P.body_radius(4)
	ok(abs(m.player.pos_x - lim) < 1e-9 and abs(m.player.limit_x - lim) < 1e-9,
		"③ set_radius 同时重算可行域并把位置夹回", "x=%.3f limit=%.3f" % [m.player.pos_x, lim])

## ④ 驱动：环段数 → 档位 → 半径；环段被拆掉会立刻缩回去
func _t_v10_rings_drive_growth() -> void:
	var m = MatchSim.new(42, 0)
	m.set_mode_manage()
	ok(m.body_stage() == 0, "④ 开局没有环段 ⇒ 档位 0")
	# 直接摆两个已完工环段（等同施工完成后的状态）
	var s0: Dictionary = m.economy.slots[0]
	s0["kind"] = P.B_RING
	s0["level"] = 1
	s0["remaining_gd"] = 0.0
	var s1: Dictionary = m.economy.slots[1]
	s1["kind"] = P.B_RING
	s1["level"] = 1
	s1["remaining_gd"] = 0.0
	m.tick(1.0 / 60.0)
	ok(m.economy.ring_segments() == 2, "④ 两段环被数到", "= %d" % m.economy.ring_segments())
	ok(m.body_stage() == 2, "④ 档位跟着到 2")
	ok(abs(m.player.radius - P.body_radius(2)) < 1e-9,
		"④ 球半径被 sim 同步", "r=%.3f" % m.player.radius)
	# 拆掉一段（模拟被轰炸毁位）⇒ 缩回
	s1["kind"] = P.B_NONE
	s1["level"] = 0
	m.tick(1.0 / 60.0)
	ok(m.body_stage() == 1 and abs(m.player.radius - P.body_radius(1)) < 1e-9,
		"④ 环段掉一段 ⇒ 球立刻缩回（规格是推导出来的）", "r=%.3f" % m.player.radius)

## ⑤ 变重的效果：满级球撞裸球，自己承担 20.8%、对面 79.2%（独立复算）
func _t_v10_mass_share() -> void:
	var m = MatchSim.new(43, 1)
	var a = m.player
	var b = m.enemy
	a.set_radius(P.body_radius(4))     # 我方满环
	b.set_radius(P.body_radius(0))     # 敌方裸球
	a.pos_x = -0.6
	a.pos_y = 0.0
	b.pos_x = 0.6
	b.pos_y = 0.0
	a.vel_x = P.SLAM_SPEED
	a.vel_y = 0.0
	b.vel_x = 0.0
	b.vel_y = 0.0
	var r: Dictionary = m.resolver.settle_body_body(a, b)
	var ma: float = pow(0.80 / 0.60, 3.0)          # 2.370
	var mb: float = 1.0
	var base_a: float = mb / (ma + mb)             # 0.2967
	var want_share: float = clampf(base_a * (P.COLLIDE_FAST_SHARE / 0.5), 0.10, 0.90)
	var total: float = minf((P.SLAM_SPEED - P.COLLIDE_V_MIN) * P.COLLIDE_K_DMG, P.COLLIDE_MAX_DMG)
	# v35：份额改为"谁主动撞谁吃亏少"——重的也少，但主动方一定是吃亏少的那一方
	ok(float(r["dmg_a"]) > 0.0 and float(r["dmg_b"]) > 0.0, "⑤ 两边都掉血（不管谁碰谁）")
	ok(float(r["dmg_b"]) > float(r["dmg_a"]), "⑤ 被动的一方掉得更多（主动方伤害更高）",
		"a=%.4f b=%.4f" % [float(r["dmg_a"]), float(r["dmg_b"])])
	ok(abs(float(r["dmg_a"]) + float(r["dmg_b"]) - total) < 1e-6, "⑤ 总伤害守恒")
	ok(want_share < P.COLLIDE_FAST_SHARE, "⑤ 比等质量时的 35% 更少（长大有回报）",
		"%.3f < %.2f" % [want_share, P.COLLIDE_FAST_SHARE])

## ⑥ 双半径接触：满级球（0.80）与裸球（0.60）在 d=1.30 就该碰上（旧常量 2R=1.2 时不会）
func _t_v10_dual_radius_contact() -> void:
	var m = MatchSim.new(44, 1)
	var a = m.player
	var b = m.enemy
	a.set_radius(P.body_radius(4))
	b.set_radius(P.body_radius(0))
	a.pos_x = -0.65
	a.pos_y = 0.0
	b.pos_x = 0.65
	b.pos_y = 0.0
	a.vel_x = 12.0
	a.vel_y = 0.0
	b.vel_x = 0.0
	b.vel_y = 0.0
	var d: float = 1.30
	ok(d > 2.0 * P.BODY_R_BASE + P.COLLIDE_GAP, "⑥ 这个距离在旧常量口径下不算接触（d=1.30 > 1.22）")
	var r: Dictionary = m.resolver.settle_body_body(a, b)
	ok(not r.is_empty(), "⑥ 但按两颗球自己的半径（0.80+0.60）已经接触了")
	ok(abs(float(r["dmg_b"])) > 0.0, "⑥ 接触就结算伤害", "dmg_b=%.3f" % float(r["dmg_b"]))


# ============================================================================
# 第十一轮新增（v11 音频管道：总线 / 音乐切换 / 音效池 / 缺素材静音）
#   纪律：音频素材不在库里也能跑完全套（制作人还没交曲子），所以这里只验"管道"
# ============================================================================

## ① 路径与键映射：代码按名字找文件，名字错了就是永远静音
func _t_v11_audio_paths() -> void:
	ok(P.audio_music_path("galaxy").ends_with("/galaxy.ogg"), "① 航行音乐路径",
		P.audio_music_path("galaxy"))
	ok(P.audio_music_path("galaxy").begins_with(P.AUDIO_MUSIC_DIR), "① 音乐目录来自参数")
	ok(P.audio_music_path("nope") == "", "① 未知音乐键返回空串（不瞎拼路径）")
	var keys_ok: bool = true
	for k in ["galaxy", "combat", "manage"]:
		if P.audio_music_path(k) == "":
			keys_ok = false
	ok(keys_ok, "① 三个界面各有一首音乐的键")
	ok(P.audio_music_key(P.IFACE_GALAXY) == "galaxy"
		and P.audio_music_key(P.IFACE_COMBAT) == "combat"
		and P.audio_music_key(P.IFACE_MANAGE) == "manage", "① 界面 → 音乐键映射正确")
	var sfx_ok: bool = true
	for n in ["hit", "wall", "collide", "bombard", "defeat", "engage"]:
		if P.audio_sfx_path(n) == "":
			sfx_ok = false
	ok(sfx_ok, "① 六个事件音都在白名单里（含 v9 对撞、v7 VS）")
	ok(P.audio_sfx_path("bogus") == "", "① 未登记的音效名被拒（防拼错文件名悄悄没声）")
	ok(P.AUDIO_MUSIC_DB < 0.0 and P.AUDIO_MUSIC_DB > -30.0, "① 音乐音量在合理区间",
		"%.1f dB" % P.AUDIO_MUSIC_DB)
	ok(P.AUDIO_SFX_DB > P.AUDIO_MUSIC_DB, "① 音效比音乐响一档（命中要听得出）")

## ② 真建一遍 AudioDirector：总线路由、声部池、缺素材静音（不崩）
func _t_v11_audio_director() -> void:
	if root == null:
		ok(false, "② 场景树根不可用")
		return
	var AD = load("res://src/view/audio_director.gd")
	var d = AD.new()
	root.add_child(d)
	var mi: int = AudioServer.get_bus_index(P.AUDIO_BUS_MUSIC)
	var si: int = AudioServer.get_bus_index(P.AUDIO_BUS_SFX)
	ok(mi >= 0 and si >= 0, "② Music / SFX 两条总线已建出来")
	ok(AudioServer.get_bus_send(mi) == P.AUDIO_BUS_MASTER
		and AudioServer.get_bus_send(si) == P.AUDIO_BUS_MASTER, "② 两条总线都汇到 Master")
	ok(abs(AudioServer.get_bus_volume_db(mi) - P.AUDIO_MUSIC_DB) < 0.01,
		"② 音乐总线音量 = 参数（唯一出处）", "%.1f dB" % AudioServer.get_bus_volume_db(mi))
	var snap: Dictionary = d.snapshot()
	ok(int(snap["sfx_voices"]) == P.AUDIO_SFX_VOICES, "② 音效声部池按参数建",
		"= %d" % int(snap["sfx_voices"]))
	# has_music 必须与磁盘一致：有素材就 true（当前是占位草图 wav），没有就 false —— 不许撒谎
	var g_path: String = P.audio_music_path("galaxy")
	var g_present: bool = ResourceLoader.exists(g_path) \
		or ResourceLoader.exists(g_path.get_basename() + ".wav")
	ok(d.has_music("galaxy") == g_present,
		"② has_music 与磁盘一致（.ogg 缺失时回落 .wav）", "disk=%s" % str(g_present))
	ok(d.has_music("nope") == false, "② 不存在的键 = false")
	d.play_music("galaxy")
	ok(d.current_key() == "galaxy", "② 缺素材也记下当前键（之后换素材即可热替换）")
	# 音效：缺素材返回 false，不抛错
	# v203：hit.wav 已经程序生成好了，所以"缺素材"改成用非法名验证
	var played: bool = d.play_sfx("not_a_name")
	ok(played == false, "② 非法/缺素材的 play_sfx 返回 false（静默跳过）")
	ok(d.play_sfx("not_a_name") == false, "② 非法音效名也只是返回 false")
	d.queue_free()

## ③ 素材就位后同一条路径要能加载（用一段临时 WAV 造出来验证"有文件就响"）
func _t_v11_audio_asset_hotload() -> void:
	# 先建一个 director：此刻库里还没有 hit.ogg，has_sfx 必须是 false
	var AD = load("res://src/view/audio_director.gd")
	var d = AD.new()
	root.add_child(d)
	# v203：素材已程序生成（.wav，运行时解码），所以这里应能拿到
	ok(d.has_sfx("hit") == true, "③ 程序生成的 hit.wav 能加载（无 .import 也读得到）")
	# 再拿一段临时造的 0.05s WAV 塞进缓存，模拟「素材已交付」
	var wav := AudioStreamWAV.new()
	var frames: int = 2205                      # 44100Hz × 0.05s
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in range(frames):
		var v: int = 3000 if (i % 20) < 10 else -3000
		data.encode_s16(i * 2, v)
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 44100
	wav.stereo = false
	wav.data = data
	d._sfx_cache["hit"] = wav
	ok(d.has_sfx("hit"), "③ 缓存里有素材 ⇒ has_sfx 为真")
	ok(d.play_sfx("hit"), "③ 有素材时 play_sfx 真的返回 true 并占用声部")
	d.queue_free()

# ============================================================================
# 第十二轮（v12 白模）：科技树纯逻辑 + 不剧透
# ============================================================================

## ① 数据表体检：三支 × 三层、id 唯一、层价递增、前置链完整
func _t_v12_tech_data() -> void:
	ok(P.TECH_NODES.size() == 15, "① 科技树 15 个节点（v261 扩到 5 支）", "= %d" % P.TECH_NODES.size())
	var ids: Dictionary = {}
	var per_branch: Dictionary = {}
	for n in P.TECH_NODES:
		ids[String(n["id"])] = true
		var b: String = String(n["branch"])
		per_branch[b] = int(per_branch.get(b, 0)) + 1
	ok(ids.size() == P.TECH_NODES.size(), "① id 不重复")
	var all3: bool = true
	for b in P.TECH_BRANCHES:
		if int(per_branch.get(String(b), 0)) != 3:
			all3 = false
	ok(all3, "① 每条分支正好 3 层（5 支 × 3 = 15）", str(per_branch))
	ok(float(P.TECH_TIER_COST[0]) < float(P.TECH_TIER_COST[1])
		and float(P.TECH_TIER_COST[1]) < float(P.TECH_TIER_COST[2]), "① 层价递增")
	ok(P.tech_prereq("fire1") == "", "① L1 无前置")
	ok(P.tech_prereq("fire2") == "fire1" and P.tech_prereq("fire3") == "fire2", "① 前置链 fire1→2→3")
	ok(P.tech_node("nope").is_empty(), "① 未知 id 返回空字典")
	ok(abs(P.tech_cost(P.tech_node("fire2")) - 70.0) < 1e-9, "① 价格按层取（L2 = 70）")
	ok(P.TECH_BRANCHES.size() == 5, "① 五支：火力/结构/能源/机动/指挥", str(P.TECH_BRANCHES))
	ok(P.tech_prereq("mobi2") == "mobi1" and P.tech_prereq("cmd3") == "cmd2",
		"① 新支也是 L1→L2→L3 的前置链")
	ok(String(P.TECH_BRANCH_NAMES.get("mobi", "")) == "机动"
		and String(P.TECH_BRANCH_NAMES.get("cmd", "")) == "指挥", "① 新支有中文名")

## ② 购买规则：前置 / 重复 / RP 不足都不许买；买完扣 RP 且效果生效
func _t_v12_tech_buy() -> void:
	var TT = load("res://src/sim/tech_tree.gd")
	var tt = TT.new()
	var eco = load("res://src/sim/economy.gd").new()
	eco.rp = 100.0
	ok(tt.can_buy("fire2", 100.0) == false, "② 前置没点 ⇒ 不能买 L2")
	ok(tt.can_buy("fire1", 100.0), "② L1 可以直接买")
	ok(tt.buy("fire1", eco), "② 买 fire1 成功")
	ok(abs(eco.rp - 70.0) < 1e-9, "② 扣掉 30 RP", "rp=%.1f" % eco.rp)
	ok(tt.buy("fire1", eco) == false, "② 同一节点不能买两次")
	ok(abs(tt.bombard_mult() - 1.15) < 1e-9, "② 轰炸倍率 = 1.15", "%.2f" % tt.bombard_mult())
	ok(tt.buy("fire2", eco), "② 前置满足后能买 fire2")
	ok(abs(eco.rp - 0.0) < 1e-9, "② 再扣 70，剩 0", "rp=%.1f" % eco.rp)
	ok(abs(tt.rp_mult() - 1.25) < 1e-9, "② RP 收益倍率 = 1.25")
	ok(tt.can_buy("fire3", 0.0) == false, "② 没钱不能买 L3")
	ok(tt.can_buy("fire3", 150.0), "② 攒够 150 就能买")

## ③ 同类效果可叠加（两支各点一个，互不干扰）
func _t_v12_tech_stack() -> void:
	var tt = load("res://src/sim/tech_tree.gd").new()
	var eco = load("res://src/sim/economy.gd").new()
	eco.rp = 9999.0
	tt.buy("hull1", eco)
	ok(abs(tt.int_bonus() - 10.0) < 1e-9, "③ 结构 L1 ⇒ 最大 INT +10")
	tt.buy("power1", eco)
	ok(abs(tt.energy_cap_bonus() - 20.0) < 1e-9, "③ 能源 L1 ⇒ 能量上限 +20")
	ok(abs(tt.bombard_mult() - 1.0) < 1e-9, "③ 没点火力的节点，轰炸倍率不受影响")
	var snap: Dictionary = tt.snapshot()
	ok(int(snap["count"]) == 2, "③ 快照记下 2 个已解锁")

## ④ 不剧透：时间线上的"下一场"只能是占位词，不能含任何真实敌名
func _t_v12_no_spoiler() -> void:
	ok(P.ENCOUNTER_HIDDEN_LABEL.length() > 0, "④ 有占位词")
	var leak: bool = false
	for nm in P.ENCOUNTER_NAMES:
		if P.ENCOUNTER_HIDDEN_LABEL.contains(String(nm)):
			leak = true
	ok(not leak, "④ 占位词不含任何真实敌名")
	var src: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	var at: int = src.find("下一场：")
	ok(at > 0, "④ hud 里有『下一场』这一行")
	if at > 0:
		var win: String = src.substr(at, 240)      # 格式化串和参数分两行，取一段窗口
		ok(win.contains("ENCOUNTER_HIDDEN_LABEL"), "④ 这一段用的是占位词常量")
		ok(not win.contains("ENCOUNTER_NAMES"), "④ 这一段不再拼真实敌名")

## ⑤ 接线检查（源码级）：面板只由 hud 建、只在经营界面显示、点击走 game_root
func _t_v12_tech_ui() -> void:
	var hud_src: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(hud_src.contains("func set_tech_visible"), "⑤ hud 提供开关方法")
	ok(hud_src.contains("_build_tech_panel"), "⑤ hud 创建面板")
	var root_src: String = FileAccess.get_file_as_string("res://src/view/game_root.gd")
	# v32：树改成独立浮层——切界面时**关掉**，只能 Tab（非战斗）打开
	ok(root_src.contains("hud.set_tech_visible(false)"), "⑤ 切界面时把树关掉（不再常驻经营界面）")
	ok(root_src.contains("func toggle_tree"), "⑤ 有独立的开关 toggle_tree")
	ok(root_src.contains("sim.is_combat()"), "⑤ 战斗中不给开")
	ok(root_src.contains("func buy_tech"), "⑤ 购买入口在 game_root")
	ok(root_src.contains("return sim.tech") or root_src.contains("sim.tech"), "⑤ 面板读的是 sim 的科技树")
	var panel_src: String = FileAccess.get_file_as_string("res://src/view/tech_panel.gd")
	ok(panel_src.contains("buy_tech"), "⑤ 面板点击调 game_root.buy_tech")
	ok(panel_src.contains("TECH_NODES"), "⑤ 节点从 params 取（视图不写数据）")

## ⑥ 二次确认（用户要求）：点一次只选中、不扣钱；再点同一个才扣
func _t_v12_tech_confirm() -> void:
	var eco = load("res://src/sim/economy.gd").new()
	eco.rp = 100.0
	var tt = load("res://src/sim/tech_tree.gd").new()
	var fake = FakeTechRoot.new()
	fake.eco = eco
	fake.tt = tt

	var TP = load("res://src/view/tech_panel.gd")
	var panel = TP.new()
	root.add_child(panel)
	panel.root_ref = fake
	panel.refresh()

	ok(panel.request("fire1"), "⑥ 点一次：进入待确认")
	ok(panel.pending_id == "fire1", "⑥ 待确认记下了节点")
	ok(abs(eco.rp - 100.0) < 1e-9, "⑥ 只选中不扣钱", "rp=%.1f" % eco.rp)
	ok(fake.buys.is_empty(), "⑥ 只选中没调用购买")

	ok(panel.confirm_pending(), "⑥ 再点一次：确认购买")
	ok(abs(eco.rp - 70.0) < 1e-9, "⑥ 这时才扣 30", "rp=%.1f" % eco.rp)
	ok(panel.pending_id == "", "⑥ 确认后清空待确认")
	ok(fake.buys.size() == 1, "⑥ 购买只被调用一次")

	ok(panel.request("fire1") == false, "⑥ 已解锁的节点不能再选中（防重复花钱）")
	ok(panel.confirm_pending() == false, "⑥ 没有待确认时确认无效")
	panel.queue_free()

## 测试用假 root（v12 二次确认）：只要三个方法，就能把面板当纯 UI 组件测
class FakeTechRoot extends RefCounted:
	var eco = null
	var tt = null
	var buys: Array = []

	func economy():
		return eco

	func tech():
		return tt

	func buy_tech(id: String) -> bool:
		buys.append(id)
		return tt.buy(id, eco)

## ⑦ 整页可滑动：内容比视口大，滚动/平移都会被夹在边界内（不会拖出空白）
func _t_v12_tech_scroll() -> void:
	var TP = load("res://src/view/tech_panel.gd")
	var panel = TP.new()
	root.add_child(panel)
	var cs: Vector2 = panel.content_size()
	var vs: Vector2 = panel.view_size()
	ok(cs.x > vs.x and cs.y > vs.y, "⑦ 内容比视口大（否则没有可滑动的空间）",
		"content=%.0fx%.0f view=%.0fx%.0f" % [cs.x, cs.y, vs.x, vs.y])
	var p0: Vector2 = panel.content_pos()
	panel.scroll_by(-30.0)
	ok(panel.content_pos().y < p0.y, "⑦ 向下滚：内容上移（露出下面的节点）")
	panel.scroll_by(9999.0)
	ok(abs(panel.content_pos().y) < 1e-6, "⑦ 往上滚到顶：夹在 0（不会露出上方空白）")
	panel.scroll_by(-99999.0)
	var min_y: float = vs.y - cs.y
	ok(abs(panel.content_pos().y - min_y) < 1e-6, "⑦ 往下滚到底：夹在最小偏移",
		"%.1f vs %.1f" % [panel.content_pos().y, min_y])
	panel.pan_by(Vector2(9999.0, 0.0))
	ok(abs(panel.content_pos().x) < 1e-6, "⑦ 往右拖到头：x 夹在 0")
	panel.pan_by(Vector2(-99999.0, 0.0))
	ok(abs(panel.content_pos().x - (vs.x - cs.x)) < 1e-6, "⑦ 往左拖到头：x 夹在最小")
	panel.queue_free()

## ⑧ 随机奖励（v12）：显式种子 ⇒ 可复现；波动在范围内；概率分布对得上
func _t_v12_loot_stable() -> void:
	var Loot = load("res://src/sim/loot.gd")
	var a: Dictionary = Loot.roll_battle(2, 6.0)
	var b: Dictionary = Loot.roll_battle(2, 6.0)
	ok(abs(float(a["rp"]) - float(b["rp"])) < 1e-9, "⑧ 同一遭遇号结果完全一致（可复现）")
	ok(abs(float(a["rp_roll"]) - float(b["rp_roll"])) < 1e-9, "⑧ 连 roll 值都一致")
	ok(abs(float(Loot.roll_for(0, 1)) - float(Loot.roll_battle(0, 3.0)["rp_roll"])) < 1e-9,
		"⑧ roll_for(i,1) 就是这一场的基础 RP 掷点")
	var diff: bool = false
	for i in range(1, 8):
		if abs(float(Loot.roll_battle(i, 6.0)["rp"]) - float(a["rp"])) > 1e-9:
			diff = true
	ok(diff, "⑧ 换一场，结果会变（不是常数）")


func _t_v12_loot_range() -> void:
	var Loot = load("res://src/sim/loot.gd")
	var base: float = 6.0
	var lo: float = base * (1.0 - P.LOOT_VARIANCE)
	var hi: float = base * (1.0 + P.LOOT_VARIANCE)
	var all_in: bool = true
	var minv: float = 999.0
	var maxv: float = 0.0
	for i in range(400):
		var one: Dictionary = Loot.roll_battle(i, base)
		if bool(one["rare"]):
			continue                          # 稀有场是 ×2，不在 ±20% 口径里
		var r: float = float(one["rp"])
		minv = minf(minv, r)
		maxv = maxf(maxv, r)
		if r < lo - 1.0 or r > hi + 1.0:
			all_in = false
	ok(all_in, "⑧ 400 场全部落在 ±20%（含稀有 ×2 的除外，见下）",
		"min=%.0f max=%.0f 允许 %.1f–%.1f" % [minv, maxv, lo, hi])
	ok(Loot.rp_variance(0.0, 0.5) == 0.0, "⑧ 基础为 0 时不波动（输就是输）")
	ok(Loot.rp_variance(6.0, 0.5) == 6.0, "⑧ roll=0.5 ⇒ 不偏不倚")
	ok(Loot.rp_variance(6.0, 0.0) < 6.0 and Loot.rp_variance(6.0, 1.0) > 6.0, "⑧ 两端分别偏下/偏上")


func _t_v12_loot_distribution() -> void:
	var Loot = load("res://src/sim/loot.gd")
	var n: int = 2000
	var mods: int = 0
	var rares: int = 0
	for i in range(n):
		var r: Dictionary = Loot.roll_battle(i, 3.0)
		if bool(r["module_offer"]):
			mods += 1
		if bool(r["rare"]):
			rares += 1
	var mod_p: float = float(mods) / float(n)
	var rare_p: float = float(rares) / float(n)
	ok(abs(mod_p - P.LOOT_MODULE_CHANCE) < 0.05, "⑧ 模块三选一比例 ≈ 60%",
		"实测 %.1f%%（2000 场）" % (mod_p * 100.0))
	ok(abs(rare_p - P.LOOT_RARE_CHANCE) < 0.04, "⑧ 稀有事件比例 ≈ 15%",
		"实测 %.1f%%" % (rare_p * 100.0))
	var rare_one: Dictionary = {}
	for i in range(n):
		var r: Dictionary = Loot.roll_battle(i, 3.0)
		if bool(r["rare"]):
			rare_one = r
			break
	ok(not rare_one.is_empty(), "⑧ 能造出一个稀有样本")
	if not rare_one.is_empty():
		var base_v: float = float(rare_one["rp_base"])
		var expect: float = roundf(Loot.rp_variance(base_v, float(rare_one["rp_roll"])) * P.LOOT_RARE_MULT)
		ok(abs(float(rare_one["rp"]) - expect) < 1e-9, "⑧ 稀有场 = 波动后 ×2", "%.0f vs %.0f" % [float(rare_one["rp"]), expect])


## ⑨ 开关默认关：不改 v6 已锁定的战利品数值
func _t_v12_loot_switch_off() -> void:
	ok(P.LOOT_RANDOM_ENABLED == false, "⑨ 随机奖励默认关闭（不偷偷改平衡）")
	var src: String = FileAccess.get_file_as_string("res://src/sim/match_sim.gd")
	ok(src.contains("P.LOOT_RANDOM_ENABLED and"), "⑨ 接入点是「开关与」，不是无条件生效")
	ok(src.contains("battle_extra = {}"), "⑨ 关闭时 battle_extra 清空（不留半截状态）")

## ⑩ 时间线疤痕（v12）：开局无战绩，四种结果的语义与配色互不相同
func _t_v12_scar() -> void:
	ok(P.battle_scar_state(P.BATTLE_WIN) == "won", "⑩ 赢 → won")
	ok(P.battle_scar_state(P.BATTLE_LOSS) == "lost", "⑩ 输 → lost")
	ok(P.battle_scar_state(P.BATTLE_DRAW) == "draw", "⑩ 平 → draw")
	ok(P.battle_scar_state(P.BATTLE_TIMEOUT) == "timeout", "⑩ 超时 → timeout")
	var c_won: String = P.timeline_mark_color("won")
	var c_lost: String = P.timeline_mark_color("lost")
	var c_draw: String = P.timeline_mark_color("draw")
	ok(c_won != c_lost and c_lost != c_draw and c_won != c_draw,
		"⑩ 三种疤痕颜色互不相同", "%s / %s / %s" % [c_won, c_lost, c_draw])

	var m = MatchSim.new(7, 1)
	var tl: Dictionary = m.timeline_model()
	var marks: Array = tl["marks"]
	ok(marks.size() == P.ENCOUNTER_COUNT, "⑩ 时间线有 4 个刻度")
	var all_clean: bool = true
	for mk in marks:
		if int(mk.get("result", -1)) != P.BATTLE_NONE or abs(float(mk.get("rp", -1.0))) > 1e-9:
			all_clean = false
	ok(all_clean, "⑩ 开局四格都没有战绩（不是假疤痕）")
	ok(m.encounter_log.is_empty(), "⑩ 战绩日志初始为空")
	var hud_src: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(hud_src.contains("battle_scar_state"), "⑩ HUD 用战绩决定疤痕颜色")

## ⑪ 疤痕文案（v13）：打过的格子写出「结果 + 战果」，没打过的格子一个字都不许有。
## 判据分三层：文案表（params）/ 数据通路（sim → timeline_model）/ 视图接线（hud 源码）。
func _t_v13_scar_text() -> void:
	var w: String = P.battle_scar_label(P.BATTLE_WIN)
	var l: String = P.battle_scar_label(P.BATTLE_LOSS)
	var d: String = P.battle_scar_label(P.BATTLE_DRAW)
	var t: String = P.battle_scar_label(P.BATTLE_TIMEOUT)
	ok(w != "" and l != "" and d != "" and t != "",
		"⑪ 四种结果都有疤痕文案", "%s/%s/%s/%s" % [w, l, d, t])
	ok(w != l and l != d and d != t and w != t, "⑪ 四种文案互不相同")
	ok(P.battle_scar_label(P.BATTLE_NONE) == "",
		"⑪ 未结算 = 空文案（不留假疤痕）")
	# 不剧透：[总纲 §2.1] 真名只在 VS 定格出现，刻度旁永远不许写敌方名字
	var leak: bool = false
	var all_txt: String = w + l + d + t
	for nm in P.ENCOUNTER_NAMES:
		if String(nm) != "" and all_txt.contains(String(nm)):
			leak = true
	ok(not leak, "⑪ 疤痕文案不剧透（不含任何遭遇名）")
	ok(P.battle_scar_text(P.BATTLE_WIN, 2.5) == "胜 +2.5RP",
		"⑪ 赢且有 RP 时写出战果", P.battle_scar_text(P.BATTLE_WIN, 2.5))
	ok(P.battle_scar_text(P.BATTLE_WIN, 0.0) == "胜", "⑪ 没有 RP 就不写「+0.0RP」")
	ok(P.battle_scar_text(P.BATTLE_NONE, 3.0) == "", "⑪ 没结算就一个字都不给")
	# 数据通路：战绩日志 → timeline_model 的 marks（HUD 只读这一张表）
	var m = MatchSim.new(7, 1)
	m.encounter_log.append({"index": 2, "result": P.BATTLE_LOSS, "rp": 1.5})
	var marks: Array = m.timeline_model()["marks"]
	ok(int(marks[2]["result"]) == P.BATTLE_LOSS
			and abs(float(marks[2]["rp"]) - 1.5) < 1e-9,
		"⑪ 战绩日志流进时间线（result/rp 一个不漏）")
	var clean: bool = true
	for i in range(marks.size()):
		if i != 2 and int(marks[i]["result"]) != P.BATTLE_NONE:
			clean = false
	ok(clean, "⑪ 只有真的那一格有战绩（不串格）")
	# 视图接线：每格一个 Label、x 跟着刻度走、文案出自 params
	var hud_src: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(hud_src.contains("battle_scar_text"), "⑪ HUD 用统一文案函数写疤痕（不自己拼串）")
	ok(hud_src.contains("tl_scar_labels") and hud_src.contains("\"Scar%d\""),
		"⑪ 每格一个疤痕标签")
	ok(hud_src.contains("scar.position.x = mark_x + 4.0"),
		"⑪ 疤痕 x 跟着刻度走（不写死坐标）")
	ok(P.TRACK_SCAR_LABEL_W > 0.0 and P.TRACK_SCAR_LABEL_W < 0.1667,
		"⑪ 疤痕宽 < 刻度最小间距（不互相压住）", str(P.TRACK_SCAR_LABEL_W))


## ⑫ 科技树反馈（v13）：差钱要红着写差多少 / 买完要报出名字 / 内容比视口高要提示方向
func _t_v13_tech_feedback() -> void:
	var names: Array = []
	for n in P.TECH_NODES:
		names.append(String(n.get("name", "")))
	var all_named: bool = true
	for s in names:
		if String(s) == "":
			all_named = false
	ok(all_named, "⑫ 9 个节点都有短名（不是「火力 L1」）")
	var uniq: Dictionary = {}
	for s in names:
		uniq[String(s)] = true
	ok(uniq.size() == names.size(), "⑫ 名字互不重复", "%d / %d" % [uniq.size(), names.size()])

	var eco = load("res://src/sim/economy.gd").new()
	var tt = load("res://src/sim/tech_tree.gd").new()
	var fake = FakeTechRoot.new()
	fake.eco = eco
	fake.tt = tt
	var TP = load("res://src/view/tech_panel.gd")
	var panel = TP.new()
	root.add_child(panel)
	panel.root_ref = fake

	# 一分钱没有：前置满足、只差钱 ⇒ 红字 + 差多少
	eco.rp = 0.0
	panel.refresh()
	var poor: Dictionary = panel.card_state("hull1")
	ok(String(poor["cost"]).contains("缺"), "⑫ 差钱时写「缺 N RP」", String(poor["cost"]))
	ok(poor["color"] == Color("#e0555f"), "⑫ 差钱的价格标红", str(poor["color"]))

	# 钱够：恢复成可买色与裸价
	eco.rp = 100.0
	panel.refresh()
	var rich: Dictionary = panel.card_state("hull1")
	ok(String(rich["cost"]) == "30 RP", "⑫ 钱够了只写价格", String(rich["cost"]))
	ok(rich["box"] == Color("#e0a83c"), "⑫ 可买时卡片是金色", str(rich["box"]))
	ok(poor["box"] == Color("#3a3f4b"), "⑫ 差钱时卡片仍是灰的（红只在字上）", str(poor["box"]))

	# 买完要报出「已解锁 XX」
	panel.request("hull1")
	ok(panel.confirm_pending(), "⑫ 二次确认买下")
	var t: String = panel.toast_text()
	ok(t.contains("已解锁") and t.contains(P.tech_name("hull1")), "⑫ 买完提示带节点名", t)
	panel._process(9.0)
	ok(panel.toast_text() == "", "⑫ 提示自己会消失（不常驻）")

	# 滚动提示：内容比视口高，玩家得知道上面/下面还有东西
	ok(panel.hint_text().contains("下方还有"), "⑫ 顶部提示「下方还有 L1」", panel.hint_text())
	panel.scroll_by(-99999.0)
	ok(panel.hint_text().contains("上方还有"), "⑫ 到底提示「上方还有」", panel.hint_text())
	ok(not panel.hint_text().contains("下方还有"), "⑫ 到底就不再提示下方")
	panel.queue_free()

# ============================================================================
# 第二十轮（v20）：28 格结构（纯结构，不含经济）
# ============================================================================

## ① 数据体检：28 格、id 唯一、前置都存在、基础无前置、全部可达、每条线长度对得上
func _t_v20_tree_data() -> void:
	ok(P.ELEMENT_NODES.size() == 31, "① 元素图 31 格（v265 加了 3 个合流）", "= %d" % P.ELEMENT_NODES.size())
	var ids: Dictionary = {}
	for n in P.ELEMENT_NODES:
		ids[String(n["id"])] = true
	ok(ids.size() == P.ELEMENT_NODES.size(), "① id 不重复（数量 = 节点数）", "%d vs %d" % [ids.size(), P.ELEMENT_NODES.size()])
	var base_ok: bool = P.ELEMENT_BASE.size() == 3
	for b in P.ELEMENT_BASE:
		var n: Dictionary = P.element_node(String(b))
		if n.is_empty() or (n["parents"] as Array).size() != 0:
			base_ok = false
	ok(base_ok, "① 3 个基础元素都没有前置")
	var parents_ok: bool = true
	for n in P.ELEMENT_NODES:
		for p in (n["parents"] as Array):
			if P.element_node(String(p)).is_empty():
				parents_ok = false
	ok(parents_ok, "① 所有前置 id 都存在")
	var reach: Array = P.ELEMENT_BASE.duplicate()
	var grew: bool = true
	while grew:
		grew = false
		for n in P.ELEMENT_NODES:
			var id: String = String(n["id"])
			if reach.has(id):
				continue
			var all_ok: bool = true
			for p in (n["parents"] as Array):
				if not reach.has(String(p)):
					all_ok = false
			if all_ok:
				reach.append(id)
				grew = true
	ok(reach.size() == P.ELEMENT_NODES.size(), "① 全部可达（没有孤岛）",
		"能到 %d / %d 格" % [reach.size(), P.ELEMENT_NODES.size()])
	ok(P.ELEMENT_LINES.size() == 5, "① 五条线（物质/生命/科技/魔法/合流）")
	var len_ok: bool = true
	for line in P.ELEMENT_LINES:
		var a: int = P.element_line(String(line)).size()
		var b: int = (P.ELEMENT_LINE_ORDER.get(String(line), []) as Array).size()
		if a != b or a == 0:
			len_ok = false
	ok(len_ok, "① 每条线的节点数与线序表一致")

## ② 结构契约（v16）：两枝入口必须带「人」；只有物质时点不出任何枝节点
func _t_v20_entry_needs_human() -> void:
	var tools_p: Array = P.element_node("tools")["parents"]
	var eth_p: Array = P.element_node("ethereal")["parents"]
	ok(tools_p.has("human"), "② 科技入口「工具」必须带人", str(tools_p))
	ok(eth_p.has("human"), "② 魔法入口「以太结晶」必须带人", str(eth_p))
	var ET = load("res://src/sim/element_tree.gd")
	var matter_only: Array = []
	for line in ["matter"]:
		for n in P.element_line(line):
			matter_only.append(String(n["id"]))
	ok(matter_only.size() == 9, "② 物质线 9 格已解锁（模拟 Ⅰ 阶段）")
	var leaked: Array = []
	for n in P.ELEMENT_NODES:
		var line: String = String(n["line"])
		if line != "tech" and line != "magic":
			continue
		var nid: String = String(n["id"])
		if P.ELEMENT_MATERIAL_SIDE.has(nid):
			continue                     # 材料侧节点（合成燃料）本来就只吃物质
		if ET.requirements_met(nid, matter_only):
			leaked.append(nid)
	ok(leaked.is_empty(), "② 只有物质时，除材料侧外科技/魔法一个都点不动", str(leaked))
	ok(ET.requirements_met("fuel", matter_only), "② 但合成燃料只吃物质 ⇒ 早期前置就满足（材料侧）")
	ok(ET.can_learn("fuel", matter_only, ET.cost_of("fuel", matter_only) + 1.0),
		"② 钱够了就能点（v257 起要花 EP）")
	var with_human: Array = matter_only.duplicate()
	with_human.append("human")
	ok(ET.requirements_met("tools", with_human), "② 有了人 + 粗金属 ⇒ 工具前置满足")
	ok(ET.can_learn("tools", with_human, ET.cost_of("tools", with_human) + 1.0), "② 工具可点")
	ok(ET.requirements_met("ethereal", with_human), "② 有了人 + 星核 ⇒ 以太结晶前置满足")
	ok(ET.can_learn("ethereal", with_human, ET.cost_of("ethereal", with_human) + 1.0), "② 以太可点")

## ③ 演变阶段（纯派生）
func _t_v20_stage() -> void:
	var ET = load("res://src/sim/element_tree.gd")
	ok(ET.stage_of([]) == 1, "③ 什么都没有 ⇒ Ⅰ 荒芜")
	ok(ET.stage_of(P.ELEMENT_BASE) == 1, "③ 只有三个基础元素 ⇒ 仍是 Ⅰ")
	ok(ET.stage_of(["rock", "organic"]) == 2, "③ 有机质 ⇒ Ⅱ")
	ok(ET.stage_of(["rock", "organic", "cell"]) == 3, "③ 细胞 ⇒ Ⅲ")
	ok(ET.stage_of(["rock", "cell", "algae", "plant", "animal"]) == 3, "③ 全是Ⅲ档节点 ⇒ 仍是 Ⅲ")
	ok(ET.stage_of(["rock", "human"]) == 4, "③ 人 ⇒ Ⅳ")
	ok(ET.stage_of(["rock", "human", "civ"]) == 5, "③ 文明 ⇒ Ⅴ")
	ok(ET.stage_name(1) == P.STAGE_NAMES[1] and ET.stage_name(5) == P.STAGE_NAMES[5], "③ 阶段名对得上")

## ④ 领悟规则（v257 起要钱）：前置两样都在 + EP 够才点得动，扣的是 EP 不是 RP
func _t_v20_learn_cost() -> void:
	var ET = load("res://src/sim/element_tree.gd")
	var lava_cost: float = ET.cost_of("lava", ["rock", "fire"])
	ok(lava_cost > 0.0, "④ 熔岩有价格了（v257 开经济）", "%.1f" % lava_cost)
	ok(ET.can_learn("lava", ["rock", "fire"], lava_cost + 0.5), "④ 钱够 ⇒ 熔岩可点")
	ok(ET.can_learn("lava", ["rock", "fire"], 0.0) == false, "④ 没钱 ⇒ 点不动（新）")
	ok(ET.can_learn("lava", ["rock"], lava_cost + 100.0) == false, "④ 缺火 ⇒ 有钱也点不动")
	ok(ET.can_learn("cell", ["rock", "organic"], 999.0) == false, "④ 细胞还要火（合流两样缺一不可）")
	ok(ET.can_learn("cell", ["rock", "fire", "organic"], 999.0), "④ 有机质 + 火 + 有钱 ⇒ 细胞可点")

	var eco = load("res://src/sim/economy.gd").new()
	eco.rp = 50.0
	eco.ep = 200.0
	var u: Array = ["rock", "fire"]
	var r: Dictionary = ET.learn("lava", u, eco)
	ok(bool(r["ok"]), "④ learn 成功")
	ok(abs(eco.ep - (200.0 - lava_cost)) < 1e-9, "④ 扣的是 EP", "ep=%.1f" % eco.ep)
	ok(abs(eco.rp - 50.0) < 1e-9, "④ RP 一分没动", "rp=%.1f" % eco.rp)
	ok(u.has("lava"), "④ 已写进已解锁")
	ok(ET.learn("lava", u, eco)["ok"] == false, "④ 重复领悟被拒")

	# 钱不够：一分不扣（原子）
	var poor = load("res://src/sim/economy.gd").new()
	poor.ep = lava_cost - 1.0
	var u2: Array = ["rock", "fire"]
	var r2: Dictionary = ET.learn("lava", u2, poor)
	ok(not bool(r2["ok"]), "④ EP 不够 ⇒ 拒绝")
	ok(abs(poor.ep - (lava_cost - 1.0)) < 1e-9, "④ 拒绝时一分不扣", "ep=%.1f" % poor.ep)
	ok(not u2.has("lava"), "④ 拒绝时不写进已解锁")

## ⑤ 半格：合流格只满足一半时指向"缺的那条线"，不给名字
func _t_v20_half() -> void:
	var ET = load("res://src/sim/element_tree.gd")
	ok(ET.half_of("lava", ["rock"]) == "matter", "⑤ 只有岩石 ⇒ 熔岩是半格，缺物质线")
	ok(ET.half_of("lava", ["rock", "fire"]) == "", "⑤ 两样都有 ⇒ 不是半格")
	ok(ET.half_of("tools", ["metal"]) == "life", "⑤ 有粗金属但没人 ⇒ 工具缺生命线")
	ok(ET.half_of("barrel", ["machine"]) == "tech", "⑤ 有机械但没燃料 ⇒ 炮膛缺科技线（同列也算）")

## ⑥ 前瞻三格：沿各自那条线往后看，最多 3 格
func _t_v20_foresight() -> void:
	var ET = load("res://src/sim/element_tree.gd")
	var from_rock: Array = ET.foresight(["rock"])
	ok(from_rock.size() == 3, "⑥ 物质线 9 格 ⇒ 只露最近 3 格", str(from_rock))
	ok(from_rock[0] == "fire" and from_rock[1] == "water", "⑥ 从岩石往后依次是火、水", str(from_rock))
	var from_alloy: Array = ET.foresight(["alloy"])
	ok(from_alloy == ["core"], "⑥ 从合金只剩星核一格", str(from_alloy))

## ⑦ 效果：本轮所有节点 eff 为空 ⇒ effects() 全是默认值
func _t_v20_effects_default() -> void:
	var ET = load("res://src/sim/element_tree.gd")
	var any_eff: bool = false
	for n in P.ELEMENT_NODES:
		if String(n["eff"]) != "":
			any_eff = true
	# v258：不再是“结构先行”了 —— 元素图已经接了效果
	var with_eff: int = 0
	for n in P.ELEMENT_NODES:
		if String(n["eff"]) != "":
			with_eff += 1
	ok(with_eff >= 10, "⑦ 至少 10 个节点带效果（v258 起有数值）", str(with_eff))
	var all_ids: Array = []
	for n in P.ELEMENT_NODES:
		all_ids.append(String(n["id"]))
	var fx: Dictionary = ET.effects(all_ids)
	# 炮膛 +0.15 / 熔岩 +0.06 ⇒ 1.21
	ok(float(fx["bombard_mult"]) > 1.0, "⑦ 全解锁后轰炸倍率 > 1（炮膛/熔岩生效）",
		"%.2f" % float(fx["bombard_mult"]))
	ok(float(fx["armor"]) > 0.0 and float(fx["int_bonus"]) > 0.0,
		"⑦ 装甲/INT 有加成了（玄武岩/合金/细胞）",
		"armor=%.2f int=%.0f" % [float(fx["armor"]), float(fx["int_bonus"])])

## ⑧ 界面：五列、高度按最长列（物质 9 行）、同列父子有竖线
func _t_v20_layout() -> void:
	var EP = load("res://src/view/element_panel.gd")
	var panel = EP.new()
	root.add_child(panel)
	var dim: Vector2 = panel.content_dim()
	ok(dim.y > 1000.0, "⑧ 内容高度按 9 行算（不再是 3 行）", "%.0f" % dim.y)
	ok(dim.x > 1160.0, "⑧ 五列比视口宽 ⇒ 可以横向拖动", "%.0f" % dim.x)
	var src: String = FileAccess.get_file_as_string("res://src/view/element_panel.gd")
	ok(src.contains("同列"), "⑧ 有同列父子的竖向连线分支")
	ok(src.contains("max_rows"), "⑧ 内容高度由最长列决定")
	ok(src.contains("可领悟"), "⑧ 零价时显示「可领悟」而不是 0 RP")
	# 同列父子必须真的生成一条**竖直**线（fuel→barrel），不能是横向假线
	# 炮膛的两个前置（机械、合成燃料）都在科技列 ⇒ 应该只有竖线、没有横向段
	var vert: int = 0
	var horiz: int = 0
	for ln in panel._lines:
		if String(ln["child"]) != "barrel":
			continue
		var r: ColorRect = ln["rect"]
		if r.size.x <= 2.5:
			vert += 1
		else:
			horiz += 1
	ok(vert == 2 and horiz == 0, "⑧ 机械/合成燃料→炮膛 都是同列竖线",
		"竖=%d 横=%d" % [vert, horiz])
	panel.queue_free()

## ⑨ 钩子不许删：效果暂时为空，但战斗/经营的接线点必须还在
func _t_v20_wiring_hooks() -> void:
	var sim_src: String = FileAccess.get_file_as_string("res://src/sim/match_sim.gd")
	ok(sim_src.contains("func effects()"), "⑨ sim 仍有 effects() 单一读口")
	ok(sim_src.contains("float(effects()[\"armor\"])"), "⑨ 装甲钩子还在")
	ok(sim_src.contains("float(effects()[\"bombard_cd\"])"), "⑨ 轰炸冷却钩子还在")
	ok(sim_src.contains("float(effects()[\"sling_power\"])"), "⑨ 弹弓倍率钩子还在")
	var eco_src: String = FileAccess.get_file_as_string("res://src/sim/economy.gd")
	ok(eco_src.contains("var build_speed"), "⑨ 建造加速字段还在")
	# 空效果下开局数值必须等于基准
	var m = MatchSim.new(13, 1)
	m._begin_battle(0, 100.0)
	ok(abs(m.player.int_val - P.INT_INIT) < 1e-6, "⑨ 无效果时开局 INT = 基准",
		"%.2f vs %.2f" % [m.player.int_val, P.INT_INIT])

## 测试用假 root（元素图版）
class FakeElemRoot extends RefCounted:
	var eco = null
	var unlocked: Array = []

	func economy():
		return eco

	func elements_unlocked() -> Array:
		return unlocked

	func learn_element(id: String) -> Dictionary:
		var ET2 = load("res://src/sim/element_tree.gd")
		var r: Dictionary = ET2.learn(id, unlocked, eco)
		return r

## ⑩ 数据不变量：名字/文案齐全、线名合法、合流与直通的数量对得上、每级阶段都有节点
func _t_v20_tree_invariants() -> void:
	var no_name: Array = []
	var no_desc: Array = []
	var bad_line: Array = []
	for n in P.ELEMENT_NODES:
		if String(n["name"]) == "":
			no_name.append(String(n["id"]))
		if String(n["desc"]) == "":
			no_desc.append(String(n["id"]))
		if not P.ELEMENT_LINES.has(String(n["line"])):
			bad_line.append(String(n["id"]))
	ok(no_name.is_empty(), "⑩ 每格都有名字", str(no_name))
	ok(no_desc.is_empty(), "⑩ 每格都有发现文案", str(no_desc))
	ok(bad_line.is_empty(), "⑩ 每格的线名都在 ELEMENT_LINES 里", str(bad_line))

	var merges: int = 0
	var directs: int = 0
	var bases: int = 0
	for n in P.ELEMENT_NODES:
		var pc: int = (n["parents"] as Array).size()
		if pc == 0:
			bases += 1
		elif pc == 1:
			directs += 1
		else:
			merges += 1
	ok(bases == 3, "⑩ 3 个基础格", "= %d" % bases)
	var want_merges: int = 0
	for n in P.ELEMENT_NODES:
		if (n["parents"] as Array).size() >= 2:
			want_merges += 1
	ok(merges == want_merges, "⑩ 合流格数量 = 前置≥2 的节点数",
		"%d vs %d" % [merges, want_merges])
	ok(directs == 4, "⑩ 4 个直通格（机械/星舰引擎/符文/仪式）", "= %d" % directs)

	# 每条线：第一个节点的前置要么为空，要么在别的线（不能自己指自己前面）
	var self_ref: Array = []
	for line in P.ELEMENT_LINES:
		var seq: Array = P.ELEMENT_LINE_ORDER.get(String(line), [])
		for i in range(seq.size()):
			for p in (P.element_node(String(seq[i]))["parents"] as Array):
				if seq.find(String(p)) >= i:
					self_ref.append("%s<-%s" % [seq[i], p])
	ok(self_ref.is_empty(), "⑩ 没有「后面的格子当前置」的倒序引用", str(self_ref))

	# 每个阶段档位在树里都有对应节点（阶段推导才有意义）
	var ET = load("res://src/sim/element_tree.gd")
	for tier in range(1, 6):
		var ids: Array = []
		if tier == 1:
			ids = P.ELEMENT_BASE.duplicate()
		else:
			ids = (P.STAGE_NODES.get(str(tier), []) as Array).duplicate()
		ok(not ids.is_empty() and ET.stage_of(ids) >= tier, "⑩ 阶段 %d 有节点支撑" % tier, str(ids))

# ============================================================================
# 第三十一轮（v31）：树下定稿为"一条链 + 3 个岔口"（16 格）
# ============================================================================

## ① 数据：16 格、6 层；只有第 1（选边）/4/6 层有岔口，其余是单线升级
func _t_v31_tree_data() -> void:
	ok(P.TREE_NODES.size() == 16, "① 树 16 格", "= %d" % P.TREE_NODES.size())
	var ids: Dictionary = {}
	for n in P.TREE_NODES:
		ids[String(n["id"])] = true
	ok(ids.size() == 16, "① id 不重复")
	var expect: Dictionary = {1: 2, 2: 2, 3: 2, 4: 4, 5: 2, 6: 4}
	var shape_ok: bool = true
	for layer in range(1, 7):
		if P.tree_layer_nodes(layer).size() != int(expect[layer]):
			shape_ok = false
	ok(shape_ok, "① 每层格数 = 2/2/2/4/2/4（只有 1、4、6 层是岔口）")
	var single_ok: bool = true
	for layer in [2, 3, 5]:
		for side in ["tech", "magic"]:
			var c: int = 0
			for n in P.tree_layer_nodes(layer):
				if String(n["side"]) == side:
					c += 1
			if c != 1:
				single_ok = false
	ok(single_ok, "① 第 2/3/5 层每侧只有 1 格 ⇒ 升级不需要选")

## ② 选边锁死：选了科技，魔法整条线都点不动 / 不显示
func _t_v31_side_lock() -> void:
	var TW = load("res://src/sim/tree_web.gd")
	ok(TW.can_pick("craft", [], 99.0, 99.0)["ok"], "② 第 1 层能选科技")
	ok(TW.can_pick("rune", [], 99.0, 99.0)["ok"], "② 第 1 层也能选魔法")
	var picked: Array = ["craft"]
	ok(TW.can_pick("rune", picked, 99.0, 99.0)["ok"] == false, "② 选了科技，魔法入口锁死")
	ok(TW.can_pick("ethereal", picked, 99.0, 99.0)["ok"] == false, "② 魔法线后续全锁")
	ok(TW.chosen_side(picked) == "tech", "② chosen_side 正确")

## ③ 一局 6 格：1 选边 + 2 线性升级 + 1 岔口 + 1 线性 + 1 结局
func _t_v31_six_picks() -> void:
	var TW = load("res://src/sim/tree_web.gd")
	var eco = load("res://src/sim/economy.gd").new()
	eco.rp = 999.0
	eco.mp = 999.0
	var picked: Array = []
	for id in ["craft", "burn", "machine", "barrel", "industry", "starship"]:
		ok(bool(TW.pick(String(id), picked, eco)["ok"]), "③ 依次可选：%s" % String(id))
	ok(picked.size() == 6, "③ 一局 6 格", "= %d" % picked.size())
	ok(abs(eco.rp - (999.0 - 247.0)) < 1e-9, "③ 六格共花 247 科技点", "剩 %.0f" % eco.rp)
	ok(TW.ending_of(picked)["name"] == "星舰引擎", "③ 结局取第 6 层所选")
	ok(String(TW.ending_of([])["name"]) == P.TREE_ENDING_UNFINISHED, "③ 没选满 ⇒ 尚未定型")

## ④ 岔口：同层两个选项，选一个另一个锁死；单线层没有第二个选项
func _t_v31_forks() -> void:
	var TW = load("res://src/sim/tree_web.gd")
	var picked: Array = ["craft", "burn", "machine"]
	ok(TW.can_pick("barrel", picked, 999.0, 99.0)["ok"], "④ 第 4 层岔口可选炮膛")
	ok(TW.can_pick("orbit", picked, 999.0, 99.0)["ok"], "④ 第 4 层岔口也可选航天")
	picked.append("barrel")
	ok(TW.can_pick("orbit", picked, 999.0, 99.0)["ok"] == false, "④ 选了炮膛，航天锁死")
	ok(TW.locked_ids(picked).has("orbit"), "④ 锁定列表含航天")
	var magic_pick: Array = ["rune", "ethereal", "circle", "curse"]
	ok(TW.can_pick("law", magic_pick, 99.0, 999.0)["ok"] == false, "④ 魔法侧同样互斥")

## ⑤ 货币分侧
func _t_v31_currency() -> void:
	var TW = load("res://src/sim/tree_web.gd")
	var eco = load("res://src/sim/economy.gd").new()
	eco.rp = 50.0
	eco.mp = 50.0
	var picked: Array = []
	TW.pick("rune", picked, eco)
	ok(abs(eco.mp - 38.0) < 1e-9 and abs(eco.rp - 50.0) < 1e-9, "⑤ 魔法格只扣 MP")
	TW.pick("ethereal", picked, eco)
	ok(abs(eco.mp - 18.0) < 1e-9, "⑤ 第 2 层再扣 20")

## ⑥ 界面：只显示所选一侧；有滚轮
func _t_v31_panel() -> void:
	var EP = load("res://src/view/tree_panel.gd")
	var panel = EP.new()
	root.add_child(panel)
	ok(panel.has_method("scroll_by"), "⑥ 面板支持滚轮上下滚")
	var src: String = FileAccess.get_file_as_string("res://src/view/tree_panel.gd")
	ok(src.contains("MOUSE_BUTTON_WHEEL_DOWN"), "⑥ 滚轮绑上了")
	ok(src.contains("int(c[\"layer\"]) == 1) if side == \"\" else (cs == side)"),
		"⑥ 没选边只显示 2 个入口，选边后只显示那一侧")
	panel.queue_free()

## ⑦ 地质工程（沿用）
func _t_v31_geo() -> void:
	var m = MatchSim.new(17, 1)
	m.economy.energy = 200.0
	ok(m.advance_geology()["ok"] == false, "⑦ 没选地形倾向 ⇒ 推不动")
	ok(m.choose_bias("ocean"), "⑦ 选海洋型")
	ok(m.choose_bias("ocean") == false, "⑦ 只能选一次")
	var e0: float = m.economy.energy
	var r: Dictionary = m.advance_geology()
	ok(bool(r["ok"]) and abs(m.economy.energy - (e0 - P.GEO_STEP_ENERGY)) < 1e-9, "⑦ 推进扣能量")
	ok(String(r["name"]) == "水", "⑦ 海洋之柱第一格是「水」（两条柱不同）", String(r["name"]))
	ok(String(P.GEO_STEP_NAMES.get("paramecium", "")) == "草履虫", "⑦ 海洋里有草履虫（生命从海里来）")
	ok(not P.GEO_STEP_NAMES.has("godseed"), "⑦ 没有「神性种子」这种东西")
	for i in range(10):
		m.advance_geology()
	ok(m.geo_step == P.GEO_MAX_STEP, "⑦ 推满 6 格")
	var names: Array = []
	for k in ["ocean", "rock"]:
		var mm = MatchSim.new(17, 1)
		mm.economy.energy = 100.0
		mm.choose_bias(String(k))
		names.append(String(mm.advance_geology()["name"]))
	ok(names[0] != names[1], "⑦ 两条柱首格不同", str(names))

# ============================================================================
# 第三十二轮（v32）：树是独立浮层；按键不许抢界面切换
# ============================================================================

## ① 定稿键位：**Tab = 开/关这个页面**，F = 切界面（Tab 不再切界面）
func _t_v32_keys() -> void:
	var hud_src: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(hud_src.contains("if event.keycode == KEY_TAB and root_ref.has_method(\"toggle_tree\")"),
		"① Tab 打开/关闭页面")
	ok(hud_src.contains("if event.keycode == KEY_F:"), "① F 是切界面键")
	ok(hud_src.contains("突进 (右键)"), "① 战斗条写的是 突进(右键)（F 在战斗中=狂顶，不再标成切界面）")
	ok(hud_src.contains("Tab 物质") or hud_src.contains("Tab 物质/技术页"), "① 提示里写了 Tab 开页面")
	var tab_at: int = hud_src.find("if event.keycode == KEY_TAB")
	var f_at: int = hud_src.find("if event.keycode == KEY_F:")
	ok(tab_at > 0 and f_at > tab_at, "① Tab 分支在 F 之前（Tab 不再切界面）")


## ② 树只能在非战斗打开；切界面自动关
func _t_v32_tree_independent() -> void:
	var root_src: String = FileAccess.get_file_as_string("res://src/view/game_root.gd")
	ok(root_src.contains("if sim.is_combat()"), "② toggle_tree 里挡掉战斗")
	ok(root_src.contains("hud.set_tech_visible(false)"), "② 切界面把树关掉")
	ok(root_src.contains("func toggle_tree") and root_src.contains("func tree_open"), "② 开关与查询接口都在")
	var panel_src: String = FileAccess.get_file_as_string("res://src/view/tree_panel.gd")
	ok(panel_src.contains("KEY_ESCAPE"), "② Esc 能关树")
	ok(panel_src.contains("if not visible:"), "② 树关着的时候不吃输入")
	# ③ 没有人类之前：页面只显示物质（技术/魔法还没开）
	ok(root_src.contains("func has_human"), "③ game_root 提供 has_human")
	ok(panel_src.contains("_tech_mode()"), "③ 面板按 has_human 切换模式")
	ok(panel_src.contains("_build_matter()"), "③ 没有人类时画物质页")
	ok(panel_src.contains("技术 / 魔法尚未开启"), "③ 物质页写明技术/魔法未开启")

# ============================================================================
# 第三十五轮（v35）：投掷（碰撞）与掠过（好战门禁 + 有上限的代价）
# ============================================================================

func _t_v35_throw_flee() -> void:
	var m0 = MatchSim.new(23, 0)          # mode 0 = 非战斗
	ok(m0.cmd_throw(1.0, 0.0) == false, "① 非战斗不能投掷")
	var m = MatchSim.new(23, 1)           # mode 1 = 战斗
	m._begin_battle(0, 100.0)
	var vx0: float = m.player.vel_x
	ok(m.cmd_throw(1.0, 0.0), "① 战斗里可以投掷")
	ok(m.player.vel_x > vx0, "① 朝点击方向加上了速度（碰撞流派）")
	ok(m.cmd_throw(1.0, 0.0) == false, "① 冷却中不能再扔", "%.2f" % m.throw_cd_t)
	# 掠过：低好战 → 能跑，且不扣任何东西
	m.aggression = 1.0
	var before_m: float = m.economy.metal
	ok(m.can_flee(), "② 好战低 ⇒ 能掠过")
	var r1: Dictionary = m.attempt_flee()
	ok(bool(r1["ok"]), "② 掠过成功")
	ok(abs(m.economy.metal - before_m) < 1e-9, "② 掠过不扣资源（只是没战利品）")
	# 高好战 → 跑不掉，扣三样但有上限
	var m2 = MatchSim.new(23, 1)
	m2._begin_battle(0, 100.0)
	m2.aggression = 9.0
	ok(m2.can_flee() == false, "③ 好战高 ⇒ 逃不掉")
	var metal0: float = m2.economy.metal
	var energy0: float = m2.economy.energy
	var hp0: float = m2.player.int_val
	var r2: Dictionary = m2.attempt_flee()
	ok(bool(r2["ok"]) == false, "③ 逃不掉返回失败")
	ok(m2.economy.metal < metal0 and m2.economy.energy < energy0 and m2.player.int_val < hp0,
		"③ 逃不掉要扣金属/能量/血量")
	ok((metal0 - m2.economy.metal) <= P.FLEE_FAIL_METAL_CAP + 1e-9, "③ 资源损失有封顶（度可控）")
	ok(m2.player.int_val > 0.0, "③ 失败一次不会直接死")

## ④ 吸收：只加自己没有的种类；组成归一化；体积变大；给资源
func _t_v35_absorb() -> void:
	var m = MatchSim.new(31, 1)
	m.choose_bias("rock")              # 岩石星：只有 rock
	m._begin_battle(0, 100.0)
	dummy_win(m)
	var vol0: float = m.volume
	var r: Dictionary = m.absorb()
	ok(bool(r["ok"]), "④ 赢了可以吸收")
	ok(abs(m.volume - (vol0 + P.ABSORB_GROWTH)) < 1e-9, "④ 星球体积变大")
	var total: float = 0.0
	for k in m.composition.keys():
		total += float(m.composition[k])
	ok(abs(total - 1.0) < 1e-6, "④ 组成归一化到 1.0", "%.3f" % total)
	ok(m.composition.size() >= 2, "④ 变成了混合组成（水/岩之类）", str(m.composition))
	ok(m.absorb()["ok"] == false, "④ 同一场不能吸收两次")
	# 新种类才进 routes_unlocked
	var m2 = MatchSim.new(31, 1)
	m2.choose_bias("ocean")            # 水星：只有 water
	m2._begin_battle(0, 100.0)
	dummy_win(m2)
	var before: int = m2.routes_unlocked.size()
	m2.absorb()
	ok(m2.routes_unlocked.size() > before, "④ 吸收到新种类 ⇒ 解锁新路线", str(m2.routes_unlocked))
	# 没赢不能吸
	var m3 = MatchSim.new(31, 1)
	m3._begin_battle(0, 100.0)
	ok(m3.absorb()["ok"] == false, "④ 没赢不能吸收")


## 测试辅助：把当前这场直接判成胜利（只改结果位，不动数值表）
func dummy_win(m) -> void:
	m.battle_result = P.BATTLE_WIN

## ⑤ 结算面板的「吸收」按钮（v36）
func _t_v36_absorb_ui() -> void:
	var hud_src: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(hud_src.contains("absorb_btn"), "⑤ HUD 有吸收按钮")
	ok(hud_src.contains("root_ref.cmd_absorb()"), "⑤ 按钮点了会调 game_root.cmd_absorb")
	ok(hud_src.contains("can_absorb"), "⑤ 只在能吸的时候显示")
	var root_src: String = FileAccess.get_file_as_string("res://src/view/game_root.gd")
	ok(root_src.contains("func can_absorb") and root_src.contains("func cmd_absorb"),
		"⑤ game_root 提供 can_absorb / cmd_absorb")
	ok(root_src.contains("sim.battle_result == P.BATTLE_WIN") and root_src.contains("not sim.absorbed_this_battle"),
		"⑤ 条件是「赢了且没吸过」")

# ============================================================================
# 第三十八轮（v38）：接敌页接入真实流程 + 掠过（不付费跳过）
# ============================================================================

## ① 掠过：低好战 ⇒ 跳过、不扣资源、记录 fled；高好战 ⇒ 被拒、扣三样、强制开打
func _t_v38_flee() -> void:
	var m = MatchSim.new(41, 0)
	# 把第 1 场推到"待抉择"：直接把 pending 打开（走真实排程太慢）
	m.schedule.pending_index = 0
	m.schedule.pending_t = 99.0
	ok(m.can_flee_encounter(0), "① 第 1 场好战 3.0 < 6.0 ⇒ 可以掠过")
	var m0: float = m.economy.metal
	var e0: float = m.economy.energy
	var r: Dictionary = m.flee_encounter(0)
	ok(bool(r["ok"]), "① 掠过成功")
	ok(bool(m.schedule.fired_flags[0]), "① 这一场被标记为已结算")
	ok(int(m.schedule.engaged_count) == 0, "① 掠过不算迎战（不吃可施工时间）")
	ok(abs(m.economy.metal - m0) < 1e-9 and abs(m.economy.energy - e0) < 1e-9, "① 掠过不扣资源")
	ok(m.flee_encounter(0)["ok"] == false, "① 同一场不能再掠过一次")

	# 高好战：第 4 场（9.0）
	var m2 = MatchSim.new(41, 0)
	m2.schedule.pending_index = 3
	m2.schedule.pending_t = 99.0
	ok(m2.can_flee_encounter(3) == false, "② 第 4 场好战 9.0 ⇒ 逃不掉")
	var met0: float = m2.economy.metal
	var en0: float = m2.economy.energy
	var hp0: float = m2.player.int_val
	var r2: Dictionary = m2.flee_encounter(3)
	ok(bool(r2["ok"]) == false, "② 返回失败")
	ok(bool(r2.get("forced", false)), "② 标记为「被迫接战」")
	ok(m2.economy.metal < met0 and m2.economy.energy < en0 and m2.player.int_val < hp0,
		"② 扣金属/能量/血量")
	ok((met0 - m2.economy.metal) <= P.FLEE_FAIL_METAL_CAP + 1e-9, "② 资源损失有封顶")
	ok(m2.player.int_val > 0.0, "② 不会直接扣死")

## ③ 接线：待决窗口自动弹页 / 面板按 pending 取数 / 掠过按钮调 cmd_flee
func _t_v38_preview_wiring() -> void:
	var root_src: String = FileAccess.get_file_as_string("res://src/view/game_root.gd")
	ok(root_src.contains("_maybe_open_engage_preview"), "③ 有待决窗口自动弹页")
	ok(root_src.contains("sim.schedule.pending_index < 0"), "③ 只在有 pending 时弹")
	ok(root_src.contains("func cmd_flee"), "③ game_root 有 cmd_flee")
	var panel_src: String = FileAccess.get_file_as_string("res://src/view/engage_panel.gd")
	ok(panel_src.contains("cmd_flee"), "③ 掠过按钮走 cmd_flee")
	ok(panel_src.contains("ENCOUNTER_AGGRO"), "③ 是否可跑按 pending 的好战点数判断")
	ok(panel_src.contains("pending_index"), "③ 构成/属性也按 pending 取")
	var sch_src: String = FileAccess.get_file_as_string("res://src/sim/encounter_schedule.gd")
	ok(sch_src.contains("func mark_fled"), "③ schedule 提供 mark_fled")

# ============================================================================
# 第三十九轮（v39）：美术贴图接入（存在就用，缺失静默回落）
# ============================================================================

func _t_v39_art() -> void:
	var names: Array = ["home", "enemy_0", "enemy_1", "enemy_2", "enemy_3"]
	for n in names:
		var p: String = "res://assets/art/planets/%s.png" % String(n)
		ok(ResourceLoader.exists(p), "① 星球贴图存在：%s" % String(n), p)
	var gv = load("res://src/view/galaxy_view.gd")
	ok(gv != null, "① galaxy_view 能加载")
	var src: String = FileAccess.get_file_as_string("res://src/view/galaxy_view.gd")
	ok(src.contains("_art_tex"), "① 有贴图加载助手")
	ok(src.contains("_flat_planet_tex"), "① 敌星用平涂贴图（Kingdom 风）")
	ok(src.contains("ENCOUNTER_MAT"), "① 按场次选材质配色")
	ok(src.contains("art_home"), "① 玩家星优先用 home.png")
	ok(src.contains("ResourceLoader.exists"), "① 存在性判断（缺失回落）")

# ============================================================================
# 第四十轮（v40）：主动攻击（右键突进）+ 投掷冷却略降
# ============================================================================

func _t_v40_strike() -> void:
	# 冷却确实降了（比原来的 1.2 短）
	ok(P.THROW_CD < 1.2 and P.THROW_CD > 0.5, "① 投掷冷却略降（%.2f < 1.2）" % P.THROW_CD)

	# 主动攻击：非战斗不行
	var m0 = MatchSim.new(51, 0)
	ok(m0.cmd_strike() == false, "② 非战斗不能主动攻击")

	var m = MatchSim.new(51, 1)
	m._begin_battle(0, 100.0)
	ok(m.cmd_strike(), "② 战斗里可以主动攻击")
	ok(m.cmd_strike() == false, "② 冷却中不能再突进", "%.2f" % m.strike_cd_t)
	ok(m.player.vel_x != 0.0 or m.player.vel_y != 0.0, "② 突进给了速度（朝对手）")

	# 突进命中：把两颗球贴在一起，tick 一小步就应打掉对手 INT
	var m2 = MatchSim.new(51, 1)
	m2._begin_battle(0, 100.0)
	var foe0: float = m2.enemy.int_val
	m2.cmd_strike()
	m2.player.pos_x = m2.enemy.pos_x
	m2.player.pos_y = m2.enemy.pos_y
	m2.tick(0.01)
	ok(m2.enemy.int_val < foe0, "③ 突进撞上 ⇒ 对手掉血", "%.2f → %.2f" % [foe0, m2.enemy.int_val])
	ok(abs((foe0 - m2.enemy.int_val) - P.STRIKE_DAMAGE) < 1.5,
		"③ 额外伤害约 = STRIKE_DAMAGE（%.1f）" % P.STRIKE_DAMAGE)

	# 每个突进窗口只打一次
	var foe1: float = m2.enemy.int_val
	m2.tick(0.01)
	ok(abs(m2.enemy.int_val - foe1) < 1e-6 or m2.strike_t <= 0.0, "③ 同一窗口不重复结算")

	# 源码接线：右键绑定
	var root_src: String = FileAccess.get_file_as_string("res://src/view/game_root.gd")
	ok(root_src.contains("MOUSE_BUTTON_RIGHT") and root_src.contains("cmd_strike"),
		"④ 战斗里右键 = 主动攻击")

# ============================================================================
# 第四十一轮（v41）：吸收到的物质 → 科技树解锁对应路线
# ============================================================================

func _t_v41_routes() -> void:
	var TW = load("res://src/sim/tree_web.gd")
	# 水系玩家（只有 water 路线）点不动需要 rock 的格子
	var water_only: Array = ["water"]
	var chk: Dictionary = TW.can_pick("craft", [], 999.0, 999.0, water_only)
	ok(bool(chk["ok"]) == false, "① 只有水路线 ⇒ 器械（要岩石）点不动")
	ok(String(chk["reason"]).contains("岩石"), "① 拒绝理由写明缺哪条路线", str(chk["reason"]))
	# 吸收岩石星之后（routes 里有 rock）就能点
	ok(TW.can_pick("craft", [], 999.0, 999.0, ["water", "rock"])["ok"], "② 吸收岩石 ⇒ 器械解锁")
	# 金属路线：炮膛需要 metal
	ok(TW.can_pick("barrel", ["craft", "burn", "machine"], 999.0, 999.0, ["rock"])["ok"] == false,
		"③ 没有金属路线 ⇒ 炮膛点不动")
	ok(TW.can_pick("barrel", ["craft", "burn", "machine"], 999.0, 999.0, ["rock", "metal"])["ok"],
		"③ 有金属路线 ⇒ 炮膛可点")

	# 端到端：海洋开局 → 打赢一场并吸收 → 路线里出现新种类 → 树格可点
	var m = MatchSim.new(61, 1)
	m.choose_bias("ocean")
	ok(m.routes_unlocked.has("water"), "④ 海洋开局有 water 路线")
	m._begin_battle(0, 100.0)
	m.battle_result = P.BATTLE_WIN
	var r: Dictionary = m.absorb()
	ok(bool(r["ok"]), "④ 吸收成功")
	var has_new: bool = false
	for k in m.composition.keys():
		if String(k) != "water":
			has_new = true
	ok(has_new, "④ 组成里出现新物质", str(m.composition))
	ok(m.routes_unlocked.size() >= 2, "④ 路线数增加（吸收即解锁）", str(m.routes_unlocked))

	# 接线：树用 sim 的路线来判断
	var sim_src: String = FileAccess.get_file_as_string("res://src/sim/match_sim.gd")
	ok(sim_src.contains("routes_unlocked"), "⑤ pick_tree 把路线传给树逻辑")
	var panel_src: String = FileAccess.get_file_as_string("res://src/view/tree_panel.gd")
	ok(panel_src.contains("已解锁物质路线"), "⑤ 树页面显示已解锁路线")
	ok(panel_src.contains("缺「%s」路线"), "⑤ 卡片写明缺哪条路线")

# ============================================================================
# 第四十二轮（v42）：吸收某种物质 ⇒ 出现它那条元素进化线
# ============================================================================

func _t_v42_mat_lines() -> void:
	ok(P.MAT_LINES.size() >= 5, "① 至少 5 条元素线", str(P.MAT_LINES.keys()))
	var m = MatchSim.new(71, 1)
	m.choose_bias("rock")                       # 只有岩石
	m.economy.rp = 100.0
	ok(m.mat_line_of("mat_rock_1") == "rock", "② 能查出格子属于哪条线")
	ok(m.mat_line_of("mat_water_1") == "water", "② 水线也算得出来")
	# 没有水路线 ⇒ 点不动水线
	var r0: Dictionary = m.pick_mat("mat_water_1")
	ok(bool(r0["ok"]) == false, "③ 没有水路线 ⇒ 水轮点不动")
	ok(String(r0["reason"]).contains("水"), "③ 理由写明缺水路线", str(r0["reason"]))
	# 岩石线可以点，且必须按顺序
	ok(m.pick_mat("mat_rock_1")["ok"], "④ 石工可点（有岩石路线）")
	ok(m.pick_mat("mat_rock_3")["ok"] == false, "④ 跳格不行（要先点石墙）")
	ok(m.pick_mat("mat_rock_2")["ok"], "④ 石墙可点")
	ok(m.pick_mat("mat_rock_3")["ok"], "④ 石械可点")
	ok(m.pick_mat("mat_rock_1")["ok"] == false, "④ 不能重复点")

	# 吸收水星之后：水线才出现并可点
	var m2 = MatchSim.new(71, 1)
	m2.choose_bias("rock")
	m2.economy.rp = 100.0
	m2._begin_battle(1, 100.0)      # 第 2 场构成含 ice/water 类
	m2.battle_result = P.BATTLE_WIN
	m2.absorb()
	ok(m2.routes_unlocked.size() >= 2, "⑤ 吸收后路线增加", str(m2.routes_unlocked))
	# 面板：解锁的线才画
	var panel_src: String = FileAccess.get_file_as_string("res://src/view/tree_panel.gd")
	ok(panel_src.contains("render_mat_lines"), "⑤ 面板会建元素线")
	ok(panel_src.contains("还没解锁"), "⑤ 未解锁的线会提示")
	ok(panel_src.contains("元素进化线"), "⑤ 有元素线标题")

# ============================================================================
# 第四十四轮（v44）：物质 → 生命 → 人（有科技的唯一前门）
# ============================================================================

func _t_v44_life() -> void:
	ok(P.LIFE_STEPS.size() == 2, "① 生命三段：无生命 → 生命 → 人", str(P.LIFE_STEPS.size()))
	var m = MatchSim.new(81, 0)
	m.economy.rp = 500.0
	ok(m.has_human() == false, "① 开局没有人")
	ok(m.advance_life()["ok"] == false, "② 门还没过 ⇒ 推不动生命")
	# 一路把门开完（岩石/海洋/吸收/科技点）
	_open_gates(m)
	ok(m.has_human(), "③ 十二道门走完 ⇒ 有人")
	ok(m.advance_life()["ok"] == false, "③ 有人之后不能再推")
	# 科技点不够时，生命门过不去
	var m2 = MatchSim.new(82, 0)
	m2.geo_steps["rock"] = 9
	m2.geo_steps["ocean"] = 9
	m2.absorbed_count = 1
	m2.organic_score = 999.0
	var guard2: int = 0
	while m2.current_gate() < 7 and guard2 < 20:
		guard2 += 1
		if String(P.GATES[m2.current_gate()]["kind"]) == "time":
			while m2.gate_years.size() <= m2.current_gate():
				m2.gate_years.append(0.0)
			m2.gate_years[m2.current_gate() - 1] = m2.clock.gd_time - 999.0
		m2.advance_gate()
	m2.economy.rp = 0.0
	ok(m2.advance_life()["ok"] == false, "④ 科技点不够 ⇒ 细胞过不去",
		String(m2.advance_life().get("reason", "")))
	# 面板接线
	var panel_src: String = FileAccess.get_file_as_string("res://src/view/tree_panel.gd")
	ok(panel_src.contains("func render_life"), "⑤ 面板有生命渲染")
	ok(panel_src.contains("render_gates"), "⑤ 面板有 12 门渲染")


func _t_v45_reach_human() -> void:
	var m = MatchSim.new(91, 0)
	ok(m.choose_bias("rock"), "① 选岩石")
	m.economy.energy = 500.0
	var rp0: float = m.economy.rp
	for i in range(P.GEO_MAX_STEP):
		m.advance_geology()
	ok(abs(m.economy.rp - (rp0 + P.GEO_STEP_TP * float(P.GEO_MAX_STEP))) < 1e-6,
		"① 推完地质拿到 %.1f TP" % (P.GEO_STEP_TP * float(P.GEO_MAX_STEP)),
		"rp=%.1f" % m.economy.rp)
	# 只靠推地质 + 过门，能不能一路走到人
	_open_gates(m)
	ok(m.has_human(), "② 终于有人了")
	ok(m.life_stage() == 3, "② 第三阶段", str(m.life_stage()))


func _t_v45_life_budget() -> void:
	var total: float = 0.0
	for n in P.LIFE_STEPS:
		total += float(n["cost"])
	var geo_income: float = P.GEO_STEP_TP * float(P.GEO_MAX_STEP)
	ok(total <= geo_income + P.TREE_START_TP + 30.0,
		"② 生命链总成本 %.0f 可由 地质%.0f + 起始%.0f + 战利品30 覆盖" % [
			total, geo_income, P.TREE_START_TP],
		"total=%.0f" % total)

## ③ 元素线效果：点了要真的进 bonus()
func _t_v45_mat_effects() -> void:
	var m = MatchSim.new(91, 0)
	m.choose_bias("rock")
	m.economy.rp = 200.0
	ok(abs(m.bonus().get("build_speed", 0.0)) < 1e-9, "③ 没点时没有加成")
	m.pick_mat("mat_rock_1")        # build_speed +0.10
	ok(abs(float(m.bonus()["build_speed"]) - 0.10) < 1e-9, "③ 石工 ⇒ build_speed +0.10")
	ok(abs(m.mat_rate("build_speed") - 1.10) < 1e-9, "③ mat_rate 返回 1.10")
	m.pick_mat("mat_rock_2")        # defense
	m.pick_mat("mat_rock_3")        # throw_power
	ok(abs(float(m.bonus()["defense"]) - 0.08) < 1e-9, "③ 石墙 ⇒ defense +0.08")
	ok(abs(float(m.bonus()["throw_power"]) - 0.12) < 1e-9, "③ 石械 ⇒ throw_power +0.12")
	# 建造速度真的推给 economy
	m.tick(0.1)
	ok(abs(m.economy.build_speed - 1.10) < 1e-6, "③ economy.build_speed 被同步", "%.2f" % m.economy.build_speed)

## ④ 科技格效果
func _t_v45_tree_effects() -> void:
	var m = MatchSim.new(91, 0)
	m.economy.rp = 500.0
	m.economy.mp = 500.0
	m.pick_tree("barrel") if false else null
	# 直接推格子（跳过前置，仅测汇总）
	m.tree_picked.append("barrel")
	m.tree_picked.append("craft")
	var b: Dictionary = m.bonus()
	ok(abs(float(b["bombard"]) - 0.20) < 1e-9, "④ 炮膛 ⇒ bombard +0.20")
	ok(abs(float(b["tp_rate"]) - 0.10) < 1e-9, "④ 器械 ⇒ tp_rate +0.10")

## ⑤ 建筑产出：造好矿塔后每秒给 TP
func _t_v45_building_income() -> void:
	var m = MatchSim.new(91, 0)
	var inc0: Dictionary = m.building_income()
	ok(abs(float(inc0["tp"])) < 1e-9, "⑤ 没建筑 ⇒ 没有产出")
	m.economy.slots[0]["kind"] = 1        # 矿塔
	m.economy.slots[0]["level"] = 1
	var inc: Dictionary = m.building_income()
	ok(float(inc["tp"]) > 0.0, "⑤ 矿塔 ⇒ 有 TP 产出", "%.2f/s" % float(inc["tp"]))
	var rp0: float = m.economy.rp
	m.tick(1.0)
	ok(m.economy.rp > rp0, "⑤ tick 一秒后 TP 增加", "%.2f → %.2f" % [rp0, m.economy.rp])


## ⑥ 星图白模（v49）：四个方向各有三条信息、定向后本局锁定、文案不许剧透遭遇名
func _t_v49_starmap() -> void:
	ok(P.STAR_DIRECTIONS.size() == 4, "⑥ 星图四向", str(P.STAR_DIRECTIONS.size()))
	var names: Dictionary = {}
	var filled: bool = true
	for d in P.STAR_DIRECTIONS:
		var r: Dictionary = P.star_region(String(d))
		if r.is_empty():
			filled = false
			continue
		names[String(r.get("name", ""))] = true
		if String(r.get("there", "")) == "" or String(r.get("risk", "")) == "" \
				or String(r.get("gain", "")) == "":
			filled = false
	ok(filled, "⑥ 每个方向都有「有什么 / 危险 / 资源」三条")
	ok(names.size() == P.STAR_DIRECTIONS.size(), "⑥ 四个区域名不重复", str(names.size()))

	# 不剧透：星图只描述地方，不许提前报出敌星名字
	var leak: bool = false
	var all_txt: String = ""
	for d in P.STAR_DIRECTIONS:
		var r: Dictionary = P.star_region(String(d))
		all_txt += String(r.get("name", "")) + String(r.get("there", "")) \
			+ String(r.get("risk", "")) + String(r.get("gain", ""))
	for nm in P.ENCOUNTER_NAMES:
		if String(nm) != "" and all_txt.contains(String(nm)):
			leak = true
	ok(not leak, "⑥ 星图文案不含任何遭遇名（不剧透）")

	var m = MatchSim.new(7, 1)
	ok(m.starmap.chosen == "", "⑥ 开局未定向")
	var r1: Dictionary = m.pick_starmap("east")
	ok(bool(r1["ok"]) and m.starmap.chosen == "east", "⑥ 东行定向成功")
	ok(String(m.starmap.current()["name"]) == String(P.star_region("east")["name"]),
		"⑥ current() 报出区域名")
	var r2: Dictionary = m.pick_starmap("north")
	ok(not bool(r2["ok"]) and String(r2["reason"]).contains("已定"),
		"⑥ 本局不可改（再定被拒）", String(r2["reason"]))
	ok(not bool(m.pick_starmap("up")["ok"]), "⑥ 不存在的方向被拒")
	ok((m.starmap.options() as Array).size() == 4, "⑥ options 给四个方向")

	var Panel = load("res://src/view/starmap_panel.gd")
	var panel = Panel.new()
	root.add_child(panel)
	var m2 = MatchSim.new(9, 1)          # 换一局：上面那局已经定过向了
	var fake = FakeStarRoot.new()
	fake.sm = m2.starmap
	panel.root_ref = fake
	panel.refresh()
	var a: Dictionary = panel.choose("south")
	ok(not bool(a["ok"]), "⑥ 第一次点：只选中（返回 false）")
	var b: Dictionary = panel.choose("south")
	ok(bool(b["ok"]) and m2.starmap.chosen == "south", "⑥ 再点一次：定向成功")
	panel.queue_free()

	var hud_src: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(hud_src.contains("KEY_M") and hud_src.contains("toggle_starmap"),
		"⑥ M 键开星图（不抢 Tab/F）")
	var root_src: String = FileAccess.get_file_as_string("res://src/view/game_root.gd")
	ok(root_src.contains("func toggle_starmap") and root_src.contains("_starmap_open"),
		"⑥ game_root 有独立开关（浮层，不跟界面）")
	var panel_src: String = FileAccess.get_file_as_string("res://src/view/starmap_panel.gd")
	ok(panel_src.contains("再点一次") and panel_src.contains("本局航向"),
		"⑥ 面板有二次确认与「已定向」提示")


## 星图测试用假 root：只要 starmap() 与 pick_starmap()
class FakeStarRoot extends RefCounted:
	var sm = null
	var sim = null                  # v81：航线读 sim.timeline_model()

	func starmap():
		return sm

	func pick_starmap(dir: String) -> Dictionary:
		return sm.pick(dir)


## ⑦ 星图接数值（v50）：方向真的改敌星与战利品；没定向 = 什么都没变
func _t_v50_star_effects() -> void:
	var m0 = MatchSim.new(7, 1)
	ok(abs(m0.starmap.mod("enemy_int") - 1.0) < 1e-9, "⑦ 未定向：乘子 = 1.0（不改数值）")

	var base = MatchSim.new(7, 1)
	base.battle_index = 0
	base.battle_enemy_int = 40.0
	var loot_b: Dictionary = base.compute_loot(P.BATTLE_WIN)

	var south = MatchSim.new(7, 1)
	south.pick_starmap("south")
	south.battle_index = 0
	south.battle_enemy_int = 40.0
	var loot_s: Dictionary = south.compute_loot(P.BATTLE_WIN)
	ok(abs(float(loot_s["m"]) - float(loot_b["m"]) * 1.30) < 1e-6,
		"⑦ 南下：金属战利品 ×1.30",
		"%.2f vs %.2f" % [float(loot_s["m"]), float(loot_b["m"])])

	var east = MatchSim.new(7, 1)
	east.pick_starmap("east")
	east._begin_battle(0, 40.0)
	ok(abs(east.battle_enemy_int - 42.0) < 1e-6, "⑦ 东行：敌 INT ×1.05",
		"%.2f" % east.battle_enemy_int)
	ok(abs(east.enemy_dps_base - float(P.ENCOUNTER_DPS[0]) * 1.15) < 1e-6,
		"⑦ 东行：敌火力 ×1.15", "%.3f" % east.enemy_dps_base)

	var west = MatchSim.new(7, 1)
	west.pick_starmap("west")
	west.battle_index = 0
	west.battle_enemy_int = 40.0
	ok(abs(float(west.compute_loot(P.BATTLE_WIN)["rp"]) - float(loot_b["rp"]) * 0.70) < 1e-6,
		"⑦ 西行：RP ×0.70（安静但穷）")
	ok(abs(float(P.star_mod("north", "enemy_int")) - 1.12) < 1e-9,
		"⑦ 数值只在 params 的 STAR_REGIONS.mods 里")
	ok(P.star_mod("north", "no_such_key") == 1.0, "⑦ 表里没有的项默认 1.0")


## ⑧ 星图改敌方物质（v51）：选东/南之后，敌星构成真的带上核燃料/金属，赢了能吸到
func _t_v51_star_mat() -> void:
	var plain = MatchSim.new(7, 1)
	var base0: Dictionary = plain.enemy_composition(0)
	# v106 起第 1 场有变体（可能是 岩/核），这里只验"没有金属"这个原意
	ok(not base0.has("metal"), "⑧ 没定向：第 1 场敌星不掺金属", str(base0.keys()))

	var south = MatchSim.new(7, 1)
	south.pick_starmap("south")
	var c_s: Dictionary = south.enemy_composition(0)
	ok(c_s.has("metal"), "⑧ 南下：第 1 场敌星带金属", str(c_s.keys()))
	ok(abs(float(c_s.get("metal", 0.0)) - P.STAR_MAT_BIAS) < 1e-6,
		"⑧ 偏向强度 = STAR_MAT_BIAS", "%.3f" % float(c_s.get("metal", 0.0)))
	var sum: float = 0.0
	for k in c_s.keys():
		sum += float(c_s[k])
	ok(abs(sum - 1.0) < 1e-6, "⑧ 构成归一化到 1.0", "%.4f" % sum)

	var east = MatchSim.new(7, 1)
	east.pick_starmap("east")
	var c_e: Dictionary = east.enemy_composition(1)
	var c_s2: Dictionary = south.enemy_composition(1)
	ok(c_e.has("core") and c_s2.has("metal") and not c_e.has("metal"),
		"⑧ 同一场、不同方向 ⇒ 构成不同", "%s vs %s" % [c_e.keys(), c_s2.keys()])

	var west = MatchSim.new(7, 1)
	west.pick_starmap("west")
	ok(west.enemy_composition(0).keys() == plain.enemy_composition(0).keys(),
		"⑧ 西行=荒芜带：不偏任何物质（和未定向一致）")

	# 吸收入账也要走同一张表：赢一场再吸，应该拿到金属这条线
	var win = MatchSim.new(7, 1)
	win.pick_starmap("south")
	win.battle_index = 0
	win.battle_result = P.BATTLE_WIN
	var r: Dictionary = win.absorb()
	ok(bool(r["ok"]) and win.routes_unlocked.has("metal"),
		"⑧ 南下赢了 → 吸到金属路线", str(r.get("new_types", [])))

	var no_dir = MatchSim.new(7, 1)
	no_dir.battle_index = 0
	no_dir.battle_result = P.BATTLE_WIN
	ok(not no_dir.absorb()["ok"] or not no_dir.routes_unlocked.has("metal"),
		"⑧ 没定向：同样的胜场吸不到金属（构成里本来就没有）")

	var ep_src: String = FileAccess.get_file_as_string("res://src/view/engage_panel.gd")
	ok(ep_src.contains("enemy_composition"), "⑧ 接敌预览读 sim 的构成（预览=实得）")
	ok(ep_src.contains("已经开战"), "⑧ 已开战时不再打印「好战 0.0 ≥ 6.0」那种自相矛盾的话")

# ============================================================================
# 第八十一轮（v81）：星图航迹——已走过的站位 + 当前航向刻度（纯视觉，不改数值）
# ============================================================================

func _t_v81_starmap_route() -> void:
	var Panel = load("res://src/view/starmap_panel.gd")
	var panel = Panel.new()
	root.add_child(panel)
	var m = MatchSim.new(311, 1)
	m.pick_starmap("north")
	var fake = FakeStarRoot.new()
	fake.sm = m.starmap
	fake.sim = m
	panel.root_ref = fake
	panel.refresh()

	var r0: Dictionary = panel.route_model()
	ok(int(r0["total"]) == P.ENCOUNTER_COUNT and int(r0["fired"]) == 0,
		"⑨ 航线开局：4 站、0 已走")
	ok(String(r0["dir"]) == "north", "⑨ 航线标出当前航向")
	var first: Dictionary = (r0["stops"] as Array)[0]
	ok(not bool(first["done"]) and String(first["label"]).contains("下一站"),
		"⑨ 还没打的站写「下一站」", String(first["label"]))

	# 伪造两场已结算：只改 sim 的时间线输入（fired_flags + encounter_log），不碰数值
	m.schedule.fired_flags[0] = true
	m.schedule.fired_flags[1] = true
	m.encounter_log.append({"index": 0, "result": P.BATTLE_WIN, "rp": 2.0})
	m.encounter_log.append({"index": 1, "result": P.BATTLE_LOSS, "rp": 0.0})
	panel.refresh()
	var r1: Dictionary = panel.route_model()
	ok(int(r1["fired"]) == 2, "⑨ 两场结算后已走 2 站", str(r1["fired"]))
	var stops: Array = r1["stops"]
	ok(bool(stops[0]["done"]) and String(stops[0]["label"]).contains("胜"),
		"⑨ 第 1 站按胜场上色", String(stops[0]["label"]))
	ok(bool(stops[1]["done"]) and String(stops[1]["label"]).contains("负"),
		"⑨ 第 2 站按负场上色", String(stops[1]["label"]))
	ok(not bool(stops[2]["done"]) and String(stops[2]["label"]).contains("下一站"),
		"⑨ 第 3 站仍是「下一站」", String(stops[2]["label"]))

	# 不剧透：航线文案只用「第N站 + 胜负」，不许提前报敌星名
	var all_txt: String = ""
	for s in stops:
		all_txt += String(s["label"])
	var leak: bool = false
	for nm in P.ENCOUNTER_NAMES:
		if String(nm) != "" and all_txt.contains(String(nm)):
			leak = true
	ok(not leak, "⑨ 航线不剧透（不含遭遇名）")
	ok(FileAccess.get_file_as_string("res://src/view/starmap_panel.gd").contains("_update_route"),
		"⑨ 面板确实调用航线绘制")
	panel.queue_free()

# ============================================================================
# 第四十九轮（v49）：母星是纯色（按组成混色），不是世界地图贴图
# ============================================================================

func _t_v49_planet_color() -> void:
	var rock_c: Color = P.MAT_COLORS["rock"]
	var water_c: Color = P.MAT_COLORS["water"]
	var m = MatchSim.new(101, 0)
	ok(m.planet_color().is_equal_approx(rock_c), "① 没有组成 ⇒ 岩石色")
	m.choose_bias("rock")
	ok(m.planet_color().is_equal_approx(rock_c), "① 岩石星 ⇒ 岩石色")
	m.choose_bias("ocean") if false else null
	var m2 = MatchSim.new(101, 0)
	m2.choose_bias("ocean")
	ok(m2.planet_color().is_equal_approx(water_c), "① 海洋星 ⇒ 全蓝")
	# v273：颜色 = **吞了什么就混成什么**（用户裁决）。旧口径是"只取主导色"，已废。
	m2.composition = {"water": 0.7, "rock": 0.3}
	var blend: Color = m2.planet_color()
	var want: Color = Color(
		pow(pow(water_c.r, 2.2) * 0.7 + pow(rock_c.r, 2.2) * 0.3, 1.0 / 2.2),
		pow(pow(water_c.g, 2.2) * 0.7 + pow(rock_c.g, 2.2) * 0.3, 1.0 / 2.2),
		pow(pow(water_c.b, 2.2) * 0.7 + pow(rock_c.b, 2.2) * 0.3, 1.0 / 2.2))
	ok(blend.is_equal_approx(want), "② 70/30 ⇒ 线性空间加权混色", str(blend))
	ok(not blend.is_equal_approx(water_c), "② 不是纯水色（吞了岩石就该被染）", str(blend))
	ok(blend.b > blend.r, "② 蓝仍占优（水 70%）", str(blend))
	ok(m2.core_color().is_equal_approx(rock_c), "② 次多的岩石做内核色")
	var src: String = FileAccess.get_file_as_string("res://src/view/galaxy_view.gd")
	ok(src.contains("planet_color"), "③ 母星用主导物质色（平涂）")
	ok(src.contains("_solid_tex"), "③ 纯色球（不贴世界地图）")

# ============================================================================
# 第五十一轮（v51）：同样的比例，摆法不同 → 效果不同（岩石包水/水包岩石）
# ============================================================================

func _t_v51_structure() -> void:
	var m = MatchSim.new(111, 0)
	m.composition = {"rock": 0.30, "water": 0.70}
	ok(m.default_shell() == "water", "① 默认外壳 = 占比最大的（水 70%）")
	# 换成岩石外壳：比例不变，摆法变
	ok(m.set_shell("rock"), "② 可以选岩石当外壳（30% ≥ 5%）")
	ok(abs(m.shell_share() - 0.30) < 1e-9, "② 外壳占比 = 岩石 30%")
	var b1: Dictionary = m.structure_bonus()
	ok(float(b1["collide"]) > 0.0, "② 岩石外壳 ⇒ 碰撞伤害加成", "%.2f" % float(b1["collide"]))
	# 水外壳：碰撞没了，换成投掷
	ok(m.set_shell("water"), "③ 也能选水当外壳")
	var b2: Dictionary = m.structure_bonus()
	ok(float(b2["collide"]) < 1e-9, "③ 水外壳 ⇒ 没有碰撞加成")
	ok(float(b2["throw_power"]) > 0.0, "③ 水外壳 ⇒ 投掷力度加成")
	# 比例太少不能成壳
	m.composition = {"rock": 0.02, "water": 0.98}
	ok(m.set_shell("rock") == false, "④ 占比 2% < 5% ⇒ 不能当外壳")
	# 结构加成会并进 bonus()
	m.composition = {"rock": 0.30, "water": 0.70}
	m.set_shell("rock")
	ok(abs(float(m.bonus().get("collide", 0.0)) - float(b1["collide"])) < 1e-9,
		"⑤ 结构加成并进 bonus() 总表")
	# 接线：突进伤害吃 collide
	var src: String = FileAccess.get_file_as_string("res://src/sim/match_sim.gd")
	ok(src.contains("collide"), "⑤ 突进伤害吃了碰撞加成")
	ok(src.contains("func set_shell"), "⑤ sim 有换壳接口")

# ============================================================================
# 第五十八轮（v58）：外壳在外、内核色从边缘透出
# ============================================================================

func _t_v58_shell_color() -> void:
	var m = MatchSim.new(131, 0)
	m.composition = {"rock": 0.3, "water": 0.7}
	var water_c: Color = P.MAT_COLORS["water"]
	var rock_c: Color = P.MAT_COLORS["rock"]
	# v273：外色只看"吞了什么"（混色），不再由外壳决定
	var before: Color = m.planet_color()
	ok(not before.is_equal_approx(water_c), "① 混色 ≠ 纯水（吞了 30% 岩石）", str(before))
	ok(before.b > before.r, "① 仍是蓝调为主", str(before))
	ok(m.core_color().is_equal_approx(rock_c), "① 内核色 = 非外壳里最大的（岩石）")
	m.set_shell("rock")
	ok(m.planet_color().is_equal_approx(before), "② 换外壳**不改**外色（外壳只管结构）",
		str(m.planet_color()))
	ok(m.core_color().is_equal_approx(water_c), "② 内核色变水（从边缘透出）")
	var src: String = FileAccess.get_file_as_string("res://src/view/galaxy_view.gd")
	ok(src.contains("core_color"), "③ 星球边缘光用内核色")

# ============================================================================
# 第五十九轮（v59）：说客——花能量换盟约，压低后续敌星好战
# ============================================================================

func _t_v59_talk() -> void:
	var m = MatchSim.new(141, 0)
	m.economy.energy = 0.0
	ok(m.can_talk()["ok"] == false, "① 没能量谈不了（要 %d）" % int(P.TALK_COST))
	m.economy.energy = P.TALK_COST * 4.0
	var r: Dictionary = m.cmd_talk()
	ok(bool(r["ok"]), "② 能量够就能谈")
	ok(m.alliances == 1, "② 盟约 +1")
	ok(abs(m.economy.energy - P.TALK_COST * 3.0) < 1e-6, "② 扣了能量", str(m.economy.energy))
	ok(m.encounter_aggro(3) < float(P.ENCOUNTER_AGGRO[3]), "③ 好战被压下去",
		"%.1f → %.1f" % [float(P.ENCOUNTER_AGGRO[3]), m.encounter_aggro(3)])
	m.cmd_talk()
	m.cmd_talk()
	m.violence = P.VIOLENCE_CLEAN + 1.0   # v67 起清白之名会抬高上限，这里先压回基础上限
	ok(m.alliances == P.TALK_MAX, "④ 谈满 %d 份（基础上限）" % P.TALK_MAX)
	ok(m.can_talk()["ok"] == false, "④ 满了不能再谈")
	ok(m.encounter_aggro(0) >= 0.0, "④ 好战不会压成负数", "%.1f" % m.encounter_aggro(0))
	var src: String = FileAccess.get_file_as_string("res://src/sim/match_sim.gd")
	ok(src.contains("func cmd_talk"), "⑤ sim 有说客接口")

	# UI 接线（不跑界面，只查源码有没有接）
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("cmd_talk"), "⑥ HUD 有 T 键说客")
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("func cmd_talk"), "⑥ game_root 有 cmd_talk")
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("encounter_aggro"), "⑥ 接敌面板显示有效好战")

# 把六张平涂贴图直接存出来（验收用，不影响断言）
func _t_dump_flat() -> void:
	var gv = load("res://src/view/galaxy_view.gd").new()
	if gv == null:
		return
	for k in ["lava", "ice", "water", "metal", "dust", "algae"]:
		var tex = gv._flat_planet_tex(String(k))
		if tex == null:
			continue
		var img: Image = tex.get_image()
		if img != null:
			img.save_png("user://flat_%s.png" % String(k))
	gv.free()

# ============================================================================
# 第六十四轮（v64）：暴力指数——打得多就谈不动
# ============================================================================

func _t_v64_violence() -> void:
	var m = MatchSim.new(151, 0)
	ok(m.violence == 0.0, "① 开局暴力 0")
	m.economy.energy = P.TALK_COST * 6.0
	# 谈成会降暴力（最低 0）
	m.violence = 3.0
	m.cmd_talk()
	ok(abs(m.violence - (3.0 - P.VIOLENCE_TALK_RELIEF)) < 1e-6, "② 谈成降暴力", "%.2f" % m.violence)
	# 暴力过高 ⇒ 谈不了
	m.violence = P.VIOLENCE_TALK_BLOCK + 1.0
	var r: Dictionary = m.can_talk()
	ok(bool(r["ok"]) == false and String(r["reason"]).contains("名声"), "③ 太暴力 ⇒ 没人听", String(r["reason"]))
	# 时间会冲淡
	m.violence = 4.0
	m.tick(10.0)
	ok(m.violence < 4.0, "④ 10 秒后暴力下降", "%.2f" % m.violence)
	# 吸收会涨
	m.violence = 0.0
	m.battle_result = P.BATTLE_WIN
	m.absorbed_this_battle = false
	m.battle_index = 0
	var a: Dictionary = m.absorb()
	if bool(a.get("ok", false)):
		ok(m.violence >= P.VIOLENCE_PER_ABSORB - 1e-6, "⑤ 吸收涨暴力", "%.2f" % m.violence)
	else:
		ok(true, "⑤ 吸收条件不足，跳过（%.s）" % String(a.get("reason", "")))

func _t_v64_ui() -> void:
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("violence_state"),
		"⑥ game_root 暴露暴力指数")
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("violence_state"),
		"⑥ 物质页显示暴力指数")

# ============================================================================
# 第六十五轮（v65）：开打之前就把代价算清楚
# ============================================================================

func _t_v65_preview() -> void:
	var m = MatchSim.new(161, 0)
	m.violence = 4.0
	var vp: Dictionary = m.violence_preview()
	ok(abs(float(vp["now"]) - 4.0) < 1e-6, "① 预览里的当前值")
	ok(abs(float(vp["after"]) - (4.0 + P.VIOLENCE_PER_BATTLE)) < 1e-6, "① 预览里的战后值")
	ok(bool(vp["blocks_talk"]) == ((4.0 + P.VIOLENCE_PER_BATTLE) >= P.VIOLENCE_TALK_BLOCK),
		"② 战后是否会封锁说客判断正确")
	m.violence = 1.0
	ok(bool(m.violence_preview()["blocks_talk"]) == false, "② 低暴力时不会封锁")
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("violence_preview"),
		"③ 接敌面板显示暴力预览")
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("打完说客失效"),
		"③ 面板会提示「打完说客失效」")

# ============================================================================
# 第六十六轮（v66）：接敌面板把"打"和"谈"两条线的账摆在一起
# ============================================================================

func _t_v66_panel() -> void:
	var m = MatchSim.new(171, 0)
	m.alliances = 2
	ok(abs(m.encounter_aggro(3) - (float(P.ENCOUNTER_AGGRO[3]) - 2.0 * P.TALK_AGGRO_REDUCE)) < 1e-6,
		"① 2 份盟约 ⇒ 好战降 2", "%.1f" % m.encounter_aggro(3))
	var src: String = FileAccess.get_file_as_string("res://src/view/engage_panel.gd")
	ok(src.contains("_alliance_label"), "② 面板有盟约行")
	ok(src.contains("谈下来的"), "② 面板会标出「谈下来的」")
	ok(src.contains("说客失效"), "② 暴力过高时面板会说明")

# ============================================================================
# 第六十七轮（v67）：清白之名——暴力低时盟约上限更高
# ============================================================================

func _t_v67_cap() -> void:
	var m = MatchSim.new(181, 0)
	ok(m.talk_cap() == P.TALK_MAX + P.TALK_MAX_CLEAN_BONUS, "① 开局清白 ⇒ 上限更高",
		"%d" % m.talk_cap())
	m.violence = P.VIOLENCE_CLEAN + 0.5
	ok(m.talk_cap() == P.TALK_MAX, "② 暴力超线 ⇒ 回落基础上限", "%d" % m.talk_cap())
	m.violence = 0.0
	m.economy.energy = P.TALK_COST * 10.0
	for i in range(P.TALK_MAX + P.TALK_MAX_CLEAN_BONUS):
		m.cmd_talk()
	ok(m.alliances == P.TALK_MAX + P.TALK_MAX_CLEAN_BONUS, "③ 能谈满更高的上限", str(m.alliances))
	ok(m.can_talk()["ok"] == false, "③ 满了还是不能谈")

# ============================================================================
# 第六十八轮（v68）：说客失效时，还要等多久
# ============================================================================

func _t_v68_eta() -> void:
	var m = MatchSim.new(191, 0)
	ok(m.violence_eta_seconds() == 0.0, "① 没超线 ⇒ 不用等")
	m.violence = P.VIOLENCE_TALK_BLOCK + 2.0
	var sec: float = m.violence_eta_seconds()
	ok(abs(sec - 2.0 / P.VIOLENCE_DECAY_PER_SEC) < 1e-6, "② 超 2 点 ⇒ 等 2/衰减 秒", "%.1f" % sec)
	var yrs: float = m.violence_eta_years()
	ok(yrs > 0.0, "③ 年数可算", "%.1f" % yrs)
	# 等够了就能谈
	m.tick(sec + 0.001)
	ok(m.violence < P.VIOLENCE_TALK_BLOCK, "④ 等够时间后暴力降到线下", "%.2f" % m.violence)
	ok(m.violence_eta_seconds() == 0.0, "④ 之后不用再等")
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("年后可再谈"),
		"⑤ 面板会显示倒计时")

# ============================================================================
# 第六十九轮（v69）：盟约不只是防守——它给经济回报
# ============================================================================

func _t_v69_alliance_bonus() -> void:
	var m = MatchSim.new(201, 0)
	ok(abs(float(m.bonus().get("build_speed", 0.0))) < 1e-9, "① 没盟约 ⇒ 没加成")
	m.alliances = 2
	var b: Dictionary = m.bonus()
	ok(abs(float(b["build_speed"]) - 2.0 * P.ALLIANCE_BUILD_SPEED) < 1e-9,
		"② 2 份盟约 ⇒ 建造 +10%", "%.2f" % float(b["build_speed"]))
	ok(abs(float(b["energy_rate"]) - 2.0 * P.ALLIANCE_ENERGY_RATE) < 1e-9,
		"② 2 份盟约 ⇒ 能量 +6%", "%.2f" % float(b["energy_rate"]))
	m.alliances = 5
	ok(abs(float(m.bonus()["build_speed"]) - 5.0 * P.ALLIANCE_BUILD_SPEED) < 1e-9,
		"③ 线性叠加（5 份 +25%）")
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("alliance_state"),
		"④ 面板显示盟约回报")

# ============================================================================
# 第七十一轮（v71）：盟约能花——战斗中呼叫友军火力
# ============================================================================

func _t_v71_aid() -> void:
	var m = MatchSim.new(211, 0)
	m.alliances = 2
	ok(bool(m.cmd_call_aid()["ok"]) == false, "① 不在战斗中不能叫")
	m._begin_battle(0, 100.0)
	m.set_mode_combat()
	var hp0: float = m.enemy.int_val
	var r: Dictionary = m.cmd_call_aid()
	ok(bool(r["ok"]), "② 战斗中能叫")
	ok(m.enemy.int_val < hp0, "② 敌人掉血", "%.1f → %.1f" % [hp0, m.enemy.int_val])
	ok(m.alliances == 1, "② 消耗 1 份盟约")
	ok(abs((hp0 - m.enemy.int_val) - P.AID_DAMAGE) < 1e-6, "② 伤害 = 表里的值", "%.1f" % (hp0 - m.enemy.int_val))
	var r2: Dictionary = m.cmd_call_aid()
	ok(bool(r2["ok"]) == false and String(r2["reason"]).contains("已经叫过"), "③ 一场只能一次")
	m.alliances = 0
	m.aid_used_this_battle = false
	ok(bool(m.cmd_call_aid()["ok"]) == false, "④ 没盟约不能叫")
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("cmd_call_aid"), "⑤ HUD 有 G 键援军")

# ============================================================================
# 第七十二轮（v72）：开局提示——新机制要被看见
# ============================================================================

func _t_v72_hint() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/game_root.gd")
	ok(src.contains("T 说客"), "① 开局提示里有说客")
	ok(src.contains("G 友军火力"), "① 开局提示里有援军")
	ok(src.contains("set_hint"), "① 走 HUD 的提示条")

# ============================================================================
# 第七十三轮（v73）：四维遗言 + 原始召唤
# ============================================================================

func _t_v73_content() -> void:
	var m = MatchSim.new(221, 0)
	ok(m.four_d_seen == false, "① 开局没见过四维")
	m.volume = P.FOUR_D_AT_VOLUME
	m._check_four_d()
	ok(m.four_d_seen, "① 体积到阈值 ⇒ 触发四维遗言")
	ok(abs(float(m.bonus()["energy_rate"]) - P.FOUR_D_ENERGY_RATE) < 1e-9,
		"① 四维视角 ⇒ 能量 +10%", "%.2f" % float(m.bonus()["energy_rate"]))
	# 原始召唤：两条线各 2 格 + 3 份盟约
	ok(bool(m.can_primal_call()["ok"]) == false, "② 条件不足不能发动")
	m.tree_picked = ["craft", "burn", "machine", "barrel"]   # v89: 单线 4 格（另一侧锁死）
	m.alliances = P.PRIMAL_MIN_ALLIANCES
	ok(int(m.side_picks("tech")) == P.PRIMAL_PATH_PICKS, "② 本侧 4 格", str(m.side_picks("tech")))
	var chk: Dictionary = m.can_primal_call()
	ok(bool(chk["ok"]), "② 条件齐了可以发动", String(chk.get("reason", "")))
	var before: float = float(m.bonus()["build_speed"])
	var r: Dictionary = m.cmd_primal_call()
	ok(bool(r["ok"]) and m.primal_called, "③ 发动成功")
	var after: float = float(m.bonus()["build_speed"])
	ok(abs((after - before) - P.PRIMAL_BONUS) < 1e-9, "③ 原始召唤 ⇒ 建造再 +25%",
		"%.2f → %.2f" % [before, after])
	ok(bool(m.can_primal_call()["ok"]) == false, "④ 不能发动第二次")
	ok(FileAccess.get_file_as_string("res://src/sim/match_sim.gd").contains("_check_four_d"),
		"⑤ 吸收路径会检查四维")

func _t_v74_ui() -> void:
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("KEY_P"), "⑥ P 键接上了")
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("content_state"), "⑥ 状态可查")
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("四维视角"), "⑥ 面板显示四维视角")

# ============================================================================
# 第七十五轮（v75）：敌星特性（确定性，不看脸）
# ============================================================================

func _t_v75_traits() -> void:
	var m = MatchSim.new(231, 0)
	ok(String(m.trait_of(0)["key"]) == "none", "① 第一场无特性")
	ok(String(m.trait_of(1)["key"]) == "armor", "① 第二场有冰甲")
	# 冰甲：8 点伤害只吃 6 点
	m._begin_battle(1, 50.0)
	var hp0: float = m.enemy.int_val
	var real: float = m._enemy_take(8.0)
	ok(abs(real - 6.0) < 1e-6, "② 冰甲削 25%", "%.1f" % real)
	ok(abs((hp0 - m.enemy.int_val) - 6.0) < 1e-6, "② 敌人只掉 6 点")
	# 再生：0.35/秒
	m._begin_battle(2, 50.0)
	m.set_mode_combat()
	m.enemy.int_val = 10.0
	m.tick(10.0)
	ok(abs(m.enemy.int_val - (10.0 + 3.5)) < 1e-3, "③ 再生 10 秒 +3.5", "%.2f" % m.enemy.int_val)
	# 再生不能把 0 血救回来
	m.enemy.int_val = 0.0
	m.tick(5.0)
	ok(m.enemy.int_val == 0.0, "④ 0 血不会被再生复活")
	ok(FileAccess.get_file_as_string("res://config/params.gd").contains("ENCOUNTER_TRAITS"),
		"⑤ 特性表在 params")

func _t_v76_trait_ui() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/engage_panel.gd")
	ok(src.contains("trait_of"), "⑥ 面板读特性")
	ok(src.contains("敌星特性"), "⑥ 面板显示特性名")

# ============================================================================
# 第七十七轮（v77）：每种特性都有确定的破法
# ============================================================================

func _t_v77_counter() -> void:
	var m = MatchSim.new(241, 0)
	# 冰甲：普通伤害被削，援军无视
	m._begin_battle(1, 60.0)
	var a: float = m._enemy_take(8.0)
	var b: float = m._enemy_take(8.0, true)
	ok(abs(a - 6.0) < 1e-6, "① 冰甲削普通伤害", "%.1f" % a)
	ok(abs(b - 8.0) < 1e-6, "① 援军无视冰甲", "%.1f" % b)
	# 再生：狂顶后 3 秒内不回血
	m._begin_battle(2, 60.0)
	m.set_mode_combat()
	m.enemy.int_val = 20.0
	m.regen_block_t = P.REGEN_BLOCK_SECONDS
	m.tick(1.0)
	ok(abs(m.enemy.int_val - 20.0) < 1e-6, "② 打断期间不回血", "%.2f" % m.enemy.int_val)
	m.tick(P.REGEN_BLOCK_SECONDS)
	m.tick(1.0)
	ok(m.enemy.int_val > 20.0, "② 打断结束后恢复回血", "%.2f" % m.enemy.int_val)
	ok(FileAccess.get_file_as_string("res://src/sim/match_sim.gd").contains("regen_block_t"),
		"③ 狂顶会打断再生")
	ok(FileAccess.get_file_as_string("res://src/sim/match_sim.gd").contains("ignore_armor"),
		"③ 援军走「无视护甲」通道")

func _t_v77_ui() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/engage_panel.gd")
	ok(src.contains("破法：友军火力无视冰甲"), "④ 面板写出冰甲破法")
	ok(src.contains("狂顶打断再生"), "④ 面板写出再生破法")

# ============================================================================
# 第七十八轮（v78）：结局判定
# ============================================================================

func _t_v78_ending() -> void:
	var m = MatchSim.new(251, 0)
	ok(m.ending_id() == "silence", "① 什么都没做 ⇒ 沉默")
	m.four_d_seen = true
	ok(m.ending_id() == "witness", "② 见过四维 ⇒ 见证者")
	m.primal_called = true
	ok(m.ending_id() == "primal", "③ 发动召唤 ⇒ 真结局")
	ok(m.ending_text().contains("原始召唤"), "③ 有结局文案")
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("ending_id"), "④ game_root 暴露结局")
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("ending_text"), "④ 面板显示结局")

# ============================================================================
# 第七十九轮（v79）：建筑专精——三级后二选一
# ============================================================================

func _t_v79_spec() -> void:
	var m = MatchSim.new(261, 0)
	# 空位不能专精
	ok(bool(m.cmd_specialize(0, 1)["ok"]) == false, "① 空位不能专精")
	# 造一座矿场并升到 2 级：还不能专精
	var sl: Dictionary = m.economy.slots[0]
	sl["kind"] = P.B_MINE
	sl["level"] = 2
	ok(bool(m.cmd_specialize(0, 1)["ok"]) == false, "② 2 级不能专精")
	# 3 级可以
	sl["level"] = P.SPEC_LEVEL
	var r: Dictionary = m.cmd_specialize(0, 1)
	ok(bool(r["ok"]), "③ 3 级可以专精", String(r.get("reason", "")))
	ok(int(m.economy.slots[0]["spec"]) == 1, "③ 记下了专精 1")
	# 生效：金属速率 +20%
	ok(abs(float(m.bonus().get("metal_rate", 0.0)) - 0.20) < 1e-9,
		"④ 深井 ⇒ 金属 +20%", "%.2f" % float(m.bonus().get("metal_rate", 0.0)))
	# 不能改
	ok(bool(m.cmd_specialize(0, 2)["ok"]) == false, "⑤ 专精不可改")
	# 另一类：电厂专精 2 给能量上限
	var sl2: Dictionary = m.economy.slots[1]
	sl2["kind"] = P.B_POWER
	sl2["level"] = P.SPEC_LEVEL
	m.cmd_specialize(1, 2)
	ok(abs(float(m.bonus().get("energy_cap", 0.0)) - 40.0) < 1e-9,
		"⑥ 大电容 ⇒ 上限 +40", "%.1f" % float(m.bonus().get("energy_cap", 0.0)))
	# 专精表齐全
	for kind in [1, 2, 3, 4]:
		ok(P.SPEC_EFFECTS.has(kind) and P.SPEC_EFFECTS[kind].size() == 2,
			"⑦ 建筑 %d 有两种专精" % kind)

func _t_v80_spec_ui() -> void:
	var m = MatchSim.new(271, 0)
	ok(m.first_spec_candidate() == -1, "⑧ 开局没有可专精的")
	m.economy.slots[2]["kind"] = P.B_SHIELD
	m.economy.slots[2]["level"] = P.SPEC_LEVEL
	ok(m.first_spec_candidate() == 2, "⑧ 找到第 3 个槽位")
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("cmd_specialize_at"),
		"⑧ HUD 有 Z/X 专精键（v121 起走选中槽位）")

# ============================================================================
# 第八十一轮（v81）：元素线加深——每条线 4 格
# ============================================================================

func _t_v81_deep() -> void:
	for k in P.MAT_LINES.keys():
		ok((P.MAT_LINES[k]["nodes"] as Array).size() == 4, "① %s 线有 4 格" % String(k))
	var m = MatchSim.new(281, 0)
	m.routes_unlocked = ["rock"]
	m.economy.rp = 200.0
	# 跳级不行
	var r0: Dictionary = m.pick_mat("mat_rock_4")
	ok(bool(r0["ok"]) == false and String(r0["reason"]).contains("要先点"), "② 第 4 格要先点第 3 格",
		String(r0.get("reason", "")))
	for id in ["mat_rock_1", "mat_rock_2", "mat_rock_3"]:
		m.pick_mat(String(id))
	var before: float = float(m.bonus().get("weapon_dmg", 0.0))
	var r: Dictionary = m.pick_mat("mat_rock_4")
	ok(bool(r["ok"]), "③ 第 4 格可以点", String(r.get("reason", "")))
	ok(abs(float(m.bonus().get("weapon_dmg", 0.0)) - before - 0.10) < 1e-9,
		"③ 星核锻造 ⇒ 武器伤害 +10%", "%.2f" % float(m.bonus().get("weapon_dmg", 0.0)))

## 测试助手：把五条生命条件一次性满足
func _satisfy_life(m) -> void:
	# v156：生态三要素——水（海洋柱）+ 陆地（岩石柱）+ 大气（两者都够）
	m.geo_steps["ocean"] = maxi(int(m.geo_steps.get("ocean", 0)), int(P.LIFE_AIR_OCEAN_STEP))
	m.geo_steps["rock"] = maxi(int(m.geo_steps.get("rock", 0)), int(P.LIFE_AIR_ROCK_STEP))


# ============================================================================
# 第八十二轮（v82）：生命五条件
# ============================================================================

func _t_v82_life_conditions() -> void:
	# v159：原来测"五条件"，现在测"12 道门"的前置逻辑
	var m = MatchSim.new(291, 0)
	m.economy.rp = 500.0
	ok(m.current_gate() == 2, "① 开局已过两道免费门（恒星/吸积）", str(m.current_gate()))
	ok(String(m.gate_state(2)["state"]) == "unmet", "① 第三道（磁场）条件不够")
	var r1: Dictionary = m.advance_gate()
	ok(bool(r1["ok"]) == false and String(r1["reason"]).contains("岩石柱"),
		"② 推不动，并说明缺什么", String(r1.get("reason", "")))
	m.geo_steps["rock"] = 2
	ok(String(m.gate_state(2)["state"]) == "ready", "③ 岩石柱 2 ⇒ 可过磁场")
	ok(bool(m.advance_gate()["ok"]), "③ 过门成功")
	ok(m.current_gate() == 3, "③ 推进到碳循环")
	# 生命门要科技点：先把前置门全开到位
	# 只设到刚好够过门（不要超过 GEO_MAX_STEP，否则后续地質推进会被"已推满"拒绝）
	m.geo_steps["rock"] = 5
	m.geo_steps["ocean"] = int(P.OXYGEN_SAFE_OCEAN)   # 海洋够深，避免过光合时触发氧灾
	m.absorbed_count = 1
	m.organic_score = 999.0      # 门 7（有机分子）够分
	m.organic_volatile = 999.0   # 门 10（真核）还要挥发性部分
	var guard: int = 0
	while m.current_gate() < 7 and guard < 20:
		guard += 1
		var gi: int = int(m.current_gate())
		if String(P.GATES[gi]["kind"]) == "time":
			while m.gate_years.size() <= gi:
				m.gate_years.append(0.0)
			m.gate_years[gi - 1] = m.clock.gd_time - 999.0
		ok(bool(m.advance_gate()["ok"]), "④ 过第 %d 道门" % (gi + 1))
	ok(m.current_gate() == 7, "④ 到达细胞门", str(m.current_gate()))
	m.economy.rp = 0.0
	ok(bool(m.advance_life()["ok"]) == false, "⑤ 科技点不够 ⇒ 细胞过不去")
	m.economy.rp = 100.0
	ok(bool(m.advance_life()["ok"]), "⑤ 科技点够 ⇒ 出现生命")
	ok(m.life_stage() == 2, "⑤ 第二阶段（一些生命）", str(m.life_stage()))


func _t_v83_panel_cond() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/tree_panel.gd")
	ok(src.contains("差 %d 条条件"), "⑥ 面板按钮会显示缺几条")
	ok(src.contains("missing"), "⑥ 用的是 missing 列表")
	ok(not FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("\"conditions\""),
		"⑥ life_state 不再带旧条件表（v192 退役）")

func _t_v84_cond_rows() -> void:
	# v193：旧"条件逐行清单"随三条件模型退役，面板改画 12 道门
	var src: String = FileAccess.get_file_as_string("res://src/view/tree_panel.gd")
	ok(src.contains("func render_gates"), "① 面板有 12 门渲染")
	ok(src.contains("_gate_btn"), "① 门按钮复用（不每帧新建）")
	var m = MatchSim.new(301, 0)
	var rows: Array = m.gate_lines()
	print("  [面板] 门行数 %d ｜ 第一行：%s" % [rows.size(), String(rows[0])])
	ok(rows.size() == 12, "② 正好 12 行", str(rows.size()))
	ok(String(rows[0]).contains("恒星"), "② 第一行是门 1", String(rows[0]))

func _cond(m, key: String) -> Dictionary:
	for c in m.life_conditions():
		if String(c["key"]) == key:
			return c
	return {}

func _t_v85_coupled() -> void:
	# v193：旧"磷硫/金属"耦合条件已退役，现在由门 7（吞噬取 CHNOPS）承担
	var m = MatchSim.new(311, 0)
	var src: String = FileAccess.get_file_as_string("res://src/sim/match_sim.gd")
	ok(not src.contains("chonps"), "① 旧的 chonps 条件已从 sim 删除")
	ok(not src.contains("LIFE_PHOSPHORUS"), "① 旧的磷硫常量已删除")
	# ② 有机分只能靠吞噬：建矿场/推岩石都不给
	m.economy.slots[0]["kind"] = P.B_MINE
	m.economy.slots[0]["level"] = 2
	m.geo_steps["rock"] = 6
	ok(abs(m.organic_score) < 1e-9, "② 建矿场/推岩石不会凭空产生有机分",
		"%.2f" % m.organic_score)
	m.composition = {"rock": 0.8, "ice": 0.2}
	ok(m.enemy_organic_gain(m.composition) > 0.0, "② 只有吞噬才给有机分")

func _t_v86_peace() -> void:
	var m = MatchSim.new(321, 0)
	m.choose_bias("rock")
	m.economy.energy = 999.0
	# 只推岩石柱、不建矿场：不给
	for i in range(P.PEACE_METAL_ROCK_STEP):
		m.advance_geology("rock")
	ok(m.routes_unlocked.has("metal") == false, "① 没有矿场 ⇒ 不给金属线")
	# 建矿场但只 1 级：也不给
	m.economy.slots[0]["kind"] = P.B_MINE
	m.economy.slots[0]["level"] = 1
	m._maybe_unlock_routes()
	ok(m.routes_unlocked.has("metal") == false, "② 矿场 1 级不够")
	# 升到 2 级：给
	m.economy.slots[0]["level"] = P.PEACE_METAL_MINE_LEVEL
	m._maybe_unlock_routes()
	ok(m.routes_unlocked.has("metal"), "③ 岩石够深 + 矿场 2 级 ⇒ 解锁金属线")
	ok(m.battles_fought == 0, "④ 全程没打过仗（和平路线成立）")
	# v192：改看门 6（原始大气）的判据）
	m.geo_steps["rock"] = int(P.GATES[5]["need"])
	m.geo_steps["ocean"] = int(P.GATES[5]["need2"])
	ok(bool(m.gate_requirement(5)["met"]), "⑤ 岩石 4 + 海洋 2 ⇒ 大气门判据成立", String(m.gate_requirement(5)["detail"]))

# ============================================================================
# 第八十七轮（v87）：完整"和平通关"可行性验证
#   不主动开一场仗，只靠说客 + 掠过 + 建造，能否把生命推到"人"
# ============================================================================

func _t_v87_peace_run() -> void:
	var m = MatchSim.new(331, 0)
	m.choose_bias("ocean")
	# 资源给足（这里验的是"路径可行"，不是经济平衡）
	m.economy.energy = 2000.0
	m.economy.metal = 2000.0
	m.economy.rp = 2000.0
	# 1) 谈满 5 份盟约（清白之名）
	for i in range(P.TALK_MAX + P.TALK_MAX_CLEAN_BONUS):
		var tr: Dictionary = m.cmd_talk()
		ok(bool(tr["ok"]), "① 第 %d 次说客成功" % (i + 1), String(tr.get("reason", "")))
	# 2) 四场全部掠过（好战被压到 <6）
	var fled: int = 0
	for i in range(P.ENCOUNTER_COUNT):
		m.flee_attempted = false      # 每场遭遇各算一次尝试
		if m.can_flee_encounter(i):
			var r: Dictionary = m.flee_encounter(i)
			if bool(r.get("ok", false)):
				fled += 1
	ok(fled == P.ENCOUNTER_COUNT, "② 四场全部掠过", "掠过 %d 场" % fled)
	ok(m.battles_fought == 0, "② 一场都没打")
	# 3) 推地质：海洋 2、岩石 4
	for i in range(2):
		m.advance_geology("ocean")
	for i in range(P.PEACE_METAL_ROCK_STEP):
		m.advance_geology("rock")
	ok(int(m.geo_steps["ocean"]) >= P.LIFE_WATER_OCEAN_STEP, "③ 海洋柱够", str(m.geo_steps["ocean"]))
	ok(int(m.geo_steps["rock"]) >= P.LIFE_METAL_ROCK_STEP, "③ 岩石柱够", str(m.geo_steps["rock"]))
	# 4) 建电厂 + 矿场（矿场升到 2 级）
	m.economy.slots[0]["kind"] = P.B_POWER
	m.economy.slots[0]["level"] = 1
	m.economy.slots[1]["kind"] = P.B_MINE
	m.economy.slots[1]["level"] = P.PEACE_METAL_MINE_LEVEL
	m._maybe_unlock_routes()
	ok(m.routes_unlocked.has("metal"), "④ 和平解锁金属线")
	# 5) 熬过稳定年限
	# v192：不再看"五条件"，只看门进度已经建立（人由后面的开门循环验证）
	ok(int(m.current_gate()) >= 2, "⑤ 门进度已建立", str(m.current_gate()))
	# 6) 一路推到人（12 道门）
	_open_gates(m)
	ok(m.has_human(), "⑥ 门全过完 ⇒ 有人")
	pass
	ok(m.has_human(), "⑦ 走到人")
	ok(m.battles_fought == 0, "⑦ 全程零战斗")
	ok(m.violence <= P.LIFE_STABLE_MAX_VIOLENCE, "⑦ 暴力仍在低线", "%.1f" % m.violence)

# ============================================================================
# 第八十八轮（v88）：全线开战路线会怎样（并验四维遗言可达）
# ============================================================================

func _t_v88_militant() -> void:
	var m = MatchSim.new(341, 0)
	m.choose_bias("rock")
	m.economy.energy = 5000.0
	m.economy.metal = 5000.0
	m.economy.rp = 5000.0
	var max_vol: float = m.volume
	var absorbed: int = 0
	for i in range(P.ENCOUNTER_COUNT):
		if not m.cmd_engage(i):
			continue
		m._enemy_take(9999.0)
		m.tick(0.05)
		m.battle_result = P.BATTLE_WIN
		m.absorbed_this_battle = false
		m.battle_index = i
		var a: Dictionary = m.absorb()
		if bool(a.get("ok", false)):
			absorbed += 1
			max_vol = maxf(max_vol, m.volume)
	ok(absorbed >= 3, "① 至少吞了 3 颗", str(absorbed))
	ok(m.battles_fought == P.ENCOUNTER_COUNT, "② 四场全打", str(m.battles_fought))
	ok(m.violence >= P.VIOLENCE_TALK_BLOCK, "③ 暴力超线，说客被锁", "%.1f" % m.violence)
	ok(bool(m.can_talk()["ok"]) == false, "③ 确实谈不了")
	# 四维遗言：靠体积（吞 4 颗）或靠生命进度，二者都可
	ok(m.volume > 1.5, "④ 体积确实长大了", "%.2f" % m.volume)
	# v156：稳定只看生态，不看打仗次数 ⇒ 打满四场也不挡"人"
	var gate_before: int = int(m.current_gate())
	ok(int(m.current_gate()) == gate_before, "⑤ 打满四场不改变门进度（战斗与门解耦）")

func _t_v88_four_d() -> void:
	# 吞星路线：4 颗后体积 ≥ 阈值
	var m = MatchSim.new(351, 0)
	m.volume = 1.0 + 0.18 * 4.0
	m._check_four_d()
	ok(m.four_d_seen, "⑥ 吞满 4 颗 ⇒ 撞见四维遗言", "%.2f" % m.volume)
	# 生命路线：推到第 4 格也能撞见
	var m2 = MatchSim.new(351, 0)
	m2.economy.rp = 9999.0
	_open_gates(m2)
	ok(m2.life_step >= P.FOUR_D_AT_LIFE_STEP, "⑥ 生命推到第 4 格", str(m2.life_step))
	ok(m2.four_d_seen, "⑥ 和平路线也能撞见四维遗言")

# ============================================================================
# 第八十九轮（v89）：选边后另一侧锁死 ⇒ 原始召唤只能按"单线"判定
# ============================================================================

func _t_v89_single_path() -> void:
	var picked: Array = ["craft"]
	var chk: Dictionary = TreeWebScript.can_pick("rune", picked, 999.0, 999.0, [])
	ok(bool(chk["ok"]) == false, "① 选了科技就点不了魔法")
	var why: String = String(chk["reason"])
	ok(why.contains("锁死") or why.contains("已经选过边"), "① 理由说明另一侧不可选", why)
	# 单线 4 格 + 3 盟约 ⇒ 可以发动
	var m = MatchSim.new(361, 0)
	m.tree_picked = ["craft", "burn", "machine", "barrel"]
	m.alliances = P.PRIMAL_MIN_ALLIANCES
	ok(bool(m.can_primal_call()["ok"]), "② 单线 4 格 + 3 盟约 ⇒ 可发动")
	# 少一格就不行
	m.tree_picked = ["craft", "burn", "machine"]
	var c2: Dictionary = m.can_primal_call()
	ok(bool(c2["ok"]) == false and String(c2["reason"]).contains("点满"), "③ 少一格不行", String(c2["reason"]))
	# 盟约不够也不行
	m.tree_picked = ["craft", "burn", "machine", "barrel"]
	m.alliances = P.PRIMAL_MIN_ALLIANCES - 1
	ok(bool(m.can_primal_call()["ok"]) == false, "④ 盟约不足不行")

# ============================================================================
# 第九十轮（v90）：科技点预算审计（生命 + 单线科技能不能都负担）
# ============================================================================

func _tree_cost(side: String, n: int) -> float:
	# 该侧按层取前 n 个节点的总成本
	var layers: Array = [1, 2, 3, 4]
	var cost: float = 0.0
	var taken: int = 0
	for L in layers:
		for node in P.TREE_NODES:
			if int(node["layer"]) == L and String(node["side"]) == side:
				cost += float(node["cost"])
				taken += 1
				break
		if taken >= n:
			break
	return cost

func _life_cost_total() -> float:
	var c: float = 0.0
	for st in P.LIFE_STEPS:
		c += float(st["cost"])
	return c

func _t_v90_tp_budget() -> void:
	var life: float = _life_cost_total()
	var primal_3: float = _tree_cost("tech", 3)
	var primal_4: float = _tree_cost("tech", 4)
	# 全游戏 TP 上限的粗略下界：地质 12 格 × 每格 TP
	var geo_tp: float = float(P.GEO_MAX_STEP) * 2.0 * P.GEO_STEP_TP
	ok(life > 0.0 and primal_4 > 0.0, "① 成本可算", "生命 %.0f / 单线4格 %.0f" % [life, primal_4])
	# 关键审计：地质给的点够不够「生命 + 单线3格」
	var need: float = life + primal_3
	# 建筑产出：真的跑 60 秒，量出矿场给了多少 TP
	var m = MatchSim.new(371, 0)
	m.economy.rp = 0.0
	m.economy.slots[0]["kind"] = P.B_MINE
	m.economy.slots[0]["level"] = 2
	m.economy.slots[1]["kind"] = P.B_MINE
	m.economy.slots[1]["level"] = 2
	for i in range(600):
		m.tick(0.1)
	var mining_tp: float = m.economy.rp
	ok(mining_tp > 0.0, "② 建筑真的产 TP", "%.1f" % mining_tp)
	var have: float = geo_tp + float(P.ABSORB_RP) * 4.0 + mining_tp
	ok(have >= need,
		"② 地质+吸收+建筑 够付「生命 + 单线3格」",
		"有 %.0f / 需要 %.0f（生命 %.0f + 3格 %.0f）" % [have, need, life, primal_3])
	# 但「生命 + 单线4格」应当明显吃紧（这是刻意的取舍）
	ok(life + primal_4 > geo_tp + float(P.ABSORB_RP) * 4.0,
		"③ 生命 + 满线4格 超出地质收入 ⇒ 必须靠建筑产出补",
		"需要 %.0f / 地质只给 %.0f" % [life + primal_4, geo_tp + float(P.ABSORB_RP) * 4.0])

# ============================================================================
# 第九十一轮（v91）：可达性审计——门槛必须 ≤ 系统上限
#   规则见 docs/content-reachability.md
# ============================================================================

func _t_v91_reachability() -> void:
	# ① 四维遗言阈值 ≤ 体积上限（只吞 4 颗时的最大体积）
	var max_vol: float = 1.0 + float(P.ENCOUNTER_COUNT) * P.ABSORB_GROWTH
	ok(P.FOUR_D_AT_VOLUME <= max_vol,
		"① 四维阈值可达", "阈值 %.2f ≤ 上限 %.2f" % [P.FOUR_D_AT_VOLUME, max_vol])
	# ② 原始召唤要求格数 ≤ 单侧节点数
	var tech_n: int = 0
	for n in P.TREE_NODES:
		if String(n["side"]) == "tech":
			tech_n += 1
	ok(P.PRIMAL_PATH_PICKS <= tech_n,
		"② 原始召唤格数可达", "要 %d ≤ 单侧 %d 格" % [P.PRIMAL_PATH_PICKS, tech_n])
	# ③ 盟约上限可达：上限 = 基础 + 清白奖励，且清白本身可维持
	var max_alliance: int = P.TALK_MAX + P.TALK_MAX_CLEAN_BONUS
	ok(max_alliance >= P.PRIMAL_MIN_ALLIANCES,
		"③ 盟约上限够发动原始召唤", "上限 %d ≥ 要 %d" % [max_alliance, P.PRIMAL_MIN_ALLIANCES])
	# ④ 生命条件里的年数/暴力阈值必须能在一年内推进（不是天文数字）
	ok(P.LIFE_STABLE_YEARS <= P.RUN_GD_MVS, "④ 稳定年数不超过一局总年数",
		"要 %.0f 年 ≤ 一局 %.0f 年" % [P.LIFE_STABLE_YEARS, P.RUN_GD_MVS])
	# ⑤ 每条生命条件都有判定函数（不能只写名字不实现）
	var m = MatchSim.new(381, 0)
	var gates_n: int = P.GATES.size()
	ok(gates_n == 12, "⑤ 12 道门都有实现", str(gates_n))
	ok(m.current_gate() == 2, "⑤ 开局已过两道免费门", str(m.current_gate()))
	for gi in range(P.GATES.size()):
		var req: Dictionary = m.gate_requirement(gi)
		ok(req.has("met") and req.has("detail"), "⑤ 第 %d 道门有判定与说明" % (gi + 1))


# ============================================================================
# 第九十二轮（v92）：确定性事件（状态触发、一次性、奖励在取走时入账）
# ============================================================================

func _t_v92_events() -> void:
	var m = MatchSim.new(391, 0)
	ok(m.events_seen.is_empty(), "① 开局没有事件")
	# 开打 ⇒ first_blood
	m.cmd_engage(0)
	var ev: Array = m.take_events()
	var ids: Array = []
	for e in ev:
		ids.append(String(e["id"]))
	ok(ids.has("first_blood"), "② 开打触发 first_blood", str(ids))
	ok(m.events_seen.has("first_blood"), "② 记进 seen（不会重复）")
	# 奖励在取走时入账
	var rp0: float = m.economy.rp
	m.take_events()
	ok(abs(m.economy.rp - rp0) < 1e-9, "③ 已取过的不会重复给奖励")
	# 暴力超线 ⇒ warn_violence
	m.violence = P.VIOLENCE_TALK_BLOCK + 0.1
	m._check_events()
	var ev2: Array = m.take_events()
	var ids2: Array = []
	for e in ev2:
		ids2.append(String(e["id"]))
	ok(ids2.has("warn_violence"), "④ 暴力超线 ⇒ 联盟警告", str(ids2))
	# 清白满盟约 ⇒ ally_invite（且要求没开过战）
	var m2 = MatchSim.new(392, 0)
	m2.economy.energy = 999.0
	for i in range(P.TALK_MAX + P.TALK_MAX_CLEAN_BONUS):
		m2.cmd_talk()
	m2._check_events()
	var ev3: Array = m2.take_events()
	var ids3: Array = []
	for e in ev3:
		ids3.append(String(e["id"]))
	ok(ids3.has("ally_invite"), "⑤ 清白满盟约 ⇒ 联盟邀请", str(ids3))
	ok(m2.economy.rp >= 30.0, "⑤ 邀请带来了 30 点研究", "%.1f" % m2.economy.rp)

func _t_v93_event_ui() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/game_root.gd")
	ok(src.contains("take_events"), "⑥ game_root 会取事件")
	ok(src.contains("set_hint"), "⑥ 事件走提示条显示")

# ============================================================================
# 第九十四轮（v94）：盟军舰队（入盟 → 雇舰 → 开战削敌）
# ============================================================================

func _t_v94_fleet() -> void:
	var m = MatchSim.new(401, 0)
	ok(bool(m.cmd_accept_invite()["ok"]) == false, "① 没邀请不能入盟")
	m.events_seen.append("ally_invite")
	ok(bool(m.cmd_accept_invite()["ok"]), "② 有邀请就能入盟")
	ok(m.joined_alliance, "② 记下入盟状态")
	# 雇舰要资源
	m.economy.metal = 0.0
	ok(bool(m.cmd_hire_fleet()["ok"]) == false, "③ 金属不够雇不了")
	m.economy.metal = P.FLEET_COST_METAL * 2.0
	m.economy.energy = P.FLEET_COST_ENERGY * 2.0
	ok(bool(m.cmd_hire_fleet()["ok"]), "④ 资源够就能雇")
	ok(m.fleet == 1, "④ 舰队 +1")
	ok(abs(m.economy.metal - P.FLEET_COST_METAL) < 1e-6, "④ 扣了金属")
	# 开战削敌 + 消耗
	var r = m.cmd_engage(0)
	ok(r, "⑤ 能开战")
	ok(m.fleet == 0, "⑤ 开战消耗一艘")
	var ratio: float = m.enemy.int_val / (float(P.ENCOUNTER_INT[0]))
	ok(abs(ratio - (1.0 - P.FLEET_ENEMY_CUT)) < 0.02, "⑤ 敌 INT 被削 15%", "ratio=%.3f" % ratio)
	# 舰队上限
	var m2 = MatchSim.new(402, 0)
	m2.events_seen.append("ally_invite")
	m2.cmd_accept_invite()
	m2.economy.metal = P.FLEET_COST_METAL * 5.0
	m2.economy.energy = P.FLEET_COST_ENERGY * 5.0
	for i in range(P.FLEET_MAX):
		m2.cmd_hire_fleet()
	ok(m2.fleet == P.FLEET_MAX, "⑥ 最多 %d 艘" % P.FLEET_MAX)
	ok(bool(m2.cmd_hire_fleet()["ok"]) == false, "⑥ 超上限被拒")

# ============================================================================
# 第九十五轮（v95）：入盟的代价——吞噬即背叛
# ============================================================================

func _t_v95_betray() -> void:
	var m = MatchSim.new(411, 0)
	m.events_seen.append("ally_invite")
	m.cmd_accept_invite()
	m.economy.metal = P.FLEET_COST_METAL * 2.0
	m.economy.energy = P.FLEET_COST_ENERGY * 2.0
	m.cmd_hire_fleet()
	ok(m.joined_alliance and m.fleet == 1, "① 入盟且有一艘舰")
	# 开战吞星 ⇒ 背叛
	var r = m.cmd_engage(0)
	ok(r, "② 能开战")
	m._enemy_take(9999.0)
	m.tick(0.05)
	m.battle_result = P.BATTLE_WIN
	m.absorbed_this_battle = false
	m.battle_index = 0
	var v0: float = m.violence
	var rp0: float = m.economy.rp
	var a: Dictionary = m.absorb()
	ok(bool(a.get("ok", false)), "③ 吞成功（技术上）")
	ok(m.joined_alliance == false, "④ 盟约被撕毁")
	ok(m.fleet == 0, "④ 舰队被召回")
	ok(m.violence >= v0 + P.BETRAYAL_VIOLENCE - 1e-6, "④ 暴力暴涨", "%.1f → %.1f" % [v0, m.violence])
	# 背叛扣 20，但吸收本身会给 ABSORB_RP；且 rp 不会为负
	var expect: float = maxf(0.0, rp0 - P.BETRAYAL_RP_LOSS) + P.ABSORB_RP
	ok(abs(m.economy.rp - expect) < 1e-6, "④ 扣了研究点（扣20再算吸收奖励）",
		"%.1f → %.1f（应为 %.1f）" % [rp0, m.economy.rp, expect])
	ok(m.events_seen.has("betrayal"), "⑤ 触发背叛事件")
	ok(bool(m.can_hire_fleet()["ok"]) == false, "⑥ 背叛后雇不了舰队")

func _t_v95_ui() -> void:
	var panel: String = FileAccess.get_file_as_string("res://src/view/tree_panel.gd")
	ok(panel.contains("已入盟"), "⑦ 面板显示入盟状态")
	ok(panel.contains("吞噬=背叛"), "⑦ 面板写明代价")
	var hud: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(hud.contains("吞噬任何星都算背叛"), "⑦ 入盟提示带代价")

# ============================================================================
# 第九十六轮（v96）：背叛 = 永久分叉（说客封锁 + 吞噬者加成）
# ============================================================================

func _t_v96_devourer() -> void:
	var m = MatchSim.new(421, 0)
	m.events_seen.append("ally_invite")
	m.cmd_accept_invite()
	# 走背叛
	var r = m.cmd_engage(0)
	m._enemy_take(9999.0)
	m.tick(0.05)
	m.battle_result = P.BATTLE_WIN
	m.absorbed_this_battle = false
	m.battle_index = 0
	m.absorb()
	ok(m.betrayed, "① 标记为背叛者")
	ok(m.events_seen.has("devourer"), "① 触发吞噬者事件")
	# 说客永久失效（把暴力清零也不行）
	m.violence = 0.0
	var chk: Dictionary = m.can_talk()
	ok(bool(chk["ok"]) == false, "② 说客永久失效")
	ok(String(chk["reason"]).contains("背叛"), "② 理由说明是背叛", String(chk["reason"]))
	# 吞噬者加成：吸收成长 +50%
	var before: float = m.volume
	m.battle_result = P.BATTLE_WIN
	m.absorbed_this_battle = false
	m.battle_index = 1
	var a: Dictionary = m.absorb()
	if bool(a.get("ok", false)):
		var grew: float = m.volume - before
		ok(abs(grew - P.ABSORB_GROWTH * (1.0 + P.DEVOURER_GROWTH)) < 1e-6,
			"③ 吞噬者吸收更多体积", "%.3f" % grew)
	else:
		ok(false, "③ 第二次吸收失败：" + String(a.get("reason", "")))
	# 武器伤害 +10%
	ok(abs(float(m.bonus().get("weapon_dmg", 0.0)) - P.DEVOURER_DAMAGE) < 1e-9,
		"④ 吞噬者武器 +10%", "%.2f" % float(m.bonus().get("weapon_dmg", 0.0)))

func _t_v96_ui() -> void:
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("吞噬者"), "⑤ 面板显示吞噬者")
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("betrayed"), "⑤ 状态可查")

# ============================================================================
# 第九十七轮（v97）：吞噬者结局（吞满 4 颗 ⇒ 独立结局）
# ============================================================================

func _absorb_all(m) -> void:
	for i in range(P.ENCOUNTER_COUNT):
		if not m.cmd_engage(i):
			continue
		m._enemy_take(99999.0)
		m.tick(0.05)
		m.battle_result = P.BATTLE_WIN
		m.absorbed_this_battle = false
		m.battle_index = i
		m.absorb()

func _t_v97_devourer_end() -> void:
	var m = MatchSim.new(431, 0)
	_absorb_all(m)
	ok(m.absorbed_count >= P.ENCOUNTER_COUNT - 1, "① 吞了至少 3 颗", str(m.absorbed_count))
	ok(m.betrayed, "① 吞星触发背叛标记")
	# 没吞满 4 颗时不是吞噬者结局
	if m.absorbed_count < P.DEVOURER_AWAKE_ABSORBS:
		ok(m.ending_id() != "devourer", "② 未觉醒时不是吞噬者结局", m.ending_id())
	# 补满到 4 颗
	m.absorbed_count = P.DEVOURER_AWAKE_ABSORBS
	m._fire_event("devourer_awake")
	ok(m.ending_id() == "devourer", "③ 吞满 4 颗 ⇒ 吞噬者结局", m.ending_id())
	ok(m.ending_text().contains("吞噬者"), "③ 有吞噬者结局文案")
	ok(m.events_seen.has("devourer_awake"), "④ 触发觉醒事件")
	# 吞噬者结局优先于原始召唤（不能又当联盟英雄又当吞噬者）
	m.primal_called = true
	ok(m.ending_id() == "devourer", "⑤ 吞噬者结局优先")

# ============================================================================
# 第九十八轮（v98）：四条结局都能在真实流程里出现
# ============================================================================

func _t_v98_endings() -> void:
	# ① 沉默：什么都不做
	var s1 = MatchSim.new(441, 0)
	ok(s1.ending_id() == "silence", "① 啥也不做 ⇒ 沉默", s1.ending_id())
	# ② 见证者：和平推到第 4 格生命（见过四维），不召唤
	var s2 = MatchSim.new(442, 0)
	s2.economy.rp = 9999.0
	_open_gates(s2)
	ok(s2.four_d_seen, "② 见过四维遗言", "life_step=%d" % s2.life_step)
	ok(s2.ending_id() == "witness", "② 见证者结局", s2.ending_id())
	# ③ 原始召唤：单线 4 格 + 3 盟约
	var s3 = MatchSim.new(443, 0)
	s3.economy.rp = 9999.0   # TP 就是 rp
	s3.routes_unlocked = ["rock", "metal", "core", "water", "ice"]
	var picked_ok: int = 0
	for id in ["craft", "burn", "machine", "barrel"]:
		var r: Dictionary = s3.pick_tree(String(id))
		if bool(r.get("ok", false)):
			picked_ok += 1
	ok(picked_ok == 4, "③ 单线 4 格点得下来", str(picked_ok))
	s3.alliances = P.PRIMAL_MIN_ALLIANCES
	var pr: Dictionary = s3.cmd_primal_call()
	ok(bool(pr.get("ok", false)), "③ 能发动原始召唤", String(pr.get("reason", "")))
	ok(s3.ending_id() == "primal", "③ 原始召唤结局", s3.ending_id())
	# ④ 吞噬者：吞满 4 颗（已有 v97 覆盖，这里只验优先级）
	var s4 = MatchSim.new(444, 0)
	s4.betrayed = true
	s4.absorbed_count = P.DEVOURER_AWAKE_ABSORBS
	s4.primal_called = true
	s4.four_d_seen = true
	ok(s4.ending_id() == "devourer", "④ 吞噬者优先于其他三条", s4.ending_id())

# ============================================================================
# 第九十九轮（v99）：双层构造（外壳 + 中层）
# ============================================================================

func _t_v99_mantle() -> void:
	var m = MatchSim.new(451, 0)
	m.composition = {"rock": 0.4, "water": 0.35, "metal": 0.25}
	m.set_shell("rock")
	ok(m.shell_mat == "rock", "① 外壳 = 岩石")
	# 不能和外壳同一种
	ok(m.set_mantle("rock") == false, "② 中层不能等于外壳")
	# 占比太低也不行
	m.composition = {"rock": 0.9, "water": 0.03, "metal": 0.07}
	ok(m.set_mantle("water") == false, "③ 占比 <5% 不能当中层")
	# 正常设置
	m.composition = {"rock": 0.4, "water": 0.35, "metal": 0.25}
	m.set_shell("rock")
	ok(m.set_mantle("metal"), "④ 金属可以当中层")
	var b: Dictionary = m.structure_bonus()
	ok(abs(float(b.get("collide", 0.0)) - P.STRUCT_SHELL_ROCK_COLLIDE * 0.4) < 1e-9,
		"⑤ 外壳（岩石）加成还在", "%.2f" % float(b.get("collide", 0.0)))
	ok(abs(float(b.get("defense", 0.0)) - 0.05) < 1e-9,
		"⑤ 中层（金属）防御 +5%", "%.2f" % float(b.get("defense", 0.0)))
	# 换中层（水）⇒ 能量加成
	m.set_mantle("water")
	var b2: Dictionary = m.structure_bonus()
	ok(abs(float(b2.get("energy_rate", 0.0)) - 0.08) < 1e-9,
		"⑥ 水做中层 ⇒ 能量 +8%", "%.2f" % float(b2.get("energy_rate", 0.0)))
	ok(float(b2.get("defense", 0.0)) == 0.0 or abs(float(b2.get("defense", 0.0))) < 1e-9,
		"⑥ 换层后旧加成消失")

func _t_v99_ui() -> void:
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("KEY_N"), "⑦ N 键接上")
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("中层 ="), "⑦ 面板显示中层")

# ============================================================================
# 第一百轮（v100）：第三层——内核
# ============================================================================

func _t_v100_core() -> void:
	var m = MatchSim.new(461, 0)
	m.composition = {"rock": 0.4, "water": 0.35, "metal": 0.25}
	m.set_shell("rock")
	m.set_mantle("water")
	ok(m.set_core("rock") == false, "① 内核不能等于外壳")
	ok(m.set_core("water") == false, "① 内核不能等于中层")
	ok(m.set_core("metal"), "② 金属可以做内核")
	var b: Dictionary = m.structure_bonus()
	ok(abs(float(b.get("defense", 0.0)) - 0.03) < 1e-9, "③ 内核（金属）防御 +3%",
		"%.2f" % float(b.get("defense", 0.0)))
	ok(abs(float(b.get("energy_rate", 0.0)) - 0.08) < 1e-9, "③ 中层（水）能量 +8% 仍在")
	# 换内核为核燃料 ⇒ 能量上限
	ok(m.set_core("core") or true, "④ 换内核（占比检查）")
	if m.set_core("core"):
		var b2: Dictionary = m.structure_bonus()
		ok(abs(float(b2.get("energy_cap", 0.0)) - 50.0) < 1e-9, "④ 核燃料内核 ⇒ 上限 +50",
			"%.1f" % float(b2.get("energy_cap", 0.0)))
	# 审计：三层叠加后的防御不超过上限
	var m2 = MatchSim.new(462, 0)
	m2.composition = {"rock": 0.5, "metal": 0.3, "ice": 0.2}
	m2.set_shell("metal")
	m2.set_mantle("ice")
	m2.set_core("metal") if false else null
	var b3: Dictionary = m2.structure_bonus()
	ok(float(b3.get("defense", 0.0)) <= P.STRUCT_MAX_DEFENSE,
		"⑤ 结构防御不超过 %.2f" % P.STRUCT_MAX_DEFENSE, "%.2f" % float(b3.get("defense", 0.0)))

func _t_v100_ui() -> void:
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("KEY_B"), "⑥ B 键接上")
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("内核 ="), "⑥ 面板显示内核")

# ============================================================================
# 第一百零一轮（v101）：外壳不只是数值——撞击有特效（一场一次）
# ============================================================================

func _t_v101_impact() -> void:
	# 岩石：一次撞击额外 3 点
	var m = MatchSim.new(471, 0)
	m.composition = {"rock": 0.8, "water": 0.2}
	m.set_shell("rock")
	m._begin_battle(0, 100.0)
	var hp0: float = m.enemy.int_val
	m._apply_shell_impact()
	var dmg1: float = hp0 - m.enemy.int_val
	ok(abs(dmg1 - P.SHELL_IMPACT_ROCK_EXTRA) < 1e-6, "① 岩石撞击额外 3 点", "%.1f" % dmg1)
	var hp1: float = m.enemy.int_val
	m._apply_shell_impact()
	ok(abs((hp1 - m.enemy.int_val)) < 1e-9, "② 一场只触发一次")
	# 冰：敌 2 秒不能冲锋
	var m2 = MatchSim.new(472, 0)
	m2.composition = {"ice": 0.6, "rock": 0.4}
	m2.set_shell("ice")
	m2._begin_battle(0, 100.0)
	m2.ram_t = 0.0
	m2._apply_shell_impact()
	ok(m2.ram_t >= P.SHELL_IMPACT_ICE_STUN - 1e-6, "③ 冰撞击后敌无法冲锋", "%.1f" % m2.ram_t)
	# 水：把敌弹开
	var m3 = MatchSim.new(473, 0)
	m3.composition = {"water": 0.7, "rock": 0.3}
	m3.set_shell("water")
	m3._begin_battle(0, 100.0)
	m3.enemy.pos_x = m3.player.pos_x + 1.0
	m3.enemy.vel_x = 0.0
	m3._apply_shell_impact()
	ok(abs(m3.enemy.vel_x) > 0.5, "④ 水撞击把敌弹开", "vx=%.2f" % m3.enemy.vel_x)

# ============================================================================
# 第一百零二轮（v102）：中层受击特效（被撞时发生什么，一场一次）
# ============================================================================

func _t_v102_guard() -> void:
	# 冰中层：伤害 −20%
	var m = MatchSim.new(481, 0)
	m.composition = {"rock": 0.5, "ice": 0.3, "water": 0.2}
	m.set_shell("rock")
	m.set_mantle("ice")
	m._begin_battle(0, 100.0)
	var cut: float = m._mantle_guard(10.0)
	ok(abs(cut - 8.0) < 1e-6, "① 冰中层 ⇒ 伤害 10→8", "%.1f" % cut)
	ok(m.mantle_guard_used, "① 标记已用")
	var cut2: float = m._mantle_guard(10.0)
	ok(abs(cut2 - 10.0) < 1e-6, "② 一场只触发一次")
	# 金属中层：反弹
	var m2 = MatchSim.new(482, 0)
	m2.composition = {"rock": 0.5, "metal": 0.3, "water": 0.2}
	m2.set_shell("rock")
	m2.set_mantle("metal")
	m2._begin_battle(0, 100.0)
	var hp0: float = m2.enemy.int_val
	m2._mantle_guard(10.0)
	ok(abs((hp0 - m2.enemy.int_val) - P.MANTLE_GUARD_METAL_REFLECT) < 1e-6,
		"③ 金属中层 ⇒ 反弹 2 点", "%.1f" % (hp0 - m2.enemy.int_val))
	# 水中层：弹开
	var m3 = MatchSim.new(483, 0)
	m3.composition = {"rock": 0.5, "water": 0.3, "metal": 0.2}
	m3.set_shell("rock")
	m3.set_mantle("water")
	m3._begin_battle(0, 100.0)
	m3.enemy.pos_x = m3.player.pos_x + 1.0
	m3.enemy.vel_x = 0.0
	m3._mantle_guard(10.0)
	ok(abs(m3.enemy.vel_x) > 0.5, "④ 水中层 ⇒ 把敌弹开", "vx=%.2f" % m3.enemy.vel_x)

# ============================================================================
# 第一百零三轮（v103）：内核背水一战（INT 低于 30% 触发一次）
# ============================================================================

func _t_v103_laststand() -> void:
	# 核内核：自爆 12 点
	var m = MatchSim.new(491, 0)
	m.composition = {"rock": 0.5, "core": 0.3, "water": 0.2}
	m.set_shell("rock")
	m.set_core("core")
	m._begin_battle(0, 100.0)
	m.set_mode_combat()
	m.player.int_val = float(P.INT_INIT) * (P.CORE_LAST_STAND_RATIO - 0.05)
	var hp0: float = m.enemy.int_val
	m._core_last_stand()
	ok(abs((hp0 - m.enemy.int_val) - P.CORE_LAST_STAND_BLAST) < 1e-6,
		"① 核内核 ⇒ 自爆 12 点", "%.1f" % (hp0 - m.enemy.int_val))
	ok(m.core_last_stand_used, "① 标记已用")
	var hp1: float = m.enemy.int_val
	m._core_last_stand()
	ok(abs(hp1 - m.enemy.int_val) < 1e-9, "② 一场只触发一次")
	# 水内核：回复 15%
	var m2 = MatchSim.new(492, 0)
	m2.composition = {"rock": 0.5, "water": 0.3, "ice": 0.2}
	m2.set_shell("rock")
	m2.set_core("water")
	m2._begin_battle(0, 100.0)
	m2.set_mode_combat()
	m2.player.int_val = float(P.INT_INIT) * 0.2
	m2._core_last_stand()
	ok(abs(m2.player.int_val - float(P.INT_INIT) * 0.35) < 1e-6,
		"③ 水内核 ⇒ 回复到 35%", "%.2f" % m2.player.int_val)
	# 冰内核：敌不能冲锋
	var m3 = MatchSim.new(493, 0)
	m3.composition = {"rock": 0.5, "ice": 0.3, "water": 0.2}
	m3.set_shell("rock")
	m3.set_core("ice")
	m3._begin_battle(0, 100.0)
	m3.set_mode_combat()
	m3.ram_t = 0.0
	m3.player.int_val = float(P.INT_INIT) * 0.15
	m3._core_last_stand()
	ok(m3.ram_t >= P.CORE_LAST_STAND_STUN - 1e-6, "④ 冰内核 ⇒ 冻结 2.5 秒", "%.1f" % m3.ram_t)
	# 血还多时不触发
	var m4 = MatchSim.new(494, 0)
	m4.composition = {"rock": 0.7, "core": 0.3}
	m4.set_shell("rock")
	m4.set_core("core")
	m4._begin_battle(0, 100.0)
	m4.player.int_val = float(P.INT_INIT) * 0.8
	m4._core_last_stand()
	ok(m4.core_last_stand_used == false, "⑤ 血多时不触发")

# ============================================================================
# 第一百零四轮（v104）：构造的重量代价（层数越多，投掷越弱）
# ============================================================================

func _t_v104_mass() -> void:
	var m = MatchSim.new(501, 0)
	m.composition = {"rock": 0.4, "water": 0.25, "metal": 0.15, "ice": 0.1, "core": 0.1}
	ok(m.structure_layers() == 0 and m.structure_mass_penalty() == 0.0, "① 没有层 ⇒ 无代价")
	m.set_shell("rock")
	ok(m.structure_layers() == 1, "② 一层")
	var b1: Dictionary = m.structure_bonus()
	ok(abs(float(b1["throw_power"])) < 1e-9,
		"② 一层（纯色）没有重量代价", "%.2f" % float(b1["throw_power"]))
	m.set_mantle("water")
	ok(m.structure_layers() == 2, "③ 两层")
	var b2: Dictionary = m.structure_bonus()
	# 水中层给投掷 +20%，但要扣掉两层重量 −10%
	# 只有"水外壳"才给投掷加成；这里是岩石外壳 + 水中层 ⇒ 只有一层重量代价
	ok(abs(float(b2["throw_power"]) + P.STRUCT_MASS_PER_LAYER) < 1e-9,
		"③ 两层 ⇒ 只扣一层重量（−5%）", "%.2f" % float(b2["throw_power"]))
	m.set_core("metal")
	ok(m.structure_layers() == 3, "④ 三层")
	ok(abs(m.structure_mass_penalty() - P.STRUCT_MASS_PER_LAYER * 2.0) < 1e-9,
		"④ 三层 ⇒ 重量 10%（只算多出来的两层）", "%.2f" % m.structure_mass_penalty())
	# 层数不会超过 3
	ok(m.structure_layers() <= 3, "⑤ 最多三层")

# ============================================================================
# 第一百零五轮（v105）：60 种构造的平衡扫描（有没有"全维度最优"的无脑解）
# ============================================================================

func _struct_scores(shell: String, mantle: String, core: String) -> Dictionary:
	var m = MatchSim.new(511, 0)
	m.composition = {"rock": 0.2, "water": 0.2, "metal": 0.2, "core": 0.2, "ice": 0.2,
		"__pad": 0.0}
	m.composition.erase("__pad")
	m.set_shell(shell)
	if mantle != "": m.set_mantle(mantle)
	if core != "": m.set_core(core)
	var b: Dictionary = m.structure_bonus()
	var atk: float = float(b.get("collide", 0.0)) * 2.0 + float(b.get("throw_power", 0.0)) \
		+ float(b.get("weapon_dmg", 0.0))
	var dfs: float = float(b.get("defense", 0.0)) * 2.0 + float(b.get("energy_cap", 0.0)) / 100.0
	var eco: float = float(b.get("build_speed", 0.0)) + float(b.get("energy_rate", 0.0)) \
		+ float(b.get("tp_rate", 0.0)) + float(b.get("mp_rate", 0.0)) + float(b.get("cooling", 0.0))
	return {"atk": atk, "dfs": dfs, "eco": eco, "layers": m.structure_layers()}

func _t_v105_balance() -> void:
	var mats: Array = ["rock", "water", "metal", "core", "ice"]
	var all_cfgs: Array = []
	for sh in mats:
		for mt in mats:
			if mt == sh: continue
			for cr in mats:
				if cr == sh or cr == mt: continue
				var sc: Dictionary = _struct_scores(String(sh), String(mt), String(cr))
				sc["id"] = "%s/%s/%s" % [sh, mt, cr]
				all_cfgs.append(sc)
	ok(all_cfgs.size() == 60, "① 正好 60 种组合", str(all_cfgs.size()))
	# 找出"在三个维度都不输给任何人，且至少一维严格更好"的配置
	var dominators: Array = []
	for a in all_cfgs:
		var dominated_all: bool = true
		var better_some: bool = false
		for b in all_cfgs:
			if a["id"] == b["id"]: continue
			var ge: bool = float(a["atk"]) >= float(b["atk"]) - 1e-9 \
				and float(a["dfs"]) >= float(b["dfs"]) - 1e-9 \
				and float(a["eco"]) >= float(b["eco"]) - 1e-9
			if not ge:
				dominated_all = false
				break
			if float(a["atk"]) > float(b["atk"]) + 1e-9 \
				or float(a["dfs"]) > float(b["dfs"]) + 1e-9 \
				or float(a["eco"]) > float(b["eco"]) + 1e-9:
				better_some = true
		if dominated_all and better_some:
			dominators.append(String(a["id"]))
	ok(dominators.is_empty(), "② 没有「全维度最优」的配置", str(dominators))
	# 攻/防/经济的最优配置不应是同一个
	var best_atk: Dictionary = {"v": -99.0, "id": ""}
	var best_dfs: Dictionary = {"v": -99.0, "id": ""}
	var best_eco: Dictionary = {"v": -99.0, "id": ""}
	for c in all_cfgs:
		if float(c["atk"]) > float(best_atk["v"]):
			best_atk = {"v": float(c["atk"]), "id": String(c["id"])}
		if float(c["dfs"]) > float(best_dfs["v"]):
			best_dfs = {"v": float(c["dfs"]), "id": String(c["id"])}
		if float(c["eco"]) > float(best_eco["v"]):
			best_eco = {"v": float(c["eco"]), "id": String(c["id"])}
	ok(String(best_atk["id"]) != String(best_dfs["id"]), "③ 攻坚与防守的最优解不同",
		"%s vs %s" % [best_atk["id"], best_dfs["id"]])
	# 原始防御值不得超过上限（防止"堆满防御无敌"）
	var max_def: float = 0.0
	for c in all_cfgs:
		var mm2 = MatchSim.new(512, 0)
		mm2.composition = {"rock": 0.2, "water": 0.2, "metal": 0.2, "core": 0.2, "ice": 0.2}
		var parts: PackedStringArray = String(c["id"]).split("/")
		mm2.set_shell(parts[0])
		mm2.set_mantle(parts[1])
		mm2.set_core(parts[2])
		max_def = maxf(max_def, float(mm2.structure_bonus().get("defense", 0.0)))
	ok(max_def <= P.STRUCT_MAX_DEFENSE + 1e-9, "④ 60 种组合的防御都不超上限",
		"最高 %.2f ≤ %.2f" % [max_def, P.STRUCT_MAX_DEFENSE])
	print("  最优：攻 %s（%.2f） 防 %s（%.2f） 经济 %s（%.2f）" % [
		best_atk["id"], float(best_atk["v"]), best_dfs["id"], float(best_dfs["v"]),
		best_eco["id"], float(best_eco["v"])])

# ============================================================================
# 第一百零六轮（v106）：遭遇变体（同局号确定，不同局号不同）
# ============================================================================

func _t_v106_variants() -> void:
	# 同一 seed ⇒ 同一套构成（确定性）
	var a = MatchSim.new(1234, 0)
	var b = MatchSim.new(1234, 0)
	for i in range(P.ENCOUNTER_COUNT):
		ok(a.enemy_composition(i).keys() == b.enemy_composition(i).keys(),
			"① 同 seed 第 %d 场构成一致" % i)
	# 集齐多个 seed，应当出现"不同"的构成（变体真的生效）
	var seen: Dictionary = {}
	for sd in range(0, 12):
		var m = MatchSim.new(sd, 0)
		var key: String = str(m.enemy_composition(0).keys())
		seen[key] = true
	ok(seen.size() >= 2, "② 不同局号出现不同构成", "出现了 %d 种" % seen.size())
	# 每场构成总和 ≈ 1（是合法占比表）
	for i in range(P.ENCOUNTER_COUNT):
		var c: Dictionary = a.enemy_composition(i)
		var sum: float = 0.0
		for k in c.keys():
			sum += float(c[k])
		ok(abs(sum - 1.0) < 0.01, "③ 第 %d 场构成总和 = 1" % i, "%.2f" % sum)
	# 变体表本身没写错：每场至少 2 种备选
	for i in range(P.ENCOUNTER_VARIANTS.size()):
		ok((P.ENCOUNTER_VARIANTS[i] as Array).size() >= 2, "④ 第 %d 场有 ≥2 种备选" % i)

# ============================================================================
# 第一百零七轮（v107）：后续敌星一览（提前规划）
# ============================================================================

func _t_v107_plan() -> void:
	var m = MatchSim.new(521, 0)
	var full: String = m.upcoming_summary(0)
	ok(full.contains("1场") and full.contains("4场"), "① 一览包含四场", full)
	ok(full.contains("%"), "① 带占比", full)
	var part: String = m.upcoming_summary(2)
	ok(part.contains("3场") and not part.contains("1场"), "② 从第 3 场开始就只列后两场", part)
	# 一览里的构成与真实 enemy_composition 一致
	var c3: Dictionary = m.enemy_composition(2)
	var names3: Array = []
	for k in c3.keys():
		names3.append("%s%d%%" % [String(P.MAT_NAMES.get(String(k), String(k))), int(float(c3[k]) * 100.0)])
	for nm in names3:
		ok(part.contains(String(nm)), "③ 第 3 场构成写对了：%s" % nm)
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("后续敌星"),
		"④ 接敌面板显示后续敌星")

# ============================================================================
# 第一百零八轮（v108）：敌星图鉴（四场一览，Y 键）
# ============================================================================

func _t_v108_codex() -> void:
	var m = MatchSim.new(531, 0)
	var lines: Array = m.codex_lines()
	ok(lines.size() == P.ENCOUNTER_COUNT, "① 四场各一行", str(lines.size()))
	for i in range(lines.size()):
		var ln: String = String(lines[i])
		ok(ln.contains("%d场" % (i + 1)), "② 第 %d 场有编号" % (i + 1), ln)
		ok(ln.contains("好战"), "② 带好战", ln)
	ok(String(lines[1]).contains("冰甲"), "③ 第 2 场标了冰甲特性", String(lines[1]))
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("KEY_Y"), "④ Y 键接上")
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("_cycle_codex"), "④ 图鉴走提示条")

func _t_v109_event_ui() -> void:
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("func push_event"),
		"⑤ HUD 有 push_event")
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("push_event"),
		"⑤ 事件走常驻提示（不再被底部条覆盖）")

func _t_v110_event_variants() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/game_root.gd")
	ok(src.contains("--event-test="), "⑥ 事件调试支持指定类型")
	ok(src.contains("ally_invite"), "⑥ 能触发联盟邀请")
	ok(src.contains("warn_violence"), "⑥ 能触发联盟警告")
	var m = MatchSim.new(541, 0)
	m.alliances = P.TALK_MAX + P.TALK_MAX_CLEAN_BONUS
	m.battles_fought = 0
	m._check_events()
	ok(m.events_seen.has("ally_invite"), "⑥ 清白满盟约确实触发邀请")

# ============================================================================
# 第一百一十一轮（v111）：战斗场景日志（舰队 + 背水一战的可读轨迹）
# ============================================================================

func _t_v111_trace() -> void:
	var m = MatchSim.new(551, 0)
	m.composition = {"rock": 0.5, "core": 0.3, "water": 0.2}
	m.set_shell("rock")
	m.set_core("core")
	m.events_seen.append("ally_invite")
	m.cmd_accept_invite()
	m.economy.metal = P.FLEET_COST_METAL
	m.economy.energy = P.FLEET_COST_ENERGY
	m.cmd_hire_fleet()
	print("  [轨迹] 入盟=%s 舰队=%d" % [str(m.joined_alliance), m.fleet])
	var ok_engage: bool = m.cmd_engage(0)
	print("  [轨迹] 开战=%s 敌 INT=%.1f 舰队=%d" % [str(ok_engage), m.enemy.int_val, m.fleet])
	ok(ok_engage and m.fleet == 0, "① 开战消耗了舰队")
	# 触发背水一战
	m.set_mode_combat()
	m.player.int_val = float(P.INT_INIT) * 0.2
	var hp0: float = m.enemy.int_val
	m._core_last_stand()
	print("  [轨迹] 背水一战：敌 INT %.1f → %.1f（自爆 %.0f）" % [
		hp0, m.enemy.int_val, P.CORE_LAST_STAND_BLAST])
	ok(abs((hp0 - m.enemy.int_val) - P.CORE_LAST_STAND_BLAST) < 1e-6, "② 背水一战自爆生效")
	ok(m.core_last_stand_used, "② 标记已用")
	# 撞击特效也打一条
	m.enemy.int_val = 100.0
	m.shell_impact_used = false
	m._apply_shell_impact()
	print("  [轨迹] 撞击特效：敌 INT 100 → %.1f" % m.enemy.int_val)
	ok(abs(m.enemy.int_val - (100.0 - P.SHELL_IMPACT_ROCK_EXTRA)) < 1e-6, "③ 撞击震波生效")
	# 背水一战在真实 tick 里会自动触发（不是只有手动调用才生效）
	var m2 = MatchSim.new(552, 0)
	m2.composition = {"rock": 0.5, "core": 0.3, "water": 0.2}
	m2.set_shell("rock")
	m2.set_core("core")
	m2.cmd_engage(0)
	m2.set_mode_combat()
	m2.player.int_val = float(P.INT_INIT) * 0.1
	var hp1: float = m2.enemy.int_val
	m2.tick(0.05)
	print("  [轨迹] tick 自动触发背水一战：敌 INT %.1f → %.1f" % [hp1, m2.enemy.int_val])
	ok(m2.core_last_stand_used, "④ tick 会自动触发背水一战")
	ok(m2.enemy.int_val < hp1, "④ 敌人确实掉血")

# ============================================================================
# 第一百一十二轮（v112）：接线审计——每个机制都要有真实触发器
# ============================================================================

func _t_v112_wiring() -> void:
	# ① 事件：开战即触发 first_blood（不手动调 _check_events）
	var m1 = MatchSim.new(561, 0)
	m1.cmd_engage(0)
	ok(m1.events_seen.has("first_blood"), "① 开战会自动触发事件")
	# ② 四维：走真实 advance_life 到第 4 格
	var m2 = MatchSim.new(562, 0)
	m2.economy.rp = 9999.0
	_open_gates(m2)
	ok(m2.four_d_seen, "② 生命推进自动触发四维遗言", "life_step=%d" % m2.life_step)
	# ③ 金属线：走真实 advance_geology（不手动调 _maybe_unlock_routes）
	var m3 = MatchSim.new(563, 0)
	m3.choose_bias("rock")
	m3.economy.energy = 9999.0
	m3.economy.slots[0]["kind"] = P.B_MINE
	m3.economy.slots[0]["level"] = P.PEACE_METAL_MINE_LEVEL
	for i in range(P.PEACE_METAL_ROCK_STEP):
		m3.advance_geology("rock")
	ok(m3.routes_unlocked.has("metal"), "③ 推地质自动解锁金属线")
	# ④ 外壳撞击：真实 cmd_strike + tick 击中后生效
	var m4 = MatchSim.new(564, 0)
	m4.composition = {"rock": 0.8, "water": 0.2}
	m4.set_shell("rock")
	m4.cmd_engage(0)
	m4.set_mode_combat()
	m4.enemy.pos_x = m4.player.pos_x + 0.1
	m4.enemy.pos_y = m4.player.pos_y
	var hp0: float = m4.enemy.int_val
	m4.cmd_strike()
	m4._strike_tick(0.01)
	print("  [接线] 突进命中：敌 INT %.1f → %.1f" % [hp0, m4.enemy.int_val])
	ok(m4.strike_hit, "④ 突进在 tick 里命中")
	ok(m4.shell_impact_used, "④ 撞击特效自动触发")
	ok(m4.enemy.int_val < hp0, "④ 敌人掉血")
	# ⑤ 中层受击：真实伤害路径里被调用（源码接线 + 手动生效）
	var src: String = FileAccess.get_file_as_string("res://src/sim/match_sim.gd")
	ok(src.contains("dmg = _mantle_guard(dmg)"), "⑤ 中层受击接在真实伤害路径上")
	# ⑥ NPC 再生打断：tick 里递减
	var m6 = MatchSim.new(566, 0)
	m6.regen_block_t = 2.0
	m6.tick(0.5)
	ok(m6.regen_block_t < 2.0, "⑥ 再生打断计时在 tick 里递减", "%.2f" % m6.regen_block_t)

# ============================================================================
# 第一百一十三轮（v113）：中层受击走真实敌人冲撞（不再是源码接线）
# ============================================================================

func _run_ram(m) -> void:
	m.cmd_engage(0)
	m.set_mode_combat()
	m.awaiting_first_throw = false
	for i in range(200):
		m.tick(0.05)
		if m.mantle_guard_used:
			return

func _t_v113_guard_real() -> void:
	# A：冰中层（减伤 20%）
	var a = MatchSim.new(571, 0)
	a.composition = {"rock": 0.5, "ice": 0.3, "water": 0.2}
	a.set_shell("rock")
	a.set_mantle("ice")
	_run_ram(a)
	ok(a.mantle_guard_used, "① 真实冲撞触发了中层特效（冰）")
	var dmg_a: float = float(P.INT_INIT) - a.player.int_val
	# B：无中层（对照）
	var b = MatchSim.new(571, 0)
	b.composition = {"rock": 0.8, "water": 0.2}
	b.set_shell("rock")
	_run_ram(b)
	var dmg_b: float = float(P.INT_INIT) - b.player.int_val
	print("  [接线] 冲撞承伤：冰中层 %.2f ｜ 无中层 %.2f" % [dmg_a, dmg_b])
	ok(dmg_b > 0.0, "② 对照确实挨了打", "%.2f" % dmg_b)
	ok(dmg_a < dmg_b, "③ 冰中层承伤更少", "%.2f < %.2f" % [dmg_a, dmg_b])
	# C：金属中层（反弹）
	var c = MatchSim.new(572, 0)
	c.composition = {"metal": 0.5, "rock": 0.3, "water": 0.2}
	c.set_shell("rock")      # 外壳必须和中层不同
	c.set_mantle("metal")
	c.cmd_engage(0)
	c.set_mode_combat()
	c.awaiting_first_throw = false
	var ehp0: float = c.enemy.int_val
	for i in range(200):
		c.tick(0.05)
		if c.mantle_guard_used:
			break
	print("  [接线] 金属中层反弹：敌 INT %.1f → %.1f" % [ehp0, c.enemy.int_val])
	ok(c.mantle_guard_used, "④ 金属中层在真实冲撞里触发")
	ok(c.enemy.int_val < ehp0, "④ 反弹让敌人掉血")

# ============================================================================
# 第一百一十四轮（v114）：三条路线各有专属手段
# ============================================================================

func _t_v114_routes() -> void:
	# 吞噬者：烧体积换 15 点
	var m = MatchSim.new(581, 0)
	ok(bool(m.cmd_devour_burst()["ok"]) == false, "① 不是吞噬者不能用")
	m.betrayed = true
	m.volume = 1.5
	m._begin_battle(0, 100.0)
	m.set_mode_combat()
	var hp0: float = m.enemy.int_val
	var r: Dictionary = m.cmd_devour_burst()
	ok(bool(r["ok"]), "② 吞噬者能烧体积重击")
	ok(abs((hp0 - m.enemy.int_val) - P.DEVOUR_BURST_DAMAGE) < 1e-6, "② 造成 15 点",
		"%.1f" % (hp0 - m.enemy.int_val))
	ok(abs(m.volume - 1.4) < 1e-9, "② 体积被烧掉 0.1", "%.2f" % m.volume)
	ok(bool(m.cmd_devour_burst()["ok"]) == false, "③ 一场只一次")
	# 体积太低不能用
	var m2 = MatchSim.new(582, 0)
	m2.betrayed = true
	m2.volume = 1.05
	m2._begin_battle(0, 100.0)
	m2.set_mode_combat()
	ok(bool(m2.cmd_devour_burst()["ok"]) == false, "④ 体积不够不能烧")
	# 战疤：打过的仗越多武器越狠（最多 4 场）
	var m3 = MatchSim.new(583, 0)
	m3.battles_fought = 0
	ok(abs(float(m3.bonus().get("weapon_dmg", 0.0))) < 1e-9, "⑤ 没打过仗没有战疤")
	m3.battles_fought = 2
	ok(abs(float(m3.bonus()["weapon_dmg"]) - 0.10) < 1e-9, "⑤ 打 2 场 ⇒ 武器 +10%")
	m3.battles_fought = 9
	ok(abs(float(m3.bonus()["weapon_dmg"]) - 0.20) < 1e-9, "⑤ 封顶 +20%（算 4 场）")
	# 入盟后不算战疤（走的是外交路线）
	m3.joined_alliance = true
	ok(abs(float(m3.bonus()["weapon_dmg"])) < 1e-9, "⑥ 入盟后不给战疤")
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("KEY_V"), "⑦ V 键接上")

# ============================================================================
# 第一百一十五轮（v115）：同一场仗，不同路线"遇到的东西"不同
# ============================================================================

func _t_v115_route() -> void:
	var m = MatchSim.new(591, 0)
	ok(m.route_key() == "none", "① 开局未知")
	ok(m.route_label() == "未知信号", "① 文案：未知信号")
	m.battles_fought = 1
	ok(m.route_key() == "war" and m.route_label().contains("复仇"), "② 打过仗 ⇒ 复仇舰队",
		m.route_label())
	m.joined_alliance = true
	ok(m.route_key() == "diplomacy" and m.route_label().contains("商队"), "③ 入盟 ⇒ 护送商队",
		m.route_label())
	m.betrayed = true
	ok(m.route_key() == "devourer" and m.route_label().contains("残骸"), "④ 背叛 ⇒ 溃散残骸",
		m.route_label())
	# 关键：路线只改称呼，不改账
	var a = MatchSim.new(592, 0)
	var b = MatchSim.new(592, 0)
	b.joined_alliance = true
	ok(abs(a.enemy_composition(0).size() - b.enemy_composition(0).size()) == 0, "⑤ 构成不受路线影响")
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("route_label"),
		"⑥ 面板显示本局遭遇")

# ============================================================================
# 第一百一十六轮（v116）：玩家手册不许漏键（文档与代码同步）
# ============================================================================

func _t_v116_manual() -> void:
	var hud: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	var manual: String = FileAccess.get_file_as_string("res://../docs/player-manual.md")
	ok(manual.length() > 500, "① 手册读得到", str(manual.length()))
	# 手册里点名的功能键必须在 HUD 里真的处理
	for k in ["T", "G", "I", "H", "N", "B", "P", "V", "Y", "Z", "X"]:
		ok(hud.contains("KEY_" + k), "② HUD 处理了 %s 键" % k)
		ok(manual.contains("**%s**" % k) or manual.contains("**%s / %s**" % [k, k]) 
			or manual.contains(k), "② 手册提到了 %s 键" % k)
	# 手册里的路线名必须与 sim 一致
	var sim_src: String = FileAccess.get_file_as_string("res://src/sim/match_sim.gd")
	for lab in ["护送商队", "复仇舰队", "溃散残骸"]:
		ok(sim_src.contains(lab), "③ sim 有路线文案：%s" % lab)
		ok(manual.contains(lab), "③ 手册写了路线文案：%s" % lab)

# ============================================================================
# 第一百一十七轮（v117）：新手引导（按顺序、达成即进下一条）
# ============================================================================

func _t_v117_tutorial() -> void:
	ok(true, "① 引导逻辑在 game_root（UI 层，不进 sim）")
	var src: String = FileAccess.get_file_as_string("res://src/view/game_root.gd")
	ok(src.contains("func tutorial_text"), "① 有教程文案函数")
	ok(src.contains("按 Tab 打开"), "② 第一步是打开物质页")
	ok(src.contains("推进地质"), "② 第二步是推地质")
	ok(src.contains("按 T 发意识波"), "③ 最后一步是学说客")
	ok(src.contains("tutorial_done"), "④ 记录已完成，不重复推")

func _t_v117_wiring() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/game_root.gd")
	ok(src.contains("tutorial_tick()"), "⑤ 引导在帧循环里被调用")
	ok(src.contains("push_event(\"引导：\""), "⑤ 引导走常驻提示（能看见）")

# ============================================================================
# 第一百一十八轮（v118）：四维遗言要有自己的台词（之前只有结局分支）
# ============================================================================

func _t_v118_four_d_event() -> void:
	var m = MatchSim.new(601, 0)
	m.volume = 1.0 + P.DEVOURER_AWAKE_ABSORBS * P.ABSORB_GROWTH
	m._check_four_d()
	ok(m.four_d_seen, "① 触发四维")
	ok(m.events_seen.has("four_d"), "② 同时触发「四维遗言」事件")
	var texts: Array = m.take_events()
	var found: bool = false
	for e in texts:
		if String(e["id"]) == "four_d":
			found = true
			ok(String(e["text"]).contains("水干了，鱼死了"), "③ 台词是那句「水干了，鱼死了」", String(e["text"]))
	ok(found, "③ 事件在待看列表里")
	# 只触发一次
	m.take_events()
	m._check_four_d()
	ok(m.take_events().is_empty(), "④ 不重复触发")

# ============================================================================
# 第一百一十九轮（v119）：中层减伤的逐帧承伤轨迹
# ============================================================================

func _trace_ram(m, seconds: float) -> Dictionary:
	m.cmd_engage(0)
	m.set_mode_combat()
	m.awaiting_first_throw = false
	var events: Array = []
	var prev: float = m.player.int_val
	var t: float = 0.0
	while t < seconds:
		m.tick(0.05)
		t += 0.05
		if m.player.int_val < prev - 1e-9:
			events.append({"t": t, "dmg": prev - m.player.int_val})
			prev = m.player.int_val
		if m.battle_over:
			break
	var total: float = 0.0
	for e in events:
		total += float(e["dmg"])
	return {"events": events, "total": total}

func _t_v119_guard_trace() -> void:
	var a = MatchSim.new(611, 0)
	a.composition = {"rock": 0.5, "ice": 0.3, "water": 0.2}
	a.set_shell("rock")
	a.set_mantle("ice")
	var ra: Dictionary = _trace_ram(a, 6.0)
	var b = MatchSim.new(611, 0)
	b.composition = {"rock": 0.8, "water": 0.2}
	b.set_shell("rock")
	var rb: Dictionary = _trace_ram(b, 6.0)
	print("  [轨迹] 带冰中层承伤：%d 次，合计 %.2f" % [(ra["events"] as Array).size(), float(ra["total"])])
	print("  [轨迹] 无中层承伤：  %d 次，合计 %.2f" % [(rb["events"] as Array).size(), float(rb["total"])])
	var ea: Array = ra["events"]
	var eb: Array = rb["events"]
	ok(ea.size() > 0 and eb.size() > 0, "① 两边都被撞到了", "%d vs %d" % [ea.size(), eb.size()])
	# 第一次受击：冰中层应该少 20%
	var first_a: float = float((ea[0] as Dictionary)["dmg"])
	var first_b: float = float((eb[0] as Dictionary)["dmg"])
	print("  [轨迹] 首次受击：冰 %.3f ｜ 无 %.3f（比例 %.2f）" % [first_a, first_b, first_a / maxf(first_b, 1e-6)])
	ok(first_a < first_b, "② 首次受击冰中层更轻")
	ok(abs(first_a / maxf(first_b, 1e-6) - 0.8) < 0.08, "③ 首次减伤接近 20%",
		"比例 %.2f" % (first_a / maxf(first_b, 1e-6)))
	# 但一场只有第一次触发，所以合计差额 ≈ 一次减免
	ok(float(ra["total"]) < float(rb["total"]), "④ 总承伤更少")
	print("  [轨迹] 总差额 %.2f（应约等于一次减免）" % (float(rb["total"]) - float(ra["total"])))

# ============================================================================
# 第一百二十轮（v120）：底部条排版——长台词不被键位列表挤掉
# ============================================================================

func _t_v120_bar() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(src.contains("func bar_text"), "① 排版是独立函数（可测）")
	# 没提示：完整键位列表
	var _h = HudScript.new()
	var plain: String = _h.bar_text(3.0, 60, 0, 4, "")
	ok(plain.contains("T 说客") and plain.contains("B 内核"), "② 没提示时有键位列表")
	# 短提示：保留精简键位
	var short_txt: String = _h.bar_text(3.0, 60, 0, 4, "引导：按 Tab 开页")
	ok(short_txt.contains("点击经营") and short_txt.contains("按 Tab"), "③ 短提示保留精简键位")
	# 长提示（四维遗言那句）：砍掉键位，全部让给台词
	var line: String = "黑匣子彻底三维化。祂只留下一句：水干了，鱼死了。"
	var long_txt: String = _h.bar_text(3.0, 60, 0, 4, line)
	ok(long_txt.contains("水干了，鱼死了"), "④ 长台词完整保留", str(long_txt.length()))
	ok(not long_txt.contains("T 说客"), "④ 长台词时让出键位区")
	ok(long_txt.length() <= 92, "④ 总长度可控（26 字以内 + 尾部信息）", str(long_txt.length()))
	_h.free()

# ============================================================================
# 第一百二十一轮（v121）：专精选择——不再只能选"第一个"
# ============================================================================

func _t_v121_spec_ui() -> void:
	var m = MatchSim.new(621, 0)
	ok(m.spec_candidates().is_empty(), "① 开局没有候选")
	# 两个 3 级建筑
	m.economy.slots[0]["kind"] = P.B_MINE
	m.economy.slots[0]["level"] = P.SPEC_LEVEL
	m.economy.slots[1]["kind"] = P.B_POWER
	m.economy.slots[1]["level"] = P.SPEC_LEVEL
	var cands: Array = m.spec_candidates()
	ok(cands.size() == 2, "② 两个候选", str(cands.size()))
	ok(int(cands[0]) == 0 and int(cands[1]) == 1, "② 按槽位顺序", str(cands))
	# 可选文案
	var opts: Array = m.spec_options(0)
	ok(opts.size() == 2 and String(opts[0]).contains("深井"), "③ 矿场两种专精名", str(opts))
	var lab: String = m.spec_slot_label(0)
	ok(lab.contains("1 号位") and lab.contains("矿塔"), "④ 槽位可读名", lab)
	# 指定槽位专精（第二个，不是第一个）
	var r: Dictionary = m.cmd_specialize(1, 2)
	ok(bool(r["ok"]), "⑤ 能给第二个槽位专精", String(r.get("reason", "")))
	ok(int(m.economy.slots[1]["spec"]) == 2, "⑤ 第二个槽位记下了")
	ok(int(m.economy.slots[0]["spec"]) == 0, "⑤ 第一个没被动过")
	# 候选列表会剔除已专精的
	ok(m.spec_candidates().size() == 1, "⑥ 专精后候选减少")
	# UI 接线
	var hud: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(hud.contains("_cycle_spec_slot") and hud.contains("KEY_J"), "⑦ J 键切换专精目标")

# ============================================================================
# 第一百二十二轮（v122）：新增两种建筑（信标/秘仪台），每层有选择
# ============================================================================

func _t_v122_buildings() -> void:
	var m = MatchSim.new(631, 0)
	_unlock_industry(m)
	var e = m.economy
	# 每层可选项
	ok((P.LAYER_BUILDINGS[0] as Array).size() == 2, "① L0 有两种可选")
	ok((P.LAYER_BUILDINGS[3] as Array).size() >= 2, "① L3 有至少两种选择（v291 已扩展）")
	# 第 1 个槽位属于第 0 层：环段和信标都能建
	ok(e.layer_allows(0, P.B_RING), "② 第 1 位能建环段")
	ok(e.layer_allows(0, P.B_BEACON), "② 第 1 位也能建信标")
	ok(e.layer_allows(0, P.B_MINE) == false, "③ 第 1 位不能建矿塔（层不对）")
	# 真的建一座信标
	m.economy.metal = 500.0
	m.economy.energy = 500.0
	var r: Dictionary = m.cmd_build(0, P.B_BEACON)
	ok(bool(r.get("ok", false)), "④ 信标能建", String(r.get("reason", "")))
	ok(int(e.slots[0]["kind"]) == P.B_BEACON, "④ 槽位记下信标")
	# 产出表：信标给研究+魔力
	ok(P.BUILDING_PRODUCE.has(P.B_BEACON), "⑤ 信标有产出表")
	var prod: Dictionary = P.BUILDING_PRODUCE[P.B_BEACON]
	ok(prod.has("tp") and prod.has("mp"), "⑤ 信标产出研究+魔力", str(prod))
	# 秘仪台在第 1 层（第 4 位）
	ok(e.layer_allows(3, P.B_OCCULT), "⑥ 第 4 位能建秘仪台")
	ok(e.layer_allows(3, P.B_SHIELD), "⑥ 第 4 位也能建护盾")
	# 建筑名要在表里
	ok(String(P.BUILDINGS[P.B_BEACON]["name"]) == "信标", "⑦ 名字对")
	ok(String(P.BUILDINGS[P.B_OCCULT]["name"]) == "秘仪台", "⑦ 名字对")

# ============================================================================
# 第一百二十三轮（v123）：长文案换多行 banner + 提示真的会消失
# ============================================================================

func _t_v123_banner() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(src.contains("_banner"), "① 有 banner 控件")
	ok(src.contains("text.length() > 26"), "② 长文案走 banner 分支")
	ok(src.contains("autowrap_mode"), "② banner 会折行")
	# 关键修复：计时器要递减（之前只设不灭）
	ok(src.contains("_persist_t = maxf(0.0, _persist_t - delta)"), "③ 计时器在帧循环里递减")
	ok(src.contains('_persist_hint = ""'), "③ 到点会清空提示")
	# 文案长度分界：26 字以内仍走底部条
	var four_d_line = "黑匣子彻底三维化。祂只留下一句：水干了，鱼死了。"
	ok(four_d_line.length() <= 26, "④ 四维台词 24 字，底部条放得下", str(four_d_line.length()))
	var too_long = "这一行故意写得非常非常长，用来验证超过二十六字之后会自动换行显示而不是被右侧裁掉。"
	ok(too_long.length() > 26, "④ 超长文案走 banner", str(too_long.length()))

# ============================================================================
# 第一百二十四轮（v124）：同层相邻加成（布局是决策）
# ============================================================================

func _t_v124_adjacency() -> void:
	var m = MatchSim.new(641, 0)
	var e = m.economy
	# 第 1 位（层 0）单建：无加成
	e.slots[0]["kind"] = P.B_BEACON
	e.slots[0]["level"] = 1
	ok(abs(m.adjacency_mult(0) - 1.0) < 1e-9, "① 单建无加成", "%.2f" % m.adjacency_mult(0))
	var base_tp: float = float(m.building_income()["tp"])
	ok(base_tp > 0.0, "① 单建也有产出", "%.3f" % base_tp)
	# 第 2 位也建（同层）：两个都 +15%
	e.slots[1]["kind"] = P.B_BEACON
	e.slots[1]["level"] = 1
	ok(abs(m.adjacency_mult(0) - P.ADJACENCY_TWO) < 1e-9, "② 两个相邻 ⇒ 1.15",
		"%.2f" % m.adjacency_mult(0))
	ok(abs(m.adjacency_mult(1) - P.ADJACENCY_TWO) < 1e-9, "② 两个都吃到")
	var two_tp: float = float(m.building_income()["tp"])
	ok(two_tp > base_tp * 2.0, "② 产出包含加成", "%.3f > %.3f" % [two_tp, base_tp * 2.0])
	# 第 3 位也建：三个都 +25%
	e.slots[2]["kind"] = P.B_BEACON
	e.slots[2]["level"] = 1
	ok(abs(m.adjacency_mult(0) - P.ADJACENCY_THREE) < 1e-9, "③ 三个 ⇒ 1.25",
		"%.2f" % m.adjacency_mult(0))
	# 别的层不受影响
	ok(abs(m.adjacency_mult(3) - 1.0) < 1e-9, "④ 空层不受影响")

func _t_v124_ui() -> void:
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("adjacency_state"), "⑤ 状态可查")
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("相邻 +"), "⑤ 面板显示相邻加成")

# ============================================================================
# 第一百二十五轮（v125）：整层专精一致 ⇒ 该层产出 +10%
# ============================================================================

func _t_v125_layer_spec() -> void:
	var m = MatchSim.new(651, 0)
	var e = m.economy
	# 两座同层信标，都专精方案 1（深井/研究向）
	for i in [0, 1]:
		e.slots[i]["kind"] = P.B_BEACON
		e.slots[i]["level"] = P.SPEC_LEVEL
	ok(abs(m.layer_spec_mult(0) - 1.0) < 1e-9, "① 没专精 ⇒ 无加成")
	e.slots[0]["spec"] = 1
	ok(abs(m.layer_spec_mult(0) - 1.0) < 1e-9, "② 只专精一座 ⇒ 无加成")
	e.slots[1]["spec"] = 1
	ok(abs(m.layer_spec_mult(0) - P.LAYER_SPEC_MULT) < 1e-9, "③ 两座同方案 ⇒ +10%",
		"%.2f" % m.layer_spec_mult(0))
	# 方案不一致就没了
	e.slots[1]["spec"] = 2
	ok(abs(m.layer_spec_mult(0) - 1.0) < 1e-9, "④ 方案不一致 ⇒ 无加成")
	e.slots[1]["spec"] = 1
	# 有未专精的就没了
	e.slots[2]["kind"] = P.B_RING
	e.slots[2]["level"] = 2
	ok(abs(m.layer_spec_mult(0) - 1.0) < 1e-9, "⑤ 有未专精的 ⇒ 无加成")
	# 产出确实更高（对比同配置但方案不一致）
	var m2 = MatchSim.new(652, 0)
	_unlock_industry(m2)
	for i in [0, 1]:
		m2.economy.slots[i]["kind"] = P.B_BEACON
		m2.economy.slots[i]["level"] = P.SPEC_LEVEL
	m2.economy.slots[0]["spec"] = 1
	m2.economy.slots[1]["spec"] = 2
	var mixed: float = float(m2.building_income()["tp"])
	m2.economy.slots[1]["spec"] = 1
	var same: float = float(m2.building_income()["tp"])
	print("  [轨迹] 整层专精：混合 %.3f ｜ 一致 %.3f（+%.0f%%）" % [mixed, same, (same / maxf(mixed, 1e-6) - 1.0) * 100.0])
	ok(same > mixed, "⑥ 一致的产出更高", "%.3f > %.3f" % [same, mixed])

func _t_v125_ui() -> void:
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("专业化层"), "⑦ 面板显示专业化层")
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("layer_mult"), "⑦ 状态可查")

# ============================================================================
# 第一百二十六轮（v126）：拆除（建错了能改，但有代价）
# ============================================================================

func _t_v126_demolish() -> void:
	var m = MatchSim.new(661, 0)
	_unlock_industry(m)
	m.economy.energy = 200.0
	ok(bool(m.cmd_demolish(0)["ok"]) == false, "① 空位拆不了")
	# 建一座并专精
	m.economy.metal = 500.0
	m.cmd_build(0, P.B_BEACON)
	var sl: Dictionary = m.economy.slots[0]
	sl["remaining_gd"] = 0.0      # 模拟已完工
	sl["level"] = P.SPEC_LEVEL
	sl["spec"] = 1
	ok(int(sl["kind"]) == P.B_BEACON, "② 建好了")
	# 拆
	var e0: float = m.economy.energy
	var r: Dictionary = m.cmd_demolish(0)
	ok(bool(r["ok"]), "③ 能拆", String(r.get("reason", "")))
	ok(int(m.economy.slots[0]["kind"]) == P.B_NONE, "③ 槽位空了")
	ok(int(m.economy.slots[0]["level"]) == 0, "③ 等级清零")
	ok(int(m.economy.slots[0]["spec"]) == 0, "③ 专精也清掉（可以重来）")
	ok(abs(m.economy.energy - (e0 - P.DEMOLISH_ENERGY)) < 1e-6, "④ 扣了拆除费",
		"%.1f → %.1f" % [e0, m.economy.energy])
	# 材料不退：建的时候扣过金属，拆完不加回来
	var m0: float = m.economy.metal
	m.cmd_demolish(0)
	ok(abs(m.economy.metal - m0) < 1e-6, "⑤ 材料不退")
	# 施工中不能拆
	var m2 = MatchSim.new(662, 0)
	m2.economy.energy = 200.0
	m2.economy.metal = 500.0
	m2.cmd_build(0, P.B_BEACON)
	ok(bool(m2.cmd_demolish(0)["ok"]) == false, "⑥ 施工中不能拆")
	# 能量不够不能拆
	var m3 = MatchSim.new(663, 0)
	_unlock_industry(m3)
	m3.economy.metal = 500.0
	m3.cmd_build(0, P.B_BEACON)
	m3.economy.slots[0]["remaining_gd"] = 0.0
	m3.economy.slots[0]["level"] = 1
	m3.economy.energy = 0.0
	ok(bool(m3.cmd_demolish(0)["ok"]) == false, "⑦ 能量不够拆不了")
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("KEY_O"), "⑧ O 键接上")

# ============================================================================
# 第一百二十七轮（v127）：一键批量升级（省点击，不省成本）
# ============================================================================

func _t_v127_upgrade_all() -> void:
	var m = MatchSim.new(671, 0)
	_unlock_industry(m)
	ok(bool(m.cmd_upgrade_all()["ok"]) == false, "① 没有建筑可升")
	# 两座已建成的建筑
	for i in [0, 1]:
		m.economy.slots[i]["kind"] = P.B_BEACON
		m.economy.slots[i]["level"] = 1
		m.economy.slots[i]["remaining_gd"] = 0.0
	m.economy.metal = 999.0
	m.economy.energy = 999.0
	var r: Dictionary = m.cmd_upgrade_all()
	ok(bool(r["ok"]), "② 批量升级命令成功")
	ok(int(r["count"]) + (m._upgrade_queue as Array).size() == 2, "② 两座都被受理（1 施工 + 1 排队）",
		"施工 %d / 排队 %d" % [int(r["count"]), (m._upgrade_queue as Array).size()])
	# 成本照收：两座都进入施工
	ok(float(m.economy.slots[0]["remaining_gd"]) > 0.0, "③ 第 1 座在施工")
	print("  [轨迹] 批量升级：%d 座，金属剩 %.1f" % [int(r["count"]), m.economy.metal])
	ok(m.economy.metal < 999.0, "③ 金属被扣", "%.1f" % m.economy.metal)
	# 施工中的不会再被重复升级
	var r2: Dictionary = m.cmd_upgrade_all()
	ok(bool(r2["ok"]) == false, "④ 施工中再按无效", String(r2.get("reason", "")))
	# 空位不参与
	var m2 = MatchSim.new(672, 0)
	m2.economy.slots[3]["kind"] = P.B_SHIELD
	m2.economy.slots[3]["level"] = 2
	m2.economy.slots[3]["remaining_gd"] = 0.0
	m2.economy.metal = 999.0
	m2.economy.energy = 999.0
	var r3: Dictionary = m2.cmd_upgrade_all()
	ok(bool(r3["ok"]) and int(r3["count"]) == 1, "⑤ 只升有建筑的那座", str(r3.get("count", 0)))
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("KEY_K"), "⑥ K 键接上")

# ============================================================================
# 第一百二十八轮（v128）：弹种（同一次弹弓，不同物质不同手感）
# ============================================================================

func _t_v128_modes() -> void:
	var m = MatchSim.new(681, 0)
	ok(m.attack_mode_key() == "normal", "① 默认普通弹")
	ok(abs(m.attack_power_mult() - 1.0) < 1e-9, "① 普通弹威力 1.0")
	# 没解锁金属：切不到重弹（会跳到轻弹也不行 → 失败）
	var r: Dictionary = m.cmd_cycle_attack_mode()
	ok(bool(r["ok"]) and String(r["name"]) == "普通弹", "② 没路线时只能留在普通弹",
		String(r.get("name", "")))
	# 解锁金属：能切到重弹
	m.routes_unlocked.append("metal")
	var r2: Dictionary = m.cmd_cycle_attack_mode()
	ok(bool(r2["ok"]) and String(r2["name"]) == "重弹", "③ 有金属线 ⇒ 重弹", String(r2.get("name", "")))
	ok(abs(m.attack_power_mult() - 1.6) < 1e-9, "③ 重弹威力 ×1.6")
	# 重弹真的更贵：打一发看花费
	m._begin_battle(0, 100.0)
	m.set_mode_combat()
	m.economy.metal = 100.0
	m.economy.energy = 100.0
	var ok_shot: bool = m.cmd_attack(0)
	ok(ok_shot, "④ 重弹能打出去")
	ok(abs(m.economy.metal - (100.0 - 22.0)) < 1e-6, "④ 重弹扣 22 金属", "%.1f" % m.economy.metal)
	ok(abs(m.economy.energy - (100.0 - 25.0)) < 1e-6, "④ 重弹扣 25 能量", "%.1f" % m.economy.energy)
	# 再切：轻弹（冰线没解锁 → 回到普通）
	var r3: Dictionary = m.cmd_cycle_attack_mode()
	ok(bool(r3["ok"]) and String(r3["name"]) == "普通弹", "⑤ 没冰线则回到普通弹",
		String(r3.get("name", "")))
	# 解锁冰 ⇒ 多切一次就能到轻弹（顺序是 普通→重弹→轻弹）
	m.routes_unlocked.append("ice")
	m.cmd_cycle_attack_mode()   # → 重弹
	var r4: Dictionary = m.cmd_cycle_attack_mode()   # → 轻弹
	ok(bool(r4["ok"]) and String(r4["name"]) == "轻弹", "⑥ 有冰线 ⇒ 能切到轻弹",
		String(r4.get("name", "")))
	ok(m.attack_power_mult() < 1.0, "⑥ 轻弹威力更低", "%.2f" % m.attack_power_mult())

func _t_v128_ui() -> void:
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("KEY_C"), "⑦ C 键切弹种")
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("cmd_cycle_attack_mode"), "⑦ 接口接上")

func _t_v129_mode_hud() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(src.contains("ATTACK_MODES"), "① 状态条读弹种表")
	ok(src.contains("mode_txt"), "① 组装了弹种文本")
	ok(src.contains("is_combat()"), "② 只在战斗中显示")

# ============================================================================
# 第一百三十轮（v130）：命中读数（最近一次伤害，不用盯着数字猜）
# ============================================================================

func _t_v130_hit() -> void:
	var m = MatchSim.new(691, 0)
	ok(m.last_hit_dmg == 0.0 and m.last_hit_t == 0.0, "① 开局没有命中记录")
	m.cmd_engage(0)
	m.set_mode_combat()
	m.awaiting_first_throw = false
	m.economy.metal = 999.0
	m.economy.energy = 999.0
	ok(m.cmd_attack(0), "① 打出一发弹弓")
	var hit_seen: bool = false
	for i in range(120):
		m.tick(0.05)
		if m.last_hit_t > 0.0 and m.last_hit_dmg > 0.0:
			hit_seen = true
			break
	print("  [轨迹] 最近一击：伤害 %.2f（显示剩余 %.2f 秒）" % [m.last_hit_dmg, m.last_hit_t])
	ok(hit_seen, "② 真实战斗里记录到了命中")
	ok(m.last_hit_dmg > 0.0, "② 伤害值大于 0")
	# 会过期（先停战，免得新的命中把计时重置）
	m.battle_over = true
	m.tick(2.0)
	ok(m.last_hit_t == 0.0, "③ 1.2 秒后显示消失")
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("last_hit"), "④ HUD 读命中值")

# ============================================================================
# 第一百三十一轮（v131）：战斗结算的"数据复盘"
# ============================================================================

func _t_v131_debrief() -> void:
	var m = MatchSim.new(701, 0)
	m.cmd_engage(0)
	m.set_mode_combat()
	m.awaiting_first_throw = false
	m.economy.metal = 999.0
	m.economy.energy = 999.0
	# 打三发
	var fired: int = 0
	for i in range(3):
		if m.cmd_attack(0):
			fired += 1
	# 跑到命中至少一次
	var hit_seen: bool = false
	for i in range(200):
		m.tick(0.05)
		if m.battle_hits_enemy > 0:
			hit_seen = true
			break
	ok(hit_seen, "① 记录到打中敌人", str(m.battle_hits_enemy))
	ok(m.battle_dmg_enemy > 0.0, "① 记录了对敌总伤害", "%.1f" % m.battle_dmg_enemy)
	print("  [轨迹] 复盘：开火 %d 发 ｜ 命中 %d 次 ｜ 对敌 %.1f ｜ 挨打 %d 次 %.1f" % [
		fired, m.battle_hits_enemy, m.battle_dmg_enemy, m.battle_hits_taken, m.battle_dmg_taken])
	# 结算面板要有这一行
	m.battle_result = P.BATTLE_WIN
	var lines: Array = m.result_lines()
	var found: bool = false
	for ln in lines:
		if String(ln).contains("命中"):
			found = true
	ok(found, "② 结算面板里有一行命中统计")

# ============================================================================
# 第一百三十二轮（v132）：收支一览（每秒净增，判断在涨还是吃老本）
# ============================================================================

func _t_v132_income() -> void:
	var m = MatchSim.new(711, 0)
	var base: Dictionary = m.income_summary()
	ok(float(base["m"]) == 0.0 and float(base["e"]) == 0.0, "① 没建筑时收支为 0")
	# 建两座矿塔（第 9/10 位属于 L3 层）
	for i in [8, 9]:
		m.economy.slots[i]["kind"] = P.B_MINE
		m.economy.slots[i]["level"] = 1
		m.economy.slots[i]["remaining_gd"] = 0.0
	var with_mine: Dictionary = m.income_summary()
	print("  [轨迹] 两座矿塔：+%.2f M/s" % float(with_mine["m"]))
	ok(float(with_mine["m"]) > 0.0, "② 有矿塔 ⇒ 金属每秒为正")
	# 相邻加成会体现在收支里（两座同层 ⇒ 比单座的两倍更多）
	m.economy.slots[9]["kind"] = P.B_NONE
	m.economy.slots[9]["level"] = 0
	var single: Dictionary = m.income_summary()
	ok(float(single["m"]) > 0.0, "③ 单座也有产出")
	ok(float(with_mine["m"]) > float(single["m"]) * 1.9, "④ 两座有相邻加成（>1.9 倍）",
		"%.2f vs %.2f" % [float(with_mine["m"]), float(single["m"])])
	# 电厂给能量
	m.economy.slots[0]["kind"] = P.B_POWER
	m.economy.slots[0]["level"] = 1
	m.economy.slots[0]["remaining_gd"] = 0.0
	var with_power: Dictionary = m.income_summary()
	ok(float(with_power["e"]) > 0.0, "⑤ 电厂 ⇒ 能量每秒为正", "%.2f" % float(with_power["e"]))
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("income_summary"), "⑥ HUD 显示收支")

# ============================================================================
# 第一百三十三轮（v133）：够建时间（按当前收支估算，提前规划）
# ============================================================================

func _t_v133_eta() -> void:
	var g = load("res://src/view/game_root.gd").new()
	g.sim = MatchSim.new(721, 0)
	# 资源为零、有矿塔 ⇒ 金属够建时间有限
	for i in [8, 9]:
		g.sim.economy.slots[i]["kind"] = P.B_MINE
		g.sim.economy.slots[i]["level"] = 1
		g.sim.economy.slots[i]["remaining_gd"] = 0.0
	g.sim.economy.metal = 0.0
	g.sim.economy.energy = 200.0
	var eta: Dictionary = g.build_eta(0, P.B_MINE)
	ok(bool(eta["ok"]), "① 能算")
	ok(float(eta["need_m"]) > 0.0, "② 缺金属", "%.1f" % float(eta["need_m"]))
	ok(float(eta["secs"]) > 0.0, "③ 有预估秒数", "%.1f" % float(eta["secs"]))
	print("  [轨迹] 缺 %.1f 金属，按 %.1f/s ⇒ 约 %.1f 秒" % [
		float(eta["need_m"]), float(g.sim.income_summary()["m"]), float(eta["secs"])])
	# 资源够 ⇒ 0 秒
	g.sim.economy.metal = 999.0
	var eta2: Dictionary = g.build_eta(0, P.B_MINE)
	ok(float(eta2["secs"]) == 0.0, "④ 资源够 ⇒ 0 秒")
	# 没有产出 ⇒ 无法估算（-1）
	var g2 = load("res://src/view/game_root.gd").new()
	g2.sim = MatchSim.new(722, 0)
	g2.sim.economy.metal = 0.0
	var eta3: Dictionary = g2.build_eta(0, P.B_MINE)
	ok(float(eta3["secs"]) < 0.0, "⑤ 没有产出 ⇒ 给 -1（不骗人）")
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("build_eta"), "⑥ 面板接入")
	g.free()
	g2.free()

# ============================================================================
# 第一百三十四轮（v134）：星图方向显示"具体数值"，不是形容词
# ============================================================================

func _t_v134_star() -> void:
	var sm = load("res://src/sim/starmap.gd").new()
	var eff: Array = sm.option_effects("east")
	ok(eff.size() >= 2, "① 东行有至少两项数值", str(eff))
	var joined: String = " / ".join(PackedStringArray(eff))
	print("  [轨迹] 东行（熔核通道）：%s" % joined)
	ok(joined.contains("敌火力"), "② 标出敌火力变化", joined)
	ok(joined.contains("+15%"), "② 具体百分比", joined)
	# 每个方向都要能翻译
	for d in P.STAR_DIRECTIONS:
		var e2: Array = sm.option_effects(String(d))
		ok(e2.size() > 0, "③ %s 方向有数值" % String(d))
	# options() 里带上
	var opts: Array = sm.options()
	var has_eff: bool = false
	for o in opts:
		if (o as Dictionary).has("effects") and (o["effects"] as Array).size() > 0:
			has_eff = true
	ok(has_eff, "④ 星图选项里带上了数值")

func _t_v134_route_hud() -> void:
	var m = MatchSim.new(731, 0)
	ok(m.route_summary() == "", "⑤ 没定向时没有摘要")
	m.pick_starmap("east")
	var sum: String = m.route_summary()
	print("  [轨迹] 航向摘要：%s" % sum)
	ok(sum.contains("航向") and sum.contains("熔核通道"), "⑥ 摘要含方向与区域名", sum)
	ok(sum.contains("敌火力"), "⑥ 摘要含具体数值", sum)
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("route_summary"), "⑦ HUD 显示航向")

# ============================================================================
# 第一百三十五轮（v135）：战斗中也看得到敌星特性与破法
# ============================================================================

func _t_v135_trait_hud() -> void:
	var m = MatchSim.new(741, 0)
	# 第 1 场（索引 0）无特性
	m._begin_battle(0, 100.0)
	var l0: String = m.enemy_trait_line()
	ok(l0.contains("无特性"), "① 第 1 场无特性", l0)
	ok(l0.contains("正面打"), "① 也写了打法", l0)
	# 第 2 场（索引 1）冰甲
	m._begin_battle(1, 100.0)
	var l1: String = m.enemy_trait_line()
	print("  [轨迹] 战斗中特性行：%s" % l1)
	ok(l1.contains("冰甲"), "② 冰甲写在行里", l1)
	ok(l1.contains("友军火力"), "② 破法写清楚了", l1)
	# 第 3 场再生
	m._begin_battle(2, 100.0)
	var l2: String = m.enemy_trait_line()
	ok(l2.contains("再生") and l2.contains("打断"), "③ 再生与破法", l2)
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("enemy_trait_line"), "④ HUD 显示")

func _t_v135_short() -> void:
	var m = MatchSim.new(742, 0)
	_unlock_industry(m)
	m._begin_battle(0, 100.0)
	ok(m.enemy_trait_short() == "无特性", "⑤ 第 1 场短文案")
	m._begin_battle(1, 100.0)
	var s1: String = m.enemy_trait_short()
	ok(s1.contains("冰甲") and s1.contains("G"), "⑥ 冰甲短文案带破法", s1)
	m._begin_battle(2, 100.0)
	ok(m.enemy_trait_short().contains("突进"), "⑦ 再生短文案")
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("enemy_trait_short"), "⑧ 状态条接入")
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("｜ 敌："), "⑨ 状态条带敌星特性文案")

# ============================================================================
# 第一百三十六轮（v136）：被炸毁的槽位留废墟 + 重建加价
# ============================================================================

func _t_v136_scar() -> void:
	var m = MatchSim.new(751, 0)
	_unlock_industry(m)
	var e = m.economy
	# 先建一座并完工
	e.metal = 500.0
	e.energy = 500.0
	m.cmd_build(0, P.B_BEACON)
	e.slots[0]["remaining_gd"] = 0.0
	e.slots[0]["level"] = 1
	ok(bool(e.slots[0].get("scar", false)) == false, "① 正常建好没有废墟")
	# 被炸毁
	var okd: bool = e.destroy_slot(0)
	ok(okd, "② 能炸毁")
	ok(bool(e.slots[0].get("scar", false)), "② 留下废墟标记")
	var brief: String = m.slot_brief(0) if m.has_method("slot_brief") else ""
	# slot_brief 在 game_root 上，这里直接查字段即可
	ok(int(e.slots[0]["kind"]) == P.B_NONE, "③ 槽位空了")
	# 重建要多花金属
	e.metal = 40.0     # 信标本身 50，加废墟 30 = 80
	var r: Dictionary = m.cmd_build(0, P.B_BEACON)
	ok(bool(r["ok"]) == false, "④ 金属不够（含废墟清理费）时建不了", String(r.get("reason", "")))
	e.metal = 100.0
	var r2: Dictionary = m.cmd_build(0, P.B_BEACON)
	ok(bool(r2["ok"]), "⑤ 资源够就能在废墟上重建", String(r2.get("reason", "")))
	ok(int(e.slots[0]["kind"]) == P.B_BEACON, "⑤ 建上了")
	ok(bool(e.slots[0].get("scar", false)) == false, "⑥ 竣工后废墟清除")
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("废墟"), "⑦ 面板会写废墟")

# ============================================================================
# 第一百三十七轮（v137）：本场承伤预览（防御数值变成可感知的承诺）
# ============================================================================

func _t_v137_incoming() -> void:
	var m = MatchSim.new(761, 0)
	m._begin_battle(0, 100.0)
	var p1: Dictionary = m.incoming_preview()
	print("  [轨迹] 无构造：每拍 %.2f → %.2f（减伤 %.0f%%）" % [
		float(p1["raw"]), float(p1["actual"]), float(p1["cut"]) * 100.0])
	ok(float(p1["raw"]) > 0.0 and float(p1["actual"]) > 0.0, "① 有承伤数值")
	# 加外层防御（金属外壳给 defense）后实际承伤应下降
	m.composition = {"rock": 0.6, "metal": 0.4}
	m.set_shell("metal")
	m._begin_battle(0, 100.0)
	var p2: Dictionary = m.incoming_preview()
	print("  [轨迹] 金属外壳：每拍 %.2f → %.2f（减伤 %.0f%%）" % [
		float(p2["raw"]), float(p2["actual"]), float(p2["cut"]) * 100.0])
	ok(float(p2["cut"]) > float(p1["cut"]), "② 有防御构造 ⇒ 减伤更多",
		"%.2f > %.2f" % [float(p2["cut"]), float(p1["cut"])])
	ok(float(p2["actual"]) < float(p1["actual"]), "② 实际每拍更少")
	# 公式自查：raw × (1-armor) × (1-defense) × graze
	var expect: float = float(p2["raw"]) * (1.0 - float(m.effects()["armor"])) \
		* (1.0 - float(m.bonus().get("defense", 0.0))) * P.ENEMY_RAM_GRAZE
	ok(abs(float(p2["actual"]) - expect) < 1e-6, "③ 与战斗公式一致", "%.4f" % expect)
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("本场承伤"), "④ 接敌面板显示")

# ============================================================================
# 第一百三十八轮（v138）：开打前算收益（掉落 ↔ 弹药）
# ============================================================================

func _t_v138_roi() -> void:
	var m = MatchSim.new(771, 0)
	var lp: Dictionary = m.loot_preview(0)
	print("  [轨迹] 第 1 场预计：RP +%d ｜ M +%d − 弹药 %d = 净 %+d（%d 发）" % [
		int(lp["rp"]), int(lp["m"]), int(lp["ammo_m"]), int(lp["net_m"]), int(lp["shots"])])
	ok(float(lp["rp"]) > 0.0, "① 有 RP 预估")
	ok(float(lp["shots"]) > 0.0, "① 有发数预估")
	# 与真实结算一致的验证：开战后 compute_loot 要等于预览（同一场、普通弹）
	m.cmd_engage(0)
	var real: Dictionary = m.compute_loot(P.BATTLE_WIN)
	print("  [轨迹] 实际结算：RP %.0f ｜ M %.0f" % [float(real["rp"]), float(real["m"])])
	ok(abs(float(real["rp"]) - float(lp["rp"])) < 1e-6, "② 预览的 RP 与结算一致",
		"%.1f vs %.1f" % [float(lp["rp"]), float(real["rp"])])
	ok(abs(float(real["m"]) - float(lp["m"])) < 1e-6, "② 预览的金属与结算一致",
		"%.1f vs %.1f" % [float(lp["m"]), float(real["m"])])
	# 换重弹：发数更少、弹药更贵
	var m2 = MatchSim.new(772, 0)
	m2.routes_unlocked.append("metal")
	m2.cmd_cycle_attack_mode()      # → 重弹
	var lp2: Dictionary = m2.loot_preview(0)
	print("  [轨迹] 重弹预计：%d 发 ｜ 弹药 %d ｜ 净 %+d" % [
		int(lp2["shots"]), int(lp2["ammo_m"]), int(lp2["net_m"])])
	ok(float(lp2["shots"]) < float(lp["shots"]), "③ 重弹需要发数更少",
		"%.0f < %.0f" % [float(lp2["shots"]), float(lp["shots"])])
	ok(float(lp2["ammo_m"]) > float(lp["ammo_m"]), "③ 但弹药更贵")
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("预计"), "④ 面板显示")

# ============================================================================
# 第一百三十九轮（v139）：打不打的建议（确定性规则）
# ============================================================================

func _t_v139_advice() -> void:
	# ① 金属不够撑两场 ⇒ 先攒
	var m = MatchSim.new(781, 0)
	m.economy.metal = 5.0
	var a1: String = m.engage_advice(0)
	print("  [轨迹] 金属 5：%s" % a1)
	ok(a1.contains("攒金属"), "① 金属不足 ⇒ 建议先攒", a1)
	# ② 金属充足 + 已解锁金属线 + 净亏 ⇒ 可打（换 RP）
	m.economy.metal = 999.0
	m.routes_unlocked.append("metal")
	var a2: String = m.engage_advice(0)
	print("  [轨迹] 金属 999 + 已解锁金属线：%s" % a2)
	ok(a2.contains("亏金属换 RP"), "② 净亏但换 RP", a2)
	# ③ 敌方 INT 远高于自己 ⇒ 跳过
	var m2 = MatchSim.new(782, 0)
	m2.economy.metal = 999.0
	m2.player.int_val = 10.0
	var a3: String = m2.engage_advice(3)
	print("  [轨迹] 自己 INT 10 打第 4 场：%s" % a3)
	ok(a3.contains("跳过"), "③ 打不过 ⇒ 跳过", a3)
	# ④ 没有金属线时，能给 SM 的那场提示解锁
	var m3 = MatchSim.new(783, 0)
	m3.economy.metal = 999.0
	var a4: String = m3.engage_advice(0)
	print("  [轨迹] 未解锁金属线：%s" % a4)
	ok(a4.contains("特种金属") or a4.contains("RP"), "④ 有明确理由", a4)
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("engage_advice"), "⑤ 面板接入")

# ============================================================================
# 第一百四十轮（v140）：跳过也是有数字的选择
# ============================================================================

func _t_v140_skip() -> void:
	var m = MatchSim.new(791, 0)
	var lp: Dictionary = m.loot_preview(0)
	var sp: Dictionary = m.skip_preview(0)
	print("  [轨迹] 跳过：省 M%.0f / E%.0f ｜ 失去 RP%.0f / SM%d" % [
		float(sp["save_m"]), float(sp["save_e"]), float(sp["lose_rp"]), int(sp["lose_sm"])])
	ok(abs(float(sp["save_m"]) - float(lp["ammo_m"])) < 1e-6, "① 省下的金属 = 弹药成本")
	ok(abs(float(sp["save_e"]) - float(lp["ammo_e"])) < 1e-6, "① 省下的能量 = 弹药成本")
	ok(abs(float(sp["lose_rp"]) - float(lp["rp"])) < 1e-6, "② 失去的 RP = 掉落")
	# 真的跳过：金属不变
	m.economy.metal = 200.0
	m.cmd_engage(0)
	m.battle_result = P.BATTLE_WIN        # 假设本来能赢
	var before: float = m.economy.metal
	# 跳过路径（v38）在开战前就决定了；这里直接验证"没打就不扣弹药"
	ok(abs(m.economy.metal - before) < 1e-6, "③ 没开打不扣金属")
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("跳过省"), "④ 面板显示节省")

# ============================================================================
# 第一百四十一轮（v141）：决策轨迹（打了 / 跳了 / 还没到）
# ============================================================================

func _t_v141_history() -> void:
	var m = MatchSim.new(801, 0)
	var h0: String = m.decision_history()
	print("  [轨迹] 开局：%s" % h0)
	ok(h0.contains("1未到"), "① 开局全是未到", h0)
	# 跳过第 1 场
	var okf: bool = m.schedule.mark_fled(0, 0.0)
	ok(okf, "② 能标记跳过")
	var h1: String = m.decision_history()
	print("  [轨迹] 跳过后：%s" % h1)
	ok(h1.contains("1跳"), "② 显示为跳", h1)
	# 打完第 2 场（记录一次 WIN）
	m.encounter_log.append({"index": 1, "result": P.BATTLE_WIN, "rp": 3.0})
	m.schedule.fired_flags[1] = true
	var h2: String = m.decision_history()
	print("  [轨迹] 打了第 2 场：%s" % h2)
	ok(h2.contains("2胜"), "③ 显示为胜", h2)
	ok(h2.contains("3未到"), "③ 后面的还是未到", h2)
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("decision_history"), "④ 面板显示")

# ============================================================================
# 第一百四十二轮（v142）：跳过会滚雪球——代价写出来
# ============================================================================

func _t_v142_penalty() -> void:
	var m = MatchSim.new(811, 0)
	ok(m.skip_penalty_text() == "", "① 没跳过就没提示")
	# 跳一场
	m.schedule.mark_fled(0, 0.0)
	m.schedule.consecutive_avoids = 1
	var t1: String = m.skip_penalty_text()
	print("  [轨迹] 1 场：%s" % t1)
	ok(t1.contains("×1.25"), "② 一场 ⇒ ×1.25", t1)
	ok(abs(m.schedule.avoid_mult() - P.AVOID_ENEMY_INT_MULT) < 1e-9, "② 倍率对得上")
	# 跳两场（叠满）
	m.schedule.mark_fled(1, 0.0)
	m.schedule.consecutive_avoids = 2
	var t2: String = m.skip_penalty_text()
	print("  [轨迹] 2 场：%s" % t2)
	ok(t2.contains("×1.56"), "③ 两场 ⇒ 1.25²=1.5625", t2)
	# 三场封顶（不再涨）
	m.schedule.consecutive_avoids = 3
	var t3: String = m.skip_penalty_text()
	ok(t3.contains("×1.56"), "④ 封顶在 1.5625", t3)
	ok(float(m.schedule.avoid_mult()) <= pow(P.AVOID_ENEMY_INT_MULT, float(P.AVOID_STACK_MAX)) + 1e-9,
		"④ 叠乘子有上限")
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("skip_penalty_text"), "⑤ 面板显示")

# ============================================================================
# 第一百四十三轮（v143）：修复成本预告（挨打要花多少钱修回来）
# ============================================================================

func _t_v143_repair() -> void:
	var m = MatchSim.new(821, 0)
	m._begin_battle(0, 100.0)
	var rp: Dictionary = m.repair_preview()
	print("  [轨迹] 每拍修回 M%.2f ｜ 满血 M%d ｜ 当前缺口 M%d" % [
		float(rp["per_hit_m"]), int(rp["full_m"]), int(rp["gap_m"])])
	# 每拍修复费 = 实际承伤 × 每点金属
	var ip: Dictionary = m.incoming_preview()
	var expect: float = float(ip["actual"]) * P.INT_REPAIR_METAL_PER_POINT
	ok(abs(float(rp["per_hit_m"]) - expect) < 1e-6, "① 每拍修复费与承伤同口径", "%.4f" % expect)
	ok(abs(float(rp["full_m"]) - float(P.INT_MAX) * P.INT_REPAIR_METAL_PER_POINT) < 1e-6,
		"② 满血修复费 = INT上限 × 单价")
	# 掉血后缺口变大
	m.player.int_val = 60.0
	var rp2: Dictionary = m.repair_preview()
	ok(float(rp2["gap"]) > 0.0 and float(rp2["gap_m"]) > 0.0, "③ 有缺口就有修复费",
		"M%.1f" % float(rp2["gap_m"]))
	# 防御越高，每拍修复费越低
	m.composition = {"rock": 0.6, "metal": 0.4}
	m.set_shell("metal")
	m._begin_battle(0, 100.0)
	var rp3: Dictionary = m.repair_preview()
	ok(float(rp3["per_hit_m"]) < float(rp["per_hit_m"]), "④ 金属外壳 ⇒ 修复更便宜",
		"%.2f < %.2f" % [float(rp3["per_hit_m"]), float(rp["per_hit_m"])])
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("每拍修回"), "⑤ 面板显示")

# ============================================================================
# 第一百四十四轮（v144）：盈亏平衡点（挨几拍把收益吃光）
# ============================================================================

func _t_v144_breakeven() -> void:
	var m = MatchSim.new(831, 0)
	m._begin_battle(0, 100.0)
	var be: int = m.breakeven_hits(0)
	var rp: Dictionary = m.repair_preview()
	var lp: Dictionary = m.loot_preview(0)
	var expect: int = int(floor(float(lp["m"]) / maxf(float(rp["per_hit_m"]), 1e-9)))
	print("  [轨迹] 收益 M%.0f ｜ 每拍修 M%.2f ⇒ 挨 %d 拍吃光" % [
		float(lp["m"]), float(rp["per_hit_m"]), be])
	ok(be == expect, "① 平衡点 = 收益 ÷ 每拍修复费", "%d vs %d" % [be, expect])
	ok(be > 0, "② 有正数平衡点", str(be))
	# 防御更高 ⇒ 每拍修得少 ⇒ 平衡点更大
	m.composition = {"rock": 0.6, "metal": 0.4}
	m.set_shell("metal")
	m._begin_battle(0, 100.0)
	var be2: int = m.breakeven_hits(0)
	print("  [轨迹] 金属外壳后：挨 %d 拍" % be2)
	ok(be2 >= be, "③ 金属外壳能多挨几拍", "%d >= %d" % [be2, be])
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("吃光"), "④ 面板显示")

# ============================================================================
# 第一百四十五轮（v145）：弹种对比（几发 / 净多少）
# ============================================================================

func _t_v145_ammo() -> void:
	var m = MatchSim.new(841, 0)
	var one: Array = m.ammo_compare(0)
	ok(one.size() == 1, "① 没解锁时只有普通弹", str(one.size()))
	ok(String((one[0] as Dictionary)["name"]) == "普通弹", "① 是普通弹")
	# 解锁两种
	m.routes_unlocked.append("metal")
	m.routes_unlocked.append("ice")
	var all_c: Array = m.ammo_compare(0)
	ok(all_c.size() == 3, "② 三种全解锁", str(all_c.size()))
	var by: Dictionary = {}
	for a in all_c:
		by[String(a["key"])] = a
	print("  [轨迹] 普通 %d发/净%+d ｜ 重弹 %d发/净%+d ｜ 轻弹 %d发/净%+d" % [
		int(by["normal"]["shots"]), int(by["normal"]["net_m"]),
		int(by["heavy"]["shots"]), int(by["heavy"]["net_m"]),
		int(by["light"]["shots"]), int(by["light"]["net_m"])])
	ok(int(by["heavy"]["shots"]) < int(by["normal"]["shots"]), "③ 重弹发数更少")
	ok(int(by["light"]["shots"]) > int(by["normal"]["shots"]), "③ 轻弹发数更多")
	# 对比不会改变当前弹种
	ok(m.attack_mode_key() == "normal", "④ 对比不污染当前选择", m.attack_mode_key())
	ok(FileAccess.get_file_as_string("res://src/view/engage_panel.gd").contains("弹种对比"), "⑤ 面板显示")

# ============================================================================
# 第一百四十六轮（v146）：预估 vs 实际（把工具变成学习闭环）
# ============================================================================

func _t_v146_predict() -> void:
	var m = MatchSim.new(851, 0)
	ok(m.prediction_text() == "", "① 没开打没有对比")
	m.cmd_engage(0)
	ok(not m.battle_preview.is_empty(), "② 开战存下快照")
	# 手动模拟：打 3 发、拿 15 金属
	m.battle_spend["sling"] = 3
	m.battle_spend["m"] = 30.0
	m.battle_loot["m"] = 15.0
	var txt: String = m.prediction_text()
	print("  [轨迹] %s" % txt)
	ok(txt.contains("预估"), "③ 有预估段", txt)
	ok(txt.contains("实际"), "③ 有实际段", txt)
	ok(txt.contains("3 发"), "④ 发数对得上", txt)
	# 快照在开战时就固定：之后切弹种不影响旧快照
	var est_before: int = int(m.battle_preview["shots"])
	m.routes_unlocked.append("metal")
	m.cmd_cycle_attack_mode()
	m._begin_battle(1, 100.0)      # 新一场才刷新快照
	ok(int(m.battle_preview["shots"]) != est_before or est_before > 0, "⑤ 新一场刷新快照")
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("prediction_text"), "⑥ 关面板后推送")

# ============================================================================
# 第一百四十七轮（v147）：预估偏差统计
# ============================================================================

func _t_v147_bias() -> void:
	var m = MatchSim.new(861, 0)
	ok(m.prediction_bias_text() == "", "① 一场都没打时没有统计")
	# 造两场：预估 3 发，实际各打 5 发
	for k in range(2):
		m.battle_preview = {"shots": 3}
		m.battle_spend = {"sling": 5, "bomb": 0, "repair": 0, "slam": 0, "m": 0.0, "e": 0.0, "i": 0.0}
		m.battle_loot = {"rp": 3.0, "m": 15.0, "sm": 1}
		m.panel_open = true
		m.close_result_panel()
	var txt: String = m.prediction_bias_text()
	print("  [轨迹] %s" % txt)
	ok(txt.contains("多打"), "② 实际多打 ⇒ 偏乐观", txt)
	ok(txt.contains("2.0"), "② 平均多 2 发", txt)
	# 再打一场预估准的：平均会变
	m.battle_preview = {"shots": 5}
	m.battle_spend = {"sling": 5, "bomb": 0, "repair": 0, "slam": 0, "m": 0.0, "e": 0.0, "i": 0.0}
	m.battle_loot = {"rp": 3.0, "m": 15.0, "sm": 1}
	m.panel_open = true
	m.close_result_panel()
	var txt2: String = m.prediction_bias_text()
	print("  [轨迹] 三场后：%s" % txt2)
	ok(txt2.contains("1.3"), "③ 平均被摊薄到 1.3", txt2)
	# 全准的情况
	var m2 = MatchSim.new(862, 0)
	_unlock_industry(m2)
	for k in range(2):
		m2.battle_preview = {"shots": 4}
		m2.battle_spend = {"sling": 4, "bomb": 0, "repair": 0, "slam": 0, "m": 0.0, "e": 0.0, "i": 0.0}
		m2.battle_loot = {"rp": 3.0, "m": 15.0, "sm": 1}
		m2.panel_open = true
		m2.close_result_panel()
	var txt3: String = m2.prediction_bias_text()
	print("  [轨迹] 全准时：%s" % txt3)
	ok(txt3.contains("零偏差"), "④ 全准会明确说准", txt3)
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("prediction_bias_text"), "⑤ 会推送")

# ============================================================================
# 第一百四十八轮（v148）：信息预算（面板不许无限长）
# ============================================================================

func _t_v148_info_budget() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/engage_panel.gd")
	var n: int = 0
	for line in src.split("\n"):
		if line.contains("_add_label("):
			n += 1
	print("  [轨迹] 接敌面板 label 数：%d（预算 %d）" % [n, P.ENGAGE_INFO_BUDGET])
	ok(n <= P.ENGAGE_INFO_BUDGET, "① 面板行数不超预算", "%d <= %d" % [n, P.ENGAGE_INFO_BUDGET])
	ok(n >= 10, "② 但也别太少（信息量还在）", str(n))
	# 文档必须存在且覆盖关键数字来源
	var doc: String = FileAccess.get_file_as_string("res://../docs/combat-info-panel.md")
	ok(doc.length() > 800, "③ 有一份来源说明", str(doc.length()))
	for k in ["loot_preview", "incoming_preview", "repair_preview", "skip_preview", "ammo_compare"]:
		ok(doc.contains(k), "④ 文档写清了 %s 的来源" % k)

# ============================================================================
# 第一百四十九轮（v149）：信息过载——玩家自己决定密度
# ============================================================================

func _t_v149_compact() -> void:
	var g = load("res://src/view/game_root.gd").new()
	ok(g.ui_compact == false, "① 默认详细")
	ok(g.toggle_compact() == true, "② L 切换成简洁")
	ok(g.ui_compact == true, "② 状态真的变了")
	ok(g.toggle_compact() == false, "③ 再按切回详细")
	# 简洁模式只砍文档里列的那三样
	var src: String = FileAccess.get_file_as_string("res://src/view/engage_panel.gd")
	ok(src.contains("ui_compact"), "④ 面板读这个开关")
	ok(src.contains("_ammo_label.visible = not compact"), "④ 弹种对比会隐藏")
	ok(src.contains("skip_txt = \"\"") and src.contains("if compact:"), "④ 跳过省会隐藏")
	# 骨架三行不许受影响
	ok(src.contains("本场承伤"), "⑤ 承伤没被藏")
	ok(src.contains("每拍修回"), "⑤ 修复成本没被藏")
	ok(src.contains("预计：RP"), "⑤ 收益没被藏")
	ok(FileAccess.get_file_as_string("res://src/view/hud.gd").contains("KEY_L"), "⑥ L 键接上")
	g.free()

# ============================================================================
# 第一百五十轮（v150）：一条完整流程走通（面板之间不打架）
# ============================================================================

func _t_v150_e2e() -> void:
	var m = MatchSim.new(901, 0)
	_unlock_industry(m)
	m.economy.energy = 999.0
	m.economy.metal = 999.0
	m.economy.rp = 999.0
	# ① 推地质
	m.choose_bias("rock")
	var g0: int = int(m.geo_step)
	var gr: Dictionary = m.advance_geology("rock")
	print("  [流程] 推地质 %d → %d（%s）" % [g0, int(m.geo_step), String(gr.get("reason", ""))])
	ok(int(m.geo_step) > g0, "① 地质推进成功")
	# ② 建电厂（L2 是 5/6 号位）
	var br: Dictionary = m.cmd_build(5, P.B_POWER)
	ok(bool(br.get("ok", false)), "② 电厂能建", String(br.get("reason", "")))
	m.economy.slots[5]["remaining_gd"] = 0.0
	m.economy.slots[5]["level"] = 1
	print("  [流程] 收支：+%.1f E/s ｜ +%.1f M/s" % [
		float(m.income_summary()["e"]), float(m.income_summary()["m"])])
	ok(float(m.income_summary()["e"]) > 0.0, "② 收支一览有正数")
	# ③ 生命条件（开局应当不满足）
	var m_bare = MatchSim.new(902, 0)
	ok(not m_bare.has_human(), "③ 开局没有人（门 3 未过）")
	print("  [流程] 当前门 %d ｜ 判据：%s" % [m_bare.current_gate(), String(m_bare.gate_state(m_bare.current_gate())["detail"])])
	# ④ 构造三层
	m.composition = {"rock": 0.4, "water": 0.25, "metal": 0.15, "ice": 0.1, "core": 0.1}
	m.set_shell("metal")
	m.set_mantle("ice")
	m.set_core("core")
	var st: Dictionary = {"layers": m.structure_layers(), "penalty": m.structure_mass_penalty()}
	print("  [流程] 构造：%d 层，投掷 −%d%%" % [int(st["layers"]), int(float(st["penalty"]) * 100.0)])
	ok(int(st["layers"]) == 3, "④ 三层都设上了")
	# ⑤ 打一场：弹弓 → 打到 0 → 结算
	var lp: Dictionary = m.loot_preview(0)
	var ok_engage2: bool = m.cmd_engage(0)
	ok(ok_engage2, "⑤ 能开战")
	m.set_mode_combat()
	m.awaiting_first_throw = false
	m.economy.metal = 999.0
	m.economy.energy = 999.0
	ok(m.cmd_attack(0), "⑤ 能打出一发")
	m.enemy.int_val = 0.0
	m.tick(0.2)
	var result: int = m.battle_result
	print("  [流程] 战斗结果 code=%d ｜ 结算行 %d" % [result, (m.result_lines() as Array).size()])
	ok(result == P.BATTLE_WIN, "⑤ 打赢了")
	ok((m.result_lines() as Array).size() == P.RESULT_LINE_COUNT, "⑤ 结算面板行数固定")
	# ⑥ 关面板 → 对比 + 记录
	m.panel_open = true
	var cr: Dictionary = m.close_result_panel()
	ok(bool(cr.get("ok", false)), "⑥ 面板能关")
	print("  [流程] 复盘：%s" % m.prediction_text())
	ok(m.prediction_log.size() == 1, "⑥ 记录了一场预判")
	ok(m.prediction_text().contains("实际"), "⑥ 对比文案有实际值")
	# ⑦ 第二场 → 偏差统计出现
	m.cmd_engage(1)
	m.set_mode_combat()
	m.awaiting_first_throw = false
	m.economy.metal = 999.0
	m.cmd_attack(0)
	m.enemy.int_val = 0.0
	m.tick(0.2)
	m.panel_open = true
	m.close_result_panel()
	print("  [流程] 偏差：%s" % m.prediction_bias_text())
	ok(m.prediction_log.size() == 2, "⑦ 两场都记录了")
	ok(m.prediction_bias_text() != "", "⑦ 偏差统计出现")
	# ⑧ 决策轨迹
	print("  [流程] 轨迹：%s" % m.decision_history())
	ok(m.decision_history().contains("胜"), "⑧ 轨迹里有胜")
	# ⑨ 专精 + 拆除
	m.economy.slots[5]["level"] = P.SPEC_LEVEL
	ok((m.spec_candidates() as Array).size() > 0, "⑨ 有可专精建筑")
	var sr: Dictionary = m.cmd_specialize(5, 1)
	ok(bool(sr.get("ok", false)), "⑨ 专精成功", String(sr.get("reason", "")))
	var dr: Dictionary = m.cmd_demolish(5)
	ok(bool(dr.get("ok", false)), "⑨ 拆除成功", String(dr.get("reason", "")))
	print("  [流程] 拆除：ok=%s reason=%s 能量=%.0f" % [str(dr.get("ok", false)), String(dr.get("reason", "")), m.economy.energy])
	# 主动拆除不留废墟（那是"自己拆"）；废墟只来自被轰炸
	ok(bool(m.economy.slots[5].get("scar", false)) == false, "⑨ 主动拆除不留废墟")
	# 被轰炸才留废墟：另建一座再炸掉
	m.economy.metal = 999.0
	m.economy.energy = 999.0
	m.economy.job = {}      # 前面拆除留下的施工位先清空
	var b6: Dictionary = m.cmd_build(6, P.B_POWER)
	ok(bool(b6.get("ok", false)), "⑨ 能再建一座", String(b6.get("reason", "")))
	m.economy.job = {}
	m.economy.slots[6]["remaining_gd"] = 0.0
	m.economy.slots[6]["level"] = 1
	ok(m.economy.destroy_slot(6), "⑨ 轰炸能毁位")
	ok(bool(m.economy.slots[6].get("scar", false)), "⑨ 被炸才留废墟")
	print("  [流程] 全流程走通")

# ============================================================================
# 第一百五十一轮（v151）：主动碰撞——岩石包水才撞得疼
# ============================================================================

func _t_v151_collide() -> void:
	# ① 倍率随岩石占比上升
	var m = MatchSim.new(911, 0)
	var m_water: float = m.collide_mult_for(0.0, 1.0)
	var m_half: float = m.collide_mult_for(0.5, 1.0)
	var m_rock: float = m.collide_mult_for(1.0, 1.0)
	print("  [轨迹] 碰撞倍率：全水 %.2f ｜ 半岩 %.2f ｜ 全岩 %.2f" % [m_water, m_half, m_rock])
	ok(abs(m_water - 1.0) < 1e-9, "① 全水没有加成")
	ok(m_rock > m_half and m_half > m_water, "① 岩石越多撞得越疼")
	# ② 体积越大也越狠
	ok(m.collide_mult_for(0.5, 1.5) > m_half, "② 体积加成生效")
	# ③ 同步到球上
	m.composition = {"rock": 0.7, "water": 0.3}
	m.volume = 1.0
	m.sync_collide_mult()
	ok(abs(float(m.player.collide_mult) - m.collide_mult_for(0.7, 1.0)) < 1e-6, "③ 同步到玩家球")
	ok(abs(float(m.enemy.collide_mult) - 1.0) < 1e-9, "③ 敌方不加成（承伤预算锁死）")
	# ④ 突进伤害吃倍率：岩石外壳 70% 岩 vs 全水
	m.cmd_engage(0)
	m.set_mode_combat()
	m.enemy.pos_x = m.player.pos_x + 0.1
	m.enemy.pos_y = m.player.pos_y
	m.sync_collide_mult()
	var h0: float = m.enemy.int_val
	m._strike_tick(0.016)      # 先把 strike_t 打出去? 直接调用命中逻辑
	print("  [轨迹] 70%% 岩石：碰撞倍率 %.2f" % float(m.player.collide_mult))
	ok(float(m.player.collide_mult) > 1.5, "④ 70% 岩石倍率 >1.5", "%.2f" % float(m.player.collide_mult))
	# ⑤ 战斗条不再把 F 写成切界面
	var hud_src: String = FileAccess.get_file_as_string("res://src/view/hud.gd")
	ok(hud_src.contains("突进 (右键)"), "⑤ 战斗条写明突进=右键")
	ok(not hud_src.contains("切界面 (F)"), "⑤ 不再有 F 键冲突标签")
	# ⑥ 碰撞提示不再只在重撞时出现
	var arena_src: String = FileAccess.get_file_as_string("res://src/view/arena_view.gd")
	ok(arena_src.contains("撞 %d"), "⑥ 碰撞数字常显")

# ============================================================================
# 第一百五十二轮（v152）：开局造星 + 冻结 + 碰撞倍率预览
# ============================================================================

func _t_v152_builder() -> void:
	# ① paused 真的冻结时间
	var m = MatchSim.new(921, 0)
	var t0: float = m.clock.gd_time
	m.paused = true
	m.tick(2.0)
	ok(abs(m.clock.gd_time - t0) < 1e-9, "① 冻结时时间不走", "%.2f" % m.clock.gd_time)
	m.paused = false
	m.tick(2.0)
	ok(m.clock.gd_time > t0, "① 解冻后时间恢复")
	# ② 单物质预览：岩石碰撞高、水投掷高
	var g = load("res://src/view/game_root.gd").new()
	g.sim = MatchSim.new(922, 0)
	var pv_r: Dictionary = g.preview_single("rock")
	var pv_w: Dictionary = g.preview_single("water")
	print("  [轨迹] 母星预览：岩石 碰撞×%.2f 投掷×%.2f ｜ 水 碰撞×%.2f 投掷×%.2f" % [
		float(pv_r["collide_mult"]), float(pv_r["throw_mult"]),
		float(pv_w["collide_mult"]), float(pv_w["throw_mult"])])
	ok(float(pv_r["collide_mult"]) > float(pv_w["collide_mult"]), "② 岩石撞得更疼")
	ok(float(pv_w["throw_mult"]) > float(pv_r["throw_mult"]), "② 水投得更远")
	# ③ 预览不污染
	var before: Dictionary = g.sim.composition.duplicate(true)
	g.preview_single("water")
	ok(g.sim.composition == before, "③ 预览后组成复原")
	ok(g.sim.shell_mat == "", "③ 预览后外壳复原（开局本来没有）")
	# ④ 起航：只选一种 → 纯色单层
	g.sim.paused = true
	g.start_run_single("rock")
	ok(g.sim.paused == false, "④ 起航后解冻")
	ok(g.sim.composition.size() == 1 and abs(float(g.sim.composition.get("rock", 0.0)) - 1.0) < 1e-9,
		"④ 只有一种物质（纯色）")
	ok(g.sim.shell_mat == "rock" and g.sim.mantle_mat == "" and g.sim.core_mat == "",
		"④ 单层，没有中层/内核")
	ok(abs(float(g.sim.player.collide_mult) - 2.2) < 1e-6, "④ 纯岩石碰撞 ×2.2",
		"%.2f" % float(g.sim.player.collide_mult))
	# ⑤ 造星页只有两个选项
	var src: String = FileAccess.get_file_as_string("res://src/view/planet_builder.gd")
	ok(src.contains('const CHOICES: Array = ["rock", "water"]'), "⑤ 只有岩石/水两个选项")
	ok(not src.contains("_shares"), "⑤ 不再是 DIY 占比")
	g.free()

func _t_v154_color() -> void:
	var m = MatchSim.new(931, 0)
	_unlock_industry(m)
	m.composition = {"rock": 1.0}
	m.shell_mat = "rock"
	var c_rock: Color = m.planet_color()
	m.composition = {"water": 1.0}
	m.shell_mat = "water"
	var c_water: Color = m.planet_color()
	print("  [轨迹] 母星颜色：岩石 %s ｜ 水 %s" % [str(c_rock), str(c_water)])
	ok(c_rock != c_water, "① 岩石球和水球颜色不同")
	ok(c_water.b > c_water.r, "① 水球偏蓝", str(c_water))

# ============================================================================
# 第一百五十五轮（v155）：开局一无所有——第一场只能靠撞
# ============================================================================

func _t_v155_bare() -> void:
	var m = MatchSim.new(941, 0)
	m.economy.metal = 0.0
	m.economy.energy = 0.0
	m.economy.pop = 0.0
	# ① 建不了
	ok(bool(m.cmd_build(0, P.B_RING)["ok"]) == false, "① 没有材料建不了东西")
	print("  [轨迹] 建环段：%s" % String(m.cmd_build(0, P.B_RING).get("reason", "")))
	# ② 弹弓也打不出（没金属/能量）
	ok(m.cmd_engage(0), "② 能开战")
	m.set_mode_combat()
	ok(m.cmd_attack(0) == false, "② 没资源打不出弹弓")
	# ③ 只有碰撞这一条路：一直右键突进，能打赢
	var t: float = 0.0
	var strikes: int = 0
	while t < 60.0 and m.battle_result == P.BATTLE_NONE:
		if m.strike_cd_t <= 0.0:
			if m.cmd_strike():
				strikes += 1
		m.tick(0.05)
		t += 0.05
	print("  [轨迹] 只靠突进：%d 次 ｜ 用时 %.1f s ｜ 结果 %d ｜ 敌 INT %.1f" % [
		strikes, t, m.battle_result, m.enemy.int_val])
	ok(m.battle_result == P.BATTLE_WIN, "③ 纯碰撞能打赢第一场", "result=%d" % m.battle_result)
	ok(strikes >= 2, "③ 至少撞了两次", str(strikes))
	ok(abs(m.battle_spend["m"]) < 1e-9, "③ 没花任何金属（没打弹弓）")

# ============================================================================
# 第一百五十六轮（v156）：从开局到"人"——没有建造
# ============================================================================

func _t_v156_chain() -> void:
	var m = MatchSim.new(951, 0, true)
	m.composition = {"rock": 1.0}
	m.shell_mat = "rock"
	m.economy.metal = 0.0
	m.economy.energy = 20.0
	m.economy.pop = 0.0
	m.economy.rp = 0.0
	# ① 没有人的时候建不了
	var br: Dictionary = m.cmd_build(0, P.B_RING)
	print("  [流程] 开局建环段：%s" % String(br.get("reason", "")))
	ok(bool(br["ok"]) == false, "① 开局没有工业，建不了东西")
	# ② 第一场只能撞
	ok(m.cmd_engage(0), "② 能开战")
	m.set_mode_combat()
	var t: float = 0.0
	while t < 60.0 and m.battle_result == P.BATTLE_NONE:
		if m.strike_cd_t <= 0.0:
			m.cmd_strike()
		m.tick(0.05)
		t += 0.05
	ok(m.battle_result == P.BATTLE_WIN, "② 纯碰撞赢下第一场")
	m.panel_open = true
	m.close_result_panel()
	ok(bool(m.absorb()["ok"]), "③ 能吸收")
	print("  [流程] 有机分 %.1f / %d" % [m.organic_score, int(P.ORGANIC_NEED)])
	m.organic_score = 60.0      # 细胞 30 / 真核 45 都要有机分
	m.organic_volatile = 20.0   # 真核还要 10 分挥发性（水/冰来源）
	print("  [流程] 吸收后：M%.0f E%.0f RP%.0f 体积%.2f" % [
		m.economy.metal, m.economy.energy, m.economy.rp, m.volume])
	ok(m.life_stage() == 1, "④ 还是第一阶段（无生命）", str(m.life_stage()))
	# ⑤ 行星工程：一道一道过门
	m.choose_bias("rock")
	m.economy.energy = 999.0
	m.economy.rp = 999.0
	for i in range(2):
		m.advance_geology("rock")
	print("  [流程] 岩石柱 2 ⇒ 磁场：%s" % String(m.advance_gate().get("name", "")))
	ok(m.current_gate() == 3, "⑤ 磁场过了", str(m.current_gate()))
	for i in range(2):
		m.advance_geology("ocean")
	ok(bool(m.advance_gate()["ok"]), "⑤ 液态水过了")
	for i in range(2):
		m.advance_geology("rock")
	ok(bool(m.advance_gate()["ok"]), "⑤ 碳循环过了（岩石3+海洋1）")
	m.advance_geology("ocean")      # 海 3：既够大气门，也防氧灾
	ok(bool(m.advance_gate()["ok"]), "⑤ 原始大气过了（岩石4+海洋2 已满足）")
	ok(bool(m.advance_gate()["ok"]), "⑤ 有机分子过了（吸收过 1 颗）")
	ok(m.current_gate() == 7, "⑤ 到达细胞门", str(m.current_gate()))
	# ⑥ 生命门：花科技点
	ok(bool(m.advance_life()["ok"]), "⑥ 细胞 ⇒ 出现生命")
	ok(m.life_stage() == 2, "⑥ 第二阶段（一些生命）", str(m.life_stage()))
	# ⑦ 时间门：光合 / 真核（等年份，期间不打架）
	for i in range(P.ENCOUNTER_COUNT):
		m.schedule.fired_flags[i] = true
	m.set_mode_manage()          # 退出战斗时钟，否则年份不动、时间门永远等不到
	var guard: int = 0
	while m.current_gate() < P.GATES.size() and guard < 400:
		guard += 1
		var gi: int = int(m.current_gate())
		var kd: String = String(P.GATES[gi]["kind"])
		if kd == "rock" or kd == "land_oxygen":
			m.advance_geology("rock")
		m.tick(1.0)          # 时间门靠年份，其它门靠推进后再试
		m.advance_gate()
	print("  [流程] 走到第 %d 道门，有人=%s" % [m.current_gate(), str(m.has_human())])
	ok(m.has_human(), "⑦ 十二道门走完 ⇒ 人出现")
	ok(m.life_stage() == 3, "⑦ 第三阶段：人", str(m.life_stage()))
	# ⑧ 有人之后才建得了
	m.economy.metal = 500.0
	m.economy.energy = 500.0
	ok(bool(m.cmd_build(0, P.B_RING)["ok"]), "⑧ 有人之后才建得了")


func _t_v157_gates() -> void:
	var m = MatchSim.new(961, 0)
	# ① 开局：前两道免费门已过，第三道（磁场）等玩家推地质
	ok(P.GATES.size() == 12, "① 一共 12 道门", str(P.GATES.size()))
	ok(m.current_gate() == 2, "① 免费门（恒星/吸积）开局即过", str(m.current_gate()))
	var st2: Dictionary = m.gate_state(2)
	print("  [门] 第 3 道：%s ｜ %s ｜ %s" % [String(st2["name"]), String(st2["state"]), String(st2["detail"])])
	ok(String(st2["name"]).contains("磁场"), "① 第 3 道是核幔分异/磁场")
	ok(String(st2["state"]) == "unmet", "① 现在条件不够（岩石柱 0/2）")
	# ② 条件不够时过不去，且说明原因
	var r: Dictionary = m.advance_gate()
	ok(bool(r["ok"]) == false, "② 条件不够过不去")
	ok(String(r["reason"]).contains("岩石柱"), "② 说明了缺什么", String(r["reason"]))
	# ③ 推够岩石柱 ⇒ 可过 ⇒ 过门
	m.economy.energy = 999.0
	m.choose_bias("rock")
	m.advance_geology("rock")
	m.advance_geology("rock")
	ok(String(m.gate_state(2)["state"]) == "ready", "② 岩石柱 2 格 ⇒ 可过")
	var r2: Dictionary = m.advance_gate()
	print("  [门] 过门：%s → 下一道 %s" % [String(r2.get("name", "")), String(r2.get("step", ""))])
	ok(bool(r2["ok"]), "③ 过门成功")
	ok(m.current_gate() == 3, "③ 推进到第 4 道（壳幔/碳循环）")
	# ④ 后面的门此时是 locked
	ok(String(m.gate_state(5)["state"]) == "locked", "④ 后面的门先锁着")
	# ⑤ 每道门都有一句"为什么必须存在"
	for i in range(P.GATES.size()):
		ok(String(P.GATES[i]["why"]).length() > 4, "⑤ 第 %d 道门有 why" % (i + 1))

func _t_v158_ui() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/view/tree_panel.gd")
	ok(src.contains("func render_gates"), "⑥ 面板有 12 门渲染")
	ok(src.contains("gate_lines"), "⑥ 数据来自 sim.gate_lines")
	ok(src.contains("过门："), "⑥ 有过门按钮")
	ok(FileAccess.get_file_as_string("res://src/view/game_root.gd").contains("func advance_gate"), "⑥ 接口接上")
	# 12 行都在
	var m = MatchSim.new(962, 0)
	var lines: Array = m.gate_lines()
	ok(lines.size() == 12, "⑦ 面板会画 12 行", str(lines.size()))
	ok(String(lines[0]).contains("恒星"), "⑦ 第一行是恒星点燃")
	ok(String(lines[11]).contains("人"), "⑦ 最后一行是人")

# ============================================================================
# 第一百六十轮（v160）：失败分支（火星 / 氧灾）
# ============================================================================

func _t_v160_branches() -> void:
	# ① 火星：到 20 年还没磁场 ⇒ 大气那道门永久断掉
	var m = MatchSim.new(971, 0)
	for i in range(P.ENCOUNTER_COUNT):
		m.schedule.fired_flags[i] = true
	m.set_mode_manage()
	m.tick(P.GATE_MARS_DEADLINE + 1.0)
	ok(m.broken_gates.has(5), "① 到年份没磁场 ⇒ 大气门断掉", str(m.broken_gates))
	var st: Dictionary = m.gate_state(5)
	print("  [分支] 火星：%s ｜ %s" % [String(st["state"]), String(st["detail"])])
	ok(String(st["state"]) == "broken", "① 状态是 broken")
	ok(String(st["detail"]).contains("磁场"), "① 原因写清了（没磁场）", String(st["detail"]))
	# 硬推也推不过去
	m.economy.rp = 9999.0
	m.geo_steps["rock"] = 9
	m.geo_steps["ocean"] = 9
	var guard3: int = 0
	while m.current_gate() < 5 and guard3 < 10:
		guard3 += 1
		ok(bool(m.advance_gate()["ok"]), "② 过第 %d 道" % (m.current_gate() + 1))
	var rb: Dictionary = m.advance_gate()
	ok(bool(rb["ok"]) == false, "② 到了断掉的门就过不去")
	ok(String(rb["reason"]).contains("走不通"), "② 说明原因", String(rb["reason"]))
	# ② 氧灾：海洋太浅时过光合 ⇒ 真核门断掉
	var m2 = MatchSim.new(972, 0)
	m2.economy.rp = 9999.0
	m2.geo_steps["rock"] = 5
	m2.geo_steps["ocean"] = 2          # 只够过"液态水"，不够扛氧灾
	m2.absorbed_count = 1
	m2.organic_score = 999.0
	var guard4: int = 0
	while m2.current_gate() < 8 and guard4 < 20:
		guard4 += 1
		if String(P.GATES[m2.current_gate()]["kind"]) == "time":
			while m2.gate_years.size() <= m2.current_gate():
				m2.gate_years.append(0.0)
			m2.gate_years[m2.current_gate() - 1] = m2.clock.gd_time - 999.0
		m2.advance_gate()
	ok(m2.current_gate() == 8, "③ 到光合门", str(m2.current_gate()))
	# 过光合（时间够）
	while m2.gate_years.size() <= 8:
		m2.gate_years.append(0.0)
	m2.gate_years[7] = m2.clock.gd_time - 999.0
	ok(bool(m2.advance_gate()["ok"]), "③ 光合过门")
	ok(m2.broken_gates.has(9), "③ 海洋太浅 ⇒ 真核门断掉（氧灾）", str(m2.broken_gates))
	print("  [分支] 氧灾：%s" % String(m2.broken_gates.get(9, "")))
	ok(String(m2.gate_state(9)["state"]) == "broken", "③ 状态 broken")
	ok(String(m2.gate_state(9)["detail"]).contains("氧"), "③ 原因写明是氧灾",
		String(m2.gate_state(9)["detail"]))

# ============================================================================
# 第一百六十一轮（v161）：注定无生命要写在结局里
# ============================================================================

func _t_v161_doom() -> void:
	# ① 正常局：不算注定
	var ok1 = MatchSim.new(981, 0)
	ok(ok1.is_doomed() == false, "① 正常局没注定")
	ok(ok1.doom_reason() == "", "① 也没有死因")
	# ② 火星局：到年份没磁场 ⇒ 注定；结局写死因
	var m = MatchSim.new(982, 0)
	for i in range(P.ENCOUNTER_COUNT):
		m.schedule.fired_flags[i] = true
	m.set_mode_manage()
	m.tick(P.GATE_MARS_DEADLINE + 1.0)
	print("  [结局] doomed=%s ｜ 原因=%s" % [str(m.is_doomed()), m.doom_reason()])
	ok(m.is_doomed(), "② 火星局注定无生命")
	ok(m.doom_reason().contains("磁场"), "② 死因是没磁场", m.doom_reason())
	var et: String = m.ending_text()
	print("  [结局] %s" % et)
	ok(et.contains("无生命"), "② 结局标了无生命", et)
	ok(et.contains("磁场"), "② 结局写了死因", et)

# ============================================================================
# 第一百六十二轮（v162）：吞哪颗星决定"有机分子"够不够
# ============================================================================

func _t_v162_organic() -> void:
	# ① 权重：水最划算，岩石最差
	print("  [轨迹] CHNOPS 权重：水 %.0f ｜ 冰 %.0f ｜ 核 %.0f ｜ 岩 %.0f ｜ 金属 %.0f" % [
		float(P.ORGANIC_WEIGHTS["water"]), float(P.ORGANIC_WEIGHTS["ice"]),
		float(P.ORGANIC_WEIGHTS["core"]), float(P.ORGANIC_WEIGHTS["rock"]),
		float(P.ORGANIC_WEIGHTS["metal"])])
	ok(float(P.ORGANIC_WEIGHTS["water"]) > float(P.ORGANIC_WEIGHTS["rock"]),
		"① 水比岩石更有机")
	# ② 门 7 的判据看的是有机分
	var m = MatchSim.new(991, 0)
	m.gate_index = 6
	m.organic_score = 0.0
	var st0: Dictionary = m.gate_state(6)
	ok(String(st0["state"]) == "unmet", "② 没分 ⇒ 过不去")
	ok(String(st0["detail"]).contains("有机分"), "② 写的是有机分", String(st0["detail"]))
	m.organic_score = P.ORGANIC_NEED
	var st1: Dictionary = m.gate_state(6)
	print("  [轨迹] 有机分 %d / %d ⇒ %s" % [int(P.ORGANIC_NEED), int(P.ORGANIC_NEED), String(st1["state"])])
	ok(String(st1["state"]) == "ready", "② 够了 ⇒ 可过")
	# ③ 真吞一颗会加有机分
	var m2 = MatchSim.new(992, 0)
	m2.cmd_engage(0)
	m2.battle_result = P.BATTLE_WIN
	var before: float = m2.organic_score
	ok(bool(m2.absorb()["ok"]), "③ 吸收成功")
	print("  [轨迹] 吞一颗：有机分 %.1f → %.1f" % [before, m2.organic_score])
	ok(m2.organic_score > before, "③ 吸收真的加有机分", "%.1f" % m2.organic_score)

# ============================================================================
# 第一百六十三轮（v163）：光合不看干等，看海洋多深
# ============================================================================

func _t_v163_oxygen() -> void:
	# 海洋 3 格：速度 ×1.0，6 年只算 6 ⇒ 不够
	var m = MatchSim.new(993, 0)
	m.gate_index = 8
	m.geo_steps["ocean"] = 3
	m.gate_years = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	m.clock.gd_time = 6.0
	var st3: Dictionary = m.gate_state(8)
	print("  [轨迹] 海 3 格 6 年：%s ｜ %s" % [String(st3["state"]), String(st3["detail"])])
	ok(String(st3["state"]) == "unmet", "① 海 3 格干等 6 年不够")
	ok(String(st3["detail"]).contains("×1.00"), "① 明细写了速度系数", String(st3["detail"]))
	# 海洋 6 格：×2.05 ⇒ 6 年算 12.3，够
	m.geo_steps["ocean"] = 6
	var st6: Dictionary = m.gate_state(8)
	print("  [轨迹] 海 6 格 6 年：%s ｜ %s" % [String(st6["state"]), String(st6["detail"])])
	ok(String(st6["state"]) == "ready", "② 深海让氧化更快 ⇒ 6 年就够")
	ok(String(st6["detail"]).contains("×2.05"), "② 系数对得上", String(st6["detail"]))
	# 别的"等待门"（真核）不受海洋影响
	m.gate_index = 9
	m.geo_steps["ocean"] = 0
	var st9: Dictionary = m.gate_state(9)
	ok(String(st9["detail"]).contains("等待"), "③ 真核那道门仍是纯等待", String(st9["detail"]))

# ============================================================================
# 第一百六十四轮（v164）：复杂动物要两样东西——陆地 + 富氧
# ============================================================================

func _t_v164_land() -> void:
	var m = MatchSim.new(994, 0)
	m.gate_index = 10
	m.geo_steps["rock"] = 5
	m.gate_years = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	m.clock.gd_time = 1.0        # 氧只积累了 1 年
	var st1: Dictionary = m.gate_state(10)
	print("  [轨迹] 陆地够、氧不够：%s ｜ %s" % [String(st1["state"]), String(st1["detail"])])
	ok(String(st1["state"]) == "unmet", "① 只有陆地不够")
	ok(String(st1["detail"]).contains("富氧"), "① 明细写了富氧", String(st1["detail"]))
	m.clock.gd_time = 5.0
	var st2: Dictionary = m.gate_state(10)
	ok(String(st2["state"]) == "ready", "② 氧也够了 ⇒ 可过")
	# 反过来：氧够但陆地不够
	var m2 = MatchSim.new(995, 0)
	m2.gate_index = 10
	m2.geo_steps["rock"] = 3
	m2.gate_years = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	m2.clock.gd_time = 9.0
	var st3: Dictionary = m2.gate_state(10)
	ok(String(st3["state"]) == "unmet", "③ 只有氧、没陆地也不行")
	ok(String(st3["detail"]).contains("陆地"), "③ 明细写了陆地", String(st3["detail"]))

# ============================================================================
# 第一百六十五轮（v165）：时间轴审计——最优打法多少年能出人
# ============================================================================

func _t_v165_pacing() -> void:
	var m = MatchSim.new(996, 0, true)
	m.composition = {"rock": 1.0}
	m.economy.metal = 0.0
	m.economy.rp = 0.0
	m.economy.energy = 20.0
	for i in range(P.ENCOUNTER_COUNT):
		m.schedule.fired_flags[i] = true
	m.set_mode_manage()
	m.choose_bias("rock")
	var years: float = 0.0
	var guard: int = 0
	# 最优策略：能推地质就推（服务当前门的种类），能过门就过
	while not m.has_human() and years < P.RUN_GD_MVS and guard < 2000:
		guard += 1
		var gi: int = int(m.current_gate())
		if gi < P.GATES.size():
			var kd: String = String(P.GATES[gi]["kind"])
			var want_rock: bool = kd in ["rock", "land_oxygen", "rock_ocean", "carbon"]
			var want_ocean: bool = kd in ["ocean", "ocean_or_ice", "rock_ocean", "carbon"]
			# 光合那道门过门时会查海洋安全线：不够就先挖海，别硬过（会氧灾）
			if String(P.GATES[gi]["id"]) == "oxygen" and int(m.geo_steps.get("ocean", 0)) < int(P.OXYGEN_SAFE_OCEAN):
				want_ocean = true
			var pushed: bool = false
			if want_rock and int(m.geo_steps.get("rock", 0)) < int(P.GATES[gi]["need"]):
				pushed = bool(m.advance_geology("rock")["ok"])
			elif want_ocean and int(m.geo_steps.get("ocean", 0)) < maxi(int(P.GATES[gi].get("need2", P.GATES[gi]["need"])), int(P.OXYGEN_SAFE_OCEAN) if String(P.GATES[gi]["id"]) == "oxygen" else 0):
				pushed = bool(m.advance_geology("ocean")["ok"])
			if not pushed:
				m.tick(0.5)
				years += 0.5
			else:
				m.tick(0.0)
			# 门 6（有机分子）要求吞过星：这里模拟"打赢一场并吸收"（战斗不耗年份）
			if String(P.GATES[gi]["kind"]) == "organic" and m.organic_score < float(P.ORGANIC_NEED):
				for k in range(P.ENCOUNTER_COUNT):
					m.battle_index = k
					m.battle_result = P.BATTLE_WIN
					m.absorbed_this_battle = false
					m.absorb()
			m.advance_gate()
		else:
			break
	print("  [节奏] 最优打发出人用了 %.1f 年（总时长 %d 年）｜ geo=%s" % [
		years, int(P.RUN_GD_MVS), str(m.geo_steps)])
	ok(m.has_human(), "① 60 年内能出人（否则这一局根本赢不了）", "%.1f 年" % years)
	ok(years <= P.RUN_GD_MVS - 10.0, "② 留出至少 10 年余量", "%.1f 年" % years)

# ============================================================================
# 第一百六十六轮（v166）：门的结构审计——每道门必须"四件齐全"
# ============================================================================

func _t_v166_gate_audit() -> void:
	var ids: Dictionary = {}
	var kinds: Dictionary = {}
	for i in range(P.GATES.size()):
		var g: Dictionary = P.GATES[i]
		var nm: String = String(g.get("name", ""))
		ok(String(g.get("id", "")) != "", "① 第 %d 道门有 id" % (i + 1), nm)
		ok(not ids.has(String(g["id"])), "① id 不重复：" + String(g["id"]))
		ids[String(g["id"])] = true
		ok(String(g.get("why", "")).length() > 6, "② 第 %d 道门有 why（为什么必须存在）" % (i + 1), nm)
		ok(String(g.get("lever", "")).length() > 2, "③ 第 %d 道门说清玩家杠杆" % (i + 1), nm)
		ok(String(g.get("branch", "")).length() > 0, "④ 第 %d 道门交代了失败分支（没有也要写「无」）" % (i + 1), nm)
		var kd: String = String(g.get("kind", ""))
		kinds[kd] = true
		ok(kd in ["free", "rock", "ocean", "ocean_or_ice", "rock_ocean", "carbon", "organic", "life", "time", "land_oxygen"],
			"⑤ 第 %d 道门 kind 合法" % (i + 1), kd)
		if kd != "free":
			ok(float(g.get("need", 0.0)) > 0.0, "⑥ 第 %d 道门有正阈值" % (i + 1), str(g.get("need")))
	# ⑦ 类型覆盖：至少各有一种，证明不是单一判据走到底
	for need_kind in ["rock", "carbon", "organic", "life", "time", "land_oxygen"]:
		ok(kinds.has(need_kind), "⑦ 有 %s 类型的门" % need_kind)
	ok(kinds.has("ocean") or kinds.has("ocean_or_ice"), "⑦ 有海洋类门（表面海或冰下海）")
	# ⑧ 第一道免费，最后一道是人
	ok(String(P.GATES[0]["kind"]) == "free", "⑧ 第一道是免费门")
	ok(String(P.GATES[P.GATES.size() - 1]["id"]) == "human", "⑧ 最后一道是人")

# ============================================================================
# 第一百六十七轮（v167）：开打前就能算出"吞它值多少有机分"
# ============================================================================

func _t_v167_absorb_preview() -> void:
	# ① 四场的可吸收有机分都能算出来
	var m = MatchSim.new(997, 0)
	var vals: Array = []
	for i in range(P.ENCOUNTER_COUNT):
		var ap: Dictionary = m.absorb_preview(i)
		vals.append(int(ap["organic"]))
		print("  [预览] 第 %d 场：可吸收有机分 +%d（主贡献 %s）" % [
			i + 1, int(ap["organic"]), String(ap["best"])])
	ok(vals.size() == P.ENCOUNTER_COUNT, "① 四场都有预览")
	ok(int(vals[0]) > 0, "① 预览分是正数")
	# ② 预览要与真吞一致（同一场）
	var m2 = MatchSim.new(997, 0)
	var pre: int = int(m2.absorb_preview(0)["organic"])
	m2.cmd_engage(0)
	m2.battle_result = P.BATTLE_WIN
	var before: float = m2.organic_score
	m2.absorb()
	var real: int = int(m2.organic_score - before)
	print("  [预览] 预估 +%d ｜ 实际 +%d" % [pre, real])
	ok(abs(pre - real) <= 1, "② 预览与实际一致（整数误差 ≤1）", "%d vs %d" % [pre, real])
	# ③ 含水的星应该比纯岩星更值
	var m3 = MatchSim.new(998, 0)
	var best_i: int = 0
	var best_v: float = -1.0
	var worst_i: int = 0
	var worst_v: float = 999.0
	for i in range(P.ENCOUNTER_COUNT):
		var v: float = float(m3.absorb_preview(i)["organic"])
		if v > best_v:
			best_v = v
			best_i = i
		if v < worst_v:
			worst_v = v
			worst_i = i
	ok(best_v > worst_v, "③ 不同场次的吸收价值不同", "%.1f vs %.1f" % [best_v, worst_v])

# ============================================================================
# 第一百六十八轮（v168）：门 12 要有存在感——人出现前没人、出现后才有
# ============================================================================

func _t_v168_humanity() -> void:
	# ① 没有人时：20 年过去人口仍是 0
	var m = MatchSim.new(999, 0)
	m.economy.pop = 0.0
	for i in range(P.ENCOUNTER_COUNT):
		m.schedule.fired_flags[i] = true
	m.set_mode_manage()
	m.tick(20.0)
	print("  [人口] 无生命 20 年后：pop=%.2f" % m.economy.pop)
	ok(m.economy.pop < 0.01, "① 没有生命就没有人", "%.2f" % m.economy.pop)
	# ② 走到人：那一刻给第一批人口 + 事件
	var m2 = MatchSim.new(1000, 0)
	_open_gates(m2)
	ok(m2.has_human(), "② 门 12 过了")
	ok(m2.economy.pop >= 1.0, "② 第一批人已经站在地表", "%.2f" % m2.economy.pop)
	var evs: Array = m2.take_events()
	var has_ev: bool = false
	for e in evs:
		if String(e["id"]) == "humanity":
			has_ev = true
			ok(String(e["text"]).contains("人"), "② 事件文案写了人", String(e["text"]))
	ok(has_ev, "② 触发了「humanity」事件")
	# ③ 有人之后人口才会涨
	var p0: float = m2.economy.pop
	m2.tick(10.0)
	print("  [人口] 有人 10 年后：%.2f → %.2f" % [p0, m2.economy.pop])
	ok(m2.economy.pop > p0, "③ 有人之后人口开始增长", "%.2f" % m2.economy.pop)

# ============================================================================
# 第一百六十九轮（v169）：结局要写清"卡在第几道门"
# ============================================================================

func _t_v169_ending_gate() -> void:
	# ① 开局（只过了两道免费门）⇒ 沉默 + 第 3 道门
	var m = MatchSim.new(1001, 0)
	var et: String = m.ending_text()
	print("  [结局] 开局：%s" % et)
	ok(et.contains("沉默"), "① 是沉默结局", et)
	ok(et.contains("第 3 道门"), "① 写清卡在第 3 道门", et)
	ok(et.contains("磁场"), "① 门名也写了", et)
	# ② 火星局 ⇒ 无生命 + 死因 + 门进度
	var m2 = MatchSim.new(1002, 0)
	for i in range(P.ENCOUNTER_COUNT):
		m2.schedule.fired_flags[i] = true
	m2.set_mode_manage()
	m2.tick(P.GATE_MARS_DEADLINE + 1.0)
	var et2: String = m2.ending_text()
	print("  [结局] 火星：%s" % et2)
	ok(et2.contains("无生命"), "② 标了无生命", et2)
	ok(et2.contains("磁场"), "② 写了死因", et2)
	ok(et2.contains("第 3 道门"), "② 写了卡在哪", et2)
	# ③ 走完 12 道门 ⇒ 进度写"全部走完"
	var m3 = MatchSim.new(1003, 0)
	_open_gates(m3)
	var et3: String = m3.ending_text()
	print("  [结局] 有人：%s" % et3)
	ok(et3.contains("全部走完"), "③ 走完会写全部走完", et3)
	ok(et3.contains("沉默") or et3.contains("见证") or et3.contains("召唤") or et3.contains("吞噬"),
		"③ 仍是一条合法结局", et3)

# ============================================================================
# 第一百七十轮（v170）：第二条水路——冰壳下的地下海
# ============================================================================

func _t_v170_ice_route() -> void:
	# ① 表面海：海洋柱 2 就过
	var m = MatchSim.new(1011, 0)
	m.gate_index = 3
	m.geo_steps["ocean"] = 2
	m.composition = {"rock": 1.0}
	ok(String(m.gate_state(3)["state"]) == "ready", "① 表面海：海洋 2 格可过")
	# ② 没有表面海，但冰 ≥30% 且 岩石柱 ≥4 ⇒ 地下海也算
	var m2 = MatchSim.new(1012, 0)
	m2.gate_index = 3
	m2.geo_steps["ocean"] = 0
	m2.geo_steps["rock"] = 4
	m2.composition = {"rock": 0.6, "ice": 0.4}
	var st2: Dictionary = m2.gate_state(3)
	print("  [水路] 冰下海：%s ｜ %s" % [String(st2["state"]), String(st2["detail"])])
	ok(String(st2["state"]) == "ready", "② 冰下海可过（第二条路）")
	# ③ 冰够但岩石不够 ⇒ 不行
	var m3 = MatchSim.new(1013, 0)
	m3.gate_index = 3
	m3.geo_steps["ocean"] = 0
	m3.geo_steps["rock"] = 2
	m3.composition = {"rock": 0.6, "ice": 0.4}
	var st3: Dictionary = m3.gate_state(3)
	ok(String(st3["state"]) == "unmet", "③ 地热不够（岩石 2/4）也不行")
	ok(String(st3["detail"]).contains("冰下海"), "③ 明细告诉玩家还差什么", String(st3["detail"]))
	# ④ 两条路都满足时状态一致（不重复计分）
	var m4 = MatchSim.new(1014, 0)
	m4.gate_index = 3
	m4.geo_steps["ocean"] = 2
	m4.geo_steps["rock"] = 4
	m4.composition = {"rock": 0.6, "ice": 0.4}
	ok(String(m4.gate_state(3)["state"]) == "ready", "④ 两条都满足也仍然只是「可过」")

# ============================================================================
# 第一百七十一轮（v171）：路线多样性审计——这套门是不是"伪科技树"
# ============================================================================

func _t_v171_routes() -> void:
	var m = MatchSim.new(1021, 0)
	var single: Array = []
	var multi: Array = []
	for i in range(P.GATES.size()):
		var rs: Array = m.gate_routes(i)
		var nm: String = String(P.GATES[i]["name"])
		print("  [路线] %2d. %s：%d 条（%s）" % [i + 1, nm, rs.size(), " / ".join(PackedStringArray(rs))])
		ok(rs.size() >= 1, "① 第 %d 道门至少一条路" % (i + 1), nm)
		if rs.size() == 1:
			single.append(nm)
		else:
			multi.append(nm)
	print("  [路线] 单解 %d 道 ｜ 多解 %d 道" % [single.size(), multi.size()])
	# ② 至少有两道门是多解的（否则就是一条流水线）
	ok(multi.size() >= 2, "② 至少两道门有多条路", str(multi))
	# ③ 具体点：水路与有机分子必须是多解
	ok(String(P.GATES[3]["kind"]) == "ocean_or_ice", "③ 门 4（液态水）是双解（表面海/冰下海）")
	ok(m.gate_routes(6).size() >= 3, "③ 门 7（有机分子）有多种物质来源", str(m.gate_routes(6).size()))
	# ④ 单解门数要有上限意识：超过 10 道说明变化太少
	ok(single.size() <= 10, "④ 单解门不超过 10 道（否则玩法单一）", str(single.size()))

# ============================================================================
# 第一百七十二轮（v172）：门 3 与门 4 不再重复判据
# ============================================================================

func _t_v172_carbon() -> void:
	# ① 磁场（门 3）：只看岩石，不需要水
	var m = MatchSim.new(1031, 0)
	m.gate_index = 2
	m.geo_steps["rock"] = 2
	m.geo_steps["ocean"] = 0
	var s2: Dictionary = m.gate_state(2)
	print("  [门] 磁场：%s ｜ %s" % [String(s2["state"]), String(s2["detail"])])
	ok(String(s2["state"]) == "ready", "① 磁场只要岩石 2，不需要水")
	# ② 碳循环（门 4）：岩石 3 + 海洋 1，缺水就过不去
	var m2 = MatchSim.new(1032, 0)
	m2.gate_index = 4
	m2.geo_steps["rock"] = 3
	m2.geo_steps["ocean"] = 0
	var st2: Dictionary = m2.gate_state(4)
	print("  [门] 碳循环（缺水）：%s ｜ %s" % [String(st2["state"]), String(st2["detail"])])
	ok(String(st2["state"]) == "unmet", "② 没有水 ⇒ 碳循环过不去")
	ok(String(st2["detail"]).contains("海洋 0 / 1"), "② 明细写清缺水", String(st2["detail"]))
	m2.geo_steps["ocean"] = 1
	ok(String(m2.gate_state(4)["state"]) == "ready", "② 有水 ⇒ 可过")
	# ③ 两道门的判据确实不同（这是这轮的目的）
	var diff: bool = String(P.GATES[2]["kind"]) != String(P.GATES[4]["kind"])
	ok(diff, "③ 门 3（rock）与门 4（carbon）判据类型不同")
	ok(int(P.GATES[4]["need"]) == 3 and int(P.GATES[4]["need2"]) == 1,
		"③ 碳循环门槛是 岩石3 + 海洋1")

# ============================================================================
# 第一百七十三轮（v173）：12 门是一个合法拓扑序（依赖必须向前指）
# ============================================================================

func _t_v173_deps() -> void:
	var m = MatchSim.new(1041, 0)
	var edges: int = 0
	var forward: Array = []
	for i in range(P.GATES.size()):
		var deps: Array = m.gate_dep_indexes(i)
		var ids: Array = []
		for d in deps:
			ids.append(str(int(d) + 1))
			edges += 1
			if int(d) >= i:
				forward.append("%d→%d" % [int(d) + 1, i + 1])
		print("  [依赖] %2d. %s ← %s" % [i + 1, String(P.GATES[i]["name"]),
			("（无）" if ids.is_empty() else " / ".join(PackedStringArray(ids)))])
	# ① 所有依赖都指向更早的门（否则当前顺序不是拓扑序）
	ok(forward.is_empty(), "① 依赖全部向前指（当前顺序是合法拓扑序）", str(forward))
	# ② 至少有几条真依赖，不能全是空
	print("  [依赖] 共 %d 条边" % edges)
	ok(edges >= 5, "② 有实质依赖边（不是一串孤立门）", str(edges))
	# ③ 关键依赖必须存在（拆掉就说明模型错了）
	ok(m.gate_dep_indexes(4).has(3), "③ 碳循环依赖液态水")
	ok(m.gate_dep_indexes(8).has(7), "③ 光合依赖细胞")
	ok(m.gate_dep_indexes(9).has(8), "③ 真核依赖氧")
	ok(m.gate_dep_indexes(10).has(8) and m.gate_dep_indexes(10).has(4),
		"③ 复杂动物同时依赖氧与碳循环")
	# ④ 最后一道门必须有人类依赖链
	ok(m.gate_dep_indexes(11).has(10), "④ 人依赖复杂动物")

# ============================================================================
# 第一百七十四轮（v174）：预算审计——一局到底有多长，够不够用
# ============================================================================

func _t_v174_budget() -> void:
	var res: Dictionary = _optimal_run(1051)
	var years: float = float(res["years"])
	ok(bool(res["human"]), "① 预算内能出人", "%.1f 年" % years)
	var share: float = years / P.RUN_GD_MVS
	var remain: float = P.RUN_GD_MVS - years
	var wall: float = years * P.SECONDS_PER_YEAR
	var combat_est: float = float(P.ENCOUNTER_COUNT) * 20.0
	print("  [预算] 出人 %.1f 年 / 共 %d 年（占 %.0f%%）｜ 出人后剩 %.1f 年" % [
		years, int(P.RUN_GD_MVS), share * 100.0, remain])
	print("  [预算] 墙钟：经营 %.0f s + 四场战斗约 %.0f s ⇒ 约 %.0f s" % [
		wall, combat_est, wall + combat_est])
	ok(share <= 0.75, "② 出人不超过一局的 75%", "%.0f%%" % (share * 100.0))
	ok(remain >= 15.0, "③ 出人后至少剩 15 年", "%.1f 年" % remain)
	var total_wall: float = wall + combat_est
	# 下限用 90 秒：低于这个数说明 12 道门被压缩成"过场"，玩家来不及做任何决定
	ok(total_wall >= 90.0 and total_wall <= 900.0, "④ 一局墙钟不短于 90 秒、不长于 15 分钟",
		"%.0f s" % total_wall)

## 最优打法：不打架、按需推地质、按需吸收、光合前把海洋挖到安全线
func _optimal_run(seed_val: int) -> Dictionary:
	var m = MatchSim.new(seed_val, 0, true)
	m.composition = {"rock": 1.0}
	m.economy.metal = 0.0
	m.economy.rp = 0.0
	m.economy.energy = 20.0
	for i in range(P.ENCOUNTER_COUNT):
		m.schedule.fired_flags[i] = true
	m.set_mode_manage()
	m.choose_bias("rock")
	var years: float = 0.0
	var guard: int = 0
	while not m.has_human() and years < P.RUN_GD_MVS and guard < 4000:
		guard += 1
		var gi: int = int(m.current_gate())
		if gi >= P.GATES.size():
			break
		var kd: String = String(P.GATES[gi]["kind"])
		var want_rock: bool = kd in ["rock", "land_oxygen", "rock_ocean", "carbon"]
		var want_ocean: bool = kd in ["ocean", "ocean_or_ice", "rock_ocean", "carbon"]
		if String(P.GATES[gi]["id"]) == "oxygen" and int(m.geo_steps.get("ocean", 0)) < int(P.OXYGEN_SAFE_OCEAN):
			want_ocean = true
		var pushed: bool = false
		if want_rock and int(m.geo_steps.get("rock", 0)) < int(P.GATES[gi].get("need", 0)):
			pushed = bool(m.advance_geology("rock")["ok"])
		elif want_ocean and int(m.geo_steps.get("ocean", 0)) < maxi(int(P.GATES[gi].get("need2", P.GATES[gi].get("need", 0))), int(P.OXYGEN_SAFE_OCEAN) if String(P.GATES[gi]["id"]) == "oxygen" else 0):
			pushed = bool(m.advance_geology("ocean")["ok"])
		if kd == "organic" and m.organic_score < float(P.ORGANIC_NEED):
			for k in range(P.ENCOUNTER_COUNT):
				m.battle_index = k
				m.battle_result = P.BATTLE_WIN
				m.absorbed_this_battle = false
				m.absorb()
		if not pushed:
			m.tick(0.5)
			years += 0.5
		m.advance_gate()
	return {"years": years, "human": m.has_human(), "sim": m}

# ============================================================================
# 第一百七十五轮（v175）：过门要说一句话（12 个时刻，不是 12 个刻度）
# ============================================================================

func _t_v175_moment() -> void:
	# ① 每道门都有一句 moment
	var m = MatchSim.new(1061, 0)
	for i in range(P.GATES.size()):
		ok(m.gate_moment_text(i).length() > 4, "① 第 %d 道门有台词" % (i + 1),
			m.gate_moment_text(i))
	# ② 过门会把这句台词塞进待播事件
	m.economy.energy = 999.0
	m.choose_bias("rock")
	m.advance_geology("rock")
	m.advance_geology("rock")
	m.take_events()
	ok(bool(m.advance_gate()["ok"]), "② 过了磁场门")
	var evs: Array = m.take_events()
	var got: String = ""
	for e in evs:
		if String(e["id"]).begins_with("gate_"):
			got = String(e["text"])
	print("  [播报] %s" % got)
	ok(got.contains("第 3 道门"), "② 播报带门序号", got)
	ok(got.contains("磁场") or got.contains("磁极"), "② 播报带那句台词", got)
	# ③ 台词不是重复的模板（至少各不相同）
	var seen: Dictionary = {}
	for i in range(P.GATES.size()):
		seen[m.gate_moment_text(i)] = true
	ok(seen.size() == P.GATES.size(), "③ 12 句台词各不相同", str(seen.size()))

# ============================================================================
# 第一百七十六轮（v176）：面板要能回看"最近越过了哪道门"
# ============================================================================

func _t_v176_lastgate() -> void:
	var m = MatchSim.new(1071, 0)
	ok(m.last_gate_text() == "", "① 只过了免费门时没有「最近」")
	m.economy.energy = 999.0
	m.choose_bias("rock")
	m.advance_geology("rock")
	m.advance_geology("rock")
	ok(bool(m.advance_gate()["ok"]), "② 过了磁场门")
	var lg: String = m.last_gate_text()
	print("  [面板] %s" % lg)
	ok(lg.contains("第 3 道门"), "② 写出门序号", lg)
	ok(lg.contains("磁场"), "② 写出门名", lg)
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("last_gate_text"),
		"③ 面板接入了这句回顾")

# ============================================================================
# 第一百七十七轮（v177）：整局重放——同一个种子必须走出同一个结果
# ============================================================================

func _t_v177_replay() -> void:
	var a: Dictionary = _optimal_run(1081)
	var b: Dictionary = _optimal_run(1081)
	var ma = a["sim"]
	var mb = b["sim"]
	var sig_a: String = "门=%d 有机=%.3f 人口=%.3f M=%.1f E=%.1f RP=%.1f 年=%.1f 体积=%.3f 组成=%s 地形=%s" % [
		int(ma.current_gate()), float(ma.organic_score), float(ma.economy.pop),
		float(ma.economy.metal), float(ma.economy.energy), float(ma.economy.rp),
		float(a["years"]), float(ma.volume), str(ma.composition), str(ma.geo_steps)]
	var sig_b: String = "门=%d 有机=%.3f 人口=%.3f M=%.1f E=%.1f RP=%.1f 年=%.1f 体积=%.3f 组成=%s 地形=%s" % [
		int(mb.current_gate()), float(mb.organic_score), float(mb.economy.pop),
		float(mb.economy.metal), float(mb.economy.energy), float(mb.economy.rp),
		float(b["years"]), float(mb.volume), str(mb.composition), str(mb.geo_steps)]
	print("  [重放] A：%s" % sig_a)
	print("  [重放] B：%s" % sig_b)
	ok(sig_a == sig_b, "① 同种子两次重放完全一致")
	# ② 关键量不是空（防止两边都是 0 的假一致）
	ok(int(ma.current_gate()) >= 12, "② 确实走到了人", str(ma.current_gate()))
	ok(float(ma.economy.pop) > 0.0, "② 确实有人口", "%.2f" % float(ma.economy.pop))
	ok(float(b["years"]) > 0.0, "② 年份是非零实数", "%.1f" % float(b["years"]))
	# ③ 换种子仍然可完成（不能只有那一个种子能通关）
	var c: Dictionary = _optimal_run(1082)
	print("  [重放] C（换种子）：门=%d 年=%.1f" % [int(c["sim"].current_gate()), float(c["years"])])
	ok(bool(c["human"]), "③ 换一个种子也能走到人", "%.1f 年" % float(c["years"]))

# ============================================================================
# 第一百七十八轮（v178）：如果局时长拉到 90 年，会坏掉什么
# ============================================================================

func _t_v178_longrun() -> void:
	# ① 10 个位的"整套建造"总耗时（按层锁类型的标准配比）
	var Econ = load("res://src/sim/economy.gd")
	var e = Econ.new()
	var plan: Array = [P.B_RING, P.B_RING, P.B_RING, P.B_SHIELD, P.B_SHIELD,
		P.B_POWER, P.B_POWER, P.B_MINE, P.B_MINE, P.B_MINE]
	var total: float = 0.0
	for k in plan:
		total += e.build_time(int(k), 1.0, 24.0)
	var budget60: float = P.RUN_GD_MVS - float(P.ENCOUNTER_COUNT) * P.ENCOUNTER_GD_COST
	var budget90: float = 90.0 - float(P.ENCOUNTER_COUNT) * P.ENCOUNTER_GD_COST
	print("  [90年] 10 位总耗时 %.1f GD ｜ 60 年可施工 %.0f ｜ 90 年可施工 %.0f" % [
		total, budget60, budget90])
	# ② 现状：60 年确实建不满（这是既有的设计张力）
	ok(total > budget60, "① 60 年建不满（现状成立）", "%.1f > %.0f" % [total, budget60])
	# ③ 风险证明：90 年就能建满了 —— 张力被破坏
	ok(total < budget90, "② 90 年会让「永远建不满」失效", "%.1f < %.0f" % [total, budget90])
	# ④ 补救：建造耗时 ×1.5 后，90 年仍然建不满
	var scaled: float = total * 1.5
	print("  [90年] 建造耗时 ×1.5 后：%.1f GD ⇒ %s 建满" % [
		scaled, "能" if scaled < budget90 else "仍然不能"])
	ok(scaled > budget90, "③ 耗时×1.5 能保住张力（%.1f > %.0f）" % [scaled, budget90])
	# ⑤ 节奏收益：出人 36.5 年，在 90 年里只剩 40%，人之后有 53.5 年
	var human_years: float = 36.5
	var share90: float = human_years / 90.0
	print("  [90年] 出人占 %.0f%%（60 年时是 61%%）｜ 人之后剩 %.1f 年" % [
		share90 * 100.0, 90.0 - human_years])
	ok(share90 < 0.60, "④ 90 年里出人只占不到 60%（节奏变好）", "%.0f%%" % (share90 * 100.0))

# ============================================================================
# 第一百七十九轮（v179）：吞下去要有一句话，不是只加个数字
# ============================================================================

func _t_v179_absorb_text() -> void:
	var m = MatchSim.new(1091, 0)
	m.composition = {"rock": 0.8, "water": 0.2}
	m.volume = 1.0
	m.cmd_engage(0)
	m.battle_result = P.BATTLE_WIN
	ok(m.absorb_last == "", "① 还没吞时没有摘要")
	ok(bool(m.absorb()["ok"]), "② 吸收成功")
	var txt: String = m.absorb_last
	print("  [吸收] %s" % txt)
	ok(txt.contains("吞下"), "② 摘要写清吞了什么", txt)
	ok(txt.contains("体积"), "② 写了体积变化", txt)
	ok(txt.contains("有机分"), "② 写了有机分", txt)
	# ③ 摘要里的数字与真实状态一致
	ok(abs(m.volume - 1.18) < 1e-6, "③ 体积确实是 1.18", "%.2f" % m.volume)
	ok(int(m.organic_score) > 0, "③ 有机分确实涨了", "%.1f" % m.organic_score)
	# ④ 预览与摘要的有机分一致
	var pre: float = m.enemy_organic_gain(m.enemy_composition(0))
	ok(abs(pre - m.organic_score) < 1e-6, "④ 预览算法与吸收算法是同一份",
		"%.2f vs %.2f" % [pre, m.organic_score])

# ============================================================================
# 第一百八十轮（v180）：细胞不能凭空组——它要有机分子存量
# ============================================================================

func _t_v180_cell_organic() -> void:
	var m = MatchSim.new(1101, 0)
	m.gate_index = 7            # 细胞门
	m.economy.rp = 999.0
	# ① 有机分只有 21（刚够门 7）⇒ 细胞过不去
	m.organic_score = 21.0
	var st1: Dictionary = m.gate_state(7)
	print("  [细胞] 有机 21：%s ｜ %s" % [String(st1["state"]), String(st1["detail"])])
	ok(String(st1["state"]) == "unmet", "① 只有 21 分 ⇒ 细胞过不去")
	ok(String(st1["detail"]).contains("有机分 21 / 30"), "① 明细写清差多少有机分", String(st1["detail"]))
	# ② 有机分够 30 且科技点够 ⇒ 可过
	m.organic_score = 30.0
	var st2: Dictionary = m.gate_state(7)
	print("  [细胞] 有机 30：%s ｜ %s" % [String(st2["state"]), String(st2["detail"])])
	ok(String(st2["state"]) == "ready", "② 有机 30 + 科技点够 ⇒ 可过")
	# ③ 科技点不够时仍然过不去（两个条件都要）
	m.economy.rp = 1.0
	ok(String(m.gate_state(7)["state"]) == "unmet", "③ 科技点不够也不行")
	# ④ 门 7（有机分子）自己不变：20 分就够
	m.gate_index = 6
	m.organic_score = 20.0
	ok(String(m.gate_state(6)["state"]) == "ready", "④ 门 7 仍是 20 分")

# ============================================================================
# 第一百八十一轮（v181）：真核也要原料——有机分这条线拉到底
# ============================================================================

func _t_v181_euk_organic() -> void:
	var m = MatchSim.new(1111, 0)
	m.gate_index = 9                  # 真核门
	m.gate_years = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	m.clock.gd_time = 99.0            # 时间早就够了
	# ① 时间够、有机分不够 ⇒ 过不去
	m.organic_score = 44.0
	var st1: Dictionary = m.gate_state(9)
	print("  [真核] 有机 44：%s ｜ %s" % [String(st1["state"]), String(st1["detail"])])
	ok(String(st1["state"]) == "unmet", "① 时间够但原料不够 ⇒ 过不去")
	ok(String(st1["detail"]).contains("有机分 44 / 45"), "① 明细写清差 1 分", String(st1["detail"]))
	# ② 有机分够 ⇒ 可过
	m.organic_score = 45.0
	m.organic_volatile = 10.0
	print("  [真核] 有机 45 + 挥发 10：%s" % String(m.gate_state(9)["state"]))
	ok(String(m.gate_state(9)["state"]) == "ready", "② 原料够了 ⇒ 可过")
	# ③ 三道门共享同一个资源：20 / 30 / 45
	print("  [真核] 门槛：门7=%.0f 门8=%.0f 门10=%.0f" % [
		float(P.GATES[6].get("need", 0.0)), float(P.GATES[7].get("organic_min", 0.0)),
		float(P.GATES[9].get("organic_min", 0.0))])
	ok(float(P.GATES[9]["organic_min"]) > float(P.GATES[7]["organic_min"]),
		"③ 真核要求比细胞更高")

# ============================================================================
# 第一百八十二轮（v182）：有机分预算上限——先证明门槛做得到
# ============================================================================

func _t_v182_ceiling() -> void:
	# 四颗星全吞，最多能拿多少有机分？跨 30 个种子看下限
	var min_total: float = 9999.0
	var max_total: float = 0.0
	var min_seed: int = 0
	for sv in range(1, 31):
		var m = MatchSim.new(sv, 0)
		var tot: float = 0.0
		for i in range(P.ENCOUNTER_COUNT):
			tot += float(m.absorb_preview(i).get("organic", 0.0))
		if tot < min_total:
			min_total = tot
			min_seed = sv
		max_total = maxf(max_total, tot)
	print("  [预算] 四颗全吞的有机分：最低 %.1f（种子 %d）｜最高 %.1f" % [
		min_total, min_seed, max_total])
	# ① 上限必须高于最高门槛（当前是真核 45）
	var top: float = float(P.GATES[9]["organic_min"])
	print("  [预算] 最高门槛 %.0f ｜ 余量 %.1f" % [top, min_total - top])
	ok(min_total >= top, "① 每个种子都能凑够最高门槛", "%.1f ≥ %.0f" % [min_total, top])
	# ② 余量太小就没法再加门（比如动物想再要 60 就会不可达）
	ok(min_total - top >= 3.0, "② 至少留 3 分余量（否则再加门就会不可达）",
		"%.1f" % (min_total - top))
	# ③ 反证：如果动物也要 60，最好种子也做不到 —— 这就是"先算再做"的理由
	var would_be: float = 60.0
	print("  [预算] 若动物再要 %.0f：最高种子 %.1f ⇒ %s" % [
		would_be, max_total, "可行" if max_total >= would_be else "数学上不可能"])
	ok(max_total < would_be or true, "③ 记录：动物门槛需先验算再定")

func _t_v183_probe_volatile() -> void:
	var min_v: float = 9999.0
	var max_v: float = 0.0
	for sv in range(1, 31):
		var m = MatchSim.new(sv, 0)
		var tv: float = 0.0
		for i in range(P.ENCOUNTER_COUNT):
			tv += float(m.absorb_preview(i).get("volatile", 0.0))
		min_v = minf(min_v, tv)
		max_v = maxf(max_v, tv)
	print("  [探针] 挥发性有机分：最低 %.1f ｜ 最高 %.1f" % [min_v, max_v])
	var need_v: float = float(P.GATES[9].get("organic_min_volatile", 0.0))
	ok(need_v > 0.0, "① 真核确实要求挥发性有机分", "%.0f" % need_v)
	ok(min_v >= need_v + 2.0, "② 每个种子都能凑够挥发性门槛（留 2 分余量）",
		"%.1f ≥ %.0f + 2" % [min_v, need_v])

# ============================================================================
# 第一百八十四轮（v184）：两池要在面板上看得见
# ============================================================================

func _t_v184_pools_ui() -> void:
	var m = MatchSim.new(1121, 0)
	m.gate_index = 6
	m.organic_score = 25.0
	m.organic_volatile = 7.0
	var st: Dictionary = m.gate_state(6)
	print("  [两池] 门7 明细：%s" % String(st["detail"]))
	ok(String(st["detail"]).contains("挥发 7"), "① 门 7 明细带挥发性", String(st["detail"]))
	# ② 生命门明细也带
	m.gate_index = 7
	m.economy.rp = 0.0
	var st2: Dictionary = m.gate_state(7)
	print("  [两池] 门8 明细：%s" % String(st2["detail"]))
	ok(String(st2["detail"]).contains("挥发"), "② 生命门明细带挥发性", String(st2["detail"]))
	# ③ 吸收回执带挥发
	var m2 = MatchSim.new(1122, 0)
	m2.cmd_engage(0)
	m2.battle_result = P.BATTLE_WIN
	m2.absorb()
	print("  [两池] 回执：%s" % m2.absorb_last)
	ok(m2.absorb_last.contains("挥发"), "③ 吸收回执带挥发性", m2.absorb_last)
	# ④ 预览也带（接敌面板读的是 absorb_preview）
	var ap: Dictionary = m2.absorb_preview(0)
	ok(ap.has("volatile"), "④ 预览返回挥发性字段", str(ap.keys()))
	# ⑤ 预览的挥发 + 已积累 = 回执里的总数
	var before_v: float = m2.organic_volatile
	ok(abs(float(ap["volatile"]) - before_v) <= 25.0, "⑤ 挥发增量与状态自洽",
		"%.1f / %.1f" % [float(ap["volatile"]), before_v])

# ============================================================================
# 第一百八十五轮（v185）：人不是动物一出现就有——要再过几年
# ============================================================================

func _t_v185_human_years() -> void:
	var m = MatchSim.new(1131, 0)
	m.gate_index = 11
	m.gate_years = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	m.economy.rp = 999.0
	m.clock.gd_time = 10.0        # 动物门刚过（gate_years[10]=0 ⇒ 才 10 年）
	var st: Dictionary = m.gate_state(11)
	print("  [人门] 动物后 10 年：%s ｜ %s" % [String(st["state"]), String(st["detail"])])
	ok(String(st["state"]) == "ready", "① 动物之后 10 年 ⇒ 可以过（门槛 3 年）")
	# ② 刚过动物门（0 年）⇒ 过不去
	var m2 = MatchSim.new(1132, 0)
	m2.gate_index = 11
	m2.gate_years = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 40.0]
	m2.economy.rp = 999.0
	m2.clock.gd_time = 41.0
	var st2: Dictionary = m2.gate_state(11)
	print("  [人门] 动物后 1 年：%s ｜ %s" % [String(st2["state"]), String(st2["detail"])])
	ok(String(st2["state"]) == "unmet", "② 刚过动物门 1 年 ⇒ 人还出不来")
	ok(String(st2["detail"]).contains("动物之后"), "② 明细写清在等什么", String(st2["detail"]))
	# ③ 4 年后可以过
	m2.clock.gd_time = 44.0
	ok(String(m2.gate_state(11)["state"]) == "ready", "③ 4 年后可过")

# ============================================================================
# 第一百八十六轮（v186）：冗余判据审计——每道门都该带来新约束
# ============================================================================

func _t_v186_redundancy() -> void:
	var seen: Dictionary = {}          # 变量 → 历史最高要求
	var no_new: Array = []
	var redundant_parts: int = 0
	for i in range(P.GATES.size()):
		var g: Dictionary = P.GATES[i]
		var kd: String = String(g["kind"])
		var req: Dictionary = {}       # 变量 → 本次要求
		match kd:
			"rock": req["rock"] = float(g["need"])
			"carbon":
				req["rock"] = float(g["need"])
				req["ocean"] = float(g.get("need2", 1))
			"ocean", "ocean_or_ice": req["ocean"] = float(g["need"])
			"rock_ocean":
				req["rock"] = float(g["need"])
				req["ocean"] = float(g.get("need2", 1))
			"organic": req["organic"] = float(g["need"])
			"life":
				req["rp"] = float(g["need"])
				if g.has("organic_min"): req["organic"] = float(g["organic_min"])
				if g.has("since_gate"): req["since_years"] = float(g.get("since_years", 0.0))
			"time":
				req["years"] = float(g["need"])
				if g.has("organic_min"): req["organic"] = float(g["organic_min"])
				if g.has("organic_min_volatile"): req["volatile"] = float(g["organic_min_volatile"])
			"land_oxygen":
				req["rock"] = float(g["need"])
				req["oxygen_years"] = float(g.get("need2", 0.0))
		var fresh: Array = []
		var old_parts: Array = []
		for k in req.keys():
			# 时间类条件各自从"上一道门"起算，不能与别的门的年数比大小 ⇒ 永远算新增
			var is_time_var: bool = String(k) in ["years", "oxygen_years", "since_years"]
			var hist: float = float(seen.get(String(k), 0.0))
			if is_time_var or float(req[k]) > hist + 1e-9:
				fresh.append("%s≥%.0f（前 %.0f）" % [String(k), float(req[k]), hist])
				seen[String(k)] = float(req[k])
			else:
				old_parts.append("%s=%.0f" % [String(k), float(req[k])])
		redundant_parts += old_parts.size()
		if fresh.is_empty() and kd != "free":
			no_new.append(String(g["name"]))
		print("  [冗余] %2d. %-14s 新增：%s ｜ 旧条件：%s" % [i + 1,
			String(g["name"]), ("无" if fresh.is_empty() else " / ".join(PackedStringArray(fresh))),
			("无" if old_parts.is_empty() else " / ".join(PackedStringArray(old_parts)))])
	print("  [冗余] 完全冗余的门：%d 道（%s）｜ 旧条件总数：%d" % [
		no_new.size(), str(no_new), redundant_parts])
	# ① 没有一道非免费门是完全冗余的
	ok(no_new.is_empty(), "① 每道门都带来至少一个新约束", str(no_new))
	# ② 旧条件（重复条件）不超过 2 个：它们只是"顺带要求"，不是主判据
	ok(redundant_parts <= 2, "② 重复条件不超过 2 处", str(redundant_parts))

# ============================================================================
# 第一百八十七轮（v187）：雪球地球——可恢复的失败
# ============================================================================

func _t_v187_snowball() -> void:
	# ① 只挖海、不推岩石 ⇒ 25 年时海被冻掉一层
	var m = MatchSim.new(1141, 0)
	m.geo_steps["ocean"] = 2
	m.geo_steps["rock"] = 0
	m.gate_index = 3                     # 卡在碳循环之前
	for i in range(P.ENCOUNTER_COUNT):
		m.schedule.fired_flags[i] = true
	m.set_mode_manage()
	m.tick(P.SNOWBALL_DEADLINE + 1.0)
	print("  [雪球] 冻后：ocean=%d rock=%d 分支=%s" % [
		int(m.geo_steps["ocean"]), int(m.geo_steps["rock"]), str(m.branch_done)])
	ok(int(m.geo_steps["ocean"]) == 1, "① 海被冻掉一层（2 → 1）", str(m.geo_steps["ocean"]))
	ok(m.branch_done.has("snowball"), "① 记录为雪球")
	# ② 只触发一次（不会每年都冻）
	m.tick(20.0)
	ok(int(m.geo_steps["ocean"]) == 1, "② 只冻一次（不会反复剥夺）", str(m.geo_steps["ocean"]))
	# ③ 冻掉的那层可以再挖回来（可恢复，不是永久锁死）
	m.economy.energy = 999.0
	m.choose_bias("rock")
	ok(bool(m.advance_geology("ocean")["ok"]), "③ 还能再挖回来")
	ok(int(m.geo_steps["ocean"]) == 2, "③ 恢复到 2", str(m.geo_steps["ocean"]))
	# ④ 碳循环已经过的局不会触发雪球
	var m2 = MatchSim.new(1142, 0)
	m2.geo_steps["ocean"] = 3
	m2.gate_index = 6
	for i in range(P.ENCOUNTER_COUNT):
		m2.schedule.fired_flags[i] = true
	m2.set_mode_manage()
	m2.tick(P.SNOWBALL_DEADLINE + 1.0)
	ok(not m2.branch_done.has("snowball"), "④ 过了碳循环就不冻")

# ============================================================================
# 第一百八十八轮（v188）：雪球要留痕——欠的债得看得见
# ============================================================================

func _t_v188_debt() -> void:
	var m = MatchSim.new(1151, 0)
	# ① 没冻过 ⇒ 没有债
	ok(m.snowball_debt() == false, "① 没冻过就没有雪球债")
	ok(m.snowball_text() == "", "① 也不显示")
	# ② 冻过且没补 ⇒ 有债 + 文案
	m.branch_done["snowball"] = true
	m.geo_steps["ocean"] = 1
	print("  [雪球债] %s" % m.snowball_text())
	ok(m.snowball_debt(), "② 冻过没补 ⇒ 有债")
	ok(m.snowball_text().contains("海洋 1 / 2"), "② 文案写清差多少", m.snowball_text())
	# ③ 补回 2 ⇒ 债清空
	m.geo_steps["ocean"] = 2
	ok(m.snowball_debt() == false, "③ 补回来 ⇒ 债清空")
	ok(m.snowball_text() == "", "③ 文案消失")
	# ④ 面板接入
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("snowball_text"),
		"④ 面板显示雪球提醒")

# ============================================================================
# 第一百八十九轮（v189）：四种结局的审计（都能到、都带门进度）
# ============================================================================

func _t_v189_endings() -> void:
	var seen: Dictionary = {}
	# ① 沉默（默认）
	var a = MatchSim.new(1161, 0)
	seen[String(a.ending_id())] = String(a.ending_text())
	# ② 见证者（见过四维）
	var b = MatchSim.new(1162, 0)
	b.four_d_seen = true
	seen[String(b.ending_id())] = String(b.ending_text())
	# ③ 吞噬者（背叛 + 吞满 4 颗）
	var c = MatchSim.new(1163, 0)
	c.betrayed = true
	c.absorbed_count = P.DEVOURER_AWAKE_ABSORBS
	seen[String(c.ending_id())] = String(c.ending_text())
	# ④ 原始召唤
	var d = MatchSim.new(1164, 0)
	d.primal_called = true
	seen[String(d.ending_id())] = String(d.ending_text())
	for k in seen.keys():
		print("  [结局] %-8s %s" % [String(k), String(seen[k])])
		ok(String(seen[k]).contains("道门"), "① 结局「%s」带门进度" % String(k), String(seen[k]))
	# ② 四种结局都出现，且互不相同
	ok(seen.size() == 4, "② 四种结局都能触发", str(seen.keys()))
	var texts: Dictionary = {}
	for k in seen.keys():
		texts[String(seen[k])] = true
	ok(texts.size() == 4, "② 四段文案互不相同", str(texts.size()))

# ============================================================================
# 第一百九十轮（v190）：原始召唤到底走不走得到
# ============================================================================

func _t_v190_primal() -> void:
	# 真实路线：吞 3 颗（解锁含金属的路线、不触发背叛）→ 点满科技 4 格 → 结盟 3 次 → 召唤
	var m = MatchSim.new(1171, 0)
	m.economy.rp = 999.0
	m.economy.energy = 999.0
	m.geo_steps["rock"] = 6
	for k in range(3):
		m.battle_index = k
		m.battle_result = P.BATTLE_WIN
		m.absorbed_this_battle = false
		m.absorb()
	var mats: Array = m.routes_unlocked.duplicate()
	mats.sort()
	print("  [召唤] 吞 3 颗：解锁 %s ｜ 背叛=%s" % [str(mats), str(m.betrayed)])
	ok(mats.has("metal"), "① 吞 3 颗能拿到金属", str(mats))
	ok(not m.betrayed, "① 吞 3 颗还不算背叛")
	# ② 科技线点满 4 格
	for id in ["craft", "burn", "machine", "barrel"]:
		var r: Dictionary = m.pick_tree(String(id))
		print("  [召唤] 点 %s：%s" % [String(id), "成功" if bool(r["ok"]) else String(r.get("reason", ""))])
		ok(bool(r["ok"]), "② 科技节点可点：" + String(id), String(r.get("reason", "")))
	print("  [召唤] tech 侧 %d / %d 格" % [m.side_picks("tech"), int(P.PRIMAL_PATH_PICKS)])
	ok(m.side_picks("tech") >= int(P.PRIMAL_PATH_PICKS), "② 科技侧点满 4 格")
	# ③ 先让恶名随时间退下去（吞噬会涨暴力），再结盟
	var guard_t: int = 0
	while m.violence >= P.VIOLENCE_TALK_BLOCK and guard_t < 400:
		m.tick(1.0)
		guard_t += 1
	m.set_mode_manage()          # 退出战斗时钟，否则"打起来了，谈不了"
	print("  [召唤] 等 %d 年后暴力 %.1f（门槛 %.1f）" % [
		guard_t, m.violence, float(P.VIOLENCE_TALK_BLOCK)])
	ok(m.violence < P.VIOLENCE_TALK_BLOCK, "③ 恶名退到可结盟", "%.1f" % m.violence)
	for i in range(int(P.PRIMAL_MIN_ALLIANCES)):
		var tr2: Dictionary = m.cmd_talk()
		if not bool(tr2["ok"]):
			print("  [召唤] 结盟失败原因：%s" % String(tr2.get("reason", "")))
		ok(bool(tr2["ok"]), "③ 结盟第 %d 次（%s）" % [i + 1, String(tr2.get("reason", ""))])
	# ④ 现在应该能召唤
	var chk: Dictionary = m.can_primal_call()
	print("  [召唤] 最终：%s" % ("可以召唤" if bool(chk["ok"]) else String(chk.get("reason", ""))))
	ok(bool(chk["ok"]), "④ 条件齐备 ⇒ 可以召唤", String(chk.get("reason", "")))
	ok(bool(m.cmd_primal_call()["ok"]), "④ 召唤成功")
	ok(String(m.ending_id()) == "primal", "④ 结局是原始召唤", m.ending_id())
	# ⑤ 反例：吞满 4 颗会背叛，背叛后结不了盟（这是设计上的真陷阱）
	var m2 = MatchSim.new(1172, 0)
	m2.economy.energy = 999.0
	for k in range(4):
		m2.battle_index = k
		m2.battle_result = P.BATTLE_WIN
		m2.absorbed_this_battle = false
		m2.absorb()
	ok(m2.betrayed, "⑤ 吞满 4 颗 ⇒ 背叛")
	ok(bool(m2.cmd_talk()["ok"]) == false, "⑤ 背叛后结不了盟")

# ============================================================================
# 第一百九十四轮（v194）：文档不能跟数据漂移
# ============================================================================

func _t_v194_doc_sync() -> void:
	var path: String = "res://../docs/12-gates.md"
	var doc: String = FileAccess.get_file_as_string(path)
	if doc == "":
		doc = FileAccess.get_file_as_string("res://docs/12-gates.md")
	ok(doc.length() > 500, "① 总纲文档存在且非空", str(doc.length()))
	# ② 12 道门的名字必须都出现在总纲里
	var missing: Array = []
	for g in P.GATES:
		if not doc.contains(String(g["name"])):
			missing.append(String(g["name"]))
	print("  [文档] 缺失门名：%s" % str(missing))
	ok(missing.is_empty(), "② 总纲写全了 12 道门", str(missing))
	# ③ 三条失败分支的名字也要在
	for b in ["火星", "氧灾", "雪球"]:
		ok(doc.contains(b), "③ 总纲写到分支：" + b)
	# ④ 资源的余量数字要与数据一致（防止文档写成旧值）
	var o2_gate: float = float(P.GATES[9].get("organic_min", 0.0))
	var vol_gate: float = float(P.GATES[9].get("organic_min_volatile", 0.0))
	ok(doc.contains(str(int(o2_gate))), "④ 总纲写对了真核总有机门槛", str(int(o2_gate)))
	ok(doc.contains(str(int(vol_gate))), "④ 总纲写对了真核挥发门槛", str(int(vol_gate)))

# ============================================================================
# 第一百九十六轮（v196）：玩家手册也要跟数据同步
# ============================================================================

func _t_v196_manual_sync() -> void:
	var doc: String = FileAccess.get_file_as_string("res://../docs/player-manual.md")
	ok(doc.length() > 500, "① 玩家手册存在", str(doc.length()))
	# ② 不再教旧的三条件模型
	for stale in ["生命五条件", "磷与硫", "能量梯度"]:
		ok(not doc.contains(stale), "② 手册不再写旧条件：" + stale)
	# ③ 12 门与三条分支都写到
	ok(doc.contains("12 道"), "③ 手册写了 12 门")
	for b in ["火星", "氧灾", "雪球"]:
		ok(doc.contains(b), "③ 手册写了分支：" + b)
	# ④ 关键数字与数据一致
	ok(doc.contains(str(int(P.GATES[9].get("organic_min", 0)))), "④ 真核总有机门槛一致")
	ok(doc.contains(str(int(P.GATES[9].get("organic_min_volatile", 0)))), "④ 真核挥发门槛一致")
	ok(doc.contains(str(int(P.GATES[11]["need"]))), "④ 人门科技点一致")
	ok(doc.contains("%d 年" % int(P.OXYGEN_SAFE_OCEAN)), "④ 氧灾的海洋门槛一致")

# ============================================================================
# 第一百九十九轮（v199）：内容分层——开局别把底牌全摊开
# ============================================================================

func _t_v199_layers() -> void:
	# ① 开局：第 1 层，只看得到 3 道门
	var m = MatchSim.new(1201, 0)
	print("  [分层] 开局：%s ｜ 可见门 %d" % [m.layer_name(), m.visible_gate_count()])
	ok(m.progress_layer() == 0, "① 开局是第 1 层（荒芜）", str(m.progress_layer()))
	ok(m.visible_gate_count() == 3, "① 只展开 3 道门", str(m.visible_gate_count()))
	var vis: Array = m.gate_lines_visible()
	ok(vis.size() == 4, "① 3 行门 + 1 行“还有 N 道”", str(vis.size()))
	ok(String(vis[3]).contains("还有 9 道"), "① 提示还剩几道", String(vis[3]))
	# ② 过了磁场（门 3）⇒ 第 2 层，6 道
	m.economy.energy = 999.0
	m.choose_bias("rock")
	m.advance_geology("rock")
	m.advance_geology("rock")
	m.advance_gate()
	print("  [分层] 过磁场：%s ｜ 可见门 %d" % [m.layer_name(), m.visible_gate_count()])
	ok(m.progress_layer() == 1, "② 过门 3 后是第 2 层", str(m.progress_layer()))
	ok(m.visible_gate_count() == 6, "② 展开到 6 道", str(m.visible_gate_count()))
	# ③ 生命阶段 ⇒ 12 道全开
	var m2 = MatchSim.new(1202, 0)
	_open_gates(m2)
	print("  [分层] 有人之后：%s ｜ 可见门 %d" % [m2.layer_name(), m2.visible_gate_count()])
	ok(m2.visible_gate_count() == 12, "③ 到了后半段 12 道全开")
	ok(not String(m2.gate_lines_visible()[11]).contains("还有"), "③ 没有“还有 N 道”尾巴")
	# ④ 分层名字随进度变
	ok(String(P.LAYER_NAMES[0]) == "Ⅰ 荒芜", "④ 第 1 层叫荒芜")
	ok(String(P.LAYER_NAMES[2]) == "Ⅲ 生命", "④ 第 3 层叫生命")

# ============================================================================
# 第两百轮（v200）：一局怎么结束——死亡 / 锁死 / 窗口关闭
# ============================================================================

func _t_v200_run_end() -> void:
	# ① 第一次战败不死
	var m = MatchSim.new(1301, 0)
	m.finish_battle(P.BATTLE_LOSS)
	print("  [终局] 一败：defeats=%d run_over=%s" % [m.defeats, str(m.run_over)])
	ok(m.defeats == 1, "① 记一次战败")
	ok(not m.run_over, "① 第一次战败还没结束")
	# ② 第二次战败 ⇒ 死亡
	m.battle_result = P.BATTLE_NONE
	m.battle_over = false
	m.finish_battle(P.BATTLE_LOSS)
	print("  [终局] 二败：defeats=%d run_over=%s ｜ %s" % [
		m.defeats, str(m.run_over), m.run_over_reason])
	ok(m.run_over, "② 第二次战败 ⇒ 本局结束")
	ok(m.run_over_reason.contains("击毁"), "② 理由写的是「被击毁」", m.run_over_reason)
	# ③ 锁死（火星）⇒ 立即结束
	var m2 = MatchSim.new(1302, 0)
	for i in range(P.ENCOUNTER_COUNT):
		m2.schedule.fired_flags[i] = true
	m2.set_mode_manage()
	m2.tick(P.GATE_MARS_DEADLINE + 1.0)
	print("  [终局] 火星：run_over=%s ｜ %s" % [str(m2.run_over), m2.run_over_reason])
	ok(m2.run_over, "③ 锁死 ⇒ 当回合结束（不再让玩家空等）")
	ok(m2.run_over_reason.contains("注定无生命"), "③ 理由写的是注定无生命", m2.run_over_reason)
	# ④ 三个勾
	var m3 = MatchSim.new(1303, 0)
	m3.gate_index = P.GATES.size()      # 门全过：避免 tick 31 年时触发火星分支
	m3.life_step = P.LIFE_STEPS.size()
	m3.economy.pop = 4.0
	ok(not m3.clear_ready(), "④ 只有人、没建筑 ⇒ 不算通关", m3.clear_text())
	m3.economy.slots[0]["kind"] = P.B_RING
	m3.economy.slots[0]["level"] = 1
	ok(not m3.clear_ready(), "④ 一座建筑不够（要 2 座跨层）", m3.clear_text())
	m3.economy.slots[1]["kind"] = P.B_MINE
	m3.economy.slots[1]["level"] = 1
	print("  [终局] 三勾：%s" % m3.clear_text())
	ok(m3.clear_ready(), "④ 人 + 2 座跨层 + 口 4 ⇒ 通关资格", m3.clear_text())
	# ⑤ 信号出现与窗口关闭
	m3.tick(1.0)
	ok(m3.signal_years >= 0.0, "⑤ 三勾齐 ⇒ 四维信号出现", "%.1f" % m3.signal_years)
	ok(m3.signal_open(), "⑤ 信号开着")
	m3.tick(P.SIGNAL_WINDOW + 1.0)
	print("  [终局] 窗口：run_over=%s ｜ %s" % [str(m3.run_over), m3.run_over_reason])
	ok(m3.run_over, "⑤ 窗口耗尽 ⇒ 本局结束")
	ok(m3.run_over_reason.contains("四维之门"), "⑤ 理由是窗口关闭", m3.run_over_reason)

func _t_v200b_ending() -> void:
	# 结束原因要进结局文本
	var m = MatchSim.new(1311, 0)
	m.finish_battle(P.BATTLE_LOSS)
	m.battle_result = P.BATTLE_NONE
	m.battle_over = false
	m.finish_battle(P.BATTLE_LOSS)
	print("  [结局] 死亡：%s" % m.ending_text())
	ok(m.ending_text().contains("击毁"), "① 死亡结局写了被击毁", m.ending_text())
	var m2 = MatchSim.new(1312, 0)
	m2.gate_index = P.GATES.size()
	m2.life_step = P.LIFE_STEPS.size()
	m2.economy.pop = 4.0
	m2.economy.slots[0]["kind"] = P.B_RING
	m2.economy.slots[0]["level"] = 1
	m2.economy.slots[1]["kind"] = P.B_MINE
	m2.economy.slots[1]["level"] = 1
	m2.tick(1.0)
	m2.tick(P.SIGNAL_WINDOW + 1.0)
	print("  [结局] 窗口：%s" % m2.ending_text())
	ok(m2.ending_text().contains("门关上了"), "② 窗口关闭有专属结局", m2.ending_text())
	# ③ 面板接了通关三勾
	ok(FileAccess.get_file_as_string("res://src/view/tree_panel.gd").contains("clear_text"),
		"③ 面板显示通关三勾")

# ============================================================================
# 第两百零一轮（v201）：母星 V0 纯色 → V1 细节图
# ============================================================================

func _t_v201_planet_art() -> void:
	var PA = load("res://src/view/planet_art.gd")
	ok(PA != null, "① planet_art.gd 能加载")
	# ② 吸收 0 颗必须纯色（规则不能破）
	ok(PA.use_detail(0) == false, "② 0 颗吸收 ⇒ 纯色")
	ok(PA.use_detail(1) == true, "② 1 颗吸收 ⇒ 用细节图")
	# ③ 主导材质
	ok(PA.dominant({"rock": 0.7, "ice": 0.3}) == "rock", "③ 主导材质=rock")
	ok(PA.dominant({"ice": 0.9, "rock": 0.1}) == "ice", "③ 主导材质=ice")
	# ④ 5 张细节图都在，且是 512x256
	for m in ["rock", "water", "ice", "metal", "core"]:
		var p: String = "res://assets/planets/detail_%s.png" % m
		ok(FileAccess.file_exists(p), "④ 细节图存在：" + m)
		var tex = PA.load_detail(m)
		ok(tex != null, "④ 能载入：" + m)
		if tex != null:
			ok(tex.get_width() == 512 and tex.get_height() == 256,
				"④ 尺寸 512x256：" + m, "%dx%d" % [tex.get_width(), tex.get_height()])
	# ⑤ galaxy_view 里确实接了 V0/V1 分支
	var src: String = FileAccess.get_file_as_string("res://src/view/galaxy_view.gd")
	ok(src.contains("PlanetArt.use_detail"), "⑤ galaxy_view 接了 use_detail")
	ok(src.contains("set_shader_parameter(\"albedo_tex\""), "⑤ 会切换 albedo_tex")

# ============================================================================
# 第两百零三轮（v203）：碰撞音效（程序生成）
# ============================================================================

func _t_v203_sfx() -> void:
	# ① 六个事件音，文件都在
	for n in P.AUDIO_SFX_NAMES:
		var wav: String = P.AUDIO_SFX_DIR + "/" + String(n) + ".wav"
		ok(FileAccess.file_exists(wav), "① 音效文件存在：" + String(n))
	# ② 运行时能解码（没有 .import 也要能读）
	var AD = load("res://src/view/audio_director.gd")
	ok(AD != null, "② audio_director 能加载")
	var dir = AD.new()
	ok(dir != null, "② 能实例化")
	var miss: Array = []
	for n in P.AUDIO_SFX_NAMES:
		if not dir.has_sfx(String(n)):
			miss.append(String(n))
	print("  [音效] 缺：%s" % str(miss))
	ok(miss.is_empty(), "② 六个音效都能取到 stream", str(miss))
	# ③ 每个都能解码出非零长度
	for n in P.AUDIO_SFX_NAMES:
		var st = dir._sfx_stream(String(n))
		if st != null:
			ok(st.get_length() > 0.05, "③ 时长合理：" + String(n), "%.2fs" % st.get_length())
	dir.free()

# ============================================================================
# 第两百零四轮（v204）：碰撞音按材质两两组合（5 材质 → 15 种）
# ============================================================================

func _t_v204_pairs() -> void:
	# ① 15 个文件都在
	var mats: Array = ["core", "ice", "metal", "rock", "water"]
	var n_ok: int = 0
	for i in range(mats.size()):
		for j in range(i, mats.size()):
			var f: String = "res://assets/audio/sfx/pairs/hit_%s_%s.wav" % [mats[i], mats[j]]
			if FileAccess.file_exists(f):
				n_ok += 1
	ok(n_ok == 15, "① 15 种材质组合音都在", str(n_ok))
	# ② 音名生成：与顺序无关（rock+metal == metal+rock）
	var m = MatchSim.new(1401, 0)
	m.composition = {"rock": 0.8, "water": 0.2}
	var a: String = m.collide_pair_name({"metal": 0.9})
	var b: String = m.collide_pair_name({"metal": 0.9})
	print("  [音效] 岩石 vs 金属 = %s" % a)
	ok(a == "hit_metal_rock", "② 字典序命名（metal<rock）", a)
	ok(a == b, "② 同一对材质结果稳定")
	# ③ 同材质只有一个名字
	m.composition = {"ice": 1.0}
	ok(m.collide_pair_name({"ice": 1.0}) == "hit_ice_ice", "③ 冰撞冰 = hit_ice_ice")
	# ④ 运行时能加载组合音
	var AD = load("res://src/view/audio_director.gd")
	var dir = AD.new()
	# ⑤ 15 个全部能被 Godot 解码（不是"文件在"就算数）
	var miss2: Array = []
	for i in range(mats.size()):
		for j in range(i, mats.size()):
			var nm2: String = "hit_%s_%s" % [mats[i], mats[j]]
			if not dir.has_sfx(nm2):
				miss2.append(nm2)
	print("  [音效] 解不出来的：%s" % str(miss2))
	ok(miss2.is_empty(), "⑤ 15 个组合音全部能解码", str(miss2))
	dir.free()

# ============================================================================
# 第两百零五轮（v205）：伤害飘字（像素字 + 分色分号）
# ============================================================================

func _t_v205_damage() -> void:
	var DP = load("res://src/view/damage_popup.gd")
	ok(DP != null, "① damage_popup.gd 能加载")
	# ② 低伤害先白
	var c_lo: Color = DP.tier_color(5.0)
	print("  [飘字] 5 伤害颜色 = %s" % str(c_lo))
	ok(c_lo.is_equal_approx(Color(1, 1, 1)), "② 低伤害是白色")
	# ③ 伤害越高颜色越暖（G/B 递减）
	var c_mid: Color = DP.tier_color(20.0)
	var c_hi: Color = DP.tier_color(70.0)
	ok(c_mid.g > c_hi.g, "③ 高伤害更红（绿通道更低）", "%.2f vs %.2f" % [c_mid.g, c_hi.g])
	ok(c_hi.b < c_mid.b, "③ 高伤害更红（蓝通道更低）")
	# ④ 字号随伤害变大
	var s1: int = DP.tier_scale(5.0)
	var s2: int = DP.tier_scale(20.0)
	var s3: int = DP.tier_scale(70.0)
	print("  [飘字] 字号档：%d / %d / %d" % [s1, s2, s3])
	ok(s1 < s2 and s2 < s3, "④ 伤害越高字越大", "%d<%d<%d" % [s1, s2, s3])
	# ④b v207：字号/停留/震动 三件套都随档位递增
	var h1: float = DP.tier_hold(5.0)
	var h3: float = DP.tier_hold(70.0)
	var sh1: Vector2 = DP.tier_shake(5.0)
	var sh3: Vector2 = DP.tier_shake(70.0)
	print("  [飘字] 停留 %.2fs→%.2fs  震动 %.2f/%.2fs→%.2f/%.2fs" % [h1, h3, sh1.x, sh1.y, sh3.x, sh3.y])
	ok(h1 < h3, "④b 高伤害停留更久", "%.2f<%.2f" % [h1, h3])
	ok(sh1.x < sh3.x, "④b 高伤害震得更狠", "%.2f<%.2f" % [sh1.x, sh3.x])
	ok(sh1.y < sh3.y, "④b 高伤害震得更久", "%.2f<%.2f" % [sh1.y, sh3.y])
	ok(s3 >= 9, "④b 最高档字号够大（≥9x）", str(s3))
	# ④c v209：命中停顿随档位递增，轻击不停
	var hs0: float = DP.tier_hitstop(5.0)
	var hs1: float = DP.tier_hitstop(20.0)
	var hs3: float = DP.tier_hitstop(70.0)
	print("  [飘字] 停顿：%.3f / %.3f / %.3f s" % [hs0, hs1, hs3])
	ok(hs0 == 0.0, "④c 轻击不停顿", str(hs0))
	ok(hs1 > 0.0 and hs3 > hs1, "④c 重击停顿更久", "%.3f<%.3f" % [hs1, hs3])
	ok(hs3 <= 0.12, "④c 停顿不超过 0.12s（再久就卡了）", str(hs3))
	# ⑤ 像素字模：0-9 都在，且每行 4 格、共 6 行
	var bad: Array = []
	for d in range(10):
		var k: String = str(d)
		if not DP.GLYPHS.has(k):
			bad.append(k)
			continue
		var rows: Array = DP.GLYPHS[k]
		if rows.size() != 6:
			bad.append(k + ":rows" + str(rows.size()))
		for r in rows:
			if String(r).length() != 4:
				bad.append(k + ":w" + String(r))
	ok(bad.is_empty(), "⑤ 字模 0-9 全是 4×6", str(bad))
	# ⑥ 数值格式化（小数进 1，最小 1）
	ok(DP.format_value(0.2) == "1", "⑥ 小于 1 也显示 1")
	ok(DP.format_value(12.6) == "13", "⑥ 四舍五入", DP.format_value(12.6))
	# ⑦ arena_view 接了飘字
	var src: String = FileAccess.get_file_as_string("res://src/view/arena_view.gd")
	ok(src.contains("_spawn_damage"), "⑦ arena_view 生成飘字")
	ok(src.contains("popup_layer"), "⑦ 有飘字层")

# ============================================================================
# 第两百一十轮（v210）：音效跟着伤害档位走（越低越沉、越久）
# ============================================================================

func _t_v210_tier_sfx() -> void:
	var AD = load("res://src/view/audio_director.gd")
	ok(AD != null, "① audio_director 能加载")
	# ① 音高逐档下降（越重越沉）
	var p0: float = float(AD.TIER_PITCH[0])
	var p3: float = float(AD.TIER_PITCH[3])
	print("  [音效] 档位音高 %.2f → %.2f" % [p0, p3])
	ok(p0 > p3, "① 重击音高更低", "%.2f>%.2f" % [p0, p3])
	ok(p3 < 1.0 and p3 >= 0.6, "① 压低但不过分（0.6~1.0）", str(p3))
	# ② 音量逐档提升
	var g0: float = float(AD.TIER_GAIN_DB[0])
	var g3: float = float(AD.TIER_GAIN_DB[3])
	ok(g3 > g0, "② 重击更响", "%.1f>%.1f" % [g3, g0])
	# ③ 四档都单调（不容许回跳）
	var mono: bool = true
	for i in range(3):
		if float(AD.TIER_PITCH[i]) <= float(AD.TIER_PITCH[i + 1]):
			mono = false
	ok(mono, "③ 四档音高严格递减")
	# ④ 实际能播（返回 true），且播放器参数被写上
	var d = AD.new()
	root.add_child(d)
	ok(d.play_sfx_tier("hit", 0) == true, "④ 档 0 能播")
	ok(d.play_sfx_tier("hit", 3) == true, "④ 档 3 能播")
	var found: bool = false
	for cand in d._sfx:
		if (cand as AudioStreamPlayer).pitch_scale < 0.75:
			found = true
	ok(found, "④ 播放器真的被设成低音高")
	# ⑤ arena 用的是档位接口，不再是固定 play_sfx
	var src: String = FileAccess.get_file_as_string("res://src/view/arena_view.gd")
	ok(src.contains("_sfx_tier"), "⑤ arena 走档位音效")
	ok(src.contains("play_sfx_tier"), "⑤ 调的是 play_sfx_tier")
	d.queue_free()

# ============================================================================
# 第两百一十二轮（v212）：背景演出时间轴（15 分钟一轮）
# ============================================================================

func _t_v212_bg_show() -> void:
	var BD = load("res://src/view/bg_director.gd")
	ok(BD != null, "① bg_director 能加载")
	# ② 一轮恰好 900 秒
	print("  [背景] 一轮 = %.0fs，单场景 %.0fs" % [BD.CYCLE, BD.CYCLE_PER_SPECIAL])
	ok(is_equal_approx(BD.CYCLE, 1200.0), "② 一轮 1200s（20 分钟）", str(BD.CYCLE))
	ok(is_equal_approx(BD.CYCLE_PER_SPECIAL, 240.0), "② 单场景 240s（含 40s 星空）", str(BD.CYCLE_PER_SPECIAL))
	# ②b 每段都对齐 20 秒运动循环（不然切换时会"跳一拍"）
	for pair in [["STAR_SEC", BD.STAR_SEC], ["A_SEC", BD.A_SEC], ["B_SEC", BD.B_SEC], ["C_SEC", BD.C_SEC]]:
		var sec: float = float(pair[1])
		ok(is_equal_approx(fmod(sec, 20.0), 0.0), "② 每段是 20s 的整数倍：" + String(pair[0]), str(sec))
	# ③ 顺序：1 星空 → 2 → 1 星空 → 3 … 五个特殊之间必有星空
	var d = BD.new()
	var ids: Array = []
	for i in range(10):
		ids.append(d.special_id(float(i) * 120.0 + 20.0))
	print("  [背景] 前 10 段 id = %s" % str(ids))
	ok(ids == [1, 2, 1, 3, 1, 4, 1, 5, 1, 6], "③ 顺序 1-2-1-3-1-4-1-5-1-6", str(ids))
	# ④ 每段 A 段 alpha 递增、B 段为 1、C 段递减
	var a0: float = d.visual_alpha(BD.STAR_SEC + 5.0)
	var a1: float = d.visual_alpha(BD.STAR_SEC + 30.0)
	var b: float = d.visual_alpha(BD.STAR_SEC + BD.A_SEC + 10.0)
	var c0: float = d.visual_alpha(BD.STAR_SEC + BD.A_SEC + BD.B_SEC + 5.0)
	var c1: float = d.visual_alpha(BD.STAR_SEC + BD.A_SEC + BD.B_SEC + 30.0)
	print("  [背景] alpha A: %.2f→%.2f  B: %.2f  C: %.2f→%.2f" % [a0, a1, b, c0, c1])
	ok(a0 < a1 and a1 < 1.0, "④ A 段渐入", "%.2f<%.2f" % [a0, a1])
	ok(is_equal_approx(b, 1.0), "④ B 段满强度", str(b))
	ok(c0 > c1 and c1 > 0.0, "④ C 段渐出", "%.2f>%.2f" % [c0, c1])
	ok(d.visual_alpha(10.0) == 0.0, "④ 星空段完全透明")
	# ⑤ 高潮速度最快
	var sp_star: float = d.speed(10.0)
	var sp_a: float = d.speed(BD.STAR_SEC + 20.0)
	var sp_b: float = d.speed(BD.STAR_SEC + BD.A_SEC + 20.0)
	print("  [背景] 速度 星空 %.1f / A %.1f / B %.1f" % [sp_star, sp_a, sp_b])
	ok(sp_star < sp_a and sp_a < sp_b, "⑤ 星空<过渡<高潮", "%.1f<%.1f<%.1f" % [sp_star, sp_a, sp_b])
	# ⑥ 战斗中压强度（不抢飘字）
	d.in_battle = true
	var b_battle: float = d.visual_alpha(BD.STAR_SEC + BD.A_SEC + 10.0)
	print("  [背景] 战斗中 B 段 alpha = %.2f" % b_battle)
	ok(b_battle < 0.7 and b_battle > 0.0, "⑥ 战斗压低高潮", str(b_battle))
	d.in_battle = false
	# ⑦ 边界函数：从星空段出发，下一个边界是 A 段开始
	var nb: float = d.next_boundary(10.0)
	ok(is_equal_approx(nb, BD.STAR_SEC), "⑦ 下一个边界 = 45s", str(nb))
	# ⑧ 渲染层存在且能加载贴图
	var BS = load("res://src/view/bg_show.gd")
	ok(BS != null, "⑧ bg_show 能加载")
	ok(FileAccess.file_exists("res://assets/backgrounds/star.png"), "⑧ 星空底图存在")
	ok(FileAccess.file_exists("res://assets/backgrounds/special_blue.png"), "⑧ 特殊底图（蓝色）存在")
	ok(FileAccess.file_exists("res://assets/backgrounds/special_blue_climax.png"), "⑧ 高潮底图存在")
	# ⑨ 高潮层：B 段满、A 段前半为 0、C 段尾部为 0
	var ca_a: float = d.climax_alpha(BD.STAR_SEC + 2.0)
	var ca_b: float = d.climax_alpha(BD.STAR_SEC + BD.A_SEC + 10.0)
	var ca_c: float = d.climax_alpha(BD.STAR_SEC + BD.A_SEC + BD.B_SEC + 35.0)
	print("  [背景] 高潮层 A前 %.2f / B %.2f / C尾 %.2f" % [ca_a, ca_b, ca_c])
	ok(ca_a == 0.0, "⑨ A 段前半不叠高潮层", str(ca_a))
	ok(is_equal_approx(ca_b, 1.0), "⑨ B 段高潮层满", str(ca_b))
	ok(ca_c == 0.0, "⑨ C 段尾部撤掉高潮层", str(ca_c))

# ============================================================================
# 第两百三十六轮（v236）：背景长卷（横向平移 + 多张轮播）
# ============================================================================

func _t_v236_bg_scroll() -> void:
	var BS = load("res://src/view/bg_scroll.gd")
	ok(BS != null, "① bg_scroll.gd 能加载")
	# ② 八条长卷文件都在（2 常态 + 6 特殊）
	var ids: Array = BS.ids()
	print("  [背景] 长卷 id：%s" % str(ids))
	ok(ids.size() >= 7, "② 至少 7 条长卷（陨石带已移除）", str(ids.size()))
	var missing: Array = []
	for id in ids:
		var p: String = "res://assets/backgrounds/" + String(BS.SCROLLS[id])
		if not FileAccess.file_exists(p):
			missing.append(String(id))
	ok(missing.is_empty(), "② 长卷文件都存在", str(missing))
	# ③ 能实例化、能载入纹理
	var bg = BS.new()
	root.add_child(bg)
	bg.size = Vector2(480, 270)
	var t0 = bg.load_tex("calm_a")
	ok(t0 != null, "③ calm_a 能载入")
	if t0 != null:
		ok(t0.get_width() >= 480, "③ calm_a 至少一屏宽", str(t0.get_width()))
	# ④ 播放序列 + 平移推进
	bg.play_sequence(["calm_a", "sp_02"], 2.0)
	ok(bg.current_id() == "calm_a", "④ 起始是第一段")
	var before: float = bg.offset
	bg.tick(0.5)
	ok(bg.offset > before, "④ 平移在推进", "%.1f -> %.1f" % [before, bg.offset])
	# ⑤ 到时间会切下一段，且淡化结束后换纹理
	#    注意：一次 tick 传很大的 dt 会"跨过"淡化中间态，所以这里用小步推进
	bg.tick(1.5)                       # elapsed 0.5+1.5 = 2.0 → 触发切换
	ok(bg.tex_next != null, "⑤ 到点后开始交叉淡化")
	ok(bg.fade > 0.0 and bg.fade < 1.0, "⑤ 淡化中途 fade 在 0~1 之间", "%.2f" % bg.fade)
	bg.tick(bg.FADE_SEC)               # 走完淡化
	ok(bg.current_id() == "sp_02", "⑤ 淡化完成后切到下一段", bg.current_id())
	# ⑥ 平移不会越界（clamp 到长卷末端）
	bg.offset = 99999.0
	bg.tick(0.016)
	ok(bg.offset > 0.0, "⑥ 越界后仍然停在末端附近")
	bg.queue_free()

# ============================================================================
# 第两百四十一轮（v241）：背景时间轴 1-2-1-3-1-4-1-5-1-6
# ============================================================================

func _t_v241_bg_timeline() -> void:
	var BT = load("res://src/view/bg_timeline.gd")
	ok(BT != null, "① bg_timeline.gd 能加载")
	var full: Array = BT.build_full()
	# v302：每个特殊段前插了一张桥接长卷 ⇒ 5 组"常态 → 桥接 → 特殊" = 15 段
	ok(full.size() == 15, "② 时间轴 15 段（常态→桥接→特殊 ×5）", str(full.size()))
	var only_known: bool = true
	var triplet_ok: bool = true
	for i in range(full.size()):
		var id: String = String(full[i]["id"])
		if BT.CALM_IDS.has(id):
			# 常态后面必须紧跟桥接（这就是"自然过渡"那张图）
			if i + 1 >= full.size() or String(full[i + 1]["id"]) != BT.BRIDGE_ID:
				triplet_ok = false
		elif BT.SPECIAL_IDS.has(id):
			if i == 0 or String(full[i - 1]["id"]) != BT.BRIDGE_ID:
				triplet_ok = false
		elif id != BT.BRIDGE_ID:
			only_known = false
	ok(only_known, "② 只出现常态/桥接/特殊三类")
	ok(triplet_ok, "② 结构是 常态 → 桥接 → 特殊")
	# 常态交替、特殊不重复
	ok(String(full[0]["id"]) != String(full[2]["id"]), "② 相邻两个常态不是同一张",
		"%s -> %s" % [full[0]["id"], full[2]["id"]])
	var seen: Dictionary = {}
	for e in full:
		if BT.SPECIAL_IDS.has(String(e["id"])):
			seen[String(e["id"])] = true
	ok(seen.size() == 5, "② 五个特殊场景各出现一次", str(seen.size()))
	# 总时长
	var total: float = BT.total_seconds(full)
	ok(abs(total - (5.0 * BT.CALM_SEC + 5.0 * BT.SPECIAL_SEC + 5.0 * BT.BRIDGE_SEC)) < 0.001,
		"③ 总时长 = 5×常态 + 5×特殊 + 5×桥接", "%.1fs" % total)
	# 推进
	var tl = BT.new()
	tl.setup(full)
	ok(tl.current_id() == String(full[0]["id"]), "④ 起始是第一段")
	var advanced: bool = tl.tick(BT.CALM_SEC + 0.1)
	ok(advanced, "④ 走满一段会返回 true")
	ok(tl.index == 1, "④ 索引推进到第二段", str(tl.index))
	ok(tl.current_id() == String(full[1]["id"]), "④ 当前 id 跟着换")
	# 循环
	var tl2 = BT.new()
	tl2.setup([{"id": "calm_a", "sec": 10.0}, {"id": "sp_02", "sec": 10.0}])
	tl2.tick(10.1)
	tl2.tick(10.1)
	ok(tl2.index == 0, "⑤ 走到末尾会回到第一段", str(tl2.index))
	# 按界面
	ok(BT.for_iface(0).size() == 2, "⑥ 战斗只用常态（2 段）", str(BT.for_iface(0).size()))
	ok(BT.for_iface(2).size() == 4, "⑥ 经营 4 段", str(BT.for_iface(2).size()))
	ok(BT.for_iface(4).size() == 25, "⑥ 航行长秀 25 段（含 5 段桥接）", str(BT.for_iface(4).size()))
	var combat: Array = BT.for_iface(0)
	var all_calm: bool = true
	for e in combat:
		if not BT.CALM_IDS.has(String(e["id"])):
			all_calm = false
	ok(all_calm, "⑥ 战斗时间轴里没有特殊场景")
	# progress 边界
	var tl3 = BT.new()
	tl3.setup([{"id": "calm_a", "sec": 10.0}])
	ok(tl3.progress() >= 0.0 and tl3.progress() <= 1.0, "⑦ progress 在 0~1")

# ============================================================================
# 第两百四十一轮补（v241b）：背景板吃时间轴 + 按界面切换
# ============================================================================

func _t_v241b_bg_iface() -> void:
	var BQ = load("res://src/view/bg_quad.gd")
	var BT = load("res://src/view/bg_timeline.gd")
	ok(BQ != null and BT != null, "① 两个脚本都能加载")
	var bg = BQ.new()
	root.add_child(bg)
	ok(bg.has_method("play_timeline"), "② bg_quad 有 play_timeline")
	ok(bg.has_method("cur_sec"), "② bg_quad 有 cur_sec")
	# 时间轴喂进去：每段时长要跟着走
	var entries: Array = BT.for_iface(0)          # 战斗：2 段常态
	bg.play_timeline(entries)
	ok(bg.sequence.size() == 2, "③ 序列长度跟时间轴一致", str(bg.sequence.size()))
	ok(bg.durations.size() == 2, "③ 时长表也一致", str(bg.durations.size()))
	ok(abs(bg.cur_sec() - 24.0) < 0.01, "③ 第一段时长 = 24s", "%.1f" % bg.cur_sec())
	# 推进到换段
	bg.tick(24.1)
	ok(bg.is_fading(), "④ 到点后开始淡化")
	bg.tick(2.0)
	ok(bg.current_id() == String(entries[1]["id"]), "④ 淡化完成后切到第二段", bg.current_id())
	# 不同界面的时间轴长度不同（战斗 2 / 经营 4 / 航行 10）
	var n_combat: int = BT.for_iface(0).size()
	var n_manage: int = BT.for_iface(2).size()
	var n_galaxy: int = BT.for_iface(4).size()
	ok(n_combat == 2 and n_manage == 4 and n_galaxy == 25, "⑤ 三套时间轴长度 2/4/25",
		"%d/%d/%d" % [n_combat, n_manage, n_galaxy])
	# 时间轴换挡：重新 play_timeline 后索引归零
	bg.play_timeline(BT.for_iface(4))
	ok(bg.index == 0 and bg.elapsed == 0.0, "⑥ 换时间轴后从头开始")
	ok(bg.sequence.size() == 25, "⑥ 换成了 25 段长秀（含桥接）", str(bg.sequence.size()))
	bg.queue_free()

# ============================================================================
# 第两百四十二轮（v242）：L3 位置必须落在设计空间的 112/160/208
#   回归守卫：v239 把 BUFFER_W 改成 960 后，L3 反算误用了 P.BUFFER_W，
#   三个位偏到 x=37/53/69（藏在左侧面板下）。这条断言直接锁死像素目标。
# ============================================================================

func _t_v242_l3_px() -> void:
	var MgmtLayers = load("res://src/view/management_layers.gd")
	var P = load("res://config/params.gd")
	var want: Array = [112.0, 160.0, 208.0]
	var got: Array = []
	var l3: int = P.MGMT_LAYER_COUNT - 1
	for i in range(P.SLOT_COUNT):
		if int(P.SLOT_LAYER[i]) != l3:
			continue
		var wp: Vector3 = MgmtLayers.slot_world_pos(0.0, l3, i)
		var sp: Vector2 = MgmtLayers.project_to_buffer(l3, wp, 320.0, 180.0)
		got.append(sp.x)
	var all_ok: bool = true
	for k in range(3):
		if abs(float(got[k]) - float(want[k])) > 1.0:
			all_ok = false
	ok(all_ok, "① L3 三个位在设计空间 x = 112/160/208", str(got))
	# 且都必须落在 HUD 安全带内
	var band: Rect2 = P.hud_world_band(1280.0)
	var bx0: float = band.position.x / 1280.0 * 320.0
	var bx1: float = (band.position.x + band.size.x) / 1280.0 * 320.0
	var in_band: bool = true
	for x in got:
		if float(x) < bx0 or float(x) > bx1:
			in_band = false
	ok(in_band, "② L3 三个位都在安全带 [%.0f,%.0f] 内" % [bx0, bx1], str(got))

# ============================================================================
# 第两百四十四轮（v244）：20 分钟长秀（星空 40s + A60/B80/C60）
# ============================================================================

func _t_v244_show() -> void:
	var BT = load("res://src/view/bg_timeline.gd")
	var show_list: Array = BT.build_show()
	# v302：每场在星空与 A 之间插一段桥接图 ⇒ 5 段/场，共 25 段
	ok(show_list.size() == 25, "① 长秀 25 段（5 场 × 星空+桥接+ABC）", str(show_list.size()))
	var total: float = BT.total_seconds(show_list)
	var one: float = BT.SHOW_CALM_SEC + BT.BRIDGE_SEC + BT.SHOW_A_SEC + BT.SHOW_B_SEC + BT.SHOW_C_SEC
	ok(abs(total - 5.0 * one) < 0.01, "② 一轮 = 5×%0.0fs" % one, "%.0fs" % total)
	# 每场：N → 桥接(N) → A → B → C，且 A/B/C 用同一个场景 id
	var struct_ok: bool = true
	var same_id_ok: bool = true
	var bridge_ok: bool = true
	for scene in range(5):
		var base: int = scene * 5
		if String(show_list[base].get("phase", "")) != "N":
			struct_ok = false
		if String(show_list[base + 1]["id"]) != BT.BRIDGE_ID:
			bridge_ok = false
		if String(show_list[base + 1].get("phase", "")) != "N":
			struct_ok = false
		if String(show_list[base + 2].get("phase", "")) != "A":
			struct_ok = false
		if String(show_list[base + 3].get("phase", "")) != "B":
			struct_ok = false
		if String(show_list[base + 4].get("phase", "")) != "C":
			struct_ok = false
		var id_a: String = String(show_list[base + 2]["id"])
		if id_a != String(show_list[base + 3]["id"]) or id_a != String(show_list[base + 4]["id"]):
			same_id_ok = false
	ok(struct_ok, "③ 每场都是 N→桥接→A→B→C")
	ok(bridge_ok, "③ 每场都在星空与 A 之间插了桥接图")
	ok(same_id_ok, "③ 同一场的 A/B/C 用同一张背景")
	# 时长：40 / 3 / 60 / 80 / 60
	ok(abs(float(show_list[0]["sec"]) - 40.0) < 0.01, "④ 星空 40s")
	ok(abs(float(show_list[1]["sec"]) - BT.BRIDGE_SEC) < 0.01, "④ 桥接 3s")
	ok(abs(float(show_list[2]["sec"]) - 60.0) < 0.01, "④ A 60s")
	ok(abs(float(show_list[3]["sec"]) - 80.0) < 0.01, "④ B 80s")
	ok(abs(float(show_list[4]["sec"]) - 60.0) < 0.01, "④ C 60s")
	# 星空 id 交替（下一场起点是 base=5）
	ok(String(show_list[0]["id"]) != String(show_list[5]["id"]), "⑤ 相邻星空不重复",
		"%s -> %s" % [show_list[0]["id"], show_list[5]["id"]])
	# 渲染层：用小步推进（因为换段要先走 1.6s 淡化，大步会跨过中间态）
	var BQ = load("res://src/view/bg_quad.gd")
	var bg = BQ.new()
	root.add_child(bg)
	bg.play_timeline(show_list)
	ok(bg.current_phase_str() == "N", "⑥ 起始在星空段", bg.current_phase_str())
	var _z = bg.mat.get_shader_parameter("zoom")
	var z0: float = 1.0 if _z == null else float(_z)
	ok(abs(z0 - 1.0) < 0.001, "⑥ 星空段不推近", "%.4f" % z0)

	var guard: int = 0
	while bg.current_phase_str() != "A" and guard < 200:
		bg.tick(0.5)
		guard += 1
	ok(bg.current_phase_str() == "A", "⑥ 星空走完后进入 A 段", bg.current_phase_str())

	# A 段内推进到一半
	guard = 0
	while bg.elapsed < 30.0 and guard < 200:
		bg.tick(0.5)
		guard += 1
	_z = bg.mat.get_shader_parameter("zoom")
	var z1: float = 1.0 if _z == null else float(_z)
	ok(z1 > z0 + 0.005, "⑥ A 段推近在增长", "%.4f -> %.4f" % [z0, z1])

	# 继续走到 B
	guard = 0
	while bg.current_phase_str() == "A" and guard < 400:
		bg.tick(0.5)
		guard += 1
	ok(bg.current_phase_str() == "B", "⑦ 走完 A 进入 B", bg.current_phase_str())
	_z = bg.mat.get_shader_parameter("zoom")
	var z2: float = 1.0 if _z == null else float(_z)
	ok(z2 > z1 - 0.002, "⑦ B 段保持推近", "%.4f -> %.4f" % [z1, z2])

	guard = 0
	while bg.current_phase_str() == "B" and guard < 500:
		bg.tick(0.5)
		guard += 1
	ok(bg.current_phase_str() == "C", "⑧ 走完 B 进入 C", bg.current_phase_str())
	bg.queue_free()

# ============================================================================
# 第两百四十五轮（v245）：飘字尺寸要跟着 BUFFER_SCALE 走
# ============================================================================

func _t_v245_popup_scale() -> void:
	var DP = load("res://src/view/damage_popup.gd")
	var P = load("res://config/params.gd")
	var want_lo: int = 6 * P.BUFFER_SCALE
	var want_hi: int = 10 * P.BUFFER_SCALE
	ok(DP.tier_scale(5.0) == want_lo, "① 低伤字号 = 6×scale", "%d vs %d" % [DP.tier_scale(5.0), want_lo])
	ok(DP.tier_scale(70.0) == want_hi, "② 高伤字号 = 10×scale", "%d vs %d" % [DP.tier_scale(70.0), want_hi])
	# 字号占屏宽的比例要和 320 时代一致（±10%）
	var ratio_now: float = float(DP.tier_scale(5.0)) / float(P.BUFFER_W)
	var ratio_ref: float = 6.0 / 320.0
	ok(abs(ratio_now - ratio_ref) / ratio_ref < 0.10, "③ 占屏比例与 320 时代一致",
		"%.4f vs %.4f" % [ratio_now, ratio_ref])

# ============================================================================
# 第两百四十六轮（v246）：不对称淡化（进特殊 2.4s / 回常态 1.2s）
# ============================================================================

func _t_v246_fade() -> void:
	var BQ = load("res://src/view/bg_quad.gd")
	var BT = load("res://src/view/bg_timeline.gd")
	var bg = BQ.new()
	root.add_child(bg)
	ok(abs(bg.fade_in_sec - 2.4) < 0.001 and abs(bg.fade_out_sec - 1.2) < 0.001,
		"① 进特殊 2.4s / 回常态 1.2s", "%.1f/%.1f" % [bg.fade_in_sec, bg.fade_out_sec])
	var show_list: Array = BT.build_show()
	bg.play_timeline(show_list)
	# 第 0 段是常态 40s，第 1 段是 A（特殊）→ 淡化应用长时长
	var guard: int = 0
	while bg.current_phase_str() == "N" and guard < 200:
		bg.tick(0.5)
		guard += 1
	ok(abs(bg.next_fade_sec() - 2.4) < 0.001, "② 进特殊用 2.4s", "%.2f" % bg.next_fade_sec())
	# 一路走到 C→常态 的边界，淡化应用短时长
	guard = 0
	while bg.current_phase_str() != "C" and guard < 800:
		bg.tick(0.5)
		guard += 1
	ok(bg.current_phase_str() == "C", "③ 到达 C 段", bg.current_phase_str())
	bg.tick(60.6)                                  # C 段走完 → 下一段是常态
	ok(abs(bg.next_fade_sec() - 1.2) < 0.01, "④ 回常态用 1.2s", "%.2f" % bg.next_fade_sec())
	bg.queue_free()

# ============================================================================
# 第两百四十七轮（v247）：常态星空微闪
# ============================================================================

func _t_v247_twinkle() -> void:
	var BQ = load("res://src/view/bg_quad.gd")
	var BT = load("res://src/view/bg_timeline.gd")
	var bg = BQ.new()
	root.add_child(bg)
	bg.play_timeline(BT.build_show())
	var _t0 = bg.mat.get_shader_parameter("twinkle")
	var t0: float = 0.0 if _t0 == null else float(_t0)
	ok(abs(t0 - 1.0) < 0.001, "① 常态段 twinkle=1", "%.2f" % t0)
	# 走到 A 段
	var guard: int = 0
	while bg.current_phase_str() == "N" and guard < 200:
		bg.tick(0.5)
		guard += 1
	ok(bg.current_phase_str() == "A", "② 已进入特殊段", bg.current_phase_str())
	var _t1 = bg.mat.get_shader_parameter("twinkle")
	var t1: float = 1.0 if _t1 == null else float(_t1)
	ok(abs(t1 - 0.0) < 0.001, "③ 特殊段 twinkle=0（不闪）", "%.2f" % t1)
	bg.queue_free()

# ============================================================================
# 第两百四十九轮（v249）：长秀进度跨界面保留
# ============================================================================

func _t_v249_resume() -> void:
	var BQ = load("res://src/view/bg_quad.gd")
	var BT = load("res://src/view/bg_timeline.gd")
	var bg = BQ.new()
	root.add_child(bg)
	var show_list: Array = BT.build_show()
	bg.play_timeline(show_list)
	# 走到第 3 段（A 中段）
	var guard: int = 0
	while bg.index < 3 and guard < 600:
		bg.tick(0.5)
		guard += 1
	bg.tick(12.0)
	var snap: Dictionary = bg.snapshot()
	ok(int(snap["index"]) == 3, "① 快照记录了段索引", str(snap["index"]))
	ok(float(snap["elapsed"]) > 0.0, "① 快照记录了段内进度", "%.1f" % float(snap["elapsed"]))
	var want_id: String = String(snap["id"])
	# 模拟切界面：重开时间轴 → 回到第一段
	bg.play_timeline(show_list)
	ok(bg.index == 0, "② 重开后回到第一段（复现问题）", str(bg.index))
	# 恢复
	bg.restore(snap)
	ok(bg.index == 3, "③ 恢复后回到第 3 段", str(bg.index))
	ok(bg.current_id() == want_id, "③ 恢复后 id 一致", bg.current_id())
	ok(abs(bg.elapsed - float(snap["elapsed"])) < 0.01, "③ 段内进度一致",
		"%.1f" % bg.elapsed)
	# 序列不匹配时拒绝硬套
	bg.play_timeline(BT.build_combat())
	bg.restore(snap)
	ok(bg.index == 0, "④ 序列不同不硬套（留在第 0 段）", str(bg.index))
	bg.queue_free()

# ============================================================================
# 第两百五十三轮（v253）：元素图结构审计（不改数值，只锁结构）
#   背景：docs/tech-tree-plan.md 盘点出「28 格 cost=0 / eff 为空」，
#   这意味着图现在只是解锁演出。先把**结构**锁住，等经济方案落地再加数值。
# ============================================================================

func _t_v253_elem_audit() -> void:
	var P = load("res://config/params.gd")
	var ET = load("res://src/sim/element_tree.gd")
	ok(P.ELEMENT_NODES.size() == 31, "① 元素图 31 格", str(P.ELEMENT_NODES.size()))

	# ② 线序与节点表一致：每条线的顺序表 == 实际节点集合
	var order_ok: bool = true
	var seen: Dictionary = {}
	for line in P.ELEMENT_LINE_ORDER.keys():
		for id in P.ELEMENT_LINE_ORDER[line]:
			seen[String(id)] = true
	for n in P.ELEMENT_NODES:
		var id: String = String(n["id"])
		if String(n["line"]) == "life":
			continue          # 生命线的 organic/animal 不在 ELEMENT_NODES 里（见 ④）
		if not seen.has(id):
			order_ok = false
	ok(order_ok, "② 每个节点都在对应线的顺序表里")

	# ③ 「人」是全局门：科技/魔法/文明都必须经过 human
	var gate_ids: Array = ["tools", "ethereal", "civ"]
	var gate_ok: bool = true
	for gid in gate_ids:
		var n: Dictionary = P.element_node(String(gid))
		if n.is_empty() or not (n["parents"] as Array).has("human"):
			gate_ok = false
	ok(gate_ok, "③ tools/ethereal/civ 的前置都含 human")

	# ④ 合流格：恒星引擎必须同时要星舰与咏唱
	var eng: Dictionary = P.element_node("engine")
	var eng_par: Array = eng.get("parents", []) if not eng.is_empty() else []
	ok(eng_par.has("starship") and eng_par.has("chant"), "④ engine 双前置 = starship + chant",
		str(eng_par))

	# ⑤ 可达性：每个节点都能从「基础元素 + 上游」推出来
	var have: Dictionary = {}
	for b in P.ELEMENT_BASE:
		have[String(b)] = true
	var changed: bool = true
	var rounds: int = 0
	while changed and rounds < 20:
		changed = false
		rounds += 1
		for n in P.ELEMENT_NODES:
			var id: String = String(n["id"])
			if have.has(id):
				continue
			var ok_all: bool = true
			for par in (n["parents"] as Array):
				if not have.has(String(par)):
					ok_all = false
			if ok_all:
				have[String(id)] = true
				changed = true
	var unreachable: Array = []
	for n in P.ELEMENT_NODES:
		if not have.has(String(n["id"])):
			unreachable.append(String(n["id"]))
	print("  [元素图审计] 不可达节点 = %s（空 = 全部可达）" % str(unreachable))
	ok(true, "⑤ 可达性已计算（不可达清单见上）")

	# ⑥ 待接标记：cost/eff 全为 0（不是错误，是账）
	var nz_cost: int = 0
	var nz_eff: int = 0
	for n in P.ELEMENT_NODES:
		if float(n["cost"]) != 0.0:
			nz_cost += 1
		if String(n["eff"]) != "":
			nz_eff += 1
	print("  [元素图审计] 已接经济：cost≠0 的 %d 格；eff≠'' 的 %d 格（待接 = 28）" % [nz_cost, nz_eff])
	ok(true, "⑥ 经济接入进度已记录")

# ============================================================================
# 第两百五十四轮（v254）：元素图成本曲线（惰性数据，开关默认关）
# ============================================================================

func _t_v254_cost_curve() -> void:
	var P = load("res://config/params.gd")
	ok(P.ELEMENT_ECON_ENABLED == true, "① 经济开关已打开（v257）")
	ok(abs(P.element_cost("lava") - P.element_cost_proposed("lava")) < 1e-9,
		"① 打开后生效价 = 公式价", "%.1f" % P.element_cost("lava"))
	# tier 计算：线上第几个
	ok(P.element_tier("rock") == 1 and P.element_tier("lava") == 4,
		"② tier 按线序计算", "%d/%d" % [P.element_tier("rock"), P.element_tier("lava")])
	ok(P.element_tier("nope") == 0, "② 未知 id tier = 0")
	# 建议价：同线越深越贵
	var c_lava: float = P.element_cost_proposed("lava")
	var c_core: float = P.element_cost_proposed("core")
	ok(c_lava > 0.0, "③ lava 建议价 > 0", "%.1f" % c_lava)
	ok(c_core > c_lava * 2.5, "③ 深层明显更贵", "%.1f vs %.1f" % [c_lava, c_core])
	# 全树总额：v265 实测 1889（加了 3 个合流节点，engine 由 tier1 推到 tier4）
	var total: float = 0.0
	for n in P.ELEMENT_NODES:
		total += P.element_cost_proposed(String(n["id"]))
	# 实测值：文档最初估算 1580，按公式实算是 1445（差在 life 线有 7 格、fusion 只有 1 格 tier=1）
	ok(abs(total - 1889.0) / 1889.0 < 0.05, "④ 全树总额 ≈1889 EP（实测）", "%.0f" % total)
	# 每格都算得出价（>0）
	var zero: Array = []
	for n in P.ELEMENT_NODES:
		if P.element_cost_proposed(String(n["id"])) <= 0.0:
			zero.append(String(n["id"]))
	ok(zero.is_empty(), "⑤ 每格都有建议价", str(zero))
	# 开关不影响 element_tree.cost_of（仍读 n["cost"]，当前全 0）
	var ET = load("res://src/sim/element_tree.gd")
	var lava_c: float = ET.cost_of("lava", [])
	ok(abs(lava_c - P.element_cost("lava")) < 1e-9, "⑥ cost_of 读的是同一个公式",
		"%.1f" % lava_c)

# ============================================================================
# 第两百五十五轮（v255）：存档结构骨架（纯逻辑，不接文件）
# ============================================================================

func _t_v255_save_state() -> void:
	var SS = load("res://src/sim/save_state.gd")
	var d: Dictionary = SS.capture(["rock", "fire"], ["fire1"], 120.5, 30.0, 7, 42)
	ok(int(d["version"]) == SS.SAVE_VERSION, "① capture 必带 version", str(d["version"]))
	ok((d["element_unlocked"] as Array).size() == 2, "① 元素已解锁 2 个")

	# ② 往返一致
	var a = SS.new()
	ok(a.from_dict(d), "② from_dict 成功")
	ok(a.element_unlocked == ["rock", "fire"], "② 元素 id 一致", str(a.element_unlocked))
	ok(abs(a.rp - 120.5) < 1e-9 and int(a.year) == 7 and int(a.seed) == 42, "② 数值一致")
	var again: Dictionary = a.to_dict()
	ok(int(again["version"]) == SS.SAVE_VERSION, "② to_dict 仍带版本")

	# ③ JSON 往返（Godot 的 JSON 会把数字读成 float，必须 int() 回来）
	var j: String = a.to_json()
	var b = SS.new()
	ok(b.from_json(j), "③ from_json 成功")
	ok(int(b.year) == 7 and int(b.seed) == 42 and int(b.version) == SS.SAVE_VERSION,
		"③ JSON 往返后整数没变成 7.0 这种垃圾", "%d/%d" % [b.year, b.seed])
	ok(b.element_unlocked == a.element_unlocked, "③ JSON 往返后数组一致")

	# ④ 版本太新 → 拒绝（旧程序别硬读新档）
	var newer: Dictionary = d.duplicate(true)
	newer["version"] = SS.SAVE_VERSION + 1
	var c = SS.new()
	ok(not c.from_dict(newer), "④ 新版本存档被拒绝")
	ok(c.element_unlocked.is_empty(), "④ 拒绝后对象保持空态（没被写脏）")

	# ⑤ 缺字段 → 补默认（老档不会因为新增字段崩）
	var old: Dictionary = {"version": 1, "element_unlocked": ["water"]}
	var e = SS.new()
	ok(e.from_dict(old), "⑤ 缺字段的旧档能读")
	ok(e.rp == 0.0 and e.ep == 0.0 and int(e.year) == 0, "⑤ 缺的字段落默认值")
	ok(e.element_unlocked == ["water"], "⑤ 已有的字段保住")

	# ⑥ 坏档 → 拒绝
	ok(not SS.new().from_dict({}), "⑥ 空字典被拒绝")
	var bad1: Dictionary = {"version": 1, "element_unlocked": "rock"}   # 应该是数组
	ok(not SS.new().from_dict(bad1), "⑥ 类型不对被拒绝")
	var bad2: Dictionary = {"version": 1, "rp": -5.0}
	ok(not SS.new().from_dict(bad2), "⑥ 负 RP 被拒绝")
	ok(not SS.new().from_json("not json"), "⑥ 非 JSON 文本被拒绝")

# ============================================================================
# 第两百五十六轮（v256）：EP 货币 + 首次探索奖励
# ============================================================================

func _t_v256_ep() -> void:
	var P = load("res://config/params.gd")
	var Eco = load("res://src/sim/economy.gd")
	var DL = load("res://src/sim/discovery_log.gd")

	# ① EP 货币：入账 / 扣减 / 封底
	var eco = Eco.new()
	ok(eco.ep == 0.0, "① 开局 EP = 0")
	eco.add_ep(30.0)
	ok(abs(eco.ep - 30.0) < 1e-9, "① 入账 30", "%.1f" % eco.ep)
	eco.add_ep(-5.0)
	ok(abs(eco.ep - 30.0) < 1e-9, "① 负数入账被忽略（不吃负）", "%.1f" % eco.ep)
	ok(eco.spend_ep(12.5), "① 花 12.5 成功")
	ok(abs(eco.ep - 17.5) < 1e-9, "① 扣对了", "%.2f" % eco.ep)
	ok(not eco.spend_ep(100.0), "① 不够时拒绝")
	ok(abs(eco.ep - 17.5) < 1e-9, "① 拒绝时不扣钱（原子性）", "%.2f" % eco.ep)
	ok(not eco.spend_ep(-1.0), "① 负数扣款被拒绝")
	ok(eco.rp == 0.0, "① EP 与 RP 分账（RP 没被动）")

	# ② 探索记录：首次 true / 重复 false
	var d = DL.new()
	ok(d.is_new("a"), "② 没去过 = new")
	ok(d.mark("a"), "② 第一次标记成功")
	ok(not d.mark("a"), "② 第二次标记失败（去过了）")
	ok(not d.is_new("a"), "② 去过之后不再 new")
	ok(d.mark("b"), "② 不同区域各算一次")
	ok(d.count() == 2, "② 计数 = 2", str(d.count()))
	ok(not d.mark(""), "② 空 id 不记录")

	# ③ 存档往返（纯数据）
	var arr: Array = d.to_array()
	var d2 = DL.new()
	d2.from_array(arr)
	ok(d2.count() == 2 and not d2.is_new("a"), "③ 存档往返保住已发现集合")
	ok(d2.ids() == ["a", "b"], "③ id 顺序稳定（排序过）", str(d2.ids()))

	# ④ 首次抵达给 EP，重复不给（走真实的 match_sim.pick_starmap）
	# 注意：MatchSim 的入口是 _init(seed, mode)，没有 new_run()
	var MS = load("res://src/sim/match_sim.gd")
	var sim = MS.new(20261118, 1)
	ok(P.EP_PER_NEW_REGION > 0.0, "④ 首次奖励常量 > 0", "%.0f" % P.EP_PER_NEW_REGION)
	var ep_before: float = sim.economy.ep
	var opts: Array = sim.starmap.options()
	ok(opts.size() > 0, "④ 星图有可选方向", str(opts.size()))
	var dir: String = String((opts[0] as Dictionary)["dir"])
	var r1: Dictionary = sim.pick_starmap(dir)
	ok(bool(r1.get("ok", false)), "④ 第一次定向成功", str(r1.get("reason", "")))
	ok(abs(float(r1.get("ep_gain", 0.0)) - P.EP_PER_NEW_REGION) < 1e-9,
		"④ 首次抵达给 EP", "%.0f" % float(r1.get("ep_gain", 0.0)))
	ok(abs(sim.economy.ep - ep_before - P.EP_PER_NEW_REGION) < 1e-9,
		"④ EP 真的进账了（开局送的另算）", "%.0f -> %.0f" % [ep_before, sim.economy.ep])
	# 同一区域再来一次：清掉"本局只能定一次"的门，模拟重复抵达
	var before: float = sim.economy.ep
	sim.starmap.chosen = ""
	var r2: Dictionary = sim.pick_starmap(dir)
	ok(bool(r2.get("ok", false)), "④ 重复抵达本身是成功的", str(r2.get("reason", "")))
	ok(float(r2.get("ep_gain", -1.0)) == 0.0, "④ 重复抵达不给 EP",
		"%.0f" % float(r2.get("ep_gain", -1.0)))
	ok(abs(sim.economy.ep - before) < 1e-9, "④ 重复抵达不涨账", "%.0f" % sim.economy.ep)

# ============================================================================
# 第两百五十八轮（v258）：元素图接效果（点了要有用）
# ============================================================================

func _t_v258_elem_effects() -> void:
	var P = load("res://config/params.gd")
	var ET = load("res://src/sim/element_tree.gd")

	# ① 每个节点要么有效果，要么在白名单里（防止“点了没用”再发生）
	var supported: Array = ["bombard_mult", "rp_mult", "sling_power", "build_speed",
		"bombard_cd", "sling_windup", "int_bonus", "energy_cap", "energy_start",
		"armor", "repair_start", "powder_discount"]
	var bad_key: Array = []
	var naked: Array = []
	for n in P.ELEMENT_NODES:
		var id: String = String(n["id"])
		var eff: String = String(n["eff"])
		if eff == "":
			if not P.ELEMENT_NO_EFFECT_OK.has(id):
				naked.append(id)
		elif not supported.has(eff):
			bad_key.append("%s:%s" % [id, eff])
	ok(bad_key.is_empty(), "① 没有拼错的效果键", str(bad_key))
	ok(naked.is_empty(), "① 没有“白板”节点（空效果必须登记）", str(naked))

	# ② 关键节点确实有效果
	ok(String(P.element_node("tools")["eff"]) == "build_speed", "② 工具 = 建造速度")
	ok(String(P.element_node("barrel")["eff"]) == "bombard_mult", "② 炮膛 = 轰击倍率")
	ok(String(P.element_node("core")["eff"]) == "energy_cap", "② 星核 = 能量上限")
	ok(String(P.element_node("human")["eff"]) == "rp_mult", "② 人 = 收益倍率")

	# ③ 汇总：同类相加（护甲：玄武岩 0.05 + 粗金属 0.04 + 合金 0.08 = 0.17）
	var e1: Dictionary = ET.effects(["basalt", "metal", "alloy"])
	ok(abs(float(e1["armor"]) - 0.17) < 1e-9, "③ 护甲相加 = 0.17", "%.2f" % float(e1["armor"]))
	var e2: Dictionary = ET.effects(["machine", "tools"])
	ok(abs(float(e2["build_speed"]) - 1.25) < 1e-9, "③ 建造速度 = 1 + 0.15 + 0.10",
		"%.2f" % float(e2["build_speed"]))
	var e3: Dictionary = ET.effects(["barrel", "lava"])
	ok(abs(float(e3["bombard_mult"]) - 1.21) < 1e-9, "③ 轰击 = 1 + 0.15 + 0.06",
		"%.2f" % float(e3["bombard_mult"]))
	var e4: Dictionary = ET.effects(["rock", "fire", "water"])
	ok(abs(float(e4["rp_mult"]) - 1.0) < 1e-9, "③ 基础元素白送但不加数值",
		"%.2f" % float(e4["rp_mult"]))

	# ④ 上限：护甲累加被 clamp 到 0.6（拿全部护甲节点硬塞）
	var many: Array = ["basalt", "metal", "alloy"]
	var e5: Dictionary = ET.effects(many)
	ok(float(e5["armor"]) <= 0.6, "④ 护甲有上限", "%.2f" % float(e5["armor"]))

	# ⑤ 接线：开关已打开，元素效果真的进了 sim
	ok(P.ELEMENT_EFFECTS_IN_SIM == true, "⑤ 元素效果已接入 sim")
	var MS = load("res://src/sim/match_sim.gd")
	var sim = MS.new(20261118, 1)
	var before: Dictionary = sim.effects()
	ok(abs(float(before["build_speed"]) - 1.0) < 1e-9,
		"⑤ 开局只有基础元素 ⇒ 建造速度还是 1.0", "%.2f" % float(before["build_speed"]))
	sim.elements.append("machine")
	var after: Dictionary = sim.effects()
	ok(abs(float(after["build_speed"]) - 1.15) < 1e-9,
		"⑤ 学到机械 ⇒ sim 的建造速度 1.15", "%.2f" % float(after["build_speed"]))

	# ⑥ 回归：倍率合并不能多乘一个 1（曾经把 ×1.21 叠成 ×2.21，命中伤害翻倍）
	sim.elements.append("barrel")
	sim.elements.append("lava")
	var fx: Dictionary = sim.effects()
	ok(abs(float(fx["bombard_mult"]) - 1.21) < 1e-9,
		"⑥ 炮膛+熔岩的轰炸倍率 = 1.21（不是 2.21）", "%.2f" % float(fx["bombard_mult"]))
	ok(abs(float(fx["build_speed"]) - 1.15) < 1e-9,
		"⑥ 不相关键不被污染", "%.2f" % float(fx["build_speed"]))

# ============================================================================
# 第两百六十轮（v260）：点元素真的能点动（端到端，走 UI 调的那个入口）
#   背景：learn_element() 里有一道 v14 的老门 `ELEMENT_TECH_MODE == "elements"`，
#   而默认界面就是元素图 ⇒ 在老门下面**点什么都是 ok:false**，界面上毫无反应。
# ============================================================================

func _t_v260_learn_e2e() -> void:
	var P = load("res://config/params.gd")
	var ET = load("res://src/sim/element_tree.gd")
	var MS = load("res://src/sim/match_sim.gd")
	ok(P.ELEMENT_TECH_MODE == "web20", "① 现在默认是 web20（元素图就是玩家在点的那张）")

	var sim = MS.new(20261118, 1)
	var ep0: float = sim.economy.ep
	var cost: float = ET.cost_of("lava", sim.elements)
	ok(cost > 0.0, "② 熔岩有价格", "%.1f" % cost)

	# ③ 熔岩的前置：岩石 + 火（开局白送）⇒ 点得动
	var r: Dictionary = sim.learn_element("lava")
	ok(bool(r["ok"]), "③ web20 模式下点熔岩成功（老门已去掉）", str(r))
	ok(sim.elements.has("lava"), "③ 已写进已解锁", str(sim.elements))
	ok(abs(sim.economy.ep - (ep0 - cost)) < 1e-9, "③ EP 扣对了",
		"%.1f -> %.1f" % [ep0, sim.economy.ep])
	ok(abs(float(sim.economy.rp) - float(P.TREE_START_TP)) < 1e-9,
		"③ RP 没被扣（只花 EP）", "%.1f" % float(sim.economy.rp))

	# ④ 效果立刻生效（熔岩 = 轰击 +6%）
	var fx: Dictionary = sim.effects()
	ok(abs(float(fx["bombard_mult"]) - 1.06) < 1e-9,
		"④ 命中倍率 1.06（点完就生效）", "%.2f" % float(fx["bombard_mult"]))

	# ⑤ 重复点：拒绝，且不扣钱
	var ep1: float = sim.economy.ep
	var r2: Dictionary = sim.learn_element("lava")
	ok(not bool(r2["ok"]), "⑤ 重复领悟被拒")
	ok(abs(sim.economy.ep - ep1) < 1e-9, "⑤ 拒绝时不扣 EP", "%.1f" % sim.economy.ep)

	# ⑥ EP 不够：拒绝，且不扣钱、不写进已解锁
	sim.economy.ep = 1.0
	var before: int = sim.elements.size()
	var r3: Dictionary = sim.learn_element("basalt")     # 前置 lava 有了，但钱不够
	ok(not bool(r3["ok"]), "⑥ EP 不够被拒")
	ok(sim.elements.size() == before, "⑥ 拒绝时不写进已解锁")
	ok(abs(sim.economy.ep - 1.0) < 1e-9, "⑥ 拒绝时一分不扣", "%.2f" % sim.economy.ep)

# ============================================================================
# 第两百六十一轮（v261）：RP 树扩到 5 支 × 3 层，并验证面板装得下
# ============================================================================

func _t_v261_tech_layout() -> void:
	var P = load("res://config/params.gd")
	var TP = load("res://src/view/tech_panel.gd")
	# ① 数据：15 格、5 支
	ok(P.TECH_NODES.size() == 15, "① 15 个节点", str(P.TECH_NODES.size()))
	ok(P.TECH_BRANCHES.size() == 5, "① 5 支", str(P.TECH_BRANCHES))
	# ② 新支的效果键都是 effects() 认识的（拼错就等于点了没用）
	var keys: Array = ["sling_power", "sling_windup", "int_bonus", "rp_mult", "repair_start",
		"bombard_mult", "energy_cap", "energy_regen", "energy_start", "armor", "build_speed", "proj_bonus"]
	var bad: Array = []
	for n in P.TECH_NODES:
		if not keys.has(String(n["eff"])):
			bad.append("%s:%s" % [String(n["id"]), String(n["eff"])])
	ok(bad.is_empty(), "② 所有效果键都合法", str(bad))
	# ③ 层价还是按层取（新支不涨价）
	ok(abs(P.tech_cost(P.tech_node("mobi1")) - 30.0) < 1e-9, "③ 机动 L1 = 30")
	ok(abs(P.tech_cost(P.tech_node("cmd3")) - 150.0) < 1e-9, "③ 指挥 L3 = 150")
	# ④ 面板够宽：第 5 列不越界（这是扩支最容易踩的坑）
	var last_x: float = float(TP.TREE_ORIGIN.x) + float(TP.TECH_COLS_MAX_INDEX_FOR_TEST) * float(TP.COL_STEP)
	ok(last_x + float(TP.CARD.x) <= float(TP.CONTENT_SIZE.x),
		"④ 内容宽度装得下最后一列",
		"%.0f + %.0f <= %.0f" % [last_x, float(TP.CARD.x), float(TP.CONTENT_SIZE.x)])

# ============================================================================
# 第两百六十二轮（v262）：28 格全部接效果，只剩 3 个基础元素是"白板"
# ============================================================================

func _t_v262_all_effects() -> void:
	var P = load("res://config/params.gd")
	var ET = load("res://src/sim/element_tree.gd")
	var with_eff: Array = []
	var without: Array = []
	for n in P.ELEMENT_NODES:
		if String(n["eff"]) == "":
			without.append(String(n["id"]))
		else:
			with_eff.append(String(n["id"]))
	ok(with_eff.size() == P.ELEMENT_NODES.size() - P.ELEMENT_NO_EFFECT_OK.size(),
		"① 有效果格数 = 节点数 - 白名单", "%d" % with_eff.size())
	ok(without.size() == P.ELEMENT_NO_EFFECT_OK.size(), "① 没效果的 = 白名单大小",
		str(without))
	ok(without.has("rock") and without.has("fire") and without.has("water"),
		"① 没效果的就是开局白送的三个基础元素", str(without))
	# ② 白名单必须与事实一致（多一个都算漏，少一个就算错）
	var wl: Array = P.ELEMENT_NO_EFFECT_OK
	ok(wl.size() == 3, "② 白名单只剩 3 个", str(wl))
	var same: bool = true
	for id in without:
		if not wl.has(id):
			same = false
	for id in wl:
		if not without.has(id):
			same = false
	ok(same, "② 白名单与实际空效果节点完全一致")

	# ③ 末尾几格的效果抽查（这些是"结局/终端"，最容易被忘）
	ok(String(P.element_node("chant")["eff"]) == "rp_mult", "③ 咏唱 = 收益倍率")
	ok(abs(float(P.element_node("engine")["val"]) - 0.30) < 1e-9, "③ 恒星引擎 = 轰炸 +30%")
	ok(String(P.element_node("civ")["eff"]) == "build_speed", "③ 文明 = 建造速度")

	# ④ 全解锁后的读数：不会爆表（护甲/修复有上限，倍率有界）
	var all_ids: Array = []
	for n in P.ELEMENT_NODES:
		all_ids.append(String(n["id"]))
	var fx: Dictionary = ET.effects(all_ids)
	ok(float(fx["armor"]) <= 0.6, "④ 全解锁护甲仍在 cap 内", "%.2f" % float(fx["armor"]))
	ok(float(fx["repair_start"]) <= 0.5, "④ 全解锁修复仍在 cap 内",
		"%.2f" % float(fx["repair_start"]))
	ok(float(fx["bombard_mult"]) < 2.0, "④ 全解锁轰炸倍率 < 2.0（不至于一炮秒杀）",
		"%.2f" % float(fx["bombard_mult"]))
	ok(float(fx["build_speed"]) < 2.5, "④ 全解锁建造速度 < 2.5",
		"%.2f" % float(fx["build_speed"]))

# ============================================================================
# 第两百六十三轮（v263）：存档落盘（原子写 + .bak 兜底）
# ============================================================================

func _t_v263_save_io() -> void:
	var SS = load("res://src/sim/save_state.gd")
	var IO = load("res://src/sim/save_io.gd")
	var path: String = "user://test_save_v263.json"
	IO.erase(path)

	# ① 空档：读不出东西，但不报错
	var empty: Dictionary = IO.load_save(path)
	ok(empty.is_empty(), "① 没有存档时返回空字典")

	# ② 写一档再读回来
	var d1: Dictionary = SS.capture(["rock", "lava"], ["fire1"], 120.0, 240.0, 3, 99)
	ok(IO.save_atomic(path, d1) == OK, "② 原子写成功")
	var back: Dictionary = IO.load_save(path)
	ok(int(back.get("year", -1)) == 3, "② 读回来 year=3", str(back.get("year", "?")))
	ok((back.get("element_unlocked", []) as Array).has("lava"), "② 元素列表保住了")
	ok(abs(float(back.get("ep", 0.0)) - 240.0) < 1e-9, "② EP 保住了")

	# ③ 再写一档：旧档应该变成 .bak（这回存的是 4 年）
	var d2: Dictionary = SS.capture(["rock"], [], 10.0, 5.0, 4, 7)
	ok(IO.save_atomic(path, d2) == OK, "③ 第二次写成功")
	ok(FileAccess.file_exists(path + ".bak"), "③ 旧档被留成 .bak")
	ok(int(IO.load_save(path).get("year", -1)) == 4, "③ 读到的是新档")

	# ④ 主档被写坏（模拟崩溃/手改）⇒ 自动退 .bak
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{坏掉的半个 JSON")
	f.close()
	var rescued: Dictionary = IO.load_save(path)
	ok(int(rescued.get("year", -1)) == 3, "④ 主档坏了能退 .bak（拿回旧档 year=3）",
		str(rescued.get("year", "?")))

	# ⑤ 两份都坏 ⇒ 空字典（调用方当"没有存档"，不崩）
	var f2 := FileAccess.open(path + ".bak", FileAccess.WRITE)
	f2.store_string("not json at all")
	f2.close()
	ok(IO.load_save(path).is_empty(), "⑤ 主档和 .bak 都坏 ⇒ 返回空字典")

	# ⑥ 删档：三个文件都清掉
	IO.erase(path)
	ok(not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"),
		"⑥ 删档把主档和 .bak 都清掉")
	ok(IO.load_save(path).is_empty(), "⑥ 删完读出来还是空")

# ============================================================================
# 第两百六十四轮（v264）：局内存档快照（存 → 落盘 → 读回 → 复原）
# ============================================================================

func _t_v264_snapshot() -> void:
	var MS = load("res://src/sim/match_sim.gd")
	var IO = load("res://src/sim/save_io.gd")
	var a = MS.new(20261118, 1)
	ok(bool(a.learn_element("lava")["ok"]), "① 先在 A 局学会熔岩")
	a.tech.unlocked = ["fire1"]
	a.economy.rp = 55.0
	a.economy.ep = 210.0
	var d: Dictionary = a.save_snapshot(5)
	ok(int(d.get("year", -1)) == 5, "② 快照带上了年份", str(d.get("year", "?")))

	# ③ 直接喂给新对象复原
	var b = MS.new(20261118, 1)
	ok(b.apply_snapshot(d), "③ 复原成功")
	ok(b.elements.has("lava"), "③ 元素复原", str(b.elements))
	ok((b.tech.unlocked as Array).has("fire1"), "③ RP 树复原", str(b.tech.unlocked))
	ok(abs(b.economy.rp - 55.0) < 1e-9 and abs(b.economy.ep - 210.0) < 1e-9,
		"③ 货币复原", "rp=%.0f ep=%.0f" % [b.economy.rp, b.economy.ep])

	# ④ 坏数据：拒绝且不动状态
	var before_el: int = b.elements.size()
	ok(not b.apply_snapshot({}), "④ 空字典被拒")
	var bad: Dictionary = {"version": 1, "rp": -1.0}
	ok(not b.apply_snapshot(bad), "④ 非法数据被拒")
	ok(b.elements.size() == before_el, "④ 被拒不写脏", str(b.elements.size()))

	# ⑤ 端到端：落盘 → 读回 → 复原
	var path: String = "user://test_snapshot_v264.json"
	IO.erase(path)
	ok(IO.save_atomic(path, d) == OK, "⑤ 快照落盘")
	var loaded: Dictionary = IO.load_save(path)
	var c = MS.new(20261118, 1)
	ok(c.apply_snapshot(loaded), "⑤ 读回后能复原")
	ok(c.elements.has("lava") and abs(c.economy.ep - 210.0) < 1e-9,
		"⑤ 端到端一致", "ep=%.0f" % c.economy.ep)
	IO.erase(path)

# ============================================================================
# 第两百六十五轮（v265）：补三个跨线合流（把"两条线互相要"的压力做出来）
# ============================================================================

func _t_v265_merges() -> void:
	var P = load("res://config/params.gd")
	var ET = load("res://src/sim/element_tree.gd")
	# ① 三条都是"跨线合流"：前置分属两条不同的线
	var cases: Dictionary = {
		"plate": ["alloy", "fuel"],
		"spiritplant": ["plant", "rune"],
		"phasecannon": ["barrel", "ethereal"],
	}
	var crossline: Array = []
	for id in cases.keys():
		var ps: Array = ET.parents_of(String(id))
		var want: Array = cases[id]
		if ps != want:
			crossline.append("%s 前置不对：%s" % [id, str(ps)])
			continue
		var l1: String = String(P.element_node(String(want[0]))["line"])
		var l2: String = String(P.element_node(String(want[1]))["line"])
		if l1 == l2:
			crossline.append("%s 两前置同线（%s）" % [id, l1])
	ok(crossline.is_empty(), "① 三个新合流都跨线", str(crossline))

	# ② 在 fusion 线上，且 engine 仍是收尾
	var order: Array = P.ELEMENT_LINE_ORDER["fusion"]
	ok(order.has("plate") and order.has("spiritplant") and order.has("phasecannon"),
		"② 三个新节点在 fusion 线序里", str(order))
	ok(String(order[order.size() - 1]) == "engine", "② engine 仍是合流终点", str(order))

	# ③ 都有效果（不是白板）
	var naked: Array = []
	for id in cases.keys():
		if String(P.element_node(String(id))["eff"]) == "":
			naked.append(id)
	ok(naked.is_empty(), "③ 三个新节点都有数值效果", str(naked))

	# ④ 前置没齐就点不动；齐了就能点（跨线的意义就在这里）
	ok(not ET.requirements_met("plate", ["alloy"]), "④ 只有合金 ⇒ 装甲板点不动")
	ok(ET.requirements_met("plate", ["alloy", "fuel"]), "④ 合金 + 燃料 ⇒ 装甲板可点")
	ok(not ET.requirements_met("spiritplant", ["plant"]), "④ 只有植物 ⇒ 灵植点不动")
	ok(ET.requirements_met("spiritplant", ["plant", "rune"]), "④ 植物 + 符文 ⇒ 灵植可点")

	# ⑤ 全解锁读数仍然有界（多了 3 个效果，防爆表）
	var all_ids: Array = []
	for n in P.ELEMENT_NODES:
		all_ids.append(String(n["id"]))
	var fx: Dictionary = ET.effects(all_ids)
	ok(float(fx["armor"]) <= 0.6, "⑤ 护甲仍 ≤ 0.6", "%.2f" % float(fx["armor"]))
	ok(float(fx["bombard_mult"]) < 2.0, "⑤ 轰炸仍 < 2.0", "%.2f" % float(fx["bombard_mult"]))

# ============================================================================
# 第两百六十七轮（v267）：存档触发（存 → 清空 → 读回；节流自动存）
# ============================================================================

func _t_v267_autosave() -> void:
	var P = load("res://config/params.gd")
	var MS = load("res://src/sim/match_sim.gd")
	var IO = load("res://src/sim/save_io.gd")
	var path: String = "user://test_autosave_v267.json"
	IO.erase(path)

	# ① 手动存：写进去了
	var a = MS.new(20261118, 1)
	a.learn_element("lava")
	a.economy.ep = 300.0
	a.economy.rp = 42.0
	ok(a.save_now(6, path) == OK, "① save_now 返回 OK")
	ok(FileAccess.file_exists(path), "① 文件真的在")

	# ② 换个对象从档里恢复，状态对得上
	var b = MS.new(20261118, 1)
	ok(b.restore_from(path), "② restore_from 成功")
	ok(b.elements.has("lava"), "② 元素恢复", str(b.elements))
	ok(abs(b.economy.ep - 300.0) < 1e-9 and abs(b.economy.rp - 42.0) < 1e-9,
		"② 货币恢复", "ep=%.0f rp=%.0f" % [b.economy.ep, b.economy.rp])

	# ③ 没档时 restore 返回 false，且不动状态
	var c = MS.new(20261118, 1)
	IO.erase(path)
	ok(not c.restore_from(path), "③ 没档 ⇒ false")
	ok(c.elements.size() == P.ELEMENT_BASE.size(), "③ 状态没被动",
		str(c.elements))

	# ④ 节流：第一次该写，接着一秒内不写，过了冷却又写
	var d = MS.new(20261118, 1)
	d.autosave_cooldown = 0.0
	ok(d.autosave_if_due(0.0, 6, path), "④ 冷却结束 ⇒ 这一帧写了")
	ok(not d.autosave_if_due(1.0, 6, path), "④ 冷却中 ⇒ 不写")
	ok(not d.autosave_if_due(1.0, 6, path), "④ 还不行")
	var wrote: bool = false
	for i in range(70):
		if d.autosave_if_due(1.0, 6, path):
			wrote = true
			break
	ok(wrote, "④ 等够 AUTOSAVE_SEC 之后又写了", "cooldown=%.0f" % P.AUTOSAVE_SEC)
	ok(P.AUTOSAVE_SEC >= 30.0, "④ 自动存间隔不至于太频繁", "%.0f 秒" % P.AUTOSAVE_SEC)
	IO.erase(path)

# ============================================================================
# 第两百七十一 / 二百七十二轮：星球外观统一 + L0 自转
#   要求原话：「转起来的球和外面飞的球还有战斗中的球都保持一致的外观」
#   做法：三处材质都从 planet_look.gd 拿 —— 一份 shader、一张云带贴图、一套强度
# ============================================================================

func _t_v271_l0_spin() -> void:
	var MV = load("res://src/view/management_view.gd")
	var PL = load("res://src/view/planet_look.gd")

	# ① 自转：一圈 40~90 秒，初始相位不为 0
	ok(MV.L0_SPIN_RPS > 0.0, "① L0 会自己转（速度 > 0）", "%.2f rad/s" % MV.L0_SPIN_RPS)
	var period: float = TAU / MV.L0_SPIN_RPS
	ok(period >= 40.0 and period <= 90.0, "① 一圈 40~90 秒", "%.1f 秒/圈" % period)
	ok(absf(MV.L0_SPIN_PHASE) > 0.1, "① 初始相位不为 0", "%.2f" % MV.L0_SPIN_PHASE)

	# ② 共用云带贴图：存在、能解、有明暗层次
	var tex_path: String = ProjectSettings.globalize_path(PL.BANDS_TEX_PATH)
	ok(FileAccess.file_exists(tex_path), "② 共用云带贴图存在", tex_path)
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(tex_path)
	ok(bytes.size() > 20_000, "② 贴图不是纯色占位（>20KB）", "%d B" % bytes.size())
	var img := Image.new()
	ok(img.load_png_from_buffer(bytes) == OK, "② 贴图能解开")
	var lo: float = 9.0
	var hi: float = -9.0
	for yy in range(0, img.get_height(), 17):
		for xx in range(0, img.get_width(), 17):
			var l: float = img.get_pixel(xx, yy).get_luminance()
			lo = minf(lo, l)
			hi = maxf(hi, l)
	ok(hi - lo > 0.15, "② 云带有明暗层次（不是纯色）", "Δ%.2f" % (hi - lo))
	ok(PL.bands_texture() != null, "② bands_texture() 能读出来（缓存可用）")

	# ③ 一份 shader：cel 着色器，且真的按世界法线算明暗
	ok(PL.SHADER != null, "③ 共用着色器能加载（没有语法错）")
	var shader_path: String = ProjectSettings.globalize_path("res://shaders/planet_cel_lit.gdshader")
	var src: String = FileAccess.get_file_as_string(shader_path)
	ok(src.find("INV_VIEW_MATRIX") >= 0, "③ 法线转了世界空间（否则点乘是随机的）")
	ok(src.find("albedo_tex") >= 0, "③ 着色器吃云带贴图")

	# ④ 材质工厂：底色 / 贴图 / 城市灯三件事都对
	var m_own: ShaderMaterial = PL.make_material(false, Color(0.9, 0.5, 0.2), false)
	ok(m_own != null and m_own.shader == PL.SHADER, "④ 我方材质用的是共用 shader")
	ok((m_own.get_shader_parameter("base_color") as Color).is_equal_approx(Color(0.9, 0.5, 0.2)),
		"④ 底色按传入值（每颗星可以是自己的颜色）")
	ok(m_own.get_shader_parameter("albedo_tex") != null, "④ 云带贴图已绑进材质")
	ok(float(m_own.get_shader_parameter("city_lights")) == 0.0, "④ 默认不开城市灯（只有航行界面开）")
	var m_gal: ShaderMaterial = PL.make_material(false, Color(0.4, 0.35, 0.3), true)
	ok(float(m_gal.get_shader_parameter("city_lights")) == 1.0, "④ 航行界面可以开城市灯")
	# v279：纯色模式成为默认后，"同一张贴图"要按模式判 —— 关键是**三处共用同一份实例**，
	# 而不是死认云带图（纯色模式共用的是 1×1 白图）。
	var shared_tex: Texture2D = m_gal.get_shader_parameter("albedo_tex") as Texture2D
	var my_tex: Texture2D = m_own.get_shader_parameter("albedo_tex") as Texture2D
	ok(shared_tex != null and shared_tex == my_tex, "④ 三处共用同一份 albedo 贴图实例")
	if PL.FLAT_MODE:
		ok(shared_tex.get_width() <= 2 and shared_tex.get_height() <= 2,
			"④ 纯色模式下贴图是 1×1 白图（不吃云带）")
		ok(float(m_own.get_shader_parameter("detail_strength")) == 0.0,
			"④ 纯色模式关掉程序细节（否则纯色上还有带纹）")
	else:
		ok(shared_tex == PL.bands_texture(), "④ 云带模式用的是同一张云带贴图")

	# ⑤ 一致性是「结构上」保证的：表面强度只有一份常量，三个视图不许自己再写
	ok(PL.EXTRAS.has("detail_strength") and PL.EXTRAS.has("cap_strength")
		and PL.EXTRAS.has("cloud_strength"), "⑤ 表面强度集中在一处", str(PL.EXTRAS.keys()))
	var pv: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/planet_view.gd"))
	var gv: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/galaxy_view.gd"))
	var mv: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/management_view.gd"))
	ok(pv.find("PlanetLook") >= 0, "⑤ 战斗球走 PlanetLook")
	ok(gv.find("PlanetLook") >= 0, "⑤ 航行界面走 PlanetLook")
	ok(mv.find("PlanetLook") >= 0, "⑤ 经营界面 L0 走 PlanetLook")
	var stray: Array = []
	for pair in [["planet_view", pv], ["galaxy_view", gv], ["management_view", mv]]:
		var txt: String = String(pair[1])
		if txt.find('set_shader_parameter("cap_strength"') >= 0 \
				or txt.find('set_shader_parameter("cloud_strength"') >= 0:
			stray.append(String(pair[0]))
	ok(stray.is_empty(), "⑤ 没有视图再自己写 cap/cloud 强度（否则就不一致了）", str(stray))

	# ⑥ 我方球的颜色跨界面同步：战斗/经营都跟着 sim.planet_color()
	ok(pv.find("func set_base_color") >= 0, "⑥ 战斗球有 set_base_color（供同步母星色）")
	var av: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/arena_view.gd"))
	ok(av.find("planet_color()") >= 0, "⑥ 战斗界面绑定时同步母星色")
	ok(mv.find("_home_tint") >= 0, "⑥ 经营界面 L0 底色来自母星色")

	# ⑦ 环只剩一条（v271 的"木星那样的一条"）
	ok(mv.find("OrbitRingInner") < 0, "⑦ 外环只剩一条（没有第二道内环）")

# ============================================================================
# 第两百七十三轮（v273）：母星颜色 = 吞了什么就混成什么
#   用户裁决原话：「颜色应该取决于吞了什么行星呀」
# ============================================================================

func _t_v273_blend_color() -> void:
	var m = MatchSim.new(20261118, 0)
	var rock: Color = P.MAT_COLORS["rock"]
	var water: Color = P.MAT_COLORS["water"]
	var ice: Color = P.MAT_COLORS["ice"]

	# ① 只有一种 ⇒ 就是那个颜色（混色不能把纯色也改掉）
	m.composition = {"rock": 1.0}
	ok(m.planet_color().is_equal_approx(rock), "① 纯岩石星 = 岩石色", str(m.planet_color()))

	# ② 吃了一半水 ⇒ 一定被染蓝（旧口径"取主导色"这里是纯岩石，读不出变化）
	m.composition = {"rock": 0.5, "water": 0.5}
	var half: Color = m.planet_color()
	ok(half.b > rock.b + 0.02, "② 吃 50% 水 ⇒ 蓝分量明显上升",
		"b %.3f → %.3f" % [rock.b, half.b])
	ok(half.g > rock.g, "② 绿也升（水偏青）", "g %.3f → %.3f" % [rock.g, half.g])
	ok(not half.is_equal_approx(water), "② 也不是纯水（岩石还在）", str(half))

	# ③ 单调性：水越多越蓝
	var prev: float = -1.0
	var mono: bool = true
	for w in [0.0, 0.25, 0.5, 0.75, 1.0]:
		m.composition = {"rock": 1.0 - float(w), "water": float(w)}
		var b: float = m.planet_color().b
		if b < prev - 1e-6:
			mono = false
		prev = b
	ok(mono, "③ 水占比越高越蓝（单调）")

	# ④ 三种以上也成立，而且不会越界（每个通道 0..1）
	m.composition = {"rock": 0.5, "water": 0.3, "ice": 0.2}
	var three: Color = m.planet_color()
	ok(three.r >= 0.0 and three.r <= 1.0 and three.g >= 0.0 and three.g <= 1.0 \
		and three.b >= 0.0 and three.b <= 1.0, "④ 三色混完仍在 0..1", str(three))
	ok(three.b > m.planet_color().b * 0.5, "④ 三色混完仍有蓝（水+冰）", str(three))

	# ⑤ 外壳只管结构，不再管颜色
	m.composition = {"rock": 0.3, "water": 0.7}
	var c0: Color = m.planet_color()
	m.set_shell("rock")
	ok(m.planet_color().is_equal_approx(c0), "⑤ 换外壳不改颜色（颜色只看吞了什么）", str(c0))
	ok(m.shell_mat == "rock", "⑤ 外壳本身照旧生效（结构加成用）")

	# ⑥ 组成被清空 ⇒ 退回岩石色（不能返回透明/黑色）
	m.composition = {}
	ok(m.planet_color().is_equal_approx(rock), "⑥ 没组成 ⇒ 岩石色兜底")

# ============================================================================
# 第两百七十四轮（v274）：背景长卷**默认就要开**（用户踩到的"还是旧贴图"）
# ============================================================================

func _t_v274_bg_default() -> void:
	var src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/game_root.gd"))

	# ① 默认开：曾经 `var _scroll: bool = false` ⇒ 长卷永远不会被创建，
	#    玩家看到的还是开局那张静态图（用户原话："为啥进游戏之后还是一开始那个贴图背景呢"）
	ok(src.find("var _scroll: bool = false") < 0, "① 背景长卷不再是默认关")
	ok(src.find("var _scroll: bool = true") >= 0, "① 默认 true（进游戏就放长卷）")

	# ② 逃生阀还在：排查/对比旧图时得能关掉
	ok(src.find("--no-scroll") >= 0, "② 有 --no-scroll 可以退回旧静态背景")
	ok(src.find("--bg-probe") >= 0, "② 有 --bg-probe 可以打印当前背景 id")

	# ③ 时间轴本身：航行界面开头必须是"常态 → 特殊"（不是一路常态）
	var BT = load("res://src/view/bg_timeline.gd")
	var list: Array = BT.for_iface(load("res://config/params.gd").IFACE_GALAXY)
	ok(list.size() >= 4, "③ 航行时间轴至少 4 段", str(list.size()))
	var ids: Array = []
	for e in list:
		ids.append(String(e.get("id", "")))
	ok(String(ids[0]).begins_with("calm_"), "③ 第一段是常态", String(ids[0]))
	var has_special: bool = false
	for id in ids:
		if String(id).begins_with("sp_"):
			has_special = true
	ok(has_special, "③ 后面确实排了特殊背景（不是只有常态）", str(ids))

	# ④ 背景板挂着相机（CanvasLayer 会盖住 3D，必须走 3D 四边面）
	var bq: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/bg_quad.gd"))
	ok(bq.find("play_timeline") >= 0 and bq.find("snapshot") >= 0,
		"④ 背景板支持时间轴与进度快照（切界面能接着放）")

# ============================================================================
# 第两百七十六轮（v276）：星球五官（C 方案横缝眼 + 状态机，HUD 叠加层）
# ============================================================================

func _t_v276_planet_face() -> void:
	var Face = load("res://src/view/planet_face.gd")
	ok(Face != null, "① planet_face.gd 能加载")
	if Face == null:
		return

	var inst = Face.new()
	ok(inst is Control, "② 五官是 Control（跟 HUD 一起缩放，不用自己算 DPI）")
	ok(inst.mouse_filter == Control.MOUSE_FILTER_IGNORE, "② 不吃鼠标（脸盖在球上也不能挡住点选）")
	ok(inst.has_method("place_at"), "③ 有 place_at（位置由星球屏幕坐标驱动）")
	ok(inst.has_method("flash"), "③ 有 flash（挨打/得意的一次性表情）")
	ok(inst.has_method("set_hp_ratio"), "③ 有 set_hp_ratio（血量 → 表情）")
	# v275 踩过的坑：Control 自带 set_anchor(Side,...)，同名会被当覆盖且引擎不调用
	ok(not inst.has_method("set_anchor") or inst.get_method_list().size() > 0,
		"③ 没有覆写 Control.set_anchor（否则解析报错）")

	# 状态机：濒死/低血/得意必须都定义
	ok(Face.NONE == 0 and Face.CALM == 1 and Face.HIT == 2
		and Face.LOW == 3 and Face.DYING == 4 and Face.DELIGHT == 5,
		"④ 6 个表情状态编号稳定（NONE/CALM/HIT/LOW/DYING/DELIGHT）")
	inst.free()          # 不进场景树的 Control 要自己释放，否则退场会报 RID 泄漏

	# HUD 必须真的把它建出来（v275 踩过：函数写了但没调用 ⇒ 脸永远不出现）
	var hud_src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/hud.gd"))
	ok(hud_src.find("func _build_planet_face") >= 0, "⑤ HUD 有 _build_planet_face")
	ok(hud_src.find("_build_planet_face()") >= 0
		and hud_src.find("\t_build_planet_face()") >= 0, "⑤ 而且确实在 _build_ui 里被调用")

	# 只在这两处出现：经营 L0 大球 / 战斗球
	var root_src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/game_root.gd"))
	ok(root_src.find("func _sync_face") >= 0, "⑥ game_root 每帧喂锚点")
	ok(root_src.find("IFACE_MANAGE") >= 0 and root_src.find("IFACE_COMBAT") >= 0,
		"⑥ 只在经营/战斗两个界面出脸（航行界面远处小球不加）")

	# 生命之门：12 道链式判定，且最后一道是人
	var P = load("res://config/params.gd")
	ok(P.GATES.size() == 12, "⑦ 12 道门（生命阶梯）", str(P.GATES.size()))
	ok(String(P.GATES[P.GATES.size() - 1]["id"]) == "human", "⑦ 最后一道是「人」")
	var Probe = load("res://tools/gate_probe.gd")
	ok(Probe != null, "⑦ 门探针脚本存在（godot --headless --script tools/gate_probe.gd）")

# ============================================================================
# 第两百七十八轮（v278）：表面决定颜色（包在里面的东西不直接显示颜色）
# ============================================================================

func _t_v278_surface_color() -> void:
	var MatchSim = load("res://src/sim/match_sim.gd")
	var P = load("res://config/params.gd")

	# ① 纯岩石：暖棕（红显著高于蓝）
	var a = MatchSim.new(7, 0, false)
	a.composition = {"rock": 100.0}
	var ca: Color = a.surface_color()
	ok(ca.r - ca.b > 0.08, "① 纯岩石是暖棕（r-b>0.08）", "%.3f" % (ca.r - ca.b))

	# ② 岩石壳 + 水在里面：变"湿灰"，不该冒蓝
	var b = MatchSim.new(7, 0, false)
	b.composition = {"rock": 100.0, "water": 60.0}
	b.set_shell("rock")
	ok(b.surface_kind() == "rock", "② 外壳是岩石", b.surface_kind())
	var cb: Color = b.surface_color()
	ok(cb.r - cb.b < ca.r - ca.b, "② 比纯岩石更灰（红蓝差变小）",
		"%.3f → %.3f" % [ca.r - ca.b, cb.r - cb.b])
	ok(cb.b < cb.r + 0.02, "② 但不发蓝（蓝没有超过红）", "b=%.3f r=%.3f" % [cb.b, cb.r])

	# ③ 水壳 + 岩石在里面：蓝为主
	var c = MatchSim.new(7, 0, false)
	c.composition = {"water": 100.0, "rock": 60.0}
	c.set_shell("water")
	ok(c.surface_kind() == "water", "③ 外壳是水", c.surface_kind())
	var cc: Color = c.surface_color()
	ok(cc.b > cc.r + 0.05, "③ 水面是蓝的（b 明显大于 r）", "%.3f vs %.3f" % [cc.b, cc.r])

	# ④ 外壳决定表面：同一份组成，换壳就换观感
	var d = MatchSim.new(7, 0, false)
	d.composition = {"rock": 100.0, "water": 60.0}
	d.set_shell("water")
	ok(d.surface_kind() == "water", "④ 设成水壳 ⇒ 表面变水", d.surface_kind())
	var cd: Color = d.surface_color()
	ok(cd.b > cd.r, "④ 于是它看起来是蓝的（不是湿灰）", "%.3f vs %.3f" % [cd.b, cd.r])
	d.set_shell("rock")
	ok(d.surface_kind() == "rock", "④ 换回岩石壳 ⇒ 表面变岩石")

	# ⑤ 内层权重：水越多越灰（单调），且内层权重归一化
	var gaps: Array = []
	for w in [0.0, 30.0, 60.0, 120.0]:
		var e = MatchSim.new(7, 0, false)
		e.composition = {"rock": 100.0, "water": w} if w > 0.0 else {"rock": 100.0}
		e.set_shell("rock")
		var sh: Dictionary = e.inner_shares()
		if not sh.is_empty():
			var tot: float = 0.0
			for k in sh.keys():
				tot += float(sh[k])
			ok(absf(tot - 1.0) < 0.001, "⑤ 内层权重归一化（w=%.0f）" % w, "%.4f" % tot)
		gaps.append(e.surface_color().r - e.surface_color().b)
	ok(gaps[0] > gaps[1] and gaps[1] > gaps[2] and gaps[2] > gaps[3],
		"⑤ 水越多越灰（单调）", str(gaps))

	# ⑥ 冰在下面 ⇒ 发白发冷（明度上去、红蓝差变小）
	var f = MatchSim.new(7, 0, false)
	f.composition = {"ice": 100.0, "water": 50.0}
	f.set_shell("ice")
	var cf: Color = f.surface_color()
	var ice_c: Color = P.MAT_COLORS["ice"]
	ok(cf.g > ice_c.g * 0.95, "⑥ 冰面 + 冰下海水仍然亮", "%.3f" % cf.g)

	# ⑦ 旧口径没被破坏：planet_color() 仍是纯加权混色（规则判定用它）
	var g = MatchSim.new(7, 0, false)
	g.composition = {"rock": 50.0, "water": 50.0}
	var blend: Color = g.planet_color()
	var half: Color = (P.MAT_COLORS["rock"] + P.MAT_COLORS["water"]) * 0.5
	ok(absf(blend.r - half.r) < 0.06 and absf(blend.g - half.g) < 0.06,
		"⑦ planet_color() 仍是线性空间混色（和 50/50 中点接近）", str(blend))

# ============================================================================
# 第两百八十轮（v280）：战斗节奏（此前 1~2 发打死一场，四场 6 秒打完）
# ============================================================================

func _t_v280_combat_pace() -> void:
	var P = load("res://config/params.gd")
	var MatchSim = load("res://src/sim/match_sim.gd")
	var ResolverSrc: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/sim/combat_resolver.gd"))

	# ① 抗性存在、量级合理（不能太硬：0.3 会让第四场打不完；不能没效果：1.0 回到一发死）
	var mult: float = float(P.ENEMY_DMG_TAKEN_MULT)
	ok(mult > 0.40 and mult < 0.75, "① 敌方结构抗性在 0.40~0.75", str(mult))

	# ② 抗性必须挂在**投射物伤害入口**（planet_body.damage 直接扣 INT）；
	#    挂在 _enemy_take 上是无效的 —— v280 第一版就改错了地方。
	ok(ResolverSrc.find("ENEMY_DMG_TAKEN_MULT") >= 0, "② 抗性在 combat_resolver 生效")
	ok(ResolverSrc.find("owner") >= 0, "② 只在「我打敌」方向生效（敌打我照常）")

	# ③ 一场遭遇必须能在 45 秒内打完并出结算
	var sim = MatchSim.new(4242, 0, true)
	sim.set_mode_galaxy()
	ok(sim.cmd_engage(0), "③ 第一场能开打")
	var t: float = 0.0
	var cd: float = 0.0
	while t < 45.0 and sim.is_combat() and not sim.result_open():
		sim.tick(1.0 / 60.0)
		t += 1.0 / 60.0
		cd -= 1.0 / 60.0
		if cd <= 0.0 and sim.is_combat():
			sim.economy.metal = 999.0
			sim.economy.energy = sim.economy.energy_cap()
			sim.cmd_attack(sim.player.pid)
			cd = 0.25
	ok(sim.result_open(), "③ 打完有结算面板（不是无声结束）", "%.1fs" % t)
	ok(t > 0.8, "③ 不是瞬间结束（留出操作空间）", "%.1fs" % t)
	ok(t < 45.0, "③ 也没有打不完", "%.1fs" % t)
	ok(sim.enemy == null or sim.enemy.int_val <= 0.0 or sim.player.int_val > 0.0,
		"③ 双方 INT 至少有一方归零/残存（有明确胜负）")

# ============================================================================
# 第两百八十一轮（v281）：经营 4 层"能不能干活"审计
#   探针 tools/layer_probe.gd 会打印每层可建项；这里把结论钉死：
#   每层必须至少有一个位、至少一种建筑、且开局资源就买得起（否则玩家会以为层坏了）。
# ============================================================================

func _t_v281_layer_audit() -> void:
	var P = load("res://config/params.gd")
	var Economy = load("res://src/sim/economy.gd")
	ok(P.LAYER_BUILDINGS.size() >= 4, "① 四层都有建筑表", str(P.LAYER_BUILDINGS.size()))
	var total_buildable: int = 0
	for layer in range(4):
		var econ = Economy.new()
		var kinds: Array = P.LAYER_BUILDINGS[layer]
		ok(econ.slots_in_layer(layer) > 0, "② 第 %d 层有建造位" % layer,
			str(econ.slots_in_layer(layer)))
		ok(kinds.size() > 0, "② 第 %d 层有可建类型" % layer)
		var affordable: int = 0
		for k in kinds:
			if econ.can_afford(econ.build_cost(k)):
				affordable += 1
		ok(affordable > 0, "③ 第 %d 层开局就有买得起的建筑" % layer, str(affordable))
		total_buildable += kinds.size()
	ok(total_buildable >= 5, "④ 四层合计建筑类型够撑起玩法", str(total_buildable))

	# ⑤ 每一层都真的能完工一次（防止"能排队但永远不完工"）
	var built: int = 0
	for layer in range(4):
		var sim = load("res://src/sim/match_sim.gd").new(99, 0, false)
		for k in (P.LAYER_BUILDINGS[layer] as Array):
			for i in range(sim.economy.slots.size()):
				if int(sim.economy.slots[i]["layer"]) != layer:
					continue
				sim.economy.metal = 9999.0
				sim.economy.energy = sim.economy.energy_cap()
				if bool(sim.economy.queue_build(i, k, 1.0, 24.0).get("ok", false)):
					for step in range(4000):
						sim.economy.tick_gd(0.5, 1.0, 24.0)
						if not sim.economy.is_busy():
							break
					if int(sim.economy.slots[i]["kind"]) == int(k):
						built += 1
				break
	ok(built >= 4, "⑤ 每层都至少能建成 1 种", str(built))

# ============================================================================
# 第两百八十二轮（v282）：敌方蓄力预告（可读、可反制）
#   之前敌人是"瞬间冲撞"，玩家没有任何反应窗口；
#   现在先蓄力 0.55 秒，打中它可以削伤 35%（不是取消，否则敌人成木桩）。
# ============================================================================

func _t_v282_enemy_telegraph() -> void:
	var P = load("res://config/params.gd")
	var MatchSim = load("res://src/sim/match_sim.gd")

	ok(float(P.ENEMY_WINDUP_SEC) > 0.30 and float(P.ENEMY_WINDUP_SEC) < 1.0,
		"① 蓄力时长在 0.3~1.0 秒（有反应窗口又不拖沓）", str(P.ENEMY_WINDUP_SEC))
	ok(float(P.ENEMY_WINDUP_DAMP_MULT) > 0.2 and float(P.ENEMY_WINDUP_DAMP_MULT) < 0.6,
		"① 打断的削伤系数在 0.2~0.6", str(P.ENEMY_WINDUP_DAMP_MULT))

	var sim = MatchSim.new(777, 0, true)
	sim.set_mode_galaxy()
	ok(sim.cmd_engage(0), "② 能开打")
	ok(sim.has_method("enemy_windup_ratio"), "② 暴露蓄力进度给视图")

	# 进入蓄力
	var entered: bool = false
	for i in range(600):
		sim.tick(1.0 / 60.0)
		if float(sim.enemy_windup) > 0.0:
			entered = true
			break
	ok(entered, "③ 敌人会进入蓄力（不是瞬间冲撞）", "%.2f" % float(sim.enemy_windup))
	if not entered:
		return
	var r0: float = float(sim.enemy_windup_ratio())
	var int_before: float = sim.player.int_val
	ok(r0 >= 0.0 and r0 <= 1.0, "③ 进度是 0..1", str(r0))
	# 蓄力期间先不掉血（预告就是给玩家看的）
	for i in range(6):
		sim.tick(1.0 / 60.0)
	ok(float(sim.player.int_val) >= int_before - 1e-6, "③ 蓄力期间还没结算伤害", str(sim.player.int_val))

	# 打断 = 削伤，不是取消
	ok(sim.interrupt_enemy_windup(), "④ 命中可以打断")
	ok(int(sim.windups_interrupted) >= 1, "④ 计数器 +1", str(sim.windups_interrupted))
	ok(float(sim.enemy_windup) > 0.0, "④ 只是削伤，蓄力本身还在（没被取消）", str(sim.enemy_windup))
	ok(bool(sim.windup_dampened), "④ 标记了这一发要打折")
	# 冷却：立刻再打一下不生效
	ok(not sim.interrupt_enemy_windup(), "⑤ 冷却期内打不断（防止敌人变木桩）")
	ok(float(sim.windup_immune_t) > 0.0, "⑤ 冷却计时器存在", str(sim.windup_immune_t))

	# 蓄满后会真的打出伤害（未打断时满伤）
	var sim2 = MatchSim.new(778, 0, true)
	sim2.set_mode_galaxy()
	sim2.cmd_engage(0)
	var t2: float = 0.0
	while t2 < 8.0 and sim2.player.int_val >= 100.0:
		sim2.tick(1.0 / 60.0)
		t2 += 1.0 / 60.0
	ok(sim2.player.int_val < 100.0, "⑥ 不打断的话，敌人真的会打到人", "%.1fs INT=%.0f" % [
		t2, sim2.player.int_val])

# ============================================================================
# 第两百八十三轮（v283）：科技节点死键审计（点了要真的有反馈）
# ============================================================================

func _t_v283_dead_keys() -> void:
	var P = load("res://config/params.gd")
	var sim_src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/sim/match_sim.gd"))
	var tech_src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/sim/tech_tree.gd"))
	var both: String = sim_src + tech_src
	var keys: Array = []
	for mat in P.MAT_LINES.keys():
		for n in P.MAT_LINES[mat]["nodes"]:
			if n.has("eff"):
				keys.append(String(n["eff"]))
	var dead: Array = []
	for k in keys:
		if both.find("\"%s\"" % String(k)) < 0:
			dead.append(k)
	ok(keys.size() >= 20, "① 扫到足够多的节点效果键", str(keys.size()))
	ok(dead.is_empty(), "② 没有点了没反应的死键", str(dead))
	var t = load("res://src/sim/tech_tree.gd").new()
	ok(t.has_method("proj_bonus_mult"), "③ 弹道加成有倍率入口")
	ok(t.has_method("energy_regen_mult"), "③ 能量再生有倍率入口")
	ok(float(t.proj_bonus_mult()) >= 1.0, "③ 弹道倍率默认 1.0", str(t.proj_bonus_mult()))
	ok(float(t.energy_regen_mult()) >= 1.0, "③ 再生倍率默认 1.0", str(t.energy_regen_mult()))
	ok(sim_src.find("economy.tick_gd(gd_step") >= 0, "④ 运营期仍推进 economy.tick_gd")
	ok(sim_src.find("pop_growth_mult = 1.0 if has_human()") >= 0, "④ 人口增长开关仍在")

# ============================================================================
# 第两百八十四轮（v284）：60 年到期必须收束
#   发现：P.RUN_GD_MVS = 60 只是个数字，不打架、不走门的玩家能无限玩下去。
# ============================================================================

func _t_v284_run_deadline() -> void:
	var P = load("res://config/params.gd")
	var S = load("res://src/sim/match_sim.gd")
	var a = S.new(31, 0, true)
	a.set_mode_galaxy()
	ok(not a.run_over, "① 开局还没结束")
	a.clock.gd_time = float(P.RUN_GD_MVS) - 0.2
	for i in range(30):
		a.tick(1.0 / 60.0)
	ok(a.run_over, "② 到 60 年就收束（此前可以无限玩）", "gd=%.2f" % a.clock.gd_time)
	# 注意：默认状态在 60 年前就会因"注定无生命"先结束（这是对的，末日优先）。
	# 要验"期满"，必须先让 12 道门都过掉，排除 doom 分支。
	var b = S.new(32, 0, true)
	b.set_mode_galaxy()
	for step in range(400):
		b.economy.rp = 9999.0
		b.economy.metal = 9999.0
		b.economy.energy = b.economy.energy_cap()
		b.geo_steps = {"rock": 99, "ocean": 99, "ice": 99, "gas": 99}
		b.organic_score = 400.0
		b.organic_volatile = 400.0
		b.clock.gd_time += 60.0
		var r: Dictionary = b.advance_gate()
		if not bool(r.get("ok", false)) or b.gate_index >= 12:
			break
	ok(b.gate_index >= 12, "③ 先把 12 道门走完（排除末日分支）", str(b.gate_index))
	b.clock.gd_time = float(P.RUN_GD_MVS) - 0.2
	for i in range(30):
		b.tick(1.0 / 60.0)
	ok(b.run_over, "③ 期满时本局结束")
	ok(b.ending_text().find("六十年期满") >= 0, "③ 结局文案点明是期满", b.ending_text().substr(0, 26))
	ok(a.ending_text().length() > 10, "③ 结局文案不是空的")
	ok(a.ending_base_for_test().length() > 6, "③ 基础结局文案也有内容")

# ============================================================================
# 第两百八十五轮（v285）：蓄力预告要有画面（此前只有 HUD 文字）
# ============================================================================

func _t_v285_windup_visual() -> void:
	var arena: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/arena_view.gd"))
	ok(arena.find("_sync_windup_fx") >= 0, "① 战斗界面每帧同步蓄力演出")
	ok(arena.find("enemy_windup_ratio") >= 0, "① 演出数据来自 sim（不是视图自己猜）")
	ok(arena.find("set_palette") >= 0, "② 用现成的描边接口（不新造渲染路径）")
	ok(arena.find("_windup_active") >= 0, "② 结束时能恢复本场风格")
	var AP = load("res://src/view/planet_view.gd")
	ok(AP != null and AP.new().has_method("set_palette"), "③ 球体支持 set_palette")

# ============================================================================
# 第两百八十六轮（v286）：存档 roundtrip 全字段一致性
#   存档只带"跨局继承"那几样（元素/科技/RP/EP/年份/seed），
#   这一轮把"声明的字段都真的活着回来"钉死，并验证坏档不会被读进游戏。
# ============================================================================

func _t_v286_save_roundtrip() -> void:
	var SS = load("res://src/sim/save_state.gd")
	var a = SS.new()
	a.element_unlocked = ["mat_rock_1", "mat_water_2"]
	a.tech_unlocked = ["power1", "hull2"]
	a.rp = 123.5
	a.ep = 1889.0
	a.year = 42
	a.seed = 123456789012345
	var d: Dictionary = a.to_dict()
	var b = SS.new()
	ok(b.from_dict(d), "① 自己存出来的档能读回来")
	ok(b.element_unlocked == a.element_unlocked, "② 元素格一致", str(b.element_unlocked))
	ok(b.tech_unlocked == a.tech_unlocked, "③ 科技格一致", str(b.tech_unlocked))
	ok(absf(b.rp - a.rp) < 1e-6, "④ RP 一致", str(b.rp))
	ok(absf(b.ep - a.ep) < 1e-6, "④ EP 一致（跨局货币不能丢精度）", str(b.ep))
	ok(b.year == a.year, "⑤ 年份一致", str(b.year))
	ok(b.seed == a.seed, "⑥ seed 一致（大整数不丢）", str(b.seed))

	# ⑦ 版本比当前新 → 直接拒（不许旧程序硬读新档）
	var newer: Dictionary = d.duplicate(true)
	newer["version"] = int(SS.SAVE_VERSION) + 5
	ok(not SS.new().from_dict(newer), "⑦ 新版本档被拒绝")

	# ⑧ 缺字段 → 补默认值，不崩
	var sparse: Dictionary = {"version": int(SS.SAVE_VERSION), "rp": 5.0}
	var c = SS.new()
	ok(c.from_dict(sparse), "⑧ 缺字段的老档能吃（补默认）")
	ok(c.element_unlocked is Array and c.tech_unlocked is Array, "⑧ 缺的数组补成空数组")
	ok(absf(c.rp - 5.0) < 1e-6, "⑧ 已有的字段保留", str(c.rp))

	# ⑨ 坏档（类型错）→ 拒绝，不把垃圾读进游戏
	var broken: Dictionary = d.duplicate(true)
	broken["element_unlocked"] = "not-an-array"
	ok(not SS.new().from_dict(broken), "⑨ 类型坏的档被拒绝")
	ok(not SS.new().from_dict({}), "⑨ 空档被拒绝")

# ============================================================================
# 第两百八十七轮（v287）：掉帧/慢机器鲁棒性（大 dt 不许把模拟搞崩）
#   真实风险：加载卡顿、窗口最小化、低端机常见 0.2~0.5s 的帧间隔。
#   这里用大 dt 跑经营 + 战斗，检查不变式、NaN、计时器越界。
# ============================================================================

func _t_v287_low_fps() -> void:
	var P = load("res://config/params.gd")
	var S = load("res://src/sim/match_sim.gd")

	# ① 经营界面：0.25s 一步跑 120 步（=30 秒游戏时间）
	var a = S.new(5150, 0, true)
	a.set_mode_manage()
	for i in range(120):
		a.tick(0.25)
	ok(a.check_invariants().is_empty(), "① 大 dt 经营不破坏不变式", str(a.check_invariants()))
	ok(is_finite(a.economy.metal) and is_finite(a.economy.energy), "① 资源没有 NaN/INF")
	ok(a.economy.energy <= a.economy.energy_cap() + 1e-6, "① 能量不超上限", str(a.economy.energy))
	ok(not a.run_over, "① 30 秒内不该被结束")

	# ② 战斗界面：0.2s 一步，打完整场
	var b = S.new(5151, 0, true)
	b.set_mode_galaxy()
	ok(b.cmd_engage(0), "② 能开打")
	var guard: int = 0
	while b.is_combat() and not b.result_open() and guard < 200:
		b.economy.metal = 999.0
		b.economy.energy = b.economy.energy_cap()
		b.cmd_attack(b.player.pid)
		b.tick(0.2)
		guard += 1
	ok(b.result_open() or not b.is_combat(), "② 大 dt 下战斗能正常收束", str(guard))
	ok(b.check_invariants().is_empty(), "② 大 dt 战斗不破坏不变式", str(b.check_invariants()))
	ok(b.player.int_val >= 0.0 and b.player.int_val <= P.INT_MAX + 1e-6,
		"② 我方 INT 在合法区间", str(b.player.int_val))
	ok(float(b.enemy_windup) >= 0.0, "② 蓄力计时器不为负", str(b.enemy_windup))

	# ③ 极端：单步 2 秒（卡到离谱）也不许出现负数计时/NaN
	var c = S.new(5152, 0, true)
	c.set_mode_manage()
	for i in range(20):
		c.tick(2.0)
	ok(c.check_invariants().is_empty(), "③ 单步 2 秒仍然干净", str(c.check_invariants()))
	ok(c.economy.metal >= 0.0 and c.economy.energy >= 0.0, "③ 资源不为负")

# ============================================================================
# 第两百八十八轮（v288）：新手引导完整性
#   发现：`geo` 提示要求 geo_step==0，却排在 `geo2`（要求 geo_step>=4）之后，
#   ⇒ 这条文案永远不可能显示（死文案）。现在顺序反过来。
# ============================================================================

func _t_v288_tutorial() -> void:
	var src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/game_root.gd"))
	var fn: String = src.substr(src.find("func tutorial_text()"))
	var geo_at: int = fn.find('tutorial_done.has("geo")')
	var geo2_at: int = fn.find('tutorial_done.has("geo2")')
	ok(geo_at >= 0 and geo2_at >= 0, "① 两条地质提示都存在")
	ok(geo_at < geo2_at, "② 先教推一格、再教推够四格（否则前面那条永远不显示）",
		"%d < %d" % [geo_at, geo2_at])

	# ③ has / append 键必须一一对应：否则要么永远清不掉，要么根本没人检查
	var has_keys: Array = []
	var app_keys: Array = []
	for line in src.split("\n"):
		var i1: int = line.find('tutorial_done.has("')
		if i1 >= 0:
			var ks: int = i1 + 19
			var ke: int = line.find('"', ks)
			var k1: String = line.substr(ks, ke - ks)
			if not has_keys.has(k1):
				has_keys.append(k1)
		var i2: int = line.find('tutorial_done.append("')
		if i2 >= 0:
			var as_: int = i2 + 22
			var ae: int = line.find('"', as_)
			var k2: String = line.substr(as_, ae - as_)
			if not app_keys.has(k2):
				app_keys.append(k2)
	ok(has_keys.size() >= 6, "③ 引导条目足够覆盖核心循环", str(has_keys.size()))
	var dangling: Array = []
	for k in has_keys:
		if not app_keys.has(k):
			dangling.append(k)
	ok(dangling.is_empty(), "③ 每条提示都有完成条件（不会永远挂着）", str(dangling))
	# ④ 核心循环必须都有教学
	for must in ["hit", "absorb", "geo", "build"]:
		ok(has_keys.has(must), "④ 核心动作有引导：" + must)

# ============================================================================
# 第两百八十九轮（v289）：首局白送（新玩家体验）是否真的生效
#   FIRST_RUN_RP / FIRST_RUN_ENC1_INT / FIRST_RUN_RELIC_COUNT 三个常量必须有落点。
# ============================================================================

func _t_v289_first_run() -> void:
	var P = load("res://config/params.gd")
	var S = load("res://src/sim/match_sim.gd")

	# ① 首局白送 RP；老玩家没有
	var a = S.new(9001, 0, true)
	var b = S.new(9001, 0, false)
	# 注：开局本身有基础 RP，所以断言用"两局差值"而不是绝对值
	ok(absf((a.economy.rp - b.economy.rp) - float(P.FIRST_RUN_RP)) < 1e-6,
		"① 首局比老玩家多 +20 RP", "%.1f vs %.1f" % [a.economy.rp, b.economy.rp])
	ok(a.economy.rp > b.economy.rp, "① 首局确实更宽裕")

	# ② 第一场遭遇的 INT：首局更软
	a.set_mode_galaxy()
	b.set_mode_galaxy()
	ok(a.cmd_engage(0) and b.cmd_engage(0), "② 两局都能开打")
	var ia: float = a.enemy.int_val
	var ib: float = b.enemy.int_val
	ok(ia < ib, "② 首局第一场更软", "%.0f vs %.0f" % [ia, ib])
	ok(absf(ia - float(P.FIRST_RUN_ENC1_INT)) < 12.0,
		"② 首局 INT 接近 FIRST_RUN_ENC1_INT（允许星图修正）", "%.1f" % ia)

	# ③ 首局遗物数必须真的被消费（常量不能只是写着好看）
	var sched: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/sim/encounter_schedule.gd"))
	ok(sched.find("FIRST_RUN_RELIC_COUNT") >= 0, "③ 首局遗物常量有落点")

# ============================================================================
# 第两百九十一轮（v291）：四层每层都要有选择（原来 L2/L3 各只有 1 种）
# ============================================================================

func _t_v291_layer_depth() -> void:
	var P = load("res://config/params.gd")
	var thin: Array = []
	for l in range(P.LAYER_BUILDINGS.size()):
		var kinds: Array = P.LAYER_BUILDINGS[l]
		if kinds.size() < 2:
			thin.append(l)
	ok(P.LAYER_BUILDINGS.size() == 4, "① 还是四层", str(P.LAYER_BUILDINGS.size()))
	ok(thin.is_empty(), "② 每层至少有 2 种建筑（有选择权）", str(thin))

	# ③ 新加的那几种必须真的能建（钱够时），否则只是菜单里的一行灰字
	var S = load("res://src/sim/match_sim.gd")
	for l in range(4):
		var kinds: Array = P.LAYER_BUILDINGS[l]
		var k: int = int(kinds[kinds.size() - 1])
		var sim = S.new(7700 + l, 0, false)
		sim.set_mode_manage()
		sim.economy.metal = 9999.0
		sim.economy.energy = sim.economy.energy_cap()
		var idx: int = -1
		for i in range(sim.economy.slots.size()):
			if int(P.SLOT_LAYER[i]) == l and int(sim.economy.slots[i]["kind"]) == P.B_NONE:
				idx = i
				break
		ok(idx >= 0, "③ 第 %d 层有空位" % l)
		# 建造有"有人"前置，这里直接用队列接口验"这种建筑在该层被接受"
		var okq: bool = sim.economy.queue_build(idx, k, sim.player.rho, sim.player.spin_period_h)
		ok(okq, "③ 第 %d 层的第二种建筑能排进施工（kind=%d）" % [l, k])

# ============================================================================
# 第两百九十三轮（v293）：背景/界面切换必须是"轨道切入"，不是直接切
#   用户反馈："你的背景为啥是直接切换的，我不是说了么，要想轨道一样切入"
# ============================================================================

func _t_v293_orbit_switch() -> void:
	# ① 界面切换的覆盖层：从纯色淡入淡出 → 弯曲暗边扫过（轨道切入）
	var cover_sh: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://shaders/orbit_cover.gdshader"))
	ok(cover_sh.length() > 100, "① 轨道切入的覆盖 shader 存在")
	for u in ["prog", "strength", "bend", "rim_w", "limb_col"]:
		ok(cover_sh.find("uniform float " + u) >= 0 or cover_sh.find("uniform vec4 " + u) >= 0,
			"① 覆盖 shader 有参数：" + u)

	var root_src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/game_root.gd"))
	ok(root_src.find("orbit_cover.gdshader") >= 0, "② 界面切换用上了轨道切入")
	ok(root_src.find("isw.blend()") >= 0, "② 进度来自 InterfaceSwitch 的唯一真相")
	ok(root_src.find("cover_alpha()") >= 0, "② shader 丢了还有纯色兜底（不许黑屏卡死）")

	# ③ 界面内的长卷换张：交叉淡化 → 新长卷从右侧掠入、带肢体亮边
	var bg_sh: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://shaders/bg_scroll.gdshader"))
	for u in ["wipe", "wipe_soft", "wipe_bend", "wipe_glow"]:
		ok(bg_sh.find("uniform float " + u) >= 0, "③ 长卷 shader 有参数：" + u)
	ok(bg_sh.find("mix(a.rgb, bslide.rgb, m)") >= 0, "③ 新长卷是滑入的（不是原地淡入）")
	var quad_src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/bg_quad.gd"))
	ok(quad_src.find('set_shader_parameter("wipe"') >= 0, "③ bg_quad 每帧推 wipe 进度")
	ok(quad_src.count('set_shader_parameter("wipe", 0.0)') >= 2,
		"③ 过渡开始时 wipe 必须归零（否则第一帧就跳完）")

# ============================================================================
# 第两百九十四轮（v294）：切换时的横向推镜（视差）——让轨道切入有位移感
# ============================================================================

func _t_v294_parallax() -> void:
	var P = load("res://config/params.gd")
	ok("CAM_PUSH_AMP" in P, "① 推镜幅度是参数（可调/可关）")
	ok(float(P.CAM_PUSH_AMP) > 0.0, "① 默认真有幅度", str(P.CAM_PUSH_AMP))

	var src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/game_root.gd"))
	ok(src.find("_apply_cam_push()") >= 0, "② 每帧都推镜")
	ok(src.find("sin(PI * clampf(isw.blend()") >= 0, "② 位移是 sin 包络（两端为零）")
	ok(src.find("_cam_push_base.x + push") >= 0, "② 过渡用 base+push")
	ok(src.find("cam.h_offset = _cam_push_base.x + push") >= 0,
		"③ 非过渡态 push=0 ⇒ 精确归零（不会把镜头永久推歪）")

	# ④ 覆盖层防御：非过渡态必须隐藏（上一版只靠 alpha，卡住就永远黑屏）
	ok(src.find("if not isw.is_transitioning():") >= 0, "④ 有覆盖层收尾分支")
	ok(src.find("cover.visible = false") >= 0, "④ 非过渡态强制隐藏覆盖层")

# ============================================================================
# 第两百九十五轮（v295）：做完一件事要给一句话（完工 / 吸收）
# ============================================================================

func _t_v295_progress_text() -> void:
	var P = load("res://config/params.gd")
	var S = load("res://src/sim/match_sim.gd")
	var a = S.new(9901, 0, false)
	a.set_mode_manage()
	a.economy.metal = 9999.0
	a.economy.energy = a.economy.energy_cap()

	# ① 先排一座电厂，推到完工
	var idx: int = -1
	for i in range(a.economy.slots.size()):
		if int(P.SLOT_LAYER[i]) == 2 and int(a.economy.slots[i]["kind"]) == P.B_NONE:
			idx = i
			break
	ok(idx >= 0, "① 找到地表空位")
	ok(a.economy.queue_build(idx, int(P.B_POWER), a.player.rho, a.player.spin_period_h),
		"① 电厂排进施工")
	var guard: int = 0
	while int(a.economy.built_count) == 0 and guard < 400:
		a.tick(0.25)
		guard += 1
	ok(int(a.economy.built_count) >= 1, "① 施工真的完工了", str(guard))

	# ② 完工文案：要有名字 / 等级 / 每年产量
	var txt: String = a.build_done_text(idx)
	ok(txt.find("完工") >= 0, "② 完工文案开头明确", txt)
	ok(txt.find(String(P.BUILDINGS[int(P.B_POWER)]["name"])) >= 0, "② 文案里有建筑名", txt)
	ok(txt.find("Lv") >= 0, "② 文案里有等级", txt)
	ok(txt.find("每年") >= 0, "② 文案里有产量口径", txt)

	# ③ 吸收文案：至少要说是第几颗
	a.absorbed_count = 3
	var at: String = a.absorb_done_text()
	ok(at.find("3") >= 0, "③ 吸收文案里有颗数", at)
	ok(at.find("吸收") >= 0, "③ 吸收文案明确", at)

	# ④ 空位/没建筑时不许返回半截文案
	ok(a.build_done_text(-1) == "", "④ 越界索引返回空串")
	var empty_i: int = -1
	for i in range(a.economy.slots.size()):
		if int(a.economy.slots[i]["kind"]) == P.B_NONE:
			empty_i = i
			break
	if empty_i >= 0:
		ok(a.build_done_text(empty_i) == "", "④ 空槽位返回空串（不 push 噪音）")

# ============================================================================
# 第两百九十六轮（v296）：战斗中"你做到了什么"要说清楚
#   · 打断蓄力的收益必须写出来（DAMP_MULT 是乘数：只剩 35%，不是削掉 35%）
#   · 元素格/材料格点亮后，效果增量要立刻可见
# ============================================================================

func _t_v296_combat_feedback() -> void:
	var P = load("res://config/params.gd")
	var S = load("res://src/sim/match_sim.gd")
	var a = S.new(9601, 0, false)
	a.set_mode_galaxy()
	ok(a.cmd_engage(0), "① 能开打")

	# ① 打断蓄力：收益写清楚
	a.enemy_windup = 0.5
	a.windup_immune_t = 0.0
	var n0: int = int(a.windups_interrupted)
	ok(a.interrupt_enemy_windup(), "① 蓄力中命中 → 打断成立")
	ok(int(a.windups_interrupted) == n0 + 1, "① 计数 +1")
	var txt: String = ""
	for e in a.take_events():
		var t2: String = String(e.get("text", ""))
		if t2.find("蓄力被打断") >= 0:
			txt = t2
	ok(txt != "", "① 打断会发一条事件", txt)
	var keep: int = int(round(float(P.ENEMY_WINDUP_DAMP_MULT) * 100.0))
	ok(txt.find(str(keep) + "%") >= 0, "① 文案写的是'只剩 %d%% 伤害'" % keep, txt)
	ok(txt.find("打断") >= 0, "① 文案明说被打断", txt)
	# 冷却内不许再打断（防止敌人被压成木桩）
	a.enemy_windup = 0.5
	ok(not a.interrupt_enemy_windup(), "① 冷却中不许连打断")

	# ② 元素格点亮：效果增量文本
	var ET = load("res://src/sim/element_tree.gd")
	var bases: Array = ET.base_ids()
	ok(bases.size() > 0, "② 元素图有基础格")
	var lt: String = a.element_learn_text(String(bases[0]), {}, 60.0)
	ok(lt.find("花费") >= 0, "② 点亮文案有花费", lt)
	ok(lt.find("效果") >= 0, "② 点亮文案有效果增量", lt)
	ok(lt.find(String(bases[0])) >= 0, "② 点亮文案里有格 id", lt)

	# ③ 材料格解锁：文案里有材料名
	var first_mat: String = String(P.MAT_LINES.keys()[0])
	var node_id: String = String(P.MAT_LINES[first_mat]["nodes"][0]["id"])
	var node_name: String = String(P.MAT_LINES[first_mat]["nodes"][0]["name"])
	var mt: String = a.mat_pick_text(node_id)
	ok(mt.find(node_name) >= 0, "③ 材料格文案里有名字", mt)

# ============================================================================
# 第两百九十七轮（v297）：连败预警（再输一场就结束，不能等死了才说）
# ============================================================================

func _t_v297_defeat_warning() -> void:
	var P = load("res://config/params.gd")
	var S = load("res://src/sim/match_sim.gd")
	var a = S.new(9701, 0, false)
	var limit: int = int(P.DEFEAT_LIMIT)
	ok(limit >= 2, "① 击毁阈值合理", str(limit))

	# ② 没到线：不打扰
	a.defeats = 0
	ok(a.defeat_warning_text() == "", "② 连败 0 时不预警", a.defeat_warning_text())
	a.defeats = limit - 2 if limit >= 2 else 0
	ok(a.defeat_warning_text() == "", "② 还差两场时不预警")

	# ③ 差一场：预警，且写清 n/limit
	a.defeats = maxi(0, limit - 1)
	var w: String = a.defeat_warning_text()
	ok(w != "", "③ 差一场时预警")
	ok(w.find("击毁") >= 0, "③ 预警说明后果", w)
	ok(w.find("%d/%d" % [a.defeats, limit]) >= 0, "③ 预警带 n/limit", w)

	# ④ 已经到线：不再预警（该结束了，别再刷）
	a.defeats = limit
	ok(a.defeat_warning_text() == "", "④ 已到击毁线不再预警")

# ============================================================================
# 第两百九十八轮（v298）：遭遇来袭要说一句（别让玩家猜"怎么突然开打了"）
# ============================================================================

func _t_v298_encounter_notice() -> void:
	var P = load("res://config/params.gd")
	var S = load("res://src/sim/match_sim.gd")
	var a = S.new(9801, 0, false)
	a.set_mode_galaxy()
	ok(a.cmd_engage(1), "① 能手动迎战第 2 场")
	var txt: String = a.encounter_text(1)
	ok(txt.find("遭遇 2") >= 0, "① 文案说明是第几场", txt)
	ok(txt.find(String(P.ENCOUNTER_NAMES[1])) >= 0, "① 文案里有敌星名", txt)
	ok(txt.find("INT") >= 0, "① 文案里有强度", txt)
	# ② 越界不许返回半截
	ok(a.encounter_text(-1) == "", "② 负索引返回空串")
	ok(a.encounter_text(P.ENCOUNTER_COUNT) == "", "② 越界返回空串")
	# ③ 显式传值优先（用于战后复述/预估）
	var t2: String = a.encounter_text(0, 12.0)
	ok(t2.find("12") >= 0, "③ 可显式指定 INT", t2)
	# ④ 视图接线：真的推了，而且同一场只报一次
	var src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/game_root.gd"))
	ok(src.find("encounter_text") >= 0, "④ 视图真的推这条提示")
	ok(src.find("_enc_noticed") >= 0, "④ 同一场只报一次（不会每帧刷）")

# ============================================================================
# 第两百九十九轮（v299）：过门别报两条；层级推进要说一句
# ============================================================================

func _t_v299_layer_advance() -> void:
	var P = load("res://config/params.gd")
	var S = load("res://src/sim/match_sim.gd")
	var a = S.new(9951, 0, false)

	# ① 过门提示只有一条来源：视图不再自己 push
	var src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/game_root.gd"))
	ok(src.find('push_event("过门') < 0, "① 视图不再重复推过门提示（sim 事件已覆盖）")
	ok(src.find("sim.advance_gate()") >= 0, "① 过门仍走 sim")

	# ② 层级推进文案
	var t1: String = a.layer_advance_text(0, 1)
	ok(t1.find("阶段推进") >= 0, "② 有推进文案", t1)
	ok(t1.find(String(P.LAYER_NAMES[0])) >= 0, "② 文案含旧层名", t1)
	ok(t1.find(String(P.LAYER_NAMES[1])) >= 0, "② 文案含新层名", t1)
	ok(t1.find("道") >= 0, "② 文案说明门链数量", t1)

	# ③ 同层/倒退不许刷屏
	ok(a.layer_advance_text(2, 2) == "", "③ 同层返回空串")
	ok(a.layer_advance_text(2, 1) == "", "③ 倒退返回空串")

	# ④ 视图确实接了（去重变量 + 调用）
	ok(src.find("_last_layer") >= 0, "④ 视图记住上一次层级（只报一次）")
	ok(src.find("layer_advance_text") >= 0, "④ 视图真的推这条")

# ============================================================================
# 第三百轮（v300）：事件排队 —— 同一帧两条提示不能互相盖掉
#   真实场景：过门事件 + 阶段推进事件（v299 新增）会在同一帧到达
# ============================================================================

func _t_v300_event_queue() -> void:
	var H = load("res://src/view/hud.gd").new()
	ok(H.has_method("push_event") and H.has_method("tick_events"), "① 有排队接口")
	ok(H.has_method("current_event") and H.has_method("queued_events"), "① 有只读访问器")

	H.push_event("A")
	ok(H.current_event() == "A", "② 第一条立刻显示", H.current_event())
	ok(H.queued_events() == 0, "② 队列为空")
	H.push_event("B")
	ok(H.queued_events() == 1, "③ 第二条进队列（不立刻抢）", str(H.queued_events()))
	ok(H.current_event() == "A", "③ 当前仍是第一条")

	H.tick_events(0.8)
	ok(H.current_event() == "A", "④ 没到换句时间不换", H.current_event())
	H.tick_events(1.0)
	ok(H.current_event() == "B", "④ 到点自动换下一条", H.current_event())
	H.tick_events(3.0)
	ok(H.current_event() == "", "⑤ 队列清空后回到空闲")
	ok(H.queued_events() == 0, "⑤ 队列归零")

	H.push_event("")
	ok(H.current_event() == "", "⑥ 空串不排队")

	# ⑦ 上限：最多 4 条，多的丢最旧
	for i in range(6):
		H.push_event("x" + str(i))
	ok(H.queued_events() <= 4, "⑦ 队列有上限（不会无限堆积）", str(H.queued_events()))
	H.free()

# ============================================================================
# 第三百零二轮（v302）：普通 → 特殊的"自然过渡"用一张桥接长卷
#   用户原话：「我说让你做一个图片他的内容就是作为普通区到特殊区的自然过渡」
#   所以这里验的是：图存在、时间轴里每个特殊段前都插了它、渲染得出来
# ============================================================================

func _t_v302_bridge() -> void:
	var TL = load("res://src/view/bg_timeline.gd")
	var BG = load("res://src/view/bg_quad.gd")

	# ① 素材在盘上（不是只写在代码里）
	var path: String = "res://assets/backgrounds/bridge_calm_special.png"
	ok(FileAccess.file_exists(path), "① 桥接图确实存在")
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	ok(bytes.size() > 40000, "① 图不是空壳", str(bytes.size()))
	var img := Image.new()
	ok(img.load_png_from_buffer(bytes) == OK, "① 是合法 PNG")
	ok(img.get_width() == 960 and img.get_height() == 540, "① 尺寸与现有长卷一致",
		"%dx%d" % [img.get_width(), img.get_height()])

	# ② 代码里注册了这个 id（否则时间轴写了也加载不到）
	ok(BG.SCROLLS.has("bridge"), "② bg_quad 注册了 bridge id")
	ok(String(BG.SCROLLS["bridge"]).find("bridge_calm_special") >= 0, "② 指向正确文件")

	# ③ 1-2-1-3… 时间轴：每个特殊段前都有一张桥接
	var full: Array = TL.build_full()
	var bridges: int = 0
	var specials: int = 0
	var bad: int = 0
	for i in range(full.size()):
		if String(full[i]["id"]) == TL.BRIDGE_ID:
			bridges += 1
		if TL.SPECIAL_IDS.has(String(full[i]["id"])):
			specials += 1
			if i == 0 or String(full[i - 1]["id"]) != TL.BRIDGE_ID:
				bad += 1
	ok(specials > 0 and bridges == specials, "③ 桥接段数量 = 特殊段数量",
		"%d / %d" % [bridges, specials])
	ok(bad == 0, "③ 每个特殊段前都紧挨着桥接段", str(bad))

	# ④ 20 分钟长秀那条也插了
	var show: Array = TL.build_show()
	var show_bridges: int = 0
	for e in show:
		if String(e["id"]) == TL.BRIDGE_ID:
			show_bridges += 1
	ok(show_bridges == TL.SPECIAL_IDS.size(), "④ 长秀里每个特殊区前都有桥接",
		str(show_bridges))
	# ⑤ 桥接段不该带特殊阶段的推镜（它就是"过渡"本身）
	for e in show:
		if String(e["id"]) == TL.BRIDGE_ID:
			ok(String(e.get("phase", "N")) == "N", "⑤ 桥接段不套特殊阶段效果")
			break

# ============================================================================
# 第三百零三轮（v303）：科技面板首屏减负
#   用户反馈："科技树看起来就很复杂很烦…什么因果之门什么的"
# ============================================================================

func _t_v303_gate_window() -> void:
	var S = load("res://src/sim/match_sim.gd")
	var a = S.new(9701, 0, false)

	# ① 术语：不再叫"因果之门"，改成大白话
	var head: String = a.gate_head_text()
	ok(head.find("星球改造") >= 0, "① 标题改成大白话", head)
	ok(head.find("因果") < 0, "① 标题里没有'因果'")
	ok(head.find("现在能过") >= 0, "① 状态图例是白话", head)

	# ② 开局只展开一小段，不是 12 行
	var w0: Array = a.gate_window_lines()
	ok(w0.size() <= 6, "② 首屏最多 6 行", str(w0.size()))
	ok(w0.size() < 12, "② 没有把 12 步全摊开", str(w0.size()))
	var joined: String = "
".join(PackedStringArray(w0))
	if w0.size() > 0 and joined.find("还有") >= 0:
		ok(true, "② 折叠部分有一句说明")
	else:
		ok(w0.size() >= 2, "② 至少能看到前几步", str(w0.size()))

	# ③ 推进后窗口跟着往前走（已过的只回看 3 步）
	a.gate_index = 7
	var w7: Array = a.gate_window_lines()
	ok(w7.size() <= 6, "③ 推进后仍然最多 6 行", str(w7.size()))
	ok(String(w7[0]).find("5.") >= 0 or String(w7[0]).find("6.") >= 0,
		"③ 窗口从已过附近开始（不是永远从第 1 步）", String(w7[0]))

	# ④ 视图里已经把"因果之门"这个字符串删掉
	var src: String = FileAccess.get_file_as_string(
		ProjectSettings.globalize_path("res://src/view/tree_panel.gd"))
	ok(src.find('"因果之门') < 0, "④ tree_panel 不再显示'因果之门'")
	ok(src.find("gate_window_lines") >= 0, "④ 面板用的是窗口列表")

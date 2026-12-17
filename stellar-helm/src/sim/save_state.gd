## 存档结构（v255 骨架）：**纯逻辑**，不碰文件、不碰 Node。
##
## 为什么先做结构不做文件：
##   1) 结构（存什么、版本怎么升、坏档怎么兜）是存档的真正难点，且能直接断言；
##   2) 文件 IO（user:// + 原子写 + .bak）等"是否做跨局继承"拍板后再接，避免白写。
##
## 设计依据（skill: save-systems）：
##   - 只存**纯数据**（id 字符串 / 数字），绝不存节点引用或节点路径
##   - 每次存档必带 `version`，加载时先迁移再校验
##   - Godot 的 JSON 会把所有数字读成 float，所以 version/year/seed 一律 `int()` 转换
##   - seed 超过 2^53 会丢精度：这里用 int() 并在注释标明上限
##
## 未来接文件时的收口（照 skill 的原子写法，别直接覆盖原文件）：
##   `path.tmp` 写入 → 关文件 → 旧档改名 `path.bak` → `path.tmp` 改名 `path`
##   加载顺序：path → path.bak → 空档
extends RefCounted

## 当前 schema 版本。加字段/改语义就 +1，并在 `_migrate()` 里补一条单向迁移。
const SAVE_VERSION: int = 1

## 存档字段默认值（缺字段就落在这里，老档不会因为新增字段而崩）
const DEFAULTS: Dictionary = {
	"version": SAVE_VERSION,
	"element_unlocked": [],
	"tech_unlocked": [],
	"rp": 0.0,
	"ep": 0.0,
	"year": 0,
	"seed": 0,
}

var version: int = SAVE_VERSION
var element_unlocked: Array = []
var tech_unlocked: Array = []
var rp: float = 0.0
var ep: float = 0.0
var year: int = 0
var seed: int = 0


## 从"局内状态"抓一份存档数据（调用方传纯数据，别传对象）
static func capture(element_ids: Array, tech_ids: Array, p_rp: float,
		p_ep: float, p_year: int, p_seed: int) -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"element_unlocked": element_ids.duplicate(),
		"tech_unlocked": tech_ids.duplicate(),
		"rp": float(p_rp),
		"ep": float(p_ep),
		"year": int(p_year),
		"seed": int(p_seed),
	}


func to_dict() -> Dictionary:
	return {
		"version": version,
		"element_unlocked": element_unlocked.duplicate(),
		"tech_unlocked": tech_unlocked.duplicate(),
		"rp": rp,
		"ep": ep,
		"year": year,
		"seed": seed,
	}


## 从字典读回来。返回 true 表示可以安全使用；false 表示坏了/来自新版本。
## 顺序：取版本 → 版本太新直接拒 → 迁移到当前版本 → 补默认 → 校验
func from_dict(d: Dictionary) -> bool:
	if d.is_empty():
		return false
	var v: int = int(d.get("version", 1))     # 没写版本的老档当 v1
	if v > SAVE_VERSION:
		return false                           # 新版本存出来的档，旧程序别硬读
	var data: Dictionary = d.duplicate(true)
	while v < SAVE_VERSION:
		data = _migrate(data, v)
		v += 1
		data["version"] = v
	for k in DEFAULTS.keys():
		if not data.has(k):
			data[k] = (DEFAULTS[k] as Array).duplicate() if DEFAULTS[k] is Array else DEFAULTS[k]
	if not _validate(data):
		return false
	version = int(data["version"])
	element_unlocked = (data["element_unlocked"] as Array).duplicate()
	tech_unlocked = (data["tech_unlocked"] as Array).duplicate()
	rp = float(data["rp"])
	ep = float(data["ep"])
	year = int(data["year"])
	seed = int(data["seed"])
	return true


## 单向迁移：v -> v+1。搬到一个版本就得在这里补一条，别就地改常量。
func _migrate(d: Dictionary, from_v: int) -> Dictionary:
	match from_v:
		1:
			# 目前只有 v1；将来 v2 在这里把 v1 的形状改成 v2（例如 ep 拆分、加 flags）
			return d
		_:
			return d


## 校验：类型与取值范围。存档可能被手改或被截断，不能盲信。
func _validate(d: Dictionary) -> bool:
	if not (d["element_unlocked"] is Array) or not (d["tech_unlocked"] is Array):
		return false
	for id in d["element_unlocked"]:
		if not (id is String) or String(id) == "":
			return false
	for id in d["tech_unlocked"]:
		if not (id is String) or String(id) == "":
			return false
	if float(d["rp"]) < 0.0 or float(d["ep"]) < 0.0:
		return false
	if int(d["year"]) < 0:
		return false
	return true


func to_json() -> String:
	return JSON.stringify(to_dict())


## 从 JSON 文本读回来；解析失败返回 false（调用方应回退到 .bak 或空档）
## 用 JSON.new().parse() 而不是 JSON.parse_string()：后者解析失败会往 stderr 打
## "Parse JSON failed"，坏档是**预期情况**，不该污染日志（断言里也要求 stderr 干净）。
func from_json(text: String) -> bool:
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return false
	var parsed = parser.data
	if not (parsed is Dictionary):
		return false
	return from_dict(parsed)


## 给断言/UI 看的短摘要
func summary() -> Dictionary:
	return {
		"version": version,
		"elements": element_unlocked.size(),
		"techs": tech_unlocked.size(),
		"rp": rp,
		"ep": ep,
		"year": year,
	}

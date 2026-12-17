## 探索记录（v256）：**纯逻辑**，不碰 Node / 文件 / UI。
##
## 为什么单独一个类：EP 的规则是"首次抵达才给"，这个"首次"必须能被断言直接测
## （同一区域第二次不给、不同区域各给一次、重置后清零），而不是靠试玩。
##
## 注意：现在记录的是**星区方向 id**（starmap 的 dir），不是坐标；
## 以后星图变成真正的地图时，换成区域 key 即可，接口（is_new / mark）不用动。
extends RefCounted

## 已发现的方向 id -> true（用字典而不是数组：查重 O(1)，且天然去重）
var seen: Dictionary = {}


func is_new(id: String) -> bool:
	if id == "":
		return false
	return not seen.has(id)


## 标记为已发现。返回 true = 这次是首次（调用方据此发奖励）
func mark(id: String) -> bool:
	if id == "":
		return false
	if seen.has(id):
		return false
	seen[id] = true
	return true


func count() -> int:
	return seen.size()


func ids() -> Array:
	return seen.keys()


## 存档/读档用（只存纯数据）
func to_array() -> Array:
	var out: Array = seen.keys()
	out.sort()
	return out


func from_array(arr: Array) -> void:
	seen.clear()
	for id in arr:
		if id is String and String(id) != "":
			seen[String(id)] = true


func reset() -> void:
	seen.clear()

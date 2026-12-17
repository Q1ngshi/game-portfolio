## 存档文件 IO（v263）：把 save_state 的纯数据落到 `user://`。
##
## 为什么单独一层：`save_state.gd` 只管"存什么/版本怎么升"，不碰磁盘；
## 这个文件只管"怎么写才不会把玩家存档写坏"。两层分开才能各自断言。
##
## 写法照 save-systems 的原子规则（别直接覆盖原文件）：
##   1) 写 `path.tmp`
##   2) 关文件（Godot 的 close() 会把缓冲刷给 OS；注意它**不调 fsync**）
##   3) 旧档改名 `path.bak`
##   4) `path.tmp` 改名 `path`
## 崩在任何一步，都还剩「旧档」或「.bak」，不会出现半个 JSON。
##
## 读法：path → path.bak → 空字典。手改坏、云同步截断、磁盘满都能落到 .bak。
extends RefCounted

const SaveState = preload("res://src/sim/save_state.gd")


## 原子保存。返回 OK 表示四步全走完；否则调用方应该告诉玩家"存档失败"。
static func save_atomic(path: String, state) -> int:
	var data: Dictionary
	if state is Dictionary:
		data = state
	else:
		data = state.to_dict()
	var text: String = JSON.stringify(data)
	if text == "":
		return ERR_CANT_CREATE

	var tmp: String = path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.close()                                  # 刷盘（不是 fsync，掉电仍可能丢最新一档）

	if FileAccess.file_exists(path):
		# 旧档先留成 .bak；Windows 上 rename 是"先删后移"，所以要靠 .bak 兜底
		DirAccess.remove_absolute(path + ".bak")
		var e_bak: int = DirAccess.rename_absolute(path, path + ".bak")
		if e_bak != OK and e_bak != ERR_ALREADY_EXISTS:
			return e_bak
	var e_move: int = DirAccess.rename_absolute(tmp, path)
	if e_move != OK:
		# 移不过去就把 .bak 还原，至少别把旧档弄丢
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.rename_absolute(path + ".bak", path)
		return e_move
	return OK


## 读取：主档坏了就退 .bak；都读不出来返回空字典（调用方当"没有存档"处理）
static func load_save(path: String) -> Dictionary:
	for p in [path, path + ".bak"]:
		if not FileAccess.file_exists(p):
			continue
		var text: String = FileAccess.get_file_as_string(p)
		if text.is_empty():
			continue
		var ss = SaveState.new()
		if ss.from_json(text):
			return ss.to_dict()
	return {}


## 删档（测试/调试用；删的时候连 .bak 一起删）
static func erase(path: String) -> void:
	for p in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

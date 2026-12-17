@tool
extends EditorPlugin
##
## Pixelorama 桥：**在 Godot 编辑器里直接改美术**。
##
## 为什么这条能通：Pixelorama 本身就是 Godot 4 应用（主创桌面上那份源码里就是 project.godot），
## 所以"编辑游戏里的图"不需要任何黑魔法 —— 一个 EditorPlugin 就够：
##   ① 在「项目 → 工具」菜单里加一项：用 Pixelorama 打开当前选中的文件；
##   ② 优先打开**同名的 `.pxo` 源工程**（如果它和 PNG 放在一起）——
##      这样"源工程 + 导出 PNG"并排，改完在 Pixelorama 里导出覆盖 PNG 即可；
##   ③ 之后**轮询这个文件的修改时间**，一变就调 Godot 的 `reimport_files()` 重导入
##      ⇒ 游戏里换手即生效，不用手动 Reimport。
##
## ⚠️ 这条路径是主创机器上**实测存在**的（`Pixelorama.exe` 104 MB）：
## 若哪天挪了位置，只改下面这一行常量。

const PIXELORAMA_EXE := "C:/Users/32268/Desktop/text/imges/propes/Pixelorama/Pixelorama-Windows-64bit/Pixelorama.exe"

## 轮询间隔（秒）。不用文件系统监听是因为 Godot 没有内置跨平台 watcher，
## 0.7s 轮询一个文件的 mtime 成本可以忽略。
const POLL_INTERVAL := 0.7

var _watched_path := ""
var _watched_mtime := 0
var _elapsed := 0.0

func _enter_tree() -> void:
	add_tool_menu_item("用 Pixelorama 打开选中文件", _open_selected)
	set_process(true)
	print("[Pixelorama 桥] 已启用；Pixelorama = ", PIXELORAMA_EXE)

func _exit_tree() -> void:
	remove_tool_menu_item("用 Pixelorama 打开选中文件")

## 菜单动作：拿当前选中的文件 → 优先换成同名 .pxo → 交给 Pixelorama
func _open_selected() -> void:
	var paths := EditorInterface.get_selected_paths()
	if paths.is_empty():
		push_warning("[Pixelorama 桥] 先在「文件系统」面板里选中一张图（或它的 .pxo）")
		return
	var picked: String = paths[0]
	var target := _prefer_pxo(picked)
	if not FileAccess.file_exists(target):
		push_error("[Pixelorama 桥] 文件不存在：" + target)
		return
	if not FileAccess.file_exists(PIXELORAMA_EXE):
		push_error("[Pixelorama 桥] 找不到 Pixelorama：" + PIXELORAMA_EXE + "（改脚本顶部那行常量）")
		return
	var pid := OS.create_process(PIXELORAMA_EXE, [ProjectSettings.globalize_path(target)])
	if pid <= 0:
		push_error("[Pixelorama 桥] 启动 Pixelorama 失败")
		return
	_watched_path = target
	_watched_mtime = _mtime(target)
	_elapsed = 0.0
	print("[Pixelorama 桥] 已打开：", target, "（存盘后会自动重导入）")

## 同名的 .pxo 优先：Pixelorama 的**源工程**才是可反复编辑的那份，PNG 只是导出物
func _prefer_pxo(path: String) -> String:
	if path.get_extension().to_lower() == "pxo":
		return path
	var pxo := path.get_basename() + ".pxo"
	if FileAccess.file_exists(pxo):
		return pxo
	return path

func _process(delta: float) -> void:
	if _watched_path.is_empty():
		return
	_elapsed += delta
	if _elapsed < POLL_INTERVAL:
		return
	_elapsed = 0.0
	var now := _mtime(_watched_path)
	if now == _watched_mtime:
		return
	_watched_mtime = now
	# 源工程（.pxo）变了 ⇒ 旁边的 PNG 才是要被游戏吃进去的那份
	var png := _watched_path
	if png.get_extension().to_lower() == "pxo":
		png = _watched_path.get_basename() + ".png"
	var fs := EditorInterface.get_resource_filesystem()
	fs.update_file(png)
	fs.reimport_files(PackedStringArray([png]))
	print("[Pixelorama 桥] 检测到改动，已重导入：", png)

func _mtime(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var t := f.get_modified_time(path)
	f.close()
	return t

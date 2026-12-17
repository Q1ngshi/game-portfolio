extends RefCounted
class_name Payment
##
## `src/core/payment.ts` 的 GDScript 移植（支付拆分：谁付了多少）。
##
## 逐条对照原文：
##   子家自摸：亲 2× / 每个子家 1×（合计 4×）
##   亲家自摸：**每个子家都付 2×**（合计 6×）—— ⚠️ 按**和牌者**身份算，不是按付款方身份
##   子家荣和：放铳者 4×      亲家荣和：放铳者 6×
##   取整：**每一笔都进位到 100**（日麻/雀魂口径，主创拍板）⇒ `amount` 就是"实际付出的点数"
##
## ⚠️ 与 TS 的**唯一**实现差异（有意为之，已在对照里验证等价）：
##   TS：`Math.ceil(amount / 100) * 100`（含一次浮点除法）
##   这里：`((amount + 99) / 100) * 100`（**纯整数除法**）
##   为什么换：Godot 标准版的 float 可能是 **32 位单精度**，而点数是几千几万的整数，
##   走浮点等于给"取整"这件事引入一个本不该有的误差源。金额恒为正（`base > 0` 已校验），
##   所以两种写法对正数完全等价 —— 对照脚本用同一批样例把这条**钉死**。
##
## 错误路径：GDScript 没有可捕获异常 ⇒ 用 `assert` 表达"参数非法 = 编程错误"（默认策略 A，
## 主创未拍板是否改用 Result 风格；已在进度文件里记录）。
## 非法时返回**空摊分**（payments 为空、total 0），绝不返回一个"看起来合法"的假结果。

const TOTAL_PLAYERS := 4

## 向上取整到 100（纯整数；正数语义与 TS 的 ceil 一致）
static func roundUpTo100(amount: int) -> int:
	return ((amount + 99) / 100) * 100

## 把一次和牌拆成「每个座位实际付多少」。
##
## `input` 用字典（GDScript 没有 TS 那样的对象字面量接口）：
##   winner:int、winnerIsDealer:bool、method:"tsumo"/"ron"、base:int、
##   discarder:int（荣和必须给）、seats:Array[int]（默认 [0,1,2,3]）、dealerSeat:int（默认 0）、
##   roundUpTo100:bool（默认 true）
static func splitPayment(input: Dictionary) -> Dictionary:
	var winner: int = input.get("winner", 0)
	var winner_is_dealer: bool = input.get("winnerIsDealer", false)
	var method: String = input.get("method", "tsumo")
	var base: int = input.get("base", 0)
	var dealer_seat: int = input.get("dealerSeat", 0)
	var round: bool = input.get("roundUpTo100", true) != false
	var seats: Array = input.get("seats", [0, 1, 2, 3])

	assert(seats.has(winner), "splitPayment: 和牌者 %d 不在这桌座位上 %s" % [winner, str(seats)])
	assert(base > 0, "splitPayment: 基本点必须是正数，收到 %d" % base)
	if not seats.has(winner) or base <= 0:
		return _empty(winner, method, round)

	if method == "ron":
		assert(input.has("discarder"), "splitPayment: 荣和必须指定放铳者")
		var discarder: int = input.get("discarder", -1)
		assert(discarder != winner, "splitPayment: 放铳者不能是和牌者自己")
		assert(seats.has(discarder), "splitPayment: 放铳者 %d 不在这桌座位上" % discarder)
		if not input.has("discarder") or discarder == winner or not seats.has(discarder):
			return _empty(winner, method, round)
		var amount := _pay(base * (6 if winner_is_dealer else 4), round)
		var one := {
			"seat": discarder,
			"isDealer": discarder == dealer_seat,
			"amount": amount,
		}
		return {
			"winner": winner, "method": "ron", "total": amount,
			"payments": [one] as Array[Dictionary], "rounded": round,
		}

	# 自摸：和牌者是亲家 ⇒ 每个子家都付 2×；否则「亲 2× / 子 1×」
	var payments: Array[Dictionary] = []
	var total := 0
	for seat_v in seats:
		var seat: int = seat_v
		if seat == winner:
			continue
		var is_dealer: bool = seat == dealer_seat
		var rate := 2 if (is_dealer or winner_is_dealer) else 1
		var amount := _pay(base * rate, round)
		payments.append({"seat": seat, "isDealer": is_dealer, "amount": amount})
		total += amount
	return {"winner": winner, "method": "tsumo", "total": total, "payments": payments, "rounded": round}

## 某座位在这一手里付了多少（没付钱 → 0）
static func paymentOf(split: Dictionary, seat: int) -> int:
	for item in split.get("payments", []):
		if item["seat"] == seat:
			return item["amount"]
	return 0

static func _pay(amount: int, round: bool) -> int:
	return roundUpTo100(amount) if round else amount

static func _empty(winner: int, method: String, round: bool) -> Dictionary:
	return {"winner": winner, "method": method, "total": 0, "payments": [] as Array[Dictionary], "rounded": round}

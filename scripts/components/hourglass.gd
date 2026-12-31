extends Node
## 沙漏 / Hourglass：只管一段固定时长的等待。
## 管什么：start() 开始，到期由主人调 finish_if_done() 结算，cancel() 取消；查询进度与剩余。
## 不管什么：不碰子弹、输入、界面、事件总线、全局状态、武器数值，也不决定"到期该干什么"。
## 怎么用：主人写 duration → start() → 每帧 finish_if_done()；查询用 is_running()/progress()/remaining()。
## 时间源：_physics_process(delta) 累加，暂停即冻结；不读系统时钟、不依赖引擎时间戳。

signal started(duration: float)
signal finished
signal cancelled

## 这段等待有多长（秒）。由主人写入，start() 时快照成 _duration。
var duration := 0.0

## 唯一状态：是否在跑。所有入口都先按这个 + 已走时间结算，避免"到期但没结算"的半状态。
var _running := false
var _elapsed := 0.0
var _duration := 0.0

func _physics_process(delta: float) -> void:
	if _running:
		_elapsed += delta

## 开始一次等待。已经在跑就不打断（返回 false），这样重复调用不会把计时重置。
func start() -> bool:
	finish_if_done()
	if _running:
		return false
	if duration <= 0.0:
		push_warning("Hourglass: duration 必须大于 0，本次不开始")
		return false
	_duration = duration
	_elapsed = 0.0
	_running = true
	started.emit(_duration)
	return true

## 到期就结算：一次 start 只会有一次 finished（第一次返回 true，之后都是 false）。
func finish_if_done() -> bool:
	if not _running:
		return false
	if _elapsed < _duration:
		return false
	_running = false
	_elapsed = 0.0
	finished.emit()
	return true

## 主动取消：没在跑就什么也不做，免得发出多余的 cancelled。
func cancel() -> void:
	if not _running:
		return
	_running = false
	_elapsed = 0.0
	cancelled.emit()

func is_running() -> bool:
	return _running

## 进度 0~1；没在跑时是 0。纯查询，不结算。
func progress() -> float:
	if not _running:
		return 0.0
	return clampf(_elapsed / _duration, 0.0, 1.0)

## 还剩几秒；没在跑时是 0。纯查询，不结算。
func remaining() -> float:
	if not _running:
		return 0.0
	return maxf(_duration - _elapsed, 0.0)

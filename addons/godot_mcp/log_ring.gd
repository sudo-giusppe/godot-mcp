@tool
extends RefCounted

const MAX_ENTRIES := 1000
const DEFAULT_LIMIT := 200

var _entries: Array[Dictionary] = []
var _seq := 0


func add(level: String, message: String) -> void:
	_seq += 1
	_entries.append(
		{
			"seq": _seq,
			"level": level,
			"message": message,
			"time": Time.get_datetime_string_from_system(),
		}
	)
	if _entries.size() > MAX_ENTRIES:
		_entries.pop_front()


func info(message: String) -> void:
	add("info", message)


func warn(message: String) -> void:
	add("warning", message)


func error(message: String) -> void:
	add("error", message)


func list_entries(since_seq: int = 0, limit: int = DEFAULT_LIMIT) -> Dictionary:
	var out: Array = []
	for entry in _entries:
		if int(entry.get("seq", 0)) > since_seq:
			out.append(entry)
	if out.size() > limit:
		out = out.slice(out.size() - limit)
	return {"entries": out, "last_seq": _seq}


func last_seq() -> int:
	return _seq


func clear() -> void:
	_entries.clear()
	_seq = 0

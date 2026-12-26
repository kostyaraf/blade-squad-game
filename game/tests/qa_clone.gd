extends RefCounted
## QA helper: deep copy of a running game (Pb3Session and everything it owns)
## so a search can branch from a moment instead of replaying from the entry.
## Only for tests; the game itself never uses it.

static var _shells := {}
static var _is_shell := {}


static func _shell(script: Script) -> Object:
	if _is_shell.has(script.get_instance_id()):
		script = script.get_base_script()
	var key := script.get_instance_id()
	if not _shells.has(key):
		var sc := GDScript.new()
		var base: String = script.resource_path
		sc.source_code = "extends \"%s\"\nfunc _init() -> void:\n\tpass\n" % base
		sc.reload()
		_shells[key] = sc
		_is_shell[sc.get_instance_id()] = true
	return _shells[key].new()


## Required arguments of a script's own `_init`.
static func _init_args(sc: Script) -> int:
	for m in sc.get_script_method_list():
		if m.name == "_init":
			return m.args.size() - m.default_args.size()
	return 0


static func copy(o: Object) -> Object:
	var memo := {}
	return _obj(o, memo)


static func _obj(o: Object, memo: Dictionary) -> Object:
	if o == null:
		return null
	var id := o.get_instance_id()
	if memo.has(id):
		return memo[id]
	var sc: Script = o.get_script()
	if sc == null or not (o is RefCounted):
		memo[id] = o
		return o
	var n: Object
	if sc.resource_path == "" and not _is_shell.has(sc.get_instance_id()):
		# QAI-16 -- an inner class (SolSprites.Table) has no file to extend:
		# build it with its own argument-free `_init`, then overwrite every
		# field. Sharing it would let the copy draw into the original.
		if _init_args(sc) > 0:
			push_error("qa_clone: inner class needs _init arguments, shared: %s" % str(o))
			memo[id] = o
			return o
		n = sc.new()
	else:
		n = _shell(sc)
	memo[id] = n
	for p in o.get_property_list():
		if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		n.set(p.name, _val(o.get(p.name), memo))
	return n


## QAI-16 -- arrays and dictionaries are shared by reference in the game
## (`banks = area.banks`, a guest's `arms[i]` kept both in the pair and in the
## host pool's `guest_arms`), so the copy has to share them the same way:
## each one is copied once and every later reference gets that copy. GDScript
## gives an array no id, so they are bucketed by their content hash at copy
## time and told apart with `is_same`.
static func _key(a: Variant) -> String:
	return "#%d:%d:%d" % [typeof(a), a.size(), hash(a)]


static func _seen(a: Variant, key: String, memo: Dictionary) -> Variant:
	if memo.has(key):
		var bucket: Array = memo[key]
		for i in range(0, bucket.size(), 2):
			if is_same(bucket[i], a):
				return bucket[i + 1]
	return null


static func _keep(a: Variant, b: Variant, key: String, memo: Dictionary) -> void:
	if not memo.has(key):
		memo[key] = []
	memo[key].append(a)
	memo[key].append(b)


static func _val(v: Variant, memo: Dictionary) -> Variant:
	match typeof(v):
		TYPE_OBJECT:
			return _obj(v, memo)
		TYPE_ARRAY:
			var a: Array = v
			var key := _key(a)
			var seen: Variant = _seen(a, key, memo)
			if seen != null:
				return seen
			var b: Array = a.duplicate(false)
			_keep(a, b, key, memo)
			for i in range(a.size()):
				var t := typeof(a[i])
				if t == TYPE_OBJECT or t == TYPE_ARRAY or t == TYPE_DICTIONARY or t >= TYPE_PACKED_BYTE_ARRAY or t == TYPE_CALLABLE:
					b[i] = _val(a[i], memo)
			return b
		TYPE_DICTIONARY:
			var d: Dictionary = v
			var key := _key(d)
			var seen: Variant = _seen(d, key, memo)
			if seen != null:
				return seen
			var e: Dictionary = d.duplicate(false)
			_keep(d, e, key, memo)
			for k in d:
				e[k] = _val(d[k], memo)
			return e
		TYPE_CALLABLE:
			# QAI-16 -- a callable is retargeted at the copy of its object.
			# `.bind(...)` makes a custom callable: rebuild it from the
			# object, the method and the (copied) bound arguments, or the
			# copy would go on calling into the original game.
			var c: Callable = v
			if c.is_null():
				return c
			var target: Object = c.get_object()
			var method := c.get_method()
			if target == null or method == &"" or not target.has_method(method):
				if c.is_custom():
					push_error("qa_clone: cannot copy callable %s (lambda?)" % str(c))
				return c
			var out := Callable(_obj(target, memo), method)
			var bound: Array = c.get_bound_arguments()
			if not bound.is_empty():
				out = out.bindv(_val(bound, memo))
			return out
		TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, \
		TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY, \
		TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY, \
		TYPE_PACKED_VECTOR4_ARRAY:
			# QAI-17 -- packed arrays are shared by reference too (a PB2
			# guest's mirror row sits in `guest_row[i]` and in `guest_at[i][0]`).
			var key := _key(v)
			var seen: Variant = _seen(v, key, memo)
			if seen != null:
				return seen
			var w: Variant = v.duplicate()
			_keep(v, w, key, memo)
			return w
	return v

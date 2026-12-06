class_name BigNum
extends RefCounted
## Large-number display. Values are stored as 64-bit floats (safe to ~1e308);
## this class only formats them for the UI.

const SUFFIXES := ["", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"]


static func fmt(value: float, decimals: int = 2) -> String:
	if is_nan(value):
		return "0"
	if is_inf(value):
		return "∞"
	var neg := value < 0.0
	var v: float = absf(value)
	var out: String
	if v < 1000.0:
		if v < 10.0 and v != floor(v):
			out = "%.1f" % v
		else:
			out = str(int(floor(v)))
	else:
		var exp3 := int(floor(log(v) / log(1000.0)))
		# guard against floating error at exact powers of 1000
		if pow(1000.0, exp3 + 1) <= v:
			exp3 += 1
		var mant: float = v / pow(1000.0, exp3)
		var suffix: String
		if exp3 < SUFFIXES.size():
			suffix = SUFFIXES[exp3]
		else:
			# aa, ab, ... for very large numbers
			var n := exp3 - SUFFIXES.size()
			suffix = char(97 + int(n / 26) % 26) + char(97 + n % 26)
		var d := decimals
		if mant >= 100.0:
			d = 0
		elif mant >= 10.0:
			d = mini(decimals, 1)
		# truncate (never round up to e.g. "1000K")
		var p := pow(10.0, d)
		mant = floor(mant * p) / p
		out = (("%." + str(d) + "f") % mant) + suffix
	return ("-" + out) if neg else out


static func money(value: float) -> String:
	if absf(value) < 0.05:
		return "$0"
	if value < 0.0:
		return "-$" + fmt(-value)
	return "$" + fmt(absf(value))


static func duration(seconds: float) -> String:
	var s := int(seconds)
	var h := s / 3600
	var m := (s % 3600) / 60
	var sec := s % 60
	if h > 0:
		return "%dh %02dm" % [h, m]
	if m > 0:
		return "%dm %02ds" % [m, sec]
	return "%ds" % sec

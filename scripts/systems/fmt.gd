extends RefCounted
## 大きい数を短く書く。10万までは、そのまま。その先は、万、億、兆、京。

const UNITS := [[1.0e20, "垓"], [1.0e16, "京"], [1.0e12, "兆"], [1.0e8, "億"], [1.0e4, "万"]]


static func num(v: float) -> String:
	var a := absf(v)
	if a < 100000.0:
		return str(int(round(v)))
	if a >= 1.0e24:
		var e := int(floor(log(a) / log(10.0)))
		return "%.2f×10の%d乗" % [v / pow(10.0, float(e)), e]
	for u in UNITS:
		if a >= float(u[0]):
			var x := v / float(u[0])
			return ("%.0f" % x if absf(x) >= 1000.0 else ("%.1f" % x if absf(x) >= 100.0 else "%.2f" % x)) + String(u[1])
	return str(int(round(v)))


## 装備のレベル。深い所の物は、段も書く
static func lv(item: Dictionary) -> String:
	var t := "Lv.%d" % int(item.get("level", 1))
	var dp := int(item.get("depth", 0))
	return t if dp <= 0 else "%s 難易度%d" % [t, dp]


## 攻撃力やHPの元の値。小さいうちは、小数も出す
static func base(v: float) -> String:
	return num(v) if v >= 1000.0 else str(snappedf(v, 0.1)).trim_suffix(".0")

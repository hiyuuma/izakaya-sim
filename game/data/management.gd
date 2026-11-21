extends RefCounted

const TRIAL_COST := 4800
const TRAINING_COST := 6000
const STAFF_LIMIT := 8
const INGREDIENTS := ["鶏", "豚", "魚", "貝", "野菜", "豆腐", "牛", "米"]
const METHODS := ["炭火焼き", "揚げ", "刺身・冷菜", "煮込み", "〆"]
const RECIPES := [
	["手羽の炭火焼き", "鶏の唐揚げ", "", "鶏の水炊き", ""],
	["豚の味噌焼き", "", "", "豚の角煮", ""],
	["鮭の塩焼き", "", "鯛の刺身", "", "鯛茶漬け"],
	["焼き帆立", "牡蠣フライ", "帆立の刺身", "", ""],
	["", "野菜の天ぷら", "冷やしトマト", "野菜のおでん", ""],
	["", "揚げ出し豆腐", "薬味冷奴", "", ""],
	["牛串", "牛カツ", "", "牛すじ煮込み", ""],
	["", "", "", "", "鶏だし雑炊"],
]
const HINTS := [
	"「焼き目がついていたら、香ばしくなりそう。」",
	"「衣をつけて揚げたら食べてみたいな。」",
	"「冷たい小鉢で少しずつつまみたいな。」",
	"「だしでやわらかく煮たのが食べたいな。」",
	"「最後に温かいご飯ものが欲しいな。」",
]
const PAIRINGS := {
	"焼き鳥盛り": "生ビール", "つくね": "ハイボール", "豚バラ串": "生ビール",
	"焼き野菜": "梅サワー", "炙りしめ鯖": "日本酒", "焼きおにぎり": "日本酒",
	"鯛の刺身": "日本酒", "鶏の唐揚げ": "ハイボール", "薬味冷奴": "梅サワー",
	"牛すじ煮込み": "日本酒",
}
const DECOR := [
	["観葉植物", 4500, 2, 1.0], ["提灯", 5000, 2, 1.0], ["暖簾", 5500, 3, 1.5],
	["短冊ポスター", 3000, 1, 1.0], ["飾り棚", 9500, 4, 2.0], ["水槽", 16000, 5, 3.0],
]
const SEATS := {"counter": ["カウンター", 6500, 1.0], "table": ["テーブル", 18500, 1.0], "tatami": ["座敷", 26000, 2.0]}
const UPGRADES := {
	"grill": ["焼き台", 28000, 2.0, 100000],
	"drinks": ["ドリンク場", 18000, 2.0, 70000],
	"prep": ["調理台", 24000, 2.5, 180000],
}
const TRAITS := {
	"friendly": "愛想がいい（接客の満足度＋3点）",
	"organized": "段取り上手（作業時間−15％）",
	"calm": "酔客に強い（水を出すと周囲の満足度＋2点、評判＋0.03）",
	"durable": "疲れにくい（終盤の体力低下による速度減少を半減）",
}
const PROMOTIONS := {
	"flyer": {"label": "チラシ配り", "fee": 3000, "days": 2, "traffic": 0.14, "kind": 1, "audience": "グループ会社員"},
	"sns": {"label": "SNS投稿", "fee": 1800, "days": 3, "traffic": 0.18, "kind": 4, "audience": "観光客"},
	"coupon": {"label": "クーポン", "fee": 4200, "days": 2, "traffic": 0.24, "kind": 3, "audience": "学生"},
}
const PROMOTION_LIMIT := 2

static func trait_for(person: Dictionary) -> String:
	var index := absi(int(person.id) + 1) if int(person.id) < 0 else int(person.id) % 4
	return ["friendly", "calm", "organized", "durable"][index % 4]

const STARTERS := [
	{"id":-1, "name":"小林", "role":"hall", "station":"", "skill":0.8, "speed":5.0, "stamina":0.8, "wage":1150, "xp":0},
	{"id":-2, "name":"近藤", "role":"hall", "station":"", "skill":0.65, "speed":5.0, "stamina":0.7, "wage":1100, "xp":0},
	{"id":-3, "name":"吉田", "role":"kitchen", "station":"grill", "skill":0.85, "speed":5.0, "stamina":0.8, "wage":1300, "xp":0},
	{"id":-4, "name":"松本", "role":"kitchen", "station":"drinks", "skill":0.7, "speed":5.0, "stamina":0.75, "wage":1200, "xp":0},
]
const NAMES := ["井上", "木村", "林", "清水", "斎藤", "池田", "橋本", "阿部", "山口", "石川", "中島", "藤田"]

static func recipes() -> Array:
	var dishes := []
	for ingredient in INGREDIENTS.size():
		for method in METHODS.size():
			var name: String = RECIPES[ingredient][method]
			if name.is_empty():
				continue
			var price := 680 + 60 * ingredient + 30 * method
			dishes.append({"name": name, "price": price, "cost": roundi(price * 0.3),
				"minutes": [4.0, 4.2, 2.7, 4.6, 3.5][method],
				"station": "grill" if method == 0 else "prep",
				"quality": 79 + method, "affinity": [4, 5, 5], "trial": ingredient * METHODS.size() + method})
	return dishes

static func jobs(day: int, stars: float, sales: int) -> Array:
	var candidates := []
	var tier := mini(int(stars - 1.0), sales / 200000)
	for index in 4:
		var id := day * 4 + index
		candidates.append({"id": id, "name": NAMES[(day * 5 + index) % NAMES.size()],
			"role": "hall" if index < 2 else "kitchen",
			"station": ["", "", "prep", ["grill", "drinks"][day % 2]][index],
			"skill": 0.58 + (id % 3) * 0.07 + tier * 0.035,
			"speed": 4.7 + (id % 4) * 0.17, "stamina": 0.6 + (id % 3) * 0.12,
			"wage": 980 + index * 65 + tier * 60, "fee": 3500 + index * 500 + tier * 400, "xp": 0})
	for candidate in candidates:
		candidate["trait"] = trait_for(candidate)
	return candidates

static func extend_profiles(profiles: Array) -> void:
	var names := ["鈴木 葵", "渡辺 誠", "中村 亮", "加藤 彩", "森 健一", "岡田 莉子", "原田 進", "前田 奏"]
	for index in range(profiles.size(), 12):
		var kind := index % 3
		profiles.append({"name": names[index - 4], "kind": kind, "count": [1, 3, 2][kind],
			"favorite": ["生ビール", "豚バラ串", "梅サワー"][kind], "seat": -1, "visits": 0, "loyalty": 0})
	for index in profiles.size():
		var guest: Dictionary = profiles[index]
		guest.merge({"weekday": (index + 1) % 7, "hour": 17 + (index * 3) % 6, "favorite_trial": ""})

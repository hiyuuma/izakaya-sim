extends RefCounted

# Each choice specifies deltas for the systems it affects.
const EVENTS := {
	"booking": {
		"title": "団体予約の電話",
		"text": "明日の夕方、会社の同僚と食事をしたいという電話が来ました。",
		"choices": [
			{"label": "4名のコースを受ける", "result": "4名のコース予約が入りました。明日の開店時に来店します。", "booking": 4, "stars": 0.05},
			{"label": "2名なら案内できると伝える", "result": "2名で来ることになりました。明日の開店時に来店します。", "booking": 2, "stars": 0.02},
			{"label": "今回はお断りする", "result": "電話でお断りしました。明日は通常どおりに開店します。"}
		]},
	"drunk": {
		"title": "酔ったお客さん",
		"text": "酔ったお客さんの声が大きくなり、近くの席のお客さんが気にしています。",
		"choices": [
			{"label": "水を出して声をかける", "result": "水を飲んだお客さんは、声を落として話すようになりました。", "cost": 200, "mood": 3.0, "stars": 0.04},
			{"label": "会計をお願いする", "result": "お客さんは会計に応じました。近くの席も静かになりました。", "mood": 1.0, "stars": 0.01},
			{"label": "様子を見る", "result": "声はしばらく続き、近くの席から苦情が出ました。", "mood": -4.0, "stars": -0.07}
		]},
	"blog": {
		"title": "グルメブロガーの来店",
		"text": "料理を撮影しているお客さんが、近所の飲食店を紹介するブログを書いているそうです。",
		"choices": [
			{"label": "店のおすすめを紹介する", "result": "閉店後、おすすめの料理を紹介する記事が公開されました。", "stars": 0.10, "mood": 1.0},
			{"label": "小皿をサービスする", "result": "閉店後、写真付きの記事が公開されました。小皿の評判も上々です。", "cost": 450, "stars": 0.13, "mood": 2.0},
			{"label": "いつもどおりに接客する", "result": "閉店後、店の名前と料理の写真がブログに載りました。", "stars": 0.03}
		]},
	"sale": {
		"title": "食材の特売",
		"text": "仕入れ先から、明日の食材を割引で取り置きできると連絡が来ました。",
		"choices": [
			{"label": "まとめて取り置く（手付金 ¥1,200）", "result": "手付金を払い、明日の食材原価が20％下がりました。", "fee": 1200, "discount": 0.20},
			{"label": "少量を取り置く（手付金 ¥300）", "result": "手付金を払い、明日の食材原価が8％下がりました。", "fee": 300, "discount": 0.08},
			{"label": "いつもどおりに仕入れる", "result": "明日の食材は通常価格で仕入れます。"}
		]},
	"birthday": {
		"title": "常連の誕生日",
		"text": "いつものお客さんが、今日は誕生日だと教えてくれました。",
		"choices": [
			{"label": "好物を一皿出す", "result": "好物を出すと、お客さんは「覚えていたんですね」と笑いました。", "cost": 600, "loyalty": 18, "mood": 2.0, "stars": 0.04},
			{"label": "お祝いの言葉を伝える", "result": "お祝いを伝えると、お客さんは「また来ます」と言ってくれました。", "loyalty": 8, "mood": 1.0},
			{"label": "いつもどおりに接客する", "result": "お客さんはいつもの注文を楽しんで帰りました。", "loyalty": 1}
		]},
	"inspection": {
		"title": "衛生検査", "text": "保健所から、厨房を確認したいと連絡がありました。",
		"stage": "management", "chance": 0.35, "min_day": 8, "cooldown": 7,
		"choices": [
			{"label": "開店前に清掃する", "result": "検査を終えました。設備を強化していると、評判がさらに上がります。", "stars": 0.04, "inspection": true},
			{"label": "清掃業者に頼む（¥3,500）", "result": "清掃を済ませて検査を受けました。店の評判が上がりました。", "fee": 3500, "stars": 0.12}
		]},
	"inflation": {
		"title": "食材の値上がり", "text": "仕入れ先から今日の食材が値上がりしたと聞きました。",
		"stage": "management", "chance": 0.37, "min_day": 8, "cooldown": 5,
		"choices": [
			{"label": "いつもの仕入れ先から買う", "result": "いつもの食材を確保しました。今日の食材原価は15％増です。", "discount": -0.15},
			{"label": "別の仕入れ先に頼む", "result": "値上がりは避けられました。食材が変わり、今日の満足度が2点下がります。", "opening_mood": -2.0}
		]},
	"sick": {
		"title": "店員の体調不良", "text": "店員から体調が悪く出勤できないと連絡がありました。",
		"stage": "management", "chance": 0.32, "min_day": 8, "cooldown": 7,
		"choices": [
			{"label": "残りの店員で営業する", "result": "店員は今日の勤務を休みます。残りの店員で持ち場を分担します。", "absence": true},
			{"label": "代わりの店員を呼ぶ（¥5,000）", "result": "代わりの店員が、休んだ店員の持ち場に入ります。", "fee": 5000, "substitute": true}
		]},
	"breakdown": {
		"title": "焼き台の故障", "text": "焼き台の火力が上がりません。",
		"stage": "management", "chance": 0.35, "min_day": 8, "cooldown": 6,
		"choices": [
			{"label": "火力を落として営業する", "result": "弱火で営業します。今日は焼き物の調理に時間がかかります。", "slow_grill": true},
			{"label": "開店前に修理する（¥8,000）", "result": "焼き台を修理しました。修理業者の紹介で店の評判も上がりました。", "fee": 8000, "stars": 0.03}
		]},
	"influencer": {
		"title": "SNSで写真を紹介", "text": "料理を撮ったお客さんが、写真をSNSに載せてもよいか尋ねました。",
		"stage": "service", "chance": 0.40, "min_day": 8, "min_stars": 2.0, "cooldown": 6,
		"choices": [
			{"label": "写真と一緒に店名を載せてもらう", "result": "投稿を見た人が、明日から2日間来店します。", "stars": 0.08, "publicity": 0.12},
			{"label": "店名を伏せてもらう", "result": "希望を聞いてもらえたと、お客さんは喜びました。", "mood": 2.0}
		]},
	"banquet": {
		"title": "座敷の宴会予約", "text": "明日の開店時に、4名で座敷を使いたいと電話がありました。",
		"stage": "settlement", "chance": 0.65, "min_day": 8, "cooldown": 5,
		"choices": [
			{"label": "4名で予約を受ける", "result": "明日の開店時に4名で来店します。座敷を用意します。", "booking": 4, "tatami_booking": true, "stars": 0.06},
			{"label": "別の日を案内する", "result": "お客さんは改めて日程を相談するそうです。", "stars": -0.02}
		]},
	"secret": {
		"title": "常連の頼み", "text": "常連のお客さんが、献立にない味噌焼きおにぎりを頼みました。",
		"stage": "service", "chance": 0.45, "min_day": 8, "cooldown": 4,
		"choices": [
			{"label": "味噌焼きおにぎりを作る（原価 ¥240）", "result": "味噌焼きおにぎりを食べた常連が「また来るよ」と言ってくれました。", "cost": 240, "guest_mood": 5.0, "loyalty": 12},
			{"label": "今日のおすすめを伝える", "result": "お客さんはおすすめを聞いて、次に頼む料理を決めました。", "loyalty": 2}
		]},
	"rival": {
		"title": "近所に居酒屋が開店", "text": "通りの向かいに新しい居酒屋が開きました。",
		"stage": "management", "chance": 0.34, "min_day": 8, "min_stars": 1.8, "cooldown": 9,
		"choices": [
			{"label": "いつもどおり営業する", "result": "新店に客足が向き、今日は来客が減ります。", "opening_traffic": -0.10},
			{"label": "近所にチラシを配る（¥3,000）", "result": "チラシを見た人が、明日から2日間来店します。", "fee": 3000, "publicity": 0.14}
		]},
	"tv": {
		"title": "テレビ取材の申し込み", "text": "地元のテレビ局から、店を紹介したいと電話がありました。",
		"stage": "settlement", "chance": 0.36, "min_day": 8, "min_stars": 2.5, "cooldown": 9,
		"choices": [
			{"label": "閉店後に取材を受ける", "result": "番組で店の料理が紹介され、評判が上がりました。", "stars": 0.10},
			{"label": "仕込みの様子も撮ってもらう（¥2,500）", "result": "番組で仕込みも紹介されました。明日から2日間、来客が増えます。", "fee": 2500, "stars": 0.10, "publicity": 0.18}
		]},
	"seasonal": {
		"title": "旬の食材が入荷", "text": "仕入れ先から初鰹が入ったと連絡がありました。",
		"stage": "management", "chance": 0.44, "min_day": 8, "cooldown": 5,
		"choices": [
			{"label": "初鰹のたたきを出す", "result": "初鰹のたたきが今日の献立に加わりました。", "seasonal": true},
			{"label": "いつもの食材を仕入れる", "result": "いつもの食材をまとめて仕入れ、今日の食材原価が3％下がりました。", "discount": 0.03}
		]}
}

static func stage_for(id: String) -> String:
	return EVENTS[id].get("stage", {"booking": "settlement", "sale": "management"}.get(id, "service"))

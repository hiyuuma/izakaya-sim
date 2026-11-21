extends SceneTree

const Campaign = preload("res://scripts/campaign.gd")
const Store = preload("res://scripts/save_store.gd")
const SEEDS := [721, 137, 902, 1741, 5831]
const TRIAL_DAYS := [2, 4, 6, 9, 13, 17, 21, 25]
const TRIALS := [[0, 1], [2, 2], [1, 4], [5, 2], [6, 3], [3, 1], [4, 2], [7, 4]]
const THRESHOLDS := [2.0, 3.0, 4.0, 5.0]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		if args.size() != 2 or not args[0].is_valid_int() or args[1] not in ["standard", "no-investment"]:
			printerr("Usage after --: SEED [standard|no-investment]")
			quit(2)
			return
		var single := _run_seed(int(args[0]), args[1] == "standard")
		quit(int(not single.complete))
		return
	print("Phase 5 balance | 30 days | seeds=%s" % str(SEEDS))
	print("Standard: unlocks, 8 trials, up to 2 hires, equipment, tatami, decoration, 3 promotions.")
	print("No investment: initial assets, free event choices. Both policies use default prices.")
	print("policy,seed,days,cash,stars,bankrupt,first_2,first_3,first_4,first_5")
	var standard_solvent := 0
	var standard_three := 0
	var complete := true
	for standard: bool in [true, false]:
		var cash := []
		var stars := []
		var hit_days := [[], [], [], []]
		var bankrupt := 0
		for seed in SEEDS:
			var run := _run_seed(seed, standard)
			complete = complete and run.complete
			if standard:
				standard_solvent += int(run.complete and not run.bankrupt)
				standard_three += int(run.stars >= 3.0)
			bankrupt += int(run.bankrupt)
			cash.append(run.cash)
			stars.append(run.stars)
			for i in run.hits.size():
				hit_days[i].append(run.hits[i])
		cash.sort()
		stars.sort()
		for days: Array in hit_days:
			days.sort()
		print("%s distribution: cash=%s stars=%s bankrupt=%d/%d first_day_by_threshold=%s (0=unreached)" %
			["standard" if standard else "no-investment", str(cash), str(stars), bankrupt, SEEDS.size(), str(hit_days)])
	var passed := complete and standard_solvent == SEEDS.size() and standard_three * 2 > SEEDS.size()
	print("Balance: %s | standard completed=%d/%d stars>=3=%d/%d" %
		["PASS" if passed else "FAIL", standard_solvent, SEEDS.size(), standard_three, SEEDS.size()])
	quit(int(not passed))

func _run_seed(seed: int, standard: bool) -> Dictionary:
	var folder := "user://phase5-balance-%d" % OS.get_process_id()
	var game := Campaign.new(Store.new(folder), seed)
	var hits := _month(game, standard)
	var failed: bool = game.state.stage == "bankrupt"
	print("%s,%d,%d,%d,%.4f,%s,%d,%d,%d,%d" % ["standard" if standard else "no-investment",
		seed, game.state.history.size(), game.state.funds, game.state.stars, str(failed), hits[0], hits[1], hits[2], hits[3]])
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	return {"complete": failed or game.state.stage == "complete", "bankrupt": failed,
		"cash": game.state.funds, "stars": game.state.stars, "hits": hits}

func _choose_event(game: Campaign, standard: bool) -> void:
	if game.pending.is_empty():
		return
	var wanted := 0
	if standard:
		wanted = int(game.pending in ["breakdown", "sick", "rival", "tv"])
	else:
		if game.pending == "sale":
			wanted = 2
		elif game.pending == "drunk":
			wanted = 1
		elif game.pending in ["birthday", "secret"]:
			wanted = 1
	if game.choose(wanted).is_empty():
		game.choose(0)

func _invest(game: Campaign, day: int) -> void:
	for index in range(10, 20):
		game.purchase(index)
	var recipe := TRIAL_DAYS.find(day)
	if recipe >= 0:
		game.trial(TRIALS[recipe][0], TRIALS[recipe][1])
	if day in [2, 5]:
		game.hire(game.jobs()[2 if day == 2 else 0].id)
	for station in Campaign.Management.UPGRADES:
		game.upgrade(station)
	if day == 6:
		game.edit_furniture("tatami", -1, Vector2i(0, 1))
	if day == 10:
		game.edit_furniture("decor", -1, Vector2i(0, 0), 2)
	match day:
		8: game.promote("flyer")
		15: game.promote("sns")
		22: game.promote("coupon")

func _month(game: Campaign, standard: bool) -> Array[int]:
	var hits: Array[int] = [0, 0, 0, 0]
	for day in range(1, Campaign.DAYS + 1):
		_choose_event(game, standard)
		if standard:
			_invest(game, day)
		game.open_shop()
		for tick in 3800:
			if game.state.stage != "service":
				break
			_choose_event(game, standard)
			game.step()
		_choose_event(game, standard)
		for i in THRESHOLDS.size():
			if hits[i] == 0 and game.state.stars >= THRESHOLDS[i]:
				hits[i] = day
		if game.state.stage != "settlement":
			break
		game.leave_settlement()
	return hits

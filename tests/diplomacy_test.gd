extends SceneTree
## Headless test for what the peoples know (ages, resources, copying) and
## diplomacy (trade pacts, alliances, breaking deals, betrayal, peace, spies,
## allies in battle).
##   godot --headless --path . -s tests/diplomacy_test.gd

var failures := 0


func _initialize() -> void:
	SaveGame.path = "user://saves/test.save"
	SaveGame.delete()
	_run.call_deferred()


func _run() -> void:
	seed(2024)
	var main: Node2D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.clock.speed = 0
	var tr: Tribes = main.tribes
	var kn: Knowledge = tr.knowledge
	var dip: Diplomacy = tr.diplomacy
	var pw: Powers = tr.powers
	var p: Player = main.player
	var col: Colony = main.colony
	var r: Research = main.research
	tr.said.connect(func(t: String) -> void: print("       [juego] ", t))
	for j in main.fauna.of_species("jaguar"):
		j.state = Animal.State.SLEEP
		j.calm_until = 1e9

	print("Ages")
	_check(kn.age_of("selva") == 0 and kn.age_of("dorados") == 1 and kn.age_of("falso_dios") == 2, "Selva in stone, Dorados in bronze, the False God in iron")
	_check(kn.power("falso_dios") > kn.power("dorados") and kn.power("dorados") > kn.power("selva"), "knowing more makes them stronger")
	var v_sel := pw.free_villages("selva")[0]
	var before := tr.conquest.their_strength(v_sel)
	kn.ages["selva"] = 2
	_check(tr.conquest.their_strength(v_sel) > before, "a village with iron is harder to take")
	kn.ages["selva"] = 0

	print("They need what's at hand")
	_check(kn.age_of("jaguar") == 0, "the Black Jaguar starts in stone (no tin in its valley)")
	kn.points["selva"] = Knowledge.AGE_COST[0]
	kn.daily()
	_check(kn.age_of("selva") == 0 and kn.missing("selva").contains("estaño"), "the Selva have no tin near: no bronze (%s)" % kn.describe("selva"))
	_check(kn.age_of("selva") == 0 and kn.points["selva"] <= Knowledge.AGE_COST[0], "they stop there: learning doesn't make tin appear")
	var mats := kn.own_materials("piedra")
	_check("tin" in mats and "copper" in mats, "the Stone Lords mine tin and copper near their cities (%s)" % ", ".join(mats))
	for key in kn.living_peoples():
		var bad := false
		if not tr._people_def(key).get("trader", false) and kn.can_reach(key, 1):
			var own := kn.own_materials(key)
			bad = not ("tin" in own and "copper" in own)
		_check(not bad, "%s: bronze only with copper and tin near (or trading)" % tr._people_def(key)["name"])
	_check(Knowledge.import_chance(30.0) > Knowledge.import_chance(180.0) and Knowledge.import_chance(600.0) > 0.0 and Knowledge.import_chance(INF) == 0.0,
		"caravans: close comes fast, far (through many hands) slow but possible, with no route never")
	# A trader that buys tin straight from the miner... falls out with it:
	# the tin now has to come from hand to hand.
	var relayed := false
	for key in kn.living_peoples():
		var rt := kn.route(key, "tin")
		if rt["path"].size() != 2:
			continue
		var miner: String = rt["path"][0]
		pw.wars.append([key, miner])
		var rt2 := kn.route(key, "tin")
		pw.wars.erase([key, miner])
		if rt2["path"].size() > 2:
			relayed = true
			_check(rt2["cost"] > rt["cost"], "at war with %s, tin reaches %s from hand to hand: %s (cost %d instead of %d)" % [
				tr._people_def(miner)["name"], tr._people_def(key)["name"],
				" → ".join(rt2["path"].map(func(k: String) -> String: return tr._people_def(k)["name"])), int(rt2["cost"]), int(rt["cost"])])
			_check(Knowledge.import_chance(rt2["cost"]) < Knowledge.import_chance(rt["cost"]), "so it comes slower (dearer)")
			break
	_check(relayed, "tin can travel through middlemen")
	var loner := ""
	for key in kn.living_peoples():
		if not tr._people_def(key).get("trader", false) and not ("tin" in kn.own_materials(key)):
			loner = key
			break
	_check(loner == "" or kn.route(loner, "tin")["path"].is_empty(), "a people that doesn't trade gets nothing by caravan")
	var buyer := ""
	for key in kn.living_peoples():
		if tr._people_def(key).get("trader", false) and kn.age_of(key) == 0 and not ("tin" in kn.own_materials(key)):
			buyer = key
	if buyer != "":
		_check(not kn.can_reach(buyer, 1) or "tin" in kn.materials(buyer), "%s has no tin of its own" % tr._people_def(buyer)["name"])
		for d in 120:
			kn._trade_day()
		_check(kn.imported(buyer, "tin") > 0 or kn.route(buyer, "tin")["path"].is_empty(),
			"%s buys tin by caravan, little by little (%d)" % [tr._people_def(buyer)["name"], kn.imported(buyer, "tin")])
	var start := kn.age_of("dorados")
	for d in 400:
		kn.daily()
	_check(kn.age_of("dorados") >= start, "the Dorados keep learning (now %s)" % kn.age_name("dorados"))
	_check(kn.age_of("dorados") <= Knowledge.MAX_AGE, "nobody goes past the gunpowder age yet")

	print("Trade pact")
	for i in pw.free_villages("agua"):
		tr.villages[i]["status"] = Tribes.CONTACT
		tr.villages[i]["attitude"] = 50.0
	_check(dip.can_trade("agua") == "", "the Water Men trust you enough to trade")
	dip.make_trade("agua")
	_check(dip.pact("agua") == Diplomacy.TRADE, "trade pact made")
	var goods := 0
	for item in tr._people_def("agua")["tribute"].keys():
		goods += p.inv.get(item, 0)
	main.clock.total_minutes = 1440.0 * 3 + 600.0
	dip.daily()
	var goods2 := 0
	for item in tr._people_def("agua")["tribute"].keys():
		goods2 += p.inv.get(item, 0)
	_check(goods2 == goods + 1, "a caravan brings their goods")
	var va := pw.free_villages("agua")[0]
	tr.villages[va]["attitude"] = -80.0
	tr.villages[va]["next_raid"] = 0.0
	_check(not tr._wants_raid(va, main.clock.total_minutes), "a trade partner doesn't raid you")
	tr.villages[va]["attitude"] = 50.0

	print("Selling them what they lack")
	for i in pw.free_villages("selva"):
		tr.villages[i]["status"] = Tribes.CONTACT
		tr.villages[i]["attitude"] = 50.0
	_check(not kn.can_reach("selva", 1), "without trade the Selva can't reach bronze")
	dip.make_trade("selva")
	p.inv["copper_ore"] = 0
	p.inv["tin_ore"] = 0
	p.inv["bronze"] = 0
	kn.stock.erase("selva")
	for d in 12:
		main.clock.total_minutes += 1440.0
		kn._trade_day()
	_check(kn.imported("selva", "tin") == 0, "a pact with you, but you have no copper or tin: nothing to buy")
	p.inv["copper_ore"] = 20
	p.inv["tin_ore"] = 20
	var goods_before := 0
	for item in tr._people_def("selva")["tribute"].keys():
		goods_before += p.inv.get(item, 0)
	for d in 3:
		main.clock.total_minutes += 1440.0
		kn._trade_day()
		if kn.imported("selva", "tin") > 0:
			break
	_check(p.inv["tin_ore"] == 19 and kn.imported("selva", "tin") == 1, "their caravan buys 1 tin from you")
	var paid := 0
	for item in tr._people_def("selva")["tribute"].keys():
		paid += p.inv.get(item, 0)
	paid -= goods_before
	_check(paid >= Knowledge.PRICE_BASE, "and pays %d of their goods" % paid)
	_check(kn.rarity("tin") > 0.5, "tin is rare (%d%% of the peoples lack it): it sells dear" % int(kn.rarity("tin") * 100))
	_check(not kn.can_reach("selva", 1), "one load isn't enough to make bronze")
	for d in 40:
		main.clock.total_minutes += 1440.0
		kn._trade_day()
	_check(kn.can_reach("selva", 1), "after %d loads of copper and tin they can make bronze" % Knowledge.IMPORT_NEED)
	_check(p.inv["tin_ore"] == 20 - Knowledge.IMPORT_NEED, "they stop buying once they have enough")
	kn.points["selva"] = Knowledge.AGE_COST[0]
	kn.daily()
	_check(kn.age_of("selva") == 1, "and they reach the bronze age (what they bought is used up)")
	dip.pacts.erase("selva")

	print("Alliance")
	_check(dip.can_ally("agua") == "", "they love you enough to ally")
	dip.make_alliance("agua")
	_check(dip.is_ally("agua"), "allies")
	_check(not pw.war_party_ready("agua"), "allies send no war parties")
	_check(dip.can_ally("falso_dios") != "", "the False God has no allies")
	pw.wars.append(["agua", "ceniza"])
	var vc := pw.free_villages("ceniza")[0]
	_check(dip.help_against(vc) > 0, "against the Ash Clans (their enemies) your allies fight with you (%d)" % dip.help_against(vc))
	_check(dip.help_against(pw.free_villages("dorados")[0]) == 0, "against someone they aren't at war with, they don't")
	var ash_att := dip.attitude("ceniza")
	dip.daily()
	_check(dip.attitude("ceniza") < ash_att, "their enemies see you with them")

	print("Breaking a deal")
	for i in pw.free_villages("cazadores"):
		tr.villages[i]["status"] = Tribes.CONTACT
		tr.villages[i]["attitude"] = 30.0
	var others := dip.attitude("cazadores")
	var theirs := dip.attitude("agua")
	dip.break_pact("agua")
	_check(dip.pact("agua") == "" and dip.attitude("agua") < theirs - 30.0, "they hate it")
	_check(dip.attitude("cazadores") < others, "everyone who hears trusts you less")

	print("Betrayal")
	for i in pw.free_villages("cazadores"):
		tr.villages[i]["attitude"] = 50.0
	dip.make_alliance("cazadores")
	for i in pw.free_villages("cazadores"):
		tr.villages[i]["attitude"] = 0.0
	for k in 300:
		dip._maybe_betray("cazadores")
	_check(not dip.is_ally("cazadores") and pw.is_angry("cazadores"), "an unhappy ally turns on you")

	print("Peace")
	p.inv["meat"] = 10
	p.inv["hide"] = 5
	_check(dip.can_buy_peace("cazadores"), "you can pay for peace")
	dip.buy_peace("cazadores")
	_check(not pw.is_angry("cazadores"), "peace bought")

	print("Spies")
	var spy := col._new_monkey(tr._walkable_near(col.base_cell()), "human")
	spy.tamed = true
	spy.age_days = 9000.0
	spy.state = Monkey.State.IDLE
	spy.task = ""
	var humans := col.humans().size()
	_check(dip.send_spy("dorados", "human"), "a person goes spying")
	_check(col.humans().size() == humans - 1 and dip.spies_to("dorados") == 1, "away from your camp")
	for i in pw.free_villages("dorados"):
		tr.villages[i]["attitude"] = 100.0
	main.clock.total_minutes += 1440.0 * Diplomacy.SPY_DAYS
	var tries := 0
	while dip.spies_to("dorados") > 0 and tries < 3:
		dip._spies_back(main.clock.day())
		tries += 1
	_check(dip.spies_to("dorados") == 0, "the spy comes back (or is caught)")
	if dip.reports.has("dorados"):
		_check(col.humans().size() == humans, "back home")
		var lines: Array = dip.reports["dorados"]["lines"]
		_check(lines.size() >= 3 and str(lines[0]).contains("guerreros"), "a full report: %s" % " / ".join(lines))
	var mk := col._new_monkey(tr._walkable_near(col.base_cell()), "small")
	mk.tamed = true
	mk.age_days = 900.0
	mk.state = Monkey.State.IDLE
	var rep := dip.report("jinetes", false)
	_check(rep.size() == 1 and rep[0].contains("guerreros"), "a monkey only brings signs: %s" % rep[0])

	print("Save")
	var d := tr.save_state()
	_check(d.has("knowledge") and d.has("diplomacy"), "what they know and your treaties are saved")

	print("FAILURES: %d" % failures)
	quit(failures)


func _check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)

extends RefCounted
## The chapter result counts every found penny. Spending is a separate, durable party ledger.
const GOODS := preload("res://campaign/ch01_vendor.json")
var game

func setup(campaign) -> void:
	game=campaign

func balance() -> int:
	return game.silver_wallet()

func offers() -> Array[Dictionary]:
	var result:Array[Dictionary]=[]
	var q=game.quests
	for source:Dictionary in GOODS.data:
		var row:=source.duplicate()
		var allowed:=true
		var owned:=0
		match row.id:
			"stones":
				owned=q.item_count("STONES")
				row.price=maxi(0,q.stone_capacity()-owned)
				allowed=owned<q.stone_capacity()
			"health":
				owned=q.item_count("HEALTH POTION")
				allowed=owned<q.medicine_capacity()
			"antidote":
				# All placed CH02 attackers have PoisonPct=0 in PAINTABLE.INFO.
				allowed=false
				row.description+=" В доступных главах отравление не встречается."
			"key":
				owned=q.item_count("SKELETON KEY")
				allowed=owned<9
			"vigour":
				owned=q.item_count("WATER OF VIGOR")
				allowed=owned<q.medicine_rank()+1
			"fortitude":
				owned=q.item_count("FORTITUDE")
				allowed=game.health_capacity()<30
			"bag","medicine":
				owned=q.item_count("ROCK BAG" if row.id=="bag" else "MEDICINE CHEST")
				if owned>0:row.price=row.next_price
				allowed=owned<2
		row.owned=owned
		row.enabled=allowed and int(row.price)<=balance()
		result.append(row)
	return result

func buy(id:String) -> Dictionary:
	if not game.multiplayer.is_server() or game.chapter_id!="ch01":return {"ok":false,"text":"Лавка закрыта."}
	for row:Dictionary in offers():
		if row.id!=id:continue
		if not row.enabled:return {"ok":false,"text":"Покупка недоступна."}
		var q=game.quests
		var item:String={"stones":"STONES","health":"HEALTH POTION","key":"SKELETON KEY","vigour":"WATER OF VIGOR",
			"fortitude":"FORTITUDE","bag":"ROCK BAG","medicine":"MEDICINE CHEST"}[id]
		q._give("SPENT PENNIES",int(row.price))
		q._give(item,int(row.price) if id=="stones" else 1)
		if id=="stones":q._flags["had_stones"]=true
		return {"ok":true,"text":"Куплено · "+str(row.title)}
	return {"ok":false,"text":"Неизвестный товар."}

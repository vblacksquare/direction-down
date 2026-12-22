extends ModBase
## Example mod: adds one item with an on-hit effect through a hook.
## The item works for anyone who holds it: players, and enemies the director gives it to.

const ITEM := "example_shock_tip"
const PACK := "example_shock"
const CHANCE := 0.2
const DAMAGE_PER_STACK := 0.4


func _mod_init() -> void:
	# Every item belongs to a pack: a chest draws the pack first, by its weight against the others.
	api.pack({"id": PACK, "weight": 10.0})
	api.item({"id": ITEM, "pack": PACK, "rarity": "green"})
	api.on("damage.after", _on_damage_after)
	api.log("registered %s" % ITEM)


func _on_damage_after(ctx: Dictionary) -> void:
	# Only real attacks (proc > 0) trigger it, so the extra hit can't chain into itself.
	if ctx.proc <= 0.0 or ctx.amount <= 0.0 or ctx.killed:
		return
	var world: World = ctx.world
	var stacks := world.ref_stacks(ctx.attacker, ITEM)
	if stacks <= 0 or not Combat.roll(world, ctx.attacker, CHANCE):
		return
	world.counters["enemy_items_procs"] += 1 if ctx.attacker.kind == "enemy" else 0
	world.push_event(["fx", "shock", world.ref_pos(ctx.target)])
	Combat.deal(world, ctx.attacker, ctx.target, ctx.amount * DAMAGE_PER_STACK * stacks, "magical", 0.0, {"source": ITEM})

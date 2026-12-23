class_name PlayerDress
## Client: what mods change on a hero's drawn body, after the game has made it: a weapon of their own in the hand
## (WeaponDef.view), the looks it wears (World.set_look) and the hooks "player.dressed" and "nameplate.show".

const HELD := &"HeldWeapon"
## The bones a weapon rides, the first the skeleton has.
const HAND_BONES: Array[String] = ["polearm", "hand.R", "hand_r", "RightHand"]


## The body has just been built (again).
static func built(p: Player) -> void:
	if p.world == null or p.world.is_bot:
		return
	_hold(p)
	LookView.dress_player(p, true)
	if not Hooks.has_handlers("player.dressed"):
		return
	var ctx := Hooks.emit("player.dressed", {"world": p.world, "player": p.peer_id, "local": p.is_local,
		"character": p.character, "visual": p.visual, "figure": p._figure, "skeleton": p.skeleton(),
		"nameplate": p._tag, "worn": true})
	if not ctx.worn and p.accessories:
		p.accessories.show_items({})
		p.accessories.off = true


## What the hero carries has changed.
static func items_changed(p: Player) -> void:
	if p.visual == null or p.world == null or p.world.is_bot:
		return
	_hold(p)
	if p.visual.has_meta("look"):
		LookView.dress_player(p, true)


## The text over a teammate's head, when a mod has a say in it.
static func nameplate(label: Label3D, p: Player, text: String, color: Color) -> void:
	var ctx := Hooks.emit("nameplate.show", {"world": p.world, "player": p.peer_id, "label": label, "text": text,
		"color": color, "visible": true})
	label.visible = bool(ctx.visible)
	if label.text != str(ctx.text):
		label.text = str(ctx.text)
	if label.modulate != ctx.color:
		label.modulate = ctx.color


## The weapon in the hand: the first of the hero's weapons with a view of its own takes the place of the polearm.
static func _hold(p: Player) -> void:
	var sk := p.skeleton()
	if sk == null or p._figure == null:
		return
	var want := ""
	for id: String in p.ability_state:
		var def: AbilityDef = Content.abilities.get(id)
		if def and def.weapon and def.weapon.view.is_valid():
			want = id
			break
	var had: Array = p._figure.get_meta(HELD, ["", null])
	if had[0] == want:
		return
	if is_instance_valid(had[1]):
		(had[1] as Node).queue_free()
	var bone := ""
	for name in HAND_BONES:
		if bone == "" and sk.find_bone(name) >= 0:
			bone = name
	var holder: Node3D = null
	if want != "" and bone != "":
		holder = ViewNodes.make((Content.abilities[want] as AbilityDef).weapon.view, p.world, {"kind": "held",
			"def_id": want, "player": p.peer_id})
	var at: BoneAttachment3D = null
	if holder:
		at = BoneAttachment3D.new()
		sk.add_child(at)
		at.bone_name = bone
		at.add_child(holder)
		for mi: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
			mi.set_meta("worn", true)
	Models.hide_polearm(p._figure, holder != null)
	p._figure.set_meta(HELD, [want, at])

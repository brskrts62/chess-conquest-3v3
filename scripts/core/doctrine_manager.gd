class_name DoctrineManager
extends RefCounted
## Single source of truth for the 5 Commander Doctrines (5x3 Seals — 100% FIDE-safe).
## Mapped to existing GameTypes.PieceRole IDs to preserve full lobby & network compatibility.

const GameTypes = preload("res://scripts/core/game_types.gd")

const DOCTRINE_ORDER: Array[int] = [
	GameTypes.PieceRole.KNIGHT,
	GameTypes.PieceRole.BISHOP,
	GameTypes.PieceRole.ROOK,
	GameTypes.PieceRole.QUEEN,
	GameTypes.PieceRole.PAWN,
]

const DOCTRINES: Dictionary = {
	GameTypes.PieceRole.KNIGHT: {
		"role": GameTypes.PieceRole.KNIGHT,
		"code": "N",
		"id": "tactician",
		"name_key": "DOCTRINE_TACTICIAN_NAME",
		"crest_key": "DOCTRINE_TACTICIAN_CREST",
		"desc_key": "DOCTRINE_TACTICIAN_DESC",
		"seals": [
			{
				"id": "tactician_swap",
				"slot": 0,
				"hotkey": "Q",
				"name_key": "SEAL_TAC_Q_NAME",
				"desc_key": "SEAL_TAC_Q_DESC",
				"icon": "tool_strike",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
			{
				"id": "tactician_tempo",
				"slot": 1,
				"hotkey": "W",
				"name_key": "SEAL_TAC_W_NAME",
				"desc_key": "SEAL_TAC_W_DESC",
				"icon": "tool_shield",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
			{
				"id": "tactician_plunder",
				"slot": 2,
				"hotkey": "E",
				"name_key": "SEAL_TAC_E_NAME",
				"desc_key": "SEAL_TAC_E_DESC",
				"icon": "tool_insight",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
		],
	},
	GameTypes.PieceRole.BISHOP: {
		"role": GameTypes.PieceRole.BISHOP,
		"code": "B",
		"id": "analyst",
		"name_key": "DOCTRINE_ANALYST_NAME",
		"crest_key": "DOCTRINE_ANALYST_CREST",
		"desc_key": "DOCTRINE_ANALYST_DESC",
		"seals": [
			{
				"id": "analyst_split",
				"slot": 0,
				"hotkey": "Q",
				"name_key": "SEAL_ANA_Q_NAME",
				"desc_key": "SEAL_ANA_Q_DESC",
				"icon": "tool_strike",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
			{
				"id": "analyst_hint",
				"slot": 1,
				"hotkey": "W",
				"name_key": "SEAL_ANA_W_NAME",
				"desc_key": "SEAL_ANA_W_DESC",
				"icon": "tool_shield",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
			{
				"id": "analyst_domain_shift",
				"slot": 2,
				"hotkey": "E",
				"name_key": "SEAL_ANA_E_NAME",
				"desc_key": "SEAL_ANA_E_DESC",
				"icon": "tool_insight",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
		],
	},
	GameTypes.PieceRole.ROOK: {
		"role": GameTypes.PieceRole.ROOK,
		"code": "R",
		"id": "strategist",
		"name_key": "DOCTRINE_STRATEGIST_NAME",
		"crest_key": "DOCTRINE_STRATEGIST_CREST",
		"desc_key": "DOCTRINE_STRATEGIST_DESC",
		"seals": [
			{
				"id": "strategist_time",
				"slot": 0,
				"hotkey": "Q",
				"name_key": "SEAL_STR_Q_NAME",
				"desc_key": "SEAL_STR_Q_DESC",
				"icon": "tool_strike",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
			{
				"id": "strategist_iron_defense",
				"slot": 1,
				"hotkey": "W",
				"name_key": "SEAL_STR_W_NAME",
				"desc_key": "SEAL_STR_W_DESC",
				"icon": "tool_shield",
				"defense_only": true,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
			{
				"id": "strategist_shield_seal",
				"slot": 2,
				"hotkey": "E",
				"name_key": "SEAL_STR_E_NAME",
				"desc_key": "SEAL_STR_E_DESC",
				"icon": "tool_insight",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
		],
	},
	GameTypes.PieceRole.QUEEN: {
		"role": GameTypes.PieceRole.QUEEN,
		"code": "Q",
		"id": "champion",
		"name_key": "DOCTRINE_CHAMPION_NAME",
		"crest_key": "DOCTRINE_CHAMPION_CREST",
		"desc_key": "DOCTRINE_CHAMPION_DESC",
		"seals": [
			{
				"id": "champion_gambit",
				"slot": 0,
				"hotkey": "Q",
				"name_key": "SEAL_CHA_Q_NAME",
				"desc_key": "SEAL_CHA_Q_DESC",
				"icon": "tool_strike",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
			{
				"id": "champion_escalate",
				"slot": 1,
				"hotkey": "W",
				"name_key": "SEAL_CHA_W_NAME",
				"desc_key": "SEAL_CHA_W_DESC",
				"icon": "tool_shield",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": true,
				"needs_category_choice": false,
			},
			{
				"id": "champion_domain_will",
				"slot": 2,
				"hotkey": "E",
				"name_key": "SEAL_CHA_E_NAME",
				"desc_key": "SEAL_CHA_E_DESC",
				"icon": "tool_insight",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": true,
			},
		],
	},
	GameTypes.PieceRole.PAWN: {
		"role": GameTypes.PieceRole.PAWN,
		"code": "P",
		"id": "opportunist",
		"name_key": "DOCTRINE_OPPORTUNIST_NAME",
		"crest_key": "DOCTRINE_OPPORTUNIST_CREST",
		"desc_key": "DOCTRINE_OPPORTUNIST_DESC",
		"seals": [
			{
				"id": "opportunist_double",
				"slot": 0,
				"hotkey": "Q",
				"name_key": "SEAL_OPP_Q_NAME",
				"desc_key": "SEAL_OPP_Q_DESC",
				"icon": "tool_strike",
				"defense_only": false,
				"mc_only": true,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
			{
				"id": "opportunist_counter",
				"slot": 1,
				"hotkey": "W",
				"name_key": "SEAL_OPP_W_NAME",
				"desc_key": "SEAL_OPP_W_DESC",
				"icon": "tool_shield",
				"defense_only": true,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
			{
				"id": "opportunist_silence",
				"slot": 2,
				"hotkey": "E",
				"name_key": "SEAL_OPP_E_NAME",
				"desc_key": "SEAL_OPP_E_DESC",
				"icon": "tool_insight",
				"defense_only": false,
				"mc_only": false,
				"requires_tier_below_3": false,
				"needs_category_choice": false,
			},
		],
	},
}


static func get_doctrine(role_id: int) -> Dictionary:
	if DOCTRINES.has(role_id):
		return (DOCTRINES[role_id] as Dictionary).duplicate(true)
	return (DOCTRINES[GameTypes.PieceRole.KNIGHT] as Dictionary).duplicate(true)


static func get_all_doctrines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for role_id: int in DOCTRINE_ORDER:
		out.append(get_doctrine(role_id))
	return out


static func get_seals_for_role(role_id: int) -> Array[Dictionary]:
	var doc: Dictionary = get_doctrine(role_id)
	var out: Array[Dictionary] = []
	for raw_seal: Variant in doc.get("seals", []):
		if raw_seal is Dictionary:
			out.append((raw_seal as Dictionary).duplicate(true))
	return out


static func get_seal(role_id: int, slot_idx: int) -> Dictionary:
	var seals: Array[Dictionary] = get_seals_for_role(role_id)
	if slot_idx < 0 or slot_idx >= seals.size():
		return {}
	return seals[slot_idx]


static func get_seal_by_id(seal_id: String) -> Dictionary:
	for role_id: int in DOCTRINE_ORDER:
		for seal: Dictionary in get_seals_for_role(role_id):
			if str(seal.get("id", "")) == seal_id:
				return seal
	return {}


static func can_use_seal(seal: Dictionary, context: Dictionary) -> Dictionary:
	if seal.is_empty():
		return {"ok": false, "reason": "invalid_seal"}
	if int(context.get("charges", 0)) <= 0:
		return {"ok": false, "reason": "no_charges"}
	if not bool(context.get("in_duel", false)):
		return {"ok": false, "reason": "only_during_duel"}
	if bool(context.get("already_answered", false)):
		return {"ok": false, "reason": "already_answered"}
	if bool(context.get("silenced", false)):
		return {"ok": false, "reason": "silenced"}
	if bool(seal.get("defense_only", false)) and not bool(context.get("is_defender", false)):
		return {"ok": false, "reason": "defense_only"}
	if bool(seal.get("mc_only", false)) and str(context.get("q_type", "multiple_choice")) != "multiple_choice":
		return {"ok": false, "reason": "only_multiple_choice"}
	if bool(seal.get("requires_tier_below_3", false)) and int(context.get("tier", 1)) >= 3:
		return {"ok": false, "reason": "already_tier_3"}
	return {"ok": true, "reason": ""}

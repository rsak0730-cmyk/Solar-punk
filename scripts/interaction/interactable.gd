class_name Interactable
extends Node3D

signal interaction_completed(actor: Node, outcome: Dictionary)


func is_interaction_available(_actor: Node) -> bool:
	return false


func get_interaction_prompt(_actor: Node) -> String:
	return ""


func perform_interaction(_actor: Node) -> Dictionary:
	return {"ok": false, "error": "This target does not implement an interaction."}


func execute_interaction(actor: Node) -> Dictionary:
	if not is_interaction_available(actor):
		return {"ok": false, "error": "This interaction is no longer available."}
	var outcome: Dictionary = perform_interaction(actor)
	if bool(outcome.get("ok", false)):
		interaction_completed.emit(actor, outcome)
	return outcome

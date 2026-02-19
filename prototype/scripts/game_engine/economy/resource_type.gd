extends RefCounted
class_name ResourceType
## Domain model for a single resource (raw material, refined material, or component).

var id: String
var name: String
var category: String
var description: String

# Raw materials: where and how gathered
var source: String       # e.g. forest, bog_iron_pit, sheep
var gather_method: String # e.g. logging, foraging, extraction
var seasonal: String      # optional, e.g. summer

# Refined materials / components: production chain
var produced_from: String # input resource id
var produced_in: String   # building id
var ratio: String         # e.g. "1 bog_iron → 1 iron"


func _init(
	p_id: String,
	p_name: String,
	p_category: String,
	p_description: String,
	p_source: String = "",
	p_gather_method: String = "",
	p_seasonal: String = "",
	p_produced_from: String = "",
	p_produced_in: String = "",
	p_ratio: String = ""
) -> void:
	id = p_id
	name = p_name
	category = p_category
	description = p_description
	source = p_source
	gather_method = p_gather_method
	seasonal = p_seasonal
	produced_from = p_produced_from
	produced_in = p_produced_in
	ratio = p_ratio


func is_raw() -> bool:
	return source != "" or gather_method != ""


func is_produced() -> bool:
	return produced_from != "" and produced_in != ""

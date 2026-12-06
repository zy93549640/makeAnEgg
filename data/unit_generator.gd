extends RefCounted

const RULES: JSON = preload("res://data/unit_rules.json")

static func _budget(rng: RandomNumberGenerator, bands: Array, step: int) -> int:
	var ticket := rng.randi_range(1, 100)
	for band in bands:
		ticket -= int(band.chance)
		if ticket <= 0:
			return int(band.low) + step * rng.randi_range(0, int((band.high - band.low) / step))
	return 0

static func _allocate(rng: RandomNumberGenerator, attributes: Array, kind: String, weights: PackedFloat64Array, budget: int, step: int) -> Dictionary:
	var values := {}
	var candidates: Array[int] = []
	for i in attributes.size():
		var stat: Dictionary = attributes[i]
		values[stat.id] = int(stat[kind][0])
		budget -= int(stat[kind][0])
		if stat[kind][0] < stat[kind][1]:
			candidates.append(i)
	while budget > 0:
		var total := 0.0
		for i in candidates:
			total += weights[i]
		var roll := rng.randf() * total
		for j in candidates.size():
			var i := candidates[j]
			roll -= weights[i]
			if roll <= 0.0 or j == candidates.size() - 1:
				var stat: Dictionary = attributes[i]
				values[stat.id] += step
				budget -= step
				if values[stat.id] >= stat[kind][1]:
					candidates.remove_at(j)
				break
	return values

static func generate(unit_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = unit_seed
	var config: Dictionary = RULES.data
	var p: Dictionary = config.parameters
	var attributes: Array = config.attributes
	var remaining := range(attributes.size())
	var tendencies := {}
	var factors := PackedFloat64Array()
	factors.resize(attributes.size())
	factors.fill(p.normal)
	for role in ["primary", "secondary", "weak"]:
		var slot := rng.randi_range(0, remaining.size() - 1)
		var i: int = remaining.pop_at(slot)
		tendencies[role] = attributes[i].id
		factors[i] = p[role]
	var b := _budget(rng, config.budgets.initial, p.initial_step)
	var g := _budget(rng, config.budgets.aptitude, p.aptitude_step)
	var apt_weights := PackedFloat64Array()
	for i in attributes.size():
		factors[i] *= rng.randf_range(p.initial_noise_min, p.initial_noise_max)
		var independent := rng.randf_range(p.aptitude_noise_min, p.aptitude_noise_max)
		apt_weights.append(lerpf(independent, factors[i], p.inheritance))
	var initial := _allocate(rng, attributes, "initial", factors, b, p.initial_step)
	var aptitudes := _allocate(rng, attributes, "aptitude", apt_weights, g, p.aptitude_step)
	return {"seed": str(unit_seed), "rules_version": int(p.version), "tendencies": tendencies,
			"initial_budget": b, "aptitude_budget": g, "level": 0, "initial": initial,
			"aptitudes": aptitudes, "base": initial.duplicate(), "current_hp": initial.hp}

## Resolve an enemy's first appearance from its saved birth stats and growth seed.
static func encounter_stats(unit: Dictionary, level: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(unit.growth_seed)
	var base: Dictionary = unit.initial.duplicate()
	for _step in range(level):
		for stat in RULES.data.attributes:
			var rate := int(unit.aptitudes[stat.id])
			@warning_ignore("integer_division")
			var gain := rate / 100
			if rng.randi_range(0, 99) < rate % 100:
				gain += 1
			base[stat.id] = int(base[stat.id]) + gain
	return base

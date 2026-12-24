extends RefCounted
## Every plant in the grove and what each earned day does to it. No graphics and no files here:
## main.gd calls grow_to() after days are earned, garden_view.gd draws the plants, save_store.gd keeps them.
##
## Ages count earned days, not calendar days. A plant's age is how many days were earned since its
## planting day. A seed that lands on earned day N gets planting day N + 1, so it sprouts on the next
## earned day. Each day draws its own random numbers, seeded by the day's number, so earning 30 days
## at once gives exactly the plants that 30 single days give.
const World := preload("res://world/world.gd")
const Rocks := preload("res://world/rocks/rocks.gd")

## Tree growth as [stage, first age in earned days]. Tune the timeline here.
const TREE_STAGES := [["seed", 0], ["leaves", 1], ["stem", 4], ["sapling", 12], ["young", 25], ["mature", 45]]
## Flower growth as [stage, first age]. A seed waiting on the ground has a negative age.
const FLOWER_STAGES := [["sprout", 0], ["leaves", 2], ["bloom", 5]]
const TREE_SEEDS_FROM := 45
const FLOWER_SEEDS_FROM := 5

## Flower patches start from these plants on these days, then spread by seed:
## one patch by the near bank, one at the forest edge across the lake.
const FOUNDERS := [
	["Daisy", Vector2(-8.6, 5.4), 5], ["Daisy", Vector2(-9.3, 4.8), 5], ["Daisy", Vector2(-8.0, 6.1), 6],
	["Daffodil", Vector2(5.6, -10.8), 8], ["Daffodil", Vector2(6.4, -11.3), 8], ["Daffodil", Vector2(4.9, -11.4), 9],
]

## Density settings. Change these to make the grove fuller or emptier.
const MAX_FLOWERS := 240
const FLOWER_SEED_CHANCE := 0.3
const FLOWER_SEED_REACH := Vector2(0.4, 1.8)
const FLOWER_SPACING := 0.25
## At most this many flowers may stand within 1.2 m of a new one.
const FLOWER_CROWD := 14
## The main tree and its offspring together.
const MAX_TREES := 3
const TREE_SEED_CHANCE := 0.05
## Heavy tree seeds fall in any direction, carried by wind and animals.
const TREE_SEED_REACH := Vector2(5.0, 12.0)
const TREE_SPACING := 9.0
## Landing spots a seed tries before it is lost.
const ATTEMPTS := 4
## Ground where nothing new grows: the open meadow in front of the lake.
const OPEN_GROUND := Rect2(-5.0, 3.0, 13.0, 7.0)
## Clear ground around the main tree's roots, in meters.
const ROOT_SPACE := 2.4
## Trees keep this far from the lines of sight to the waterfall and to the main tree.
const VIEW_LANE := 3.0
const FLOWER_AREA := Rect2(-15.0, -13.0, 30.0, 21.5)
## Seedling trees take root only at the far right edge, where they frame the view, and on the far
## shore behind the lake, where a smaller tree adds depth. Elsewhere they would crowd the main tree.
const TREE_AREAS := [Rect2(16.0, -12.0, 3.5, 15.0), Rect2(-1.0, -12.6, 7.0, 1.8)]
const WORLD_SEED := 6271


class Plant:
	var id := 0
	## "tree" or "flower".
	var kind := "tree"
	## Cherry, Oak, Pine, Daisy or Daffodil. Empty for the main tree, which shows the species chosen in the menu.
	var species := ""
	## Position on the ground as world x and z.
	var spot := Vector2.ZERO
	var planted_on := 0
	## The plant whose seed this grew from, or -1.
	var parent := -1

	func age(day: int) -> int:
		return day - planted_on


var plants: Array[Plant] = []
## The last earned-day count already simulated.
var day := 0
var next_id := 0
## Seeds that found no place to land.
var lost_seeds := 0
## How many trees and flowers there are, kept up to date by add_plant().
var counts := {"tree": 0, "flower": 0}


static func stage_of(stages: Array, age: int) -> String:
	var found: String = stages[0][0]
	for entry: Array in stages:
		if age >= entry[1]:
			found = entry[0]
	return found


static func tree_stage(age: int) -> String:
	return stage_of(TREE_STAGES, age)


static func flower_stage(age: int) -> String:
	return "seed" if age < 0 else stage_of(FLOWER_STAGES, age)


static func stage_start(stages: Array, stage: String) -> int:
	for entry: Array in stages:
		if entry[0] == stage:
			return entry[1]
	return 0


## The last age that still belongs to `stage`. The final stage never ends, so it returns its start.
static func stage_end(stages: Array, stage: String) -> int:
	for i in stages.size() - 1:
		if stages[i][0] == stage:
			return stages[i + 1][1] - 1
	return stage_start(stages, stage)


## Simulates every earned day after `day` up to `earned_days`. `main_species` is the species chosen in
## the menu. `land` answers height_at() and steepness_at(). Returns the seeds that landed, for animation,
## as {"plant": new plant id, "parent": parent id, "day": day it landed}.
func grow_to(earned_days: int, main_species: String, land) -> Array:
	if plants.is_empty():
		add_plant("tree", "", World.TREE_SPOT, 0, -1)
	var landed := []
	while day < earned_days:
		day += 1
		landed.append_array(simulate_day(day, main_species, land))
	return landed


func simulate_day(today: int, main_species: String, land) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = WORLD_SEED * 100003 + today
	for founder: Array in FOUNDERS:
		if founder[2] == today and fits_flower(founder[1], land):
			add_plant("flower", founder[0], founder[1], today, -1)
	var landed := []
	for parent: Plant in plants.duplicate():
		var age: int = parent.age(today)
		if parent.kind == "flower" and age >= FLOWER_SEEDS_FROM and rng.randf() < FLOWER_SEED_CHANCE:
			if count("flower") < MAX_FLOWERS:
				var spot: Variant = scatter(parent, FLOWER_SEED_REACH, 1.2, rng, func(s): return fits_flower(s, land) and rng.randf() < flower_liking(s, land))
				if spot != null:
					landed.append({"plant": add_plant("flower", parent.species, spot, today + 1, parent.id).id, "parent": parent.id, "day": today})
		elif parent.kind == "tree" and age >= TREE_SEEDS_FROM and rng.randf() < TREE_SEED_CHANCE:
			if count("tree") < MAX_TREES:
				var spot: Variant = scatter(parent, TREE_SEED_REACH, PI, rng, func(s): return fits_tree(s, land))
				if spot != null:
					var species: String = parent.species if parent.species != "" else main_species
					landed.append({"plant": add_plant("tree", species, spot, today + 1, parent.id).id, "parent": parent.id, "day": today})
	return landed


## Throws a seed downwind, give or take `spread` radians, and returns the first spot `fits` accepts,
## or null after ATTEMPTS misses.
func scatter(parent: Plant, reach: Vector2, spread: float, rng: RandomNumberGenerator, fits: Callable) -> Variant:
	var downwind := World.WIND_DIRECTION.angle()
	for attempt in ATTEMPTS:
		var angle := downwind + rng.randf_range(-spread, spread)
		var spot := parent.spot + Vector2.from_angle(angle) * rng.randf_range(reach.x, reach.y)
		spot = spot.snapped(Vector2(0.001, 0.001))
		if fits.call(spot):
			return spot
	lost_seeds += 1
	return null


## Dry, gentle, open ground with room around it: not water, sand, rock, steep slope, open meadow or roots.
func fits_flower(spot: Vector2, land) -> bool:
	if not FLOWER_AREA.has_point(spot) or OPEN_GROUND.has_point(spot) or blocked(spot, land, 0.28, 0.3):
		return false
	var crowd := 0
	for plant in plants:
		var gap := spot.distance_to(plant.spot)
		if plant.kind == "tree" and gap < 0.8:
			return false
		if plant.kind == "flower":
			if gap < FLOWER_SPACING:
				return false
			if gap < 1.2:
				crowd += 1
	return crowd < FLOWER_CROWD


func fits_tree(spot: Vector2, land) -> bool:
	if not TREE_AREAS.any(func(area: Rect2) -> bool: return area.has_point(spot)):
		return false
	if OPEN_GROUND.has_point(spot) or blocked(spot, land, 0.4, 0.25):
		return false
	if in_view_lane(spot, World.FALLS_SPOT) or in_view_lane(spot, World.TREE_SPOT) or behind_main_tree(spot):
		return false
	for plant in plants:
		if plant.kind == "tree" and spot.distance_to(plant.spot) < TREE_SPACING:
			return false
	return true


func blocked(spot: Vector2, land, lowest: float, steepest: float) -> bool:
	if spot.distance_to(World.TREE_SPOT) < ROOT_SPACE:
		return true
	if land.height_at(spot.x, spot.y) < lowest or land.steepness_at(spot.x, spot.y) > steepest:
		return true
	for rock: Array in Rocks.PLACED + Rocks.FORMER:
		if spot.distance_to(Vector2(rock[1], rock[2])) < 0.45 * rock[3] + 0.2:
			return true
	return false


## Right behind the main tree as the camera sees it, where another crown would muddle its silhouette.
func behind_main_tree(spot: Vector2) -> bool:
	var toward := (World.TREE_SPOT - World.CAMERA_SPOT).normalized()
	var offset := spot - World.TREE_SPOT
	return offset.dot(toward) > 0.0 and absf(offset.x * toward.y - offset.y * toward.x) < VIEW_LANE + 0.5


func in_view_lane(spot: Vector2, target: Vector2) -> bool:
	var closest := Geometry2D.get_closest_point_to_segment(spot, World.CAMERA_SPOT, target)
	return spot.distance_to(closest) < VIEW_LANE


## 0 to 1: how well a flower likes a spot. Flowers like the water's edge and the shade near the forest,
## and dislike slopes. A seed only takes root if a random draw falls below this.
func flower_liking(spot: Vector2, land) -> float:
	var near_water := 0.0
	for reach: float in [1.0, 2.0, 3.5]:
		for i in 8:
			var probe := spot + Vector2.from_angle(i * TAU / 8.0) * reach
			if land.height_at(probe.x, probe.y) < 0.0:
				near_water = maxf(near_water, 1.0 - reach / 4.5)
	var shade := smoothstep(-6.0, -10.0, spot.y)
	return clampf(0.3 + 0.45 * near_water + 0.35 * shade - 2.0 * land.steepness_at(spot.x, spot.y), 0.05, 1.0)


func add_plant(kind: String, species: String, spot: Vector2, planted_on: int, parent: int) -> Plant:
	var plant := Plant.new()
	plant.id = next_id
	plant.kind = kind
	plant.species = species
	plant.spot = spot
	plant.planted_on = planted_on
	plant.parent = parent
	next_id += 1
	plants.append(plant)
	counts[kind] += 1
	return plant


func count(kind: String) -> int:
	return counts[kind]


func to_dict() -> Dictionary:
	var rows := []
	for plant in plants:
		rows.append([plant.id, plant.kind, plant.species, plant.spot.x, plant.spot.y, plant.planted_on, plant.parent])
	return {"day": day, "next_id": next_id, "lost_seeds": lost_seeds, "plants": rows}


## Fills an empty garden from saved data. Returns false, leaving the garden empty, if anything is malformed.
func read(data: Variant) -> bool:
	if not data is Dictionary or not data.get("plants") is Array:
		return false
	for key in ["day", "next_id", "lost_seeds"]:
		if not data.get(key) is float or data[key] < 0 or data[key] != floor(data[key]):
			return false
	var ids := {}
	for row: Variant in data.plants:
		if not row is Array or row.size() != 7 or not row[1] in ["tree", "flower"] or not row[2] is String:
			return false
		for i in [0, 3, 4, 5, 6]:
			if not row[i] is float:
				return false
		if ids.has(int(row[0])) or int(row[0]) >= data.next_id or int(row[5]) > data.day + 1:
			return false
		ids[int(row[0])] = true
	for row: Array in data.plants:
		add_plant(row[1], row[2], Vector2(row[3], row[4]), int(row[5]), int(row[6])).id = int(row[0])
	day = int(data.day)
	next_id = int(data.next_id)
	lost_seeds = int(data.lost_seeds)
	return true

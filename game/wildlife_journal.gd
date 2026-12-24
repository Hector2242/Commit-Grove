extends RefCounted
## Each entry needs a visible event, independently of the habitat unlock date.
const ENTRIES := {
	"star": [1,"Shooting star","A clear night sky"],
	"snow": [1,"First snowfall","Snow settling on the grove"],
	"catch": [160,"Salmon catch","A bear lifting a salmon from the water"],
	"owl": [220,"Owl hunt","A low hunting pass at dusk"],
	"wolf": [280,"Wolf sighting","A wolf out of the trees"],
	"family": [320,"Deer family","A doe and fawn together"],
	"stag": [365,"White stag","An ivory stag under the aurora"]
}


static func visible(actor: Node3D, camera: Camera3D) -> bool:
	return actor and actor.is_visible_in_tree() and camera.is_position_in_frustum(actor.global_position)


static func observe(world, wildlife) -> Array[String]:
	var found: Array[String] = []
	var camera: Camera3D = world.get_node("Camera")
	var weather = world.weather
	if weather.meteor() > 0.12:
		found.append("star")
	if weather.snow>0.55 and weather.condition=="snow":
		found.append("snow")
	var bear = wildlife.bear
	if visible(bear,camera):
		var school = bear.school
		var age: float = school.now-school.pass_by.strike
		if school.pass_by.hooked and age>=0.18 and age<2.52 and school.shoal.enabled:
			found.append("catch")
	var night = wildlife.night
	if night and visible(night.owl,camera) and night.diving:
		found.append("owl")
	if night and visible(night.wolf,camera) and night.wolf.position.z > -11.8:
		found.append("wolf")
	var year = wildlife.ecology.year if wildlife.ecology else null
	if year:
		if visible(wildlife.fawn,camera) and visible(wildlife.doe,camera) and wildlife.fawn.position.distance_to(wildlife.doe.position)<2.9:
			found.append("family")
		if year.aurora>0.64 and visible(year.stag,camera):
			found.append("stag")
	return found

extends Node3D
## The herd interrupts its active gait only when a resident senses danger.
const Trail := preload("res://world/wildlife/trail.gd")
const Walker := preload("res://world/wildlife/walker.gd")
const Ground := preload("res://world/wildlife/ground_sense.gd")
const Needs := preload("res://world/wildlife/needs.gd")
var elk: Walker
var elk_clock := 0.0
var fleeing := []
var started := -1.0
var hidden := false
var scent := Vector2.INF
var last := -1.0
var cover := {}
var ground: Ground
var next_scan := 0.0
var calm := 1.0
var cover_checked := false
var first_fade := INF


func setup_elk(terrain: Node, session: int) -> void:
	elk = Walker.new()
	add_child(elk)
	elk.setup(terrain,"Buck",0.585,null,session ^ 478)
	elk.trail.kind = "Elk"
	elk.trail.needs = Needs.new("Elk",session)
	elk.trail.needs.home = Vector2(6.6,-17.0)
	elk.trail.needs.water = Vector2(7.4,-12.7)
	var rng := RandomNumberGenerator.new()
	rng.seed = session ^ 297
	var first := elk.trail.needs.home
	for i in 16:
		var p := first + Vector2(rng.randf_range(-2.8,2.8),rng.randf_range(-1.8,1.8))
		if elk.trail.passable(p) and elk.trail.room_to_turn(p) and elk.trail.footing(p,0.0):
			first = p
			break
	elk.trail.relocate(first,rng.randf_range(-PI,PI),0.0)
	for mat in elk.layers:
		if mat.shader == Walker.Coat:
			mat.set_shader_parameter("elk",true)

func append_leg(track: Trail, start: Vector2, end: Vector2, yaw: float, speed: float, stride: float, rest: float) -> void:
	var leg := Trail.Outing.new()
	if not track.outings.is_empty():
		leg.start = track.outings[-1].finish()
		leg.base = track.outings[-1].cycles()
	leg.origin = start
	leg.departure = start
	leg.control = start.lerp(end,0.5)
	leg.goal = end
	leg.facing = yaw
	var delta := end-start
	leg.arc = angle_difference(yaw,atan2(delta.x,delta.y))
	leg.steps = maxf(1.,ceil(absf(leg.arc)*1.2))
	leg.turn = leg.steps*(0.34 if speed>1.0 else 0.72)
	leg.strides = maxf(1.,round(delta.length()/stride))
	leg.travel = Trail.RAMP+delta.length()/speed
	leg.pause = rest
	leg.alert = speed>1.0
	track.outings.append(leg)


func wolf_danger(actor: Walker, wolf: Node3D, distance: float) -> float:
	if not wolf or not wolf.is_visible_in_tree():
		return 0.0
	var delta := wolf.position-actor.position
	if delta.length_squared()>distance*distance:
		return 0.0
	var facing := Vector2(sin(actor.rotation.y),cos(actor.rotation.y))
	var toward := Vector2(delta.x,delta.z).normalized()
	var heard := delta.length()<5.65
	var seen := facing.dot(toward)>-0.46 and ground.sight(actor.position+Vector3.UP*1.03,wolf.position+Vector3.UP*0.84)
	return 1.0-smoothstep(3.7,distance,delta.length()) if seen or heard else 0.0


func cover_score(point: Vector2, threat: Vector2) -> float:
	var shelter := 0.0
	for rock in ground.obstacles:
		var gap := point.distance_to(Vector2(rock.x,rock.y))-rock.z
		shelter = maxf(shelter,1.0-smoothstep(0.53,2.15,gap))
	if threat.is_finite():
		var eye := Vector3(threat.x,ground.terrain.height_at(threat.x,threat.y)+0.87,threat.y)
		var flank := Vector3(point.x,ground.terrain.height_at(point.x,point.y)+0.89,point.y)
		if not ground.sight(eye,flank):
			shelter += 1.65
	return shelter


func escape_goal(actor: Walker, start: Vector2, danger: Vector2, other: Vector2, yaw: float, continuing: bool) -> Vector2:
	var away := danger.direction_to(start) if danger.is_finite() else Vector2(0.0,1.0)
	var forward := Vector2(sin(yaw),cos(yaw))
	var best := -INF
	var result := start
	for i in 19:
		var offset := (1.0 if i%2==1 else -1.0)*ceilf(i/2.0)*0.34
		var direction := away.rotated(offset)
		for reach in [6.7,4.6,2.7,1.48]:
			var candidate: Vector2 = start+direction*reach
			if not actor.trail.passable(candidate,0.06) or not actor.trail.room_to_turn(candidate):
				continue
			var gain := candidate.distance_to(danger)-start.distance_to(danger) if danger.is_finite() else 0.0
			if continuing and danger.is_finite() and gain<0.48:
				continue
			var score: float = direction.dot(away)*2.5 + 0.35*direction.dot(forward) + 0.19*reach
			var shelter := cover_score(candidate,danger)
			score += shelter*1.48
			if danger.is_finite():
				score += gain*(0.76 if continuing else 0.36)
			if other.is_finite():
				var gap := candidate.distance_to(other)
				score -= absf(3.1-gap)*0.31
			if score>best and ground.clear_segment(start,candidate,0.58,0.26):
				best = score
				result = candidate
				if shelter>=(1.6 if danger.is_finite() else 0.70):
					break
	return result


func escape(visitors, time: float, first: Walker, threat: Vector2, continuing := false) -> void:
	started = time
	cover_checked = false
	first_fade = INF
	hidden = false
	calm = 0.0
	cover.clear()
	var second: Walker = visitors.doe if first == visitors.buck else visitors.buck
	var last_goal := Vector2.INF
	for actor: Walker in [first,second]:
		var lag := 0.0 if actor == first else 0.42 + 0.038 * first.position.distance_to(second.position)
		var track := actor.trail
		var clock := actor.pose_time
		var standing := track.route(clock+lag+0.28)
		var start := Vector2(standing.x,standing.y)
		var end := escape_goal(actor,start,threat,last_goal,standing.z,continuing)
		last_goal = end
		var route := Trail.new(visitors.world.terrain,track.kind)
		route.relocate(start,standing.z,0.0)
		var alert := route.outings[0]
		var transfer := 0.43 if continuing else 0.78
		alert.pause = transfer+lag
		if end == start:
			alert.pause += 0.68
		alert.alert = true
		var stop := alert.finish()
		var yaw := standing.z
		if end != start:
			append_leg(route,start,end,standing.z,2.58 if actor==first else 2.33,1.15,0.68)
			var run := route.outings[1]
			stop = run.finish()
			yaw += run.arc
		cover[actor] = Vector3(end.x,end.y,yaw)
		var look := start.direction_to(threat) if threat.is_finite() else Vector2.DOWN
		var watch := clampf(angle_difference(standing.z,atan2(look.x,look.y)),-1.43,1.43)
		var sheltered := end != start and cover_score(end,threat)>=(1.6 if threat.is_finite() else 0.70)
		if sheltered:
			first_fade = minf(first_fade,stop-0.53)
		fleeing.append({animal=actor,track=track,escape=route,delay=lag,clock=clock,watch=watch,stop=stop,sheltered=sheltered,transfer=transfer,continued=continuing})
	if not fleeing[0].sheltered or not fleeing[1].sheltered:
		for entry in fleeing:
			entry.sheltered = false


func restore() -> void:
	for entry in fleeing:
		entry.animal.trail = entry.track
	fleeing.clear()
	started = -1.0


func reset(_visitors) -> void:
	restore()
	hidden = false
	last = -1.0
	next_scan = 0.0
	calm = 1.0
	cover.clear()
	scent = Vector2.INF
	if elk:
		elk.hide()


func sample(visitors, time: float, days: int, rain: float, storm: float) -> bool:
	var world: Node = visitors.world
	var light: float = world.lighting.phase.x
	var active: bool = not world.paused and not visitors.reduced
	var dt := clampf(time-last,0.0,0.25) if last>=0.0 and active else 0.0
	last = time
	var wolf: Node3D = visitors.night.wolf if days>=280 and visitors.night and visitors.night.hunting else null
	if not ground:
		ground = Ground.new(world.terrain,Rect2(Vector2(-16,-24),Vector2(32,36)))
	if days>=300:
		if not elk:
			setup_elk(world.terrain,visitors.session_seed)
		var weather := 1.0-smoothstep(0.45,0.95,rain)
		elk.emerge(smoothstep(0.16,0.53,light)*weather*(1.0-0.8*world.lighting.phase.w))
		if elk.visible:
			sample_elk(wolf,rain,storm,light,dt)
	if days<200 or not visitors.doe or not visitors.buck:
		return false
	var shelter := rain>0.64 or storm>0.19
	if dt>0.0 and time>=next_scan and fleeing.is_empty() and not hidden:
		next_scan = time+0.22
		var doe: Walker = visitors.doe
		var buck: Walker = visitors.buck
		var doe_danger := wolf_danger(doe,wolf,12.0) if doe.visible else 0.0
		var buck_danger := wolf_danger(buck,wolf,12.0) if buck.visible else 0.0
		var first := doe if doe_danger>buck_danger else buck
		if maxf(doe_danger,buck_danger)>0.24:
			var trail_scent: Vector2 = visitors.night.wolf_scent
			scent = trail_scent if trail_scent.is_finite() else Vector2(first.position.x,first.position.z)
			escape(visitors,time,first,Vector2(wolf.position.x,wolf.position.z))
		elif shelter and buck.visible:
			escape(visitors,time,buck,Vector2.INF)
	if not fleeing.is_empty():
		var elapsed := time-started
		if not cover_checked and elapsed>=first_fade:
			cover_checked = true
			if wolf and wolf.is_visible_in_tree():
				var threat := Vector2(wolf.position.x,wolf.position.z)
				for point: Vector3 in cover.values():
					var end := Vector2(point.x,point.y)
					if end.distance_to(threat)<5.65 or cover_score(end,threat)<1.6:
						for entry in fleeing:
							entry.sheltered = false
						break
		var done := true
		var enclosed := true
		for entry in fleeing:
			var arrived: bool = elapsed>=entry.stop
			enclosed = enclosed and entry.sheltered
			var amount := 1.0-smoothstep(entry.stop-0.53,entry.stop,elapsed) if entry.sheltered else 1.0
			var actor: Walker = entry.animal
			actor.emerge(amount)
			done = done and arrived
			if amount>0.0:
				var age: float = elapsed-entry.delay
				var focus := 1.0 if entry.continued else smoothstep(0.0,0.41,age)
				var look: float = entry.watch*focus*(1.0-smoothstep(0.61,1.27,age))
				if age<float(entry.transfer):
					# Load the planted hoof before switching to the escape route.
					var braking := clampf(age/0.56,0.0,1.0)
					var advance := minf(age,0.0)+0.56*braking*(1.0-0.5*braking)
					actor.pose(maxf(0.0,entry.clock+entry.delay+advance),look,focus)
				else:
					actor.trail = entry.escape
					actor.pose(minf(elapsed,entry.stop-0.18),look,focus)
		if done:
			restore()
			hidden = enclosed
			if not hidden:
				continue_retreat(visitors,time,wolf)
		return true
	if hidden:
		var safe := not shelter and light>0.29
		if safe and wolf and wolf.is_visible_in_tree():
			for point: Vector3 in cover.values():
				if Vector2(point.x,point.y).distance_to(Vector2(wolf.position.x,wolf.position.z))<8.7:
					safe = false
					break
		calm = move_toward(calm,1.0 if safe else 0.0,dt*0.51)
		if calm < 1.0:
			visitors.buck.emerge(0.0)
			visitors.doe.emerge(0.0)
			return true
		hidden = false
		rejoin(visitors,time)
	return false


func sample_elk(wolf: Node3D,rain: float,storm: float,light: float,dt: float) -> void:
	var track := elk.trail
	var leg := track.outing(elk_clock)
	var danger := wolf_danger(elk,wolf,9.2)
	var pose := track.route(elk_clock)
	var at := Vector2(pose.x,pose.y)
	var moving := elk_clock < leg.finish()-leg.pause
	if dt>0.0:
		elk_clock += dt
		track.needs.review(elk_clock,at,moving,not moving,danger,light,rain,0.0)
		track.prepare(elk_clock)
	var gaze := 0.0
	if danger>0.0:
		var toward := wolf.position-elk.position
		gaze = clampf(angle_difference(pose.z,atan2(toward.x,toward.z)),-1.2,1.2)
	elk.pose(elk_clock,gaze,maxf(storm,danger))


func continue_retreat(visitors, time: float, wolf: Node3D) -> void:
	var doe: Walker = visitors.doe
	var buck: Walker = visitors.buck
	var doe_danger := wolf_danger(doe,wolf,11.8)
	var buck_danger := wolf_danger(buck,wolf,11.8)
	var first := doe if doe_danger>buck_danger else buck
	var danger_remains := maxf(doe_danger,buck_danger)>0.24
	rejoin(visitors,time,danger_remains)
	if danger_remains:
		escape(visitors,time,first,Vector2(wolf.position.x,wolf.position.z),true)


func rejoin(visitors,time: float,vigilant := false) -> void:
	visitors.arrived[200] = time
	for deer: Walker in [visitors.doe,visitors.buck]:
		var point: Vector3 = cover[deer]
		deer.trail.relocate(Vector2(point.x,point.y),point.z,0.0)
		deer.trail.outings[0].alert = vigilant
		deer.pose(0.0,0.0,1.0 if vigilant else 0.0)
		deer.emerge(1.0 if vigilant else smoothstep(0.24,0.42,visitors.world.lighting.phase.x))
	cover.clear()

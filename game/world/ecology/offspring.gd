extends "res://world/wildlife/trail.gd"
## A juvenile sees its parent, nearby adults and danger. It cannot inspect
## the parent's future path. All targets here are in the ground plane.
var parent_at := Vector2.ZERO
var velocity := Vector2.ZERO
var away := Vector2.ZERO
var hazard := Vector2.INF
var neighbor := Vector2.INF
var alarm := false
var bolt := false
var yield_until := 0.
var dodge := Vector2.ZERO
var last_step := Vector2.INF
var latched := false
var elapsed := 0.
var active := false
var attention := 0.
var activity := "stay close"
var side := 1.


func observe(parent, other, wolf, storm: float, fleeing: bool, dt: float) -> void:
	var point := Vector2(parent.position.x,parent.position.z)
	hazard = Vector2(wolf.position.x,wolf.position.z) if wolf and wolf.visible else Vector2.INF
	neighbor = Vector2(other.position.x,other.position.z) if other and other.visible else Vector2.INF
	if not active:
		elapsed = 0.
		last_step = Vector2.INF
		yield_until = 0.
		latched = false
		velocity = Vector2.ZERO
		parent_at = point
		side = 1. if rng.randf()<0.5 else -1.
		var flank := Vector2(cos(parent.rotation.y),-sin(parent.rotation.y))
		var origin := point
		for j in 10:
			var free := point+flank.rotated(j*2.4)*1.48*side
			if free.distance_squared_to(neighbor)>1.7 and clear_patch(free) and can_turn(free):
				origin = free
				break
		relocate(origin,parent.rotation.y,0.)
		outings[0].pause = rng.randf_range(0.72,1.19)
		active = true
	if dt>0.:
		velocity = velocity.lerp(((point-parent_at)/dt).limit_length(3.8),1.-exp(-dt*4.))
	parent_at = point
	elapsed += dt
	var pose := route(elapsed)
	var here := Vector2(pose.x,pose.y)
	var danger := here.distance_to(hazard)
	var distance := here.distance_to(point)
	bolt = danger<6.9 or (bolt and danger<8.2)
	alarm = bolt or fleeing or storm>0.47
	away = (here-hazard).normalized() if hazard.is_finite() else Vector2.ZERO
	var speed := Vector2.ZERO
	if dt>0. and last_step.is_finite():
		speed = ((here-last_step)/dt).limit_length(3.8)
	last_step = here
	var relative := velocity-speed
	var future := clampf((here-point).dot(relative)/maxf(0.001,relative.length_squared()),0.,1.15)
	var crowded := future>0. and here.distance_to(point+relative*future)<1.13
	yield_until = maxf(0.,yield_until-dt)
	var urgent := bolt and (not latched or (danger<4. and speed.dot(away)<0.24 and yield_until<=0.))
	var separate := (crowded or distance<1.02) and yield_until<=0.
	if dt>0. and (urgent or separate):
		# Break off a bite or an unsafe crossing at the actual body pose.
		# Leave a short beat for the head lift before the loaded turn.
		relocate(here,pose.z,0.)
		elapsed = 0.
		outings[0].pause = 0.16
		outings[0].alert = true
		yield_until = 1.36
		dodge = Vector2.ZERO
		if separate:
			var tangent := relative.normalized().orthogonal()
			if tangent.dot(here-point)<0.:
				tangent = -tangent
			dodge = ((here-point).normalized()+tangent*1.6).normalized()
	latched = bolt
	var urgency := 1. if alarm or crowded or velocity.length_squared()>1. else 0.
	attention = move_toward(attention,urgency,dt*5.4)


func clear_patch(p: Vector2) -> bool:
	if terrain.height_at(p.x,p.y)<0.28 or terrain.steepness_at(p.x,p.y)>0.48:
		return false
	for obstacle in obstacles:
		if p.distance_squared_to(Vector2(obstacle.x,obstacle.y)) < (obstacle.z+0.18)**2:
			return false
	return true


func can_turn(p: Vector2) -> bool:
	# Keep the body in the habitat, with room for the front and rear
	# hooves to swing past the boundary during the next departure.
	if p.y>9.58 or p.y< -23.5 or p.x< -11.4 or p.x>(11.6 if p.y>0. else 14.6):
		return false
	for axis in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		if not clear_patch(p+axis*0.5):
			return false
	return true


func safe_path(leg: Outing) -> bool:
	# Test the turn and the curve actually used by the hooves.
	for i in 9:
		var time := leg.turn*0.5*i if i<2 else leg.turn+leg.travel*(i-2)/6.
		var pose := leg.sample(leg.start+time)
		var body := Vector2(pose.x,pose.y)
		var projected := parent_at+velocity*clampf(leg.start+time-elapsed,0.,1.12)
		if body.distance_to(projected)<minf(1.12,leg.origin.distance_to(parent_at)-0.14):
			return false
		if bolt and body.distance_to(hazard)<minf(4.4,leg.origin.distance_to(hazard)-0.12):
			return false
		var reach := Vector2(sin(pose.z),cos(pose.z))*0.39
		if not clear_patch(body) or not clear_patch(body-reach) or not clear_patch(body+reach):
			return false
	return true


func extend(_other: Outing, _deadline := 0) -> void:
	var past := outings[-1]
	var leg := Outing.new()
	leg.origin = past.goal
	leg.facing = past.sample(past.finish()).z
	leg.start = past.finish()
	leg.base = past.cycles()
	var gap := leg.origin.distance_to(parent_at)
	var moving := velocity.length_squared()>0.29
	var hurry := alarm or gap>3.1 or dodge!=Vector2.ZERO
	activity = "flee" if alarm else ("catch up" if moving or gap>2.65 else "browse")
	var lead := velocity*(1.24 if hurry else 1.05)
	var direction := velocity.normalized() if moving else (parent_at-leg.origin).normalized()
	var preferred := parent_at+lead+direction.orthogonal()*side*1.24
	if bolt:
		# The nearest exit away from a wolf takes priority over regrouping.
		# Favor the dam's side only if she is also moving away from it.
		preferred = leg.origin+away*4.35+(parent_at+lead-leg.origin).limit_length(2.15)
	elif dodge!=Vector2.ZERO:
		preferred = leg.origin+dodge*1.97
		activity = "yield"
	elif activity=="browse":
		preferred = parent_at+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(1.32,2.35)
	dodge = Vector2.ZERO
	var best := INF
	var chosen: Outing
	for i in (14 if hurry else 9):
		var path := (preferred-leg.origin).rotated((i+1)/2 * (0.43 if i%2 else -0.43))
		if i>=10:
			path = (preferred-leg.origin).rotated((i-10)*1.69).limit_length(1.61)
		var dest := leg.origin+path.limit_length(3.85 if hurry else 2.53)
		if not clear_patch(dest) or not clear_patch(leg.origin.lerp(dest,0.5)) or not can_turn(dest):
			continue
		var score := dest.distance_to(preferred)
		if bolt:
			var gained := dest.distance_to(hazard)-leg.origin.distance_to(hazard)
			if gained < -0.1:
				continue
			score += dest.distance_to(parent_at+lead)*0.76-gained*0.39
		score += maxf(0.,1.21-dest.distance_to(parent_at+lead))*3.
		score += maxf(0.,1.64-dest.distance_to(neighbor))*3.
		score += maxf(0.,1.02-Geometry2D.get_closest_point_to_segment(parent_at,leg.origin,dest).distance_to(parent_at))*2.
		var crossing := Geometry2D.get_closest_point_to_segment(parent_at,leg.origin,dest)
		if crossing.distance_to(parent_at)<minf(1.12,gap-0.01):
			continue
		if score>=best or dest.distance_to(leg.origin)<0.42:
			continue
		var move := Outing.new()
		move.start = leg.start
		move.origin = leg.origin
		move.facing = leg.facing
		move.base = leg.base
		var delta := dest-leg.origin
		var length := delta.length()
		var aim := atan2(delta.x,delta.y)
		move.arc = angle_difference(move.facing,aim)
		move.steps = ceilf(absf(move.arc)/1.21)
		move.turn = move.steps*(0.165 if hurry else 0.36)
		move.radius = signf(move.arc)*minf(length*0.125,0.16)
		move.departure = move.turn_at(aim)
		move.control = move.departure+delta*0.47
		move.goal = dest
		move.strides = maxf(1.,roundf(length/(0.80 if hurry else 0.61)))
		move.travel = RAMP+length/(3.45 if hurry else 1.84)
		if safe_path(move):
			best = score
			chosen = move
			if best<0.14 or (bolt and best<0.6):
				break
	if chosen:
		leg = chosen
		leg.alert = activity!="browse"
		leg.pause = rng.randf_range(1.08,2.67) if not leg.alert else 0.24
	else:
		side = -side
		leg.goal = leg.origin
		leg.departure = leg.origin
		leg.control = leg.origin
		leg.pause = 0.62
		leg.alert = true
	outings.append(leg)
	if outings.size()>HISTORY:
		outings.pop_front()

extends Node3D

signal leave
signal restart
signal struck(mob, tags, depth)
signal killed(mob, tags, depth)
const RUNES=["Unruned","Voltaic Conduit","Magma Core","Tremor Echo"]
const GOLD=Color("ffd172")
var skills=preload("res://earth_skills.gd").new()
var hero=preload("res://actor.gd").new()
var horde=preload("res://horde.gd").new()
var hammer=preload("res://hammer.gd").new()
var art=preload("res://hammer_art.gd").new()
var models=preload("res://swarm_models.gd").new()
var fx=preload("res://fx.gd").new()
var cam=Camera3D.new()
var walls=[]
var faults=[]
var fires=[]
var fallen=[]
var rune=0
var gloves=false
var boots=false
var hp=180
var immunity=0.0
var aim=Vector3.FORWARD
var elapsed=0.0
var start_wave=1
var wave=0
var kills=0
var next_wave=3.0
var paused=false
var over=false
var message=""
var notice=0.0
var focus=Vector3(0,0,2)
var zoom=23.0
var shake=0.0
var socket_tick=0.0
var screen
var rng=RandomNumberGenerator.new()
var arc_budget=0

var performance_mode=false
var initial_msaa

func _exit_tree():
	get_viewport().msaa_3d=initial_msaa

func apply_quality():
	get_viewport().msaa_3d=Viewport.MSAA_DISABLED if performance_mode else initial_msaa

func _ready():
	initial_msaa=get_viewport().msaa_3d
	apply_quality()
	var court=preload("res://courtyard.gd").new()
	add_child(court)
	court.build()
	for node in [hero,art,models,fx,cam]: add_child(node)
	hero.build("hero")
	hero.scale=Vector3.ONE*1.17
	var outline=ShaderMaterial.new()
	outline.shader=Shader.new()
	outline.shader.code="""
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_back;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest;
void fragment() {
	float depth = texture(scene_depth, SCREEN_UV).r;
	if (depth <= FRAGCOORD.z + 0.00015) discard;
	ALBEDO = vec3(0.35,0.87,1.0);
	ALPHA = 0.72;
}"""
	outline.render_priority=90
	for piece in hero.find_children("*","MeshInstance3D",true,false):
		piece.material_overlay=outline
	hero.position=Vector3(0,0,4)
	for x in [-8,8]:
		var n=preload("res://fort.gd").new()
		add_child(n)
		n.build("wall")
		for mesh in n.find_children("*","MeshInstance3D",true,false):
			var mat=mesh.get_active_material(0)
			if mat is StandardMaterial3D and not mat.has_meta("slate"):
				mat.albedo_color*=Color("8597ba")
				mat.set_meta("slate",true)
		n.position=Vector3(x,0,-2)
		preload("res://batch.gd").merge(n)
		walls.append({"pos":n.position,"hp":200.0,"node":n})
	cam.fov=49
	cam.current=true
	camera(0)
	var layer=CanvasLayer.new()
	add_child(layer)
	var warnings=preload("res://warnings.gd").new()
	warnings.game=self
	layer.add_child(warnings)
	screen=preload("res://earth_hud.gd").new()
	screen.g=self
	layer.add_child(screen)
	killed.connect(on_kill)
	struck.connect(on_hit)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	say("Hammer trial   ·   Tab for runes and controls",2.9)

func say(s,duration=1.1):
	message=s
	notice=duration

func camera(dt):
	var mouse=get_viewport().get_mouse_position()
	var size=get_viewport().get_visible_rect().size
	var lead=(mouse/size-Vector2(0.5,0.5)).limit_length(0.5)*7.0
	var goal=Vector3(hero.position.x+lead.x,0,hero.position.z+lead.y-1.6)
	goal.x=clamp(goal.x,-10,10)
	goal.z=clamp(goal.z,-8,8)
	focus=focus.lerp(goal,1-exp(-8*dt))
	var danger=false
	for m in horde.mobs:
		if m.kind=="boar" and m.pos.distance_to(hero.position)<10: danger=true
	var distance=lerp(cam.position.distance_to(focus),zoom*(1.08 if danger else 1.0),1-exp(-4*dt)) if dt>0 else zoom
	cam.position=focus+Vector3(0,sin(deg_to_rad(55)),cos(deg_to_rad(55)))*distance
	cam.look_at(focus)
	cam.h_offset=sin(elapsed*132)*shake
	cam.v_offset=cos(elapsed*91)*shake*0.6
	var point=Plane(Vector3.UP,0).intersects_ray(cam.project_ray_origin(mouse),cam.project_ray_normal(mouse))
	if point!=null:
		var to_cursor=point-hero.position
		to_cursor.y=0
		if to_cursor.length()>0.1: aim=to_cursor.normalized()

func _input(e):
	if paused and e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		var key=screen.click_at(e.position)
		if key==0: return
		e=InputEventKey.new()
		e.pressed=true
		e.keycode=key
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_ESCAPE or e.keycode==KEY_TAB:
			if over: leave.emit()
			else: pause(not paused)
			return
		if e.keycode==KEY_P and paused and not over:
			performance_mode=not performance_mode
			apply_quality()
			return
		if e.keycode==KEY_H and paused:
			start_wave=8 if start_wave==1 else 1
			restart.emit()
			return
		if e.keycode==KEY_R and (paused or over):
			restart.emit()
			return
		if e.keycode==KEY_M and paused:
			leave.emit()
			return
		if over: return
		if e.keycode in [KEY_1,KEY_2,KEY_3,KEY_4]:
			set_rune(e.keycode-KEY_1)
		if e.keycode==KEY_G:
			gloves=not gloves
			say("Arc gloves   "+("on" if gloves else "off"))
		if e.keycode==KEY_T:
			boots=not boots
			say("Siegebreaker greaves   "+("on" if boots else "off"))
		if paused: return
		if e.keycode==KEY_SPACE: hammer.press("dodge")
		if e.keycode==KEY_SHIFT: hammer.press("brace")
		if e.keycode==KEY_Q: hammer.press("q")
		if e.keycode==KEY_E: skills.cast(self,"vault")
		if e.keycode==KEY_R: skills.cast(self,"roar")
		if e.keycode==KEY_F:
			if skills.ult<100: say("Cataclysm   %d / 100"%skills.ult,0.65)
			else: skills.cast(self,"cataclysm")
	if e is InputEventMouseButton and not paused and not over:
		if e.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			var key="light" if e.button_index==MOUSE_BUTTON_LEFT else "heavy"
			if e.pressed: hammer.press(key)
			else: hammer.release(key)
		if e.pressed and e.button_index in [MOUSE_BUTTON_XBUTTON1,MOUSE_BUTTON_XBUTTON2]: hammer.press("brace")
		if e.pressed and e.button_index==MOUSE_BUTTON_WHEEL_UP: zoom=max(16,zoom-1)
		if e.pressed and e.button_index==MOUSE_BUTTON_WHEEL_DOWN: zoom=min(30,zoom+1)

func pause(value):
	paused=value
	hammer.held=false
	hammer.charging=false
	hammer.buffer.clear()
	for node in [art,fx,models]:
		node.process_mode=Node.PROCESS_MODE_DISABLED if value else Node.PROCESS_MODE_INHERIT

func set_rune(i):
	rune=i
	for f in faults:
		f.node.queue_free()
		f.node=art.fault(f.a,f.b,i)
	say(RUNES[i])

const APPROACHES=["North gate","East breach","Both flanks","West breach"]

# Keep the middle open on split waves and leave room for a reaction at spawn.
func entry(index):
	var lane=wave%4
	var north=lane==1 or (lane!=3 and index%3==0)
	var rank=index if lane==1 else (index/3 if north else index/2)
	var across=(rank%24-11.5)*1.06+rng.randf_range(-0.25,0.25)
	var depth=(rank/24)*0.88+rng.randf_range(0,0.6)
	var p=Vector3(across,0,-13.6+depth)
	if not north:
		var side=1 if lane==2 or (lane==3 and index%2==0) else -1
		if lane!=3: rank=index-index/3-1
		p=Vector3(side*(17.6-(rank/24)*0.8),0,(rank%24-11.5)*1.04)
		if abs(p.z+2)<1.1 and abs(p.x)<11.2: p.x=side*12.0
	if p.distance_to(hero.position)<5:
		p.x=-p.x
		p.z=-p.z
	return p

func spawn_wave():
	wave+=1
	next_wave=0
	hp=min(180,hp+45)
	var count=min(240,72+(wave-1)*24)
	for i in count:
		horde.spawn("imp",entry(i))
	for i in min(8,2+wave):
		horde.spawn("wolf",Vector3(16 if i%2 else -16,0,rng.randf_range(-6,7)))
	for i in min(5,1+wave/2):
		horde.spawn("elite",Vector3(4-i*2.7,0,-9))
	horde.spawn("boar",Vector3(-3,0,-8))
	fx.sound("wave")

func move_by(v,shove):
	var p=hero.position
	var slow=false
	for m in horde.mobs:
		if m.hp<=0 or p.distance_squared_to(m.pos)>2.25: continue
		var d=p.direction_to(m.pos)
		if shove and m.kind in ["imp","wolf"]:
			m.vel=d*5
			m.stun=max(m.stun,0.12)
		elif m.kind=="imp": slow=true
		elif not shove and v.dot(d)>0: v-=d*v.dot(d)
	if slow: v*=0.75
	v.y=0
	var target=p+v
	target.x=clamp(target.x,-17.6,17.6)
	target.z=clamp(target.z,-13.6,13.6)
	for w in walls:
		if abs(target.x-w.pos.x)<2.9 and abs(target.z-w.pos.z)<0.98:
			if abs(p.z-w.pos.z)>=0.98: target.z=p.z
			else: target.x=p.x
	hero.position=target

func _physics_process(dt):
	if paused or over: return
	elapsed+=dt
	arc_budget=9
	notice-=dt
	immunity-=dt
	shake=max(0.0,shake-1.5*dt)
	if next_wave>0:
		next_wave-=dt
		if next_wave<=0: spawn_wave()
	hammer.movement=Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),0,int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W))).normalized()
	skills.tick(self,dt)
	if not skills.airborne: hammer.tick(self,dt)
	update_faults(dt)
	horde.tick(self,dt)
	for i in range(horde.mobs.size()-1,-1,-1):
		if horde.mobs[i].hp<=0: horde.mobs.remove_at(i)
	if next_wave<=0 and horde.mobs.is_empty():
		next_wave=4.0
		notice=0
	for m in fallen.duplicate():
		m.vel.y-=26*dt
		m.pos+=m.vel*dt
		if m.pos.y<=0: fallen.erase(m)
	if hp<=0:
		over=true
		pause(true)

func _process(dt):
	if not paused:
		camera(dt)
		if skills.airborne:
			art.pose(hero,dt,true,"overhead",0.35,hammer.charge/0.85)
		elif hammer.freeze<=0: hammer.pose(self,dt)
		models.sync(horde.mobs+fallen,elapsed)
	screen.queue_redraw()

func hurt(_mob,amount,heavy):
	var scale=hammer.defend(self)
	if immunity>0 or scale==0: return
	hp=max(0,hp-roundi(amount*scale))
	immunity=0.36
	hammer.pause_gain=0.32
	if heavy and scale==1.0: hammer.momentum=max(0,hammer.momentum-25)
	fx.number(hero.position+Vector3.UP*2,"-%d"%roundi(amount*scale),Color("ff6257"))
	shake=0.11

func pulse(radius):
	fx.ring(hero.position,GOLD,radius)
	for m in horde.mobs:
		if m.pos.distance_to(hero.position)<radius and m.kind!="boar": m.stun=0.6

func upheaval():
	var p=hero.position
	art.swing(p,aim,"upheaval",7.5)
	fx.sound("smash")
	for m in horde.mobs:
		var diff=m.pos-p
		if diff.length()<7.5 and diff.normalized().dot(aim)>0.32 and m.kind in ["imp","wolf"]:
			var dest=p+aim*clamp(diff.dot(aim),1.6,3.8)
			for f in faults:
				var candidate=Geometry3D.get_closest_point_to_segment(m.pos,f.a,f.b)
				if candidate.distance_to(m.pos)<3.2: dest=candidate
			m.vel=m.pos.direction_to(dest)*min(13.0,sqrt(38*dest.distance_to(m.pos)))
			m.stun=0.6

func heavy(m):
	return m.kind in ["elite","boar"]

func reward():
	hammer.refund()
	if boots: hammer.free=3.0

func hit(m,amount,tags,knock,depth=0):
	if m.hp<=0 or depth>2: return
	if m.brittle>0: amount*=1.25
	if m.stun>0 and heavy(m): amount*=1.5
	if m.pos.y>0.3 and "melee" in tags: amount*=1.7
	if "wall_splat" in tags: m.stun=1.4
	if knock!=Vector3.ZERO: m.vel=knock
	m.hp-=amount
	struck.emit(m,tags,depth)
	if m.hp<=0: killed.emit(m,tags,depth)

func on_hit(m,tags,_depth):
	if not heavy(m): return
	var interrupt=m.kind=="boar" and m.state in ["wind","rush"] and ("detonation" in tags or "full" in tags)
	m.posture-=(150 if "heavy" in tags else 12)*(1.25 if m.brittle>0 else 1.0)
	if m.posture<=0 or interrupt or "wall_splat" in tags:
		m.posture=m.max_posture
		m.stun=2.2
		m.wind=0
		m.state="idle"
		if m.hp>0: reward()
		say("Ram broken" if interrupt else "Armor shattered")
	if "melee" in tags or "detonation" in tags:
		var duration=(8.0 if m.kind=="boar" else 5.0)/60
		m.freeze=duration
		local_stop(duration)

func local_stop(duration):
	if duration>hammer.hitstop:
		hammer.freeze+=duration-hammer.hitstop
		hammer.hitstop=duration
		shake=0.17

func on_kill(m,tags,depth):
	kills+=1
	if "ultimate" not in tags and (depth==0 or "detonation" in tags):
		skills.earn(10 if heavy(m) else 1)
	if heavy(m): reward()
	if kills%6==0: hp=min(180,hp+4)
	var force=clamp(3.0-m.hp/m.max_hp*6,3,15)
	var dir=hero.position.direction_to(m.pos)
	if fallen.size()<36 and m.kind!="boar":
		var body=m.duplicate()
		body.fallen=true
		body.hp=1
		body.wind=0
		body.stun=0
		body.vel=dir*force+Vector3.UP*min(10,force*0.83)
		fallen.append(body)
	if kills%3==0: fx.burst(m.pos+Vector3.UP*0.5,Color("d96245"),4,force)
	if gloves and m.shock>0 and ("charged" in tags or "detonation" in tags) and depth<2:
		for other in horde.mobs:
			if other.hp>0 and other.pos.distance_to(m.pos)<4.0:
				if arc_budget>0:
					art.arc(m.pos+Vector3.UP,other.pos+Vector3.UP)
					arc_budget-=1
				other.shock=1.0
				hit(other,105,["shock","gloves"],dir*4,depth+1)

func wall_hit(w,amount):
	if w.hp<=0: return
	w.hp-=amount
	fx.burst(w.pos+Vector3.UP,Color("b49f85"),12 if w.hp>0 else 90,10)
	if w.hp>0: return
	w.node.queue_free()
	walls.erase(w)
	fx.sound("fall")
	for m in horde.mobs:
		if m.pos.distance_to(w.pos)<4.6:
			hit(m,218,["rubble","heavy"],w.pos.direction_to(m.pos)*12+Vector3.UP*6)


func attack_frame(first):
	var h=hammer
	var a=h.action
	var p=hero.position
	var dir=h.facing
	var width=1.2 if h.momentum<75 else 1.45
	if first:
		art.swing(p,dir,a,h.reach)
		fx.sound(a if a!="drive" else "hit")
		if a=="overhead" or (a=="sunder" and h.tier==1): place_fault(p,dir)
		elif a=="sunder" and h.tier>=2:
			ignite(p,dir,h.reach,h.tier==3)
			if h.perfect: say("Perfect Sunder")
		if a in ["overhead","sunder"]:
			for w in walls.duplicate():
				var offset=w.pos-p
				var close=offset-Vector3(clamp(offset.x,-2.5,2.5),0,0)
				if close.length()<h.reach and close.normalized().dot(dir)>0.8:
					wall_hit(w,65 if a=="overhead" else 45+h.tier*25)
					local_stop(0.1)
	for m in horde.mobs:
		if m.hp<=0 or h.contacts.has(m.id): continue
		var d=m.pos-p
		d.y=0
		var along=d.dot(dir)
		var side=abs(d.cross(dir).y)
		var distance=d.length()
		var angle=d.normalized().dot(dir)
		var inside=distance<=1.2
		var tags=["melee"]
		var force=3.0
		var amount=32
		match a:
			"cleave","sweep":
				var arc=(70 if a=="cleave" else 80)+(10 if h.momentum>=75 else 0)
				inside=inside or (distance<h.reach+m.radius*0.4 and angle>=cos(deg_to_rad(arc)))
				amount=32 if a=="cleave" else 33
			"drive":
				inside=inside or (along>0 and along<h.reach and side<1.6)
				amount=45
				force=6
			"overhead":
				inside=inside or (along>0 and along<=5.5 and side<width) or (d-dir*5.5).length()<2.8
				tags.append("heavy")
				amount=85
				force=10
			"sunder":
				inside=inside or (distance<h.reach and angle>0.76)
				amount=[78,180,260,400][h.tier] if not h.empowered else 600
				force=6+h.tier*4
				if h.tier>0: tags.append_array(["charged","heavy"])
				if h.empowered: tags.append("empowered")
				if h.tier==3: tags.append("full")
		if not inside: continue
		if h.contacts.is_empty():
			if a=="sunder" and h.empowered: h.refund()
			elif a!="sunder": h.gain(12 if a=="overhead" else 7)
			elif h.tier==0: h.gain(1)
		h.contacts[m.id]=true
		if h.contacts.size()<=6 and a!="sunder": h.gain(1.5)
		var knock=dir*force*(1.25 if h.momentum>=75 else 1.0)
		if a=="sweep": knock=(dir*clamp(along,1.3,3.8)-d).limit_length(2.4)*4
		if heavy(m):
			if m.kind=="boar": knock=Vector3.ZERO
			elif not "charged" in tags: knock*=0.15
		elif a=="overhead": knock.y=4
		var before=m.hp
		hit(m,amount,tags,knock)
		if h.contacts.size()<=2 or (heavy(m) and amount>90 and h.contacts.size()<12): fx.number(m.pos+Vector3.UP*1.6,str(roundi(before-m.hp)),GOLD)
		if h.contacts.size()<=12: fx.burst(m.pos+Vector3.UP*0.6,GOLD,3,4)

func place_fault(p,dir):
	if faults.size()>=4: faults.pop_front().node.queue_free()
	var end=p+dir*6.5
	end.x=clamp(end.x,-18,18)
	end.z=clamp(end.z,-14,14)
	if p.distance_to(end)<0.2: return
	faults.append({"a":p,"b":end,"expires":elapsed+6,"due":INF,"node":art.fault(p,end,rune)})

func near(p,f):
	return p.distance_to(Geometry3D.get_closest_point_to_segment(p,f.a,f.b))

func ignite(p,dir,reach,cascade):
	var queue=[]
	for f in faults:
		if f.due!=INF: continue
		for i in 17:
			var d=f.a.lerp(f.b,i/16.0)-p
			if d.length()<reach and (d.length()<0.5 or d.normalized().dot(dir)>=0.76):
				f.due=elapsed
				queue.append(f)
				break
	if not cascade or queue.is_empty(): return
	queue.sort_custom(func(a,b): return near(p,a)<near(p,b))
	var index=0
	while index<queue.size():
		var f=queue[index]
		f.due=elapsed+index*0.08
		for n in faults:
			if n.due!=INF: continue
			var ends=Geometry3D.get_closest_points_between_segments(f.a,f.b,n.a,n.b)
			if ends[0].distance_to(ends[1])<=2.6:
				n.due=elapsed
				queue.append(n)
		index+=1

func detonate(f,ultimate=false):
	art.erupt(f.a,f.b,rune)
	fx.sound("quake")
	shake=0.15
	if rune==2:
		fires.append({"a":f.a,"b":f.b,"expires":elapsed+3.0,"node":art.fault(f.a,f.b,2)})
	for m in horde.mobs:
		if near(m.pos,f)>2.35+m.radius: continue
		var knock=f.a.direction_to(m.pos)*7+Vector3.UP*(10 if rune==3 else 4)
		if heavy(m): knock=Vector3.UP*3 if rune==3 and m.kind=="elite" else Vector3.ZERO
		var tags=["ground","detonation","heavy"]
		if ultimate: tags.append("ultimate")
		hit(m,210,tags,knock,1)
	for w in walls.duplicate():
		if min(near(w.pos,f),near(w.pos+Vector3.RIGHT*2,f),near(w.pos-Vector3.RIGHT*2,f))<=1.65: wall_hit(w,250)

func update_faults(dt):
	socket_tick-=dt
	var tick=socket_tick<=0
	if tick: socket_tick=0.18
	if tick and rune==1:
		for i in faults.size():
			for j in range(i):
				var a=faults[i].a.lerp(faults[i].b,0.5)
				var b=faults[j].a.lerp(faults[j].b,0.5)
				if a.distance_to(b)<0.2: continue
				art.arc(a+Vector3.UP*0.5,b+Vector3.UP*0.5)
				for m in horde.mobs:
					if m.pos.distance_to(Geometry3D.get_closest_point_to_segment(m.pos,a,b))<1.6: m.shock=2.2
	for f in faults.duplicate():
		if f.due<=elapsed or f.expires<=elapsed:
			faults.erase(f)
			f.node.queue_free()
			if f.due<=elapsed: detonate(f)
		elif tick:
			for m in horde.mobs:
				if near(m.pos,f)<0.85:
					m.slow=0.28
					if rune==1 and faults.size()>1: m.shock=2.2
	for f in fires.duplicate():
		if f.expires<=elapsed:
			fires.erase(f)
			f.node.queue_free()
		elif tick:
			var burning=false
			for m in horde.mobs:
				if near(m.pos,f)<1.9:
					hit(m,14,["burn"],Vector3.ZERO,2)
					burning=true
			if burning: hammer.gain(2)


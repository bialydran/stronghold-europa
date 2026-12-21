extends Node3D

const Actor = preload("res://actor.gd")
const Fort = preload("res://fort.gd")
const GOLD = Color("ffcd56")
const ICE = Color("63ecff")
const RED = Color("ff6644")
const SAVE = "user://carpathia.cfg"
const ITEMS = {
	"hammer":["weapon","Bellringer","Wall impacts stun and shatter packs"],
	"sword":["weapon","Stormblade","Rapid slashes arc to nearby foes"],
	"ember":["ring","Ashen Halo","Kills explode for 65% power"],
	"echo":["ring","Echo Band","Every third strike repeats at 150%"],
	"frost":["charm","Winter Fang","Stuns deal double damage"],
	"blood":["charm","Ruby Heart","Kills heal 5 vitality"],
	"spark":["charm","Storm Core","Hits arc to a nearby foe"],
	"haste":["ring","Golden Spur","Kills refresh skill timers by 1s"]
}
var gear = {"weapon":["hammer",1],"ring":["",0],"charm":["",0]}
var weapon = "hammer"
var sacred
var persistent
var fx = preload("res://fx.gd").new()
var arena = preload("res://arena.gd").new()
var hero = Actor.new()
var cam = Camera3D.new()
var yaw = 0.0
var pitch = 0.56
var zoom = 12.5
var shake = 0.0
var hp = 100
var dead = 0.0
var immunity = 0.0
var cd = [0.0,0.0,0.0,0.0,0.0]
var attack = 0.0
var swing = 0.0
var strikes = 0
var wave = 1
var left_count = 0
var right_count = 0
var rest = 5.0
var remaining = 0
var spawn_timer = 0.0
var enemies = []
var forts = []
var seals = []
var keep
var gate
var kills = 0
var lost = false
var offers = []
var show_loot = true
var message = ""
var banner = 0.0
var rng = RandomNumberGenerator.new()

func begin(a,b):
	sacred = a
	persistent = b
	if persistent:
		var file = ConfigFile.new()
		if file.load(SAVE)==OK:
			gear = file.get_value("hero","equipment",gear)
	weapon = gear.weapon[0]
	var env = WorldEnvironment.new()
	var sky = Environment.new()
	var sky_mat = ShaderMaterial.new()
	var sky_shader = Shader.new()
	sky_shader.code = """
shader_type sky;

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = clamp(d.y, 0.0, 1.0);
	vec3 zenith = vec3(0.022, 0.045, 0.130);
	vec3 mid_sky = vec3(0.068, 0.128, 0.270);
	vec3 horizon = vec3(0.185, 0.280, 0.465);
	vec3 col = mix(horizon, mid_sky, smoothstep(0.0, 0.26, h));
	col = mix(col, zenith, smoothstep(0.18, 0.78, h));
	// Soft dusk peach-rose glow behind the northeast mountain range
	vec3 glow_dir = normalize(vec3(0.56, 0.05, -0.82));
	float glow = pow(max(dot(d, glow_dir), 0.0), 3.6) * (1.0 - smoothstep(0.0, 0.34, h));
	float band = pow(1.0 - h, 5.8) * 0.38;
	col = mix(col, vec3(0.76, 0.46, 0.38), clamp(glow * 0.62 + band * 0.26, 0.0, 0.58));
	if (d.y < 0.0) {
		col = mix(horizon * 0.55, vec3(0.035, 0.065, 0.145), clamp(-d.y * 4.0, 0.0, 1.0));
	}
	COLOR = col;
}
"""
	sky_mat.shader = sky_shader
	var sky_res = Sky.new()
	sky_res.sky_material = sky_mat
	sky.background_mode = Environment.BG_SKY
	sky.sky = sky_res
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("567ec4")
	sky.ambient_light_energy = 0.39
	sky.tonemap_mode = Environment.TONE_MAPPER_ACES
	sky.tonemap_exposure = 0.92
	sky.glow_enabled = true
	sky.glow_intensity = 0.28
	sky.glow_strength = 0.70
	sky.glow_bloom = 0.05
	sky.glow_hdr_threshold = 1.12
	sky.fog_enabled = true
	sky.fog_mode = Environment.FOG_MODE_DEPTH
	sky.fog_light_color = Color("33558f")
	sky.fog_light_energy = 1.0
	sky.fog_depth_begin = 18.0
	sky.fog_depth_end = 115.0
	sky.fog_depth_curve = 1.20
	sky.fog_aerial_perspective = 0.30
	sky.fog_sky_affect = 0.10
	sky.fog_height = -1.6
	sky.fog_height_density = 0.22
	env.environment = sky
	add_child(env)
	# Soft cool blue moonlight with gentle shadows
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36,-46,0)
	sun.light_color = Color("86b0f2")
	sun.light_energy = 0.36
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.62
	sun.shadow_blur = 1.45
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 56
	add_child(sun)
	# Subtle warm peach dusk rim grazing distant mountain peaks from the northeast
	var rim = DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-16,142,0)
	rim.light_color = Color("e2906a")
	rim.light_energy = 0.24
	rim.shadow_enabled = false
	add_child(rim)
	# 8 amber torch/window light pools (within gl_compatibility per-mesh OmniLight budget)
	for pool in [
		[Vector3(-7.0,2.6,-12.5),Color("ff9630"),2.35,12.5,1.4],
		[Vector3(-7.0,2.5,-20.6),Color("ff8d28"),2.20,11.5,1.4],
		[Vector3(7.0,2.6,-12.5),Color("ff9630"),2.35,12.5,1.4],
		[Vector3(7.0,2.5,-20.6),Color("ff8d28"),2.20,11.5,1.4],
		[Vector3(0.0,3.5,1.6),Color("ff9833"),2.45,15.0,1.35],
		[Vector3(0.0,4.9,10.6),Color("ff902b"),2.65,18.0,1.3],
		[Vector3(-15.0,5.8,-10.2),Color("ff9632"),2.3,16.0,1.3],
		[Vector3(15.0,5.8,-10.2),Color("ff9632"),2.3,16.0,1.3],
	]:
		var lamp = OmniLight3D.new()
		lamp.position = pool[0]
		lamp.light_color = pool[1]
		lamp.light_energy = pool[2]
		lamp.omni_range = pool[3]
		lamp.omni_attenuation = pool[4]
		lamp.shadow_enabled = false
		add_child(lamp)
	add_child(arena)
	arena.build()
	preload('res://batch.gd').merge(arena,arena.bridge)
	preload('res://batch.gd').merge(arena.bridge)
	add_child(fx)
	for x in [-12.5,-7.5,-2.5,2.5,7.5,12.5]:
		structure("wall",x,-6,155)
	for x in [-10,-5,5,10]:
		structure("wall",x,3,200)
	gate = structure("gate",0,3,260)
	keep = structure("keep",0,11,460)
	for x in [-6,6]:
		structure("hut",x,-1.7,85)
	add_child(hero)
	hero.build("hero")
	hero.equip(weapon)
	hero.position = Vector3(-7,0,-9)
	add_child(cam)
	cam.fov = 62
	cam.far = 160
	cam.current = true
	camera(0)
	say("Hold both passes   •   F near the west bridge to collapse it",4)

func structure(kind,x,z,life):
	var node = Fort.new()
	add_child(node)
	node.build(kind)
	preload('res://batch.gd').merge(node)
	node.position = Vector3(x,0,z)
	var f = {"node":node,"kind":kind,"hp":life,"pos":node.position,"width":2.5,"depth":0.55}
	if kind=="hut": f.width=1.5; f.depth=1.5
	if kind=="keep": f.width=3.5; f.depth=2.5
	if kind=="barricade": f.width=2.0
	if kind=="seal": seals.append(f)
	else: forts.append(f)
	return f

func status():
	var outer = 0
	for f in forts:
		if f.pos.z==-6: outer+=f.hp
	return "Outer wall   %d%%      Gate   %d%%\nKeep   %d / 460      West bridge   %s" % [ceil(outer/9.3),ceil(gate.hp/2.6),keep.hp,"Up" if arena.bridge.visible else "Down"]

func say(s,time=2.0):
	message = s
	banner = time

func power():
	return 26+gear.weapon[1]*6+gear.ring[1]*3+gear.charm[1]*3

func has(id):
	return gear.ring[0]==id or gear.charm[0]==id

func loadout():
	var s = "%d ATK" % power()
	for slot in ["ring","charm"]:
		if gear[slot][0]!="": s+="  /  "+ITEMS[gear[slot][0]][1]
	return s

func loot_text():
	var s = "WAVE SPOILS    /    Equip one    •    Tab hides"
	for i in offers.size():
		var item = offers[i]
		var data = ITEMS[item[0]]
		var old = gear[data[0]]
		var diff = (item[1]-old[1])*(6 if data[0]=="weapon" else 3)
		s+="\n[%d]  %s  +%d   /   %+d ATK\n%s" % [i+1,data[1],item[1],diff,data[2]]
	return s

func equip(i):
	if i>=offers.size() or not show_loot: return
	var item = offers[i]
	gear[ITEMS[item[0]][0]]=item
	weapon = gear.weapon[0]
	hero.equip(weapon)
	offers.clear()
	fx.sound("loot")
	say(ITEMS[item[0]][1]+" equipped")
	if persistent:
		var file = ConfigFile.new()
		file.set_value("hero","equipment",gear)
		if file.save(SAVE)!=OK: say("Could not save equipment")

func reward():
	offers.clear()
	var tier = max(wave,gear.weapon[1]-1)
	offers.append(["sword" if weapon=="hammer" else "hammer",tier+1])
	offers.append([["ember","echo","haste"][rng.randi_range(0,2)],wave+1])
	offers.append([["spark","blood","frost"][rng.randi_range(0,2)],wave+1])
	show_loot = true
	fx.sound("loot")
	hp = min(100,hp+30)
	wave+=1
	rest=8.0
	say("Pass secured   •   Choose a relic",3)

func _input(e):
	if lost: return
	if e is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		yaw-=e.relative.x*0.003
		pitch=clamp(pitch+e.relative.y*0.002,0.32,1.15)
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_WHEEL_UP: zoom=max(7,zoom-1)
		if e.button_index==MOUSE_BUTTON_WHEEL_DOWN: zoom=min(18,zoom+1)
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode in [KEY_1,KEY_2,KEY_3]: equip(e.keycode-KEY_1)
		if dead>0: return
		if e.keycode==KEY_F: demolish()
		var i = [KEY_Q,KEY_E,KEY_R,KEY_SPACE,KEY_B].find(e.keycode)
		if i>=0 and cd[i]<=0: skill(i)

func camera(dt):
	shake = max(0,shake-dt*1.6)
	var focus = hero.position+Vector3.UP*1.1+forward()*2.2
	cam.position = focus+Vector3(0,sin(pitch),cos(pitch)).rotated(Vector3.UP,yaw)*zoom
	cam.near = max(0.3,zoom-6.0)
	cam.look_at(focus)
	cam.h_offset = randf_range(-shake,shake)
	cam.v_offset = randf_range(-shake,shake)

func forward():
	return Vector3.FORWARD.rotated(Vector3.UP,yaw)

func movement():
	return Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),0,int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W))).normalized().rotated(Vector3.UP,yaw)

func inside(p,f,pad=0.0):
	return abs(p.x-f.pos.x)<f.width+pad and abs(p.z-f.pos.z)<f.depth+pad

func ground(p):
	return abs(p.x)<15 and p.z>=-29 and p.z<=14 and (p.z<=-19 or p.z>=-14 or abs(p.x-7)<2.7 or (arena.bridge.visible and abs(p.x+7)<2.7))

func walk(v,vault=false):
	var p = hero.position+v
	if not ground(p): return
	for f in forts:
		if inside(p,f,0.3) and (not vault or f.kind in ["hut","keep"]):
			if not vault and f.kind not in ["hut","keep"] and abs(v.z)>0: say("Space + move to vault the wall",0.6)
			return
	hero.position=p

# Cross low cover only when there is a clear landing on the other side.
func dash(dir,steps,length):
	var landing = hero.position
	for j in steps:
		var old = hero.position
		walk(dir*length,true)
		if hero.position==old: break
		var clear = true
		for f in forts:
			if inside(hero.position,f,0.3):
				clear=false
				break
		if clear: landing=hero.position
	hero.position=landing

func _physics_process(dt):
	if lost: return
	banner-=dt
	immunity-=dt
	swing-=dt
	attack=max(0,attack-dt/0.35)
	for i in 5: cd[i]=max(0,cd[i]-dt)
	if dead>0:
		dead-=dt
		if dead<=0:
			hp=100
			hero.position=Vector3(0,0,6)
			hero.show()
			immunity=2
	else:
		var v = movement()
		walk(Vector3(v.x,0,0)*dt*8.6)
		walk(Vector3(0,0,v.z)*dt*8.6)
		if attack<=0: hero.rotation.y=yaw
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and swing<=0: strike()
		hero.animate(dt,v.length()>0,attack)
	camera(dt)
	if rest>0:
		rest-=dt
		if rest<=0:
			remaining=6+wave*2
			spawn_timer=0
			fx.sound("wave")
			say("Siege captain approaching" if wave%5==0 else "The banners advance")
	else:
		spawn_timer-=dt
		if remaining>0 and spawn_timer<=0 and enemies.size()<42:
			spawn()
			remaining-=1
			spawn_timer=max(0.35,1.15-wave*0.055)
		left_count=0
		right_count=0
		for e in enemies.duplicate():
			if e.node.position.x<0: left_count+=1
			else: right_count+=1
			if e.hp>0: advance(e,dt)
		if remaining==0 and enemies.is_empty(): reward()

func spawn():
	var lane = -7 if remaining%2==0 and arena.bridge.visible else 7
	var kind = "captain" if wave%5==0 and remaining==1 else ("beast" if remaining%3==0 else "raider")
	var n = Actor.new()
	add_child(n)
	n.build(kind)
	n.position=Vector3(lane+(remaining%5-2)*0.63,0,-29)
	var life = (42+wave*11)*(6 if kind=="captain" else (1.45 if kind=="beast" else 1))
	enemies.append({"node":n,"hp":life,"lane":lane,"stun":0.0,"delay":0.0,"kind":kind,"speed":(3.9 if kind=="beast" else 2.85)+min(2,wave*0.08)})

func advance(e,dt):
	var n = e.node
	e.delay-=dt
	e.stun-=dt
	if e.stun>0:
		n.animate(dt,false,0)
		return
	var p = n.position
	var dest = Vector3(e.lane,0,-5) if p.z < -6 else Vector3(0,0,2.9)
	if p.z>=1.8: dest=keep.pos
	if p.z<=-19 and abs(p.x-e.lane)>2: dest=Vector3(e.lane,0,-20)
	var dir = p.direction_to(dest)
	var victim = dead<=0 and p.distance_to(hero.position)<1.9
	var target = null
	for f in forts:
		if inside(p+dir*0.35,f,0.52):
			target=f
			break
	if target and victim and inside((p+hero.position)*0.5,target): victim=false
	if victim: dir=p.direction_to(hero.position)
	n.rotation.y=atan2(-dir.x,-dir.z)
	if victim or target:
		if e.delay<=0:
			e.delay=1.15
			var dmg = (22 if e.kind=="captain" else 8)+wave
			if victim:
				if immunity<=0:
					immunity=0.42
					hp=max(0,hp-dmg)
					fx.number(hero.position+Vector3.UP*2,"-%d"%dmg,RED)
					shake=0.12
					if hp==0:
						dead=4
						hero.hide()
						fx.sound("fall")
			else: break_fort(target,dmg)
	else:
		var step = dir*e.speed*dt
		for other in enemies:
			if other==e: continue
			var diff = p-other.node.position
			if diff.length_squared()<1.25: step+=diff.normalized()*dt*1.25
		if ground(p+step): n.position+=step
		elif ground(p+dir*dt*e.speed): n.position+=dir*dt*e.speed
		else: n.position.x=move_toward(p.x,e.lane,dt*3)
	n.animate(dt,not victim and target==null,clamp((e.delay-0.8)/0.35,0,1))

func break_fort(f,dmg):
	if f.hp<=0: return
	f.hp=max(0,f.hp-dmg)
	fx.burst(f.pos+Vector3.UP,Color("d6b38a"),6 if f.hp else 72,4 if f.hp else 10)
	if f.hp>0: return
	forts.erase(f)
	f.node.queue_free()
	fx.sound("fall")
	shake=0.23
	if f==keep: lost=true
	elif f==gate: say("Gate breached   •   Defend the keep")
	elif f.pos.z==-6: say("Outer wall breached   •   Fall back to the courtyard")

func demolish():
	var p = hero.position
	if arena.bridge.visible and p.distance_to(Vector3(-7,0,-16.5))<5.4:
		arena.bridge.hide()
		if p.z<-14 and p.z>-19: hero.position.z=-13
		for e in enemies.duplicate():
			if e.lane==-7 and e.node.position.z<-14:
				if e.node.position.z>-19: damage(e,999999)
				else: e.lane=7
		for i in 6: fx.burst(Vector3(-7,0,-14-i),Color("b5936c"),42,10)
		fx.sound("fall")
		shake=0.32
		say("West bridge down   •   Hold the east pass")
		return
	var nearest = null
	var distance = 4.0
	for f in forts+seals:
		if f==keep: continue
		var d = p.distance_to(f.pos)
		if d<distance:
			distance=d
			nearest=f
	if nearest:
		if nearest.kind=="seal":
			seals.erase(nearest)
			nearest.node.queue_free()
		else: break_fort(nearest,nearest.hp)
	else: say("Move closer to a structure or the west bridge")

func damage(e,amount):
	if e.hp<=0: return
	if has("frost") and e.stun>0: amount*=2
	e.hp-=amount
	var p = e.node.position
	fx.number(p+Vector3.UP*1.8,str(roundi(amount)),GOLD if amount>=power() else Color.WHITE)
	fx.burst(p+Vector3.UP,RED,6 if e.hp>0 else 21,5)
	if e.hp>0: return
	enemies.erase(e)
	e.node.queue_free()
	kills+=1
	if has("blood") and dead<=0: hp=min(100,hp+5)
	if has("haste"):
		for i in 3: cd[i]=max(0,cd[i]-1)
	if has("ember"):
		fx.ring(p,RED,3.8)
		area(p,3.8,power()*0.65)

func area(p,r,dmg,stun=0.0):
	for e in enemies.duplicate():
		if e.node.position.distance_to(p)<=r:
			e.stun=max(e.stun,stun)
			damage(e,dmg)

func impact(e,dir,force):
	var n = e.node
	for i in 12:
		var next = n.position+dir*force/12.0
		for f in forts:
			if inside(next,f,0.45):
				break_fort(f,12)
				fx.ring(n.position,GOLD,4.2)
				fx.sound("smash")
				shake=0.2
				area(n.position,4.2,power()*1.8,1.8)
				return
		if not ground(next):
			if next.z<-14 and next.z>-19: damage(e,999999)
			return
		n.position=next

func activate(p,reach=2.9):
	for seal in seals.duplicate():
		if p.distance_to(seal.pos)>reach: continue
		seals.erase(seal)
		seal.node.queue_free()
		fx.ring(seal.pos,GOLD,5.6)
		area(seal.pos,5.6,power()*2.2,1.5)
		activate(seal.pos,5.8)

func strike():
	var hammer = weapon=="hammer"
	swing=0.52 if hammer else 0.26
	attack=1
	strikes+=1
	var dir = forward()
	var p = hero.position
	var nearest = 4.6
	for e in enemies:
		var d = p.distance_to(e.node.position)
		if d<nearest and dir.dot(p.direction_to(e.node.position))>0.15:
			dir=p.direction_to(e.node.position)
			nearest=d
	hero.rotation.y=atan2(-dir.x,-dir.z)
	var echo = has("echo") and strikes%3==0
	fx.sound("hit")
	fx.ring(p+dir*1.7,ICE if not hammer else GOLD,2.2)
	for e in enemies.duplicate():
		var at = e.node.position
		if e.hp<=0 or p.distance_to(at)>4.4 or dir.dot(p.direction_to(at))<0.24: continue
		shake=0.08
		activate(at)
		if hammer and e.hp>0: impact(e,dir,3.8)
		damage(e,power()*(1.0 if hammer else 0.63)*(2.5 if echo else 1.0))
		if has("spark") or not hammer:
			for other in enemies:
				if other!=e and other.node.position.distance_to(at)<4.5:
					fx.ring(other.node.position,ICE,1.3)
					damage(other,power()*(0.65 if has("spark") else 0.3))
					break

func skill(i):
	var p = hero.position
	var dir = forward()
	var hammer = weapon=="hammer"
	cd[i]=[4.0,5.0,12.0,1.35,3.0][i]
	if i==4:
		var at = p+dir*2.7
		if not ground(at) or (at.z<-14 and at.z>-19):
			cd[i]=0
			say("Build on solid ground")
			return
		for f in forts+seals:
			if inside(at,f,0.75):
				cd[i]=0
				say("Placement blocked")
				return
		var placed = structure("seal" if sacred else "barricade",at.x,at.z,90)
		if sacred and seals.size()>5: seals.pop_front().node.queue_free()
		if not sacred:
			var walls = forts.filter(func(f): return f.kind=="barricade")
			if walls.size()>6: break_fort(walls[0],walls[0].hp)
		fx.ring(placed.pos,GOLD,2.4)
		fx.sound("build")
		return
	if i==3:
		if movement()!=Vector3.ZERO: dir=movement()
		immunity=0.6
		dash(dir,15,0.3)
		fx.burst(p,ICE,18,4)
		fx.sound("dash")
		return
	attack=1
	shake=0.22
	fx.sound("smash")
	if i==1:
		immunity=0.45
		dash(dir,16,0.4)
		for e in enemies.duplicate():
			var d = e.node.position-p
			if d.dot(dir)>-0.5 and d.dot(dir)<9 and abs(d.cross(dir).y)<2.6:
				activate(e.node.position)
				if hammer and e.hp>0: impact(e,dir,7)
				damage(e,power()*(1.4 if hammer else 2.8))
		fx.ring(hero.position,ICE,3)
		return
	if not hammer and i==2:
		# Tempest arcs between packs, gaining damage as it travels.
		var source = p
		var struck = []
		for hop in 18:
			var closest = null
			var reach = 14.0 if hop==0 else 6.5
			for enemy in enemies:
				var distance = source.distance_to(enemy.node.position)
				if not struck.has(enemy) and distance<reach:
					closest=enemy
					reach=distance
			if closest==null: break
			struck.append(closest)
			source=closest.node.position
			fx.ring(source,ICE,2.4)
			fx.burst(source+Vector3.UP,ICE,10,5)
			activate(source)
			damage(closest,power()*(2.5+hop*0.35))
		return
	var radius = (5.8 if hammer else 6.8) if i==0 else 11
	fx.ring(p,GOLD if hammer else ICE,radius)
	for e in enemies.duplicate():
		if e.node.position.distance_to(p)<=radius:
			activate(e.node.position)
			if hammer and e.hp>0 and i==0: impact(e,p.direction_to(e.node.position),4)
	area(p,radius,power()*((1.6 if hammer else 2.2) if i==0 else 4.8),1.6 if hammer else 0)


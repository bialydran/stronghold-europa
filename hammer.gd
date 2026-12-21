extends RefCounted

# Wind-up, active, recovery, last bailout, combo link, recovery dodge, reach.
const MOVES = {
	"cleave":[9,6,11,4,4,3,3.8],
	"sweep":[11,7,12,5,5,3,4.2],
	"overhead":[19,5,18,9,10,5,5.5],
	"drive":[5,6,9,0,3,2,3.1],
	"sunder":[8,6,20,0,99,6,9.0],
	"brace":[2,15,12,0,99,13,0.0]
}
const COMBO = ["cleave","sweep","overhead"]
var action = "idle"
var frame = 0.0
var speed = 1.0
var facing = Vector3.FORWARD
var movement = Vector3.ZERO
var dash_dir = Vector3.ZERO
var dash = 0.0
var free = 0.0
var dodges = 2
var recharge = 0.0
var drive = 0.0
var brace_cd = 0.0
var q_cd = 0.0
var momentum = 0.0
var grace = 0.0
var pause_gain = 0.0
var charge = 0.0
var bonus = 0.0
var bank = 0.0
var tier = 0
var perfect = false
var empowered = false
var next = 0
var chain = 0.0
var freeze = 0.0
var hitstop = 0.0
var contacts = {}
var buffer = {}
var held = false
var charging = false
var released = false
var pending_sunder = false
var pending_time = 0.0
var dodge_reward = false
var sweet = false
var reach = 0.0

func gain(n):
	if pause_gain<=0:
		momentum=min(100.0,momentum+n)
		grace=4.5

func refund():
	dodges=min(2,dodges+1)
	if dodges==2: recharge=0

func press(key):
	buffer[key]=0.15
	if key=="light": held=true
	if key=="heavy":
		charging=true
		released=false
		pending_sunder=false
		pending_time=0.0

func release(key):
	if key=="light": held=false
	if key=="heavy":
		charging=false
		released=true

func recovery():
	return frame-MOVES[action][0]-MOVES[action][1]

func can_dodge():
	return (dodges>0 or free>0) and in_cancel_window()

func in_cancel_window():
	if dash>0: return false
	if action=="idle": return true
	var m=MOVES[action]
	return frame<m[3] or (recovery()>=m[5]-1 and (action!="sunder" or tier>0))

func charge_max(g,window):
	charge=0.85
	bonus=max(bonus,window)
	bank=1.2
	g.fx.sound("ready")

func evade(g):
	if free<=0: dodges-=1
	dash_dir=movement if movement.length()>0 else g.aim
	action="idle"
	dash=0.20
	drive=0.42
	dodge_reward=false
	sweet=false
	if charge==0:
		pending_sunder=false
		pending_time=0.0
	g.fx.sound("dash")
	g.fx.burst(g.hero.position,Color("d4b68b"),10,3)

func defend(g):
	if dash>0:
		if dash>=0.075 and not dodge_reward:
			dodge_reward=true
			refund()
			gain(18)
			charge_max(g,0.3)
			if g.get("skills"): g.skills.earn(12)
			g.say("Perfect dodge")
		return 0.0
	if action=="brace" and frame>=2 and frame<17:
		if frame<10:
			brace_cd=0
			action="idle"
			pause_gain=0
			gain(35)
			charge_max(g,0.15)
			if g.get("skills"): g.skills.earn(12)
			g.fx.sound("brace")
			g.say("Perfect brace")
			g.pulse(3.2)
			return 0.0
		return 0.4
	return 1.0

func begin(g,name):
	action=name
	frame=0
	facing=g.aim
	contacts.clear()
	hitstop=0
	speed=min(1.55,(1.12 if momentum>=50 else 1.0)*(1.15 if sweet else 1.0)) if name in COMBO else 1.0
	reach=MOVES[name][6]
	if name=="brace": brace_cd=5.0
	if name=="sunder":
		var held_frames=roundi(charge*60)
		tier=3 if held_frames>=51 else (2 if held_frames>=33 else (1 if held_frames>=15 else 0))
		perfect=bonus>0 and tier==3
		empowered=momentum>=100 and tier==3
		if empowered: momentum-=50
		reach=[3.5,5.5,7.0,11.5 if perfect else 9.0][tier]
		charge=0
		bank=0
		pending_sunder=false
		pending_time=0.0
		released=false
		bonus=0
		next=0

func pose(g,dt):
	var visual=action
	var progress=0.0
	if dash>0:
		visual="slide"
		progress=1.0-dash/0.2
	elif action!="idle":
		var m=MOVES[action]
		if frame<m[0]: progress=0.4*frame/m[0]
		elif recovery()<0: progress=0.4+0.25*(frame-m[0])/m[1]
		else: progress=0.65+0.35*recovery()/m[2]
	elif charge>0: visual="charge"
	g.hero.rotation.y=atan2(-facing.x,-facing.z)
	g.hero.animate(dt,movement!=Vector3.ZERO,0)
	g.art.pose(g.hero,dt,movement!=Vector3.ZERO,visual,progress,charge/0.85)

func tick(g,dt):
	if freeze>0:
		freeze=max(0.0,freeze-dt)
		return
	for key in buffer.keys():
		buffer[key]-=dt
		if buffer[key]<0: buffer.erase(key)
	chain-=dt
	if chain<=0: next=0
	free-=dt
	drive-=dt
	brace_cd-=dt
	q_cd-=dt
	grace-=dt
	pause_gain-=dt
	bonus-=dt
	bank-=dt
	if grace<=0: momentum=max(0.0,momentum-12*dt)
	if dodges<2:
		recharge+=dt
		if recharge>=1.8:
			recharge-=1.8
			refund()
	if buffer.has("dodge") and can_dodge():
		buffer.erase("dodge")
		evade(g)
	if buffer.has("q") and q_cd<=0:
		buffer.erase("q")
		q_cd=4.0
		g.upheaval()
	if charging and action=="idle" and charge<0.85:
		charge=min(0.85,charge+dt)
		if charge>0.84999: charge=0.85
		if charge>=0.85: charge_max(g,0.15)
	elif bank<=0 and not charging and not released and not pending_sunder: charge=0.0
	if released:
		if charge>0 or buffer.has("heavy"):
			pending_sunder=true
			pending_time=0.15
		released=false
		buffer.erase("heavy")
	if pending_sunder and dash<=0 and pending_time>0:
		pending_time-=dt
		if pending_time<=0.0001:
			pending_sunder=false
			pending_time=0.0
	if dash>0:
		g.move_by(dash_dir*dt*26,true)
		dash=max(0.0,dash-dt)
		facing=g.aim
		if dash>0: return
	if action!="idle":
		var m=MOVES[action]
		if frame<m[0]-min(6.0,m[0]*0.38): facing=g.aim
		var prev=frame
		frame+=dt*60.0*speed
		if action=="drive" and recovery()<0: g.move_by(facing*dt*12,true)
		if action!="brace" and frame>=m[0] and prev<m[0]+m[1]:
			var first=prev<m[0]
			if first and (action in COMBO or action=="drive"):
				next=1 if action=="drive" else (COMBO.find(action)+1)%3
				chain=1.2
			g.attack_frame(first)
		var link=recovery()>=m[4]
		var can_brace=buffer.has("brace") and brace_cd<=0
		if recovery()>=m[2] or (link and (held or buffer.has("light") or pending_sunder or charging or can_brace)):
			var light_link=link and buffer.has("light") and not can_brace and not pending_sunder and not charging
			sweet=light_link and recovery()<m[4]+3 and buffer["light"]>=0.08
			action="idle"
	if action=="idle":
		facing=g.aim
		if buffer.has("brace") and brace_cd<=0:
			buffer.erase("brace")
			begin(g,"brace")
		elif pending_sunder: begin(g,"sunder")
		elif not charging and (held or buffer.has("light")):
			buffer.erase("light")
			begin(g,"drive" if drive>0 else COMBO[next])
			drive=0
			if sweet:
				gain(5)
				g.say("On beat   +5",0.48)
			sweet=false
	var stride=8.2*(1.12 if momentum>=25 else 1.0)
	if charging: stride*=0.56
	elif action!="idle": stride*=0.72
	if action!="drive": g.move_by(movement*stride*dt,false)


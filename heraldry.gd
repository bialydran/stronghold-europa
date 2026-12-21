extends Node2D

const GOLD = Color("f5cc84")
const PAPER = Color("fff3d4")
const NIGHT = Color("081329")
const RUBY = Color("cf3349")
const FONT = preload("res://assets/Cinzel.ttf")
const PATHS = {
	"lily":"M24 1 Q10 15 21 24 L22 30 Q13 9 4 18 Q-1 27 12 30 Q8 21 16 26 L20 31 H14 V34 H21 L16 40 L21 38 L24 47 L27 38 L32 40 L27 34 H34 V31 H28 L32 26 Q40 21 36 30 Q49 27 44 18 Q35 9 26 30 L27 24 Q38 15 24 1Z",
	"hammer":"M17 7 L22 2 L44 24 L39 29 Z M13 12 L17 8 L38 29 L34 33 Z M23 24 L27 28 L10 45 L5 40 Z M10 9 L14 5 L19 10 L15 14 Z",
	"sword":"M14 29 L34 6 L45 3 L42 14 L19 34 Z M6 25 L9 23 L25 39 L23 42 Z M4 40 L12 32 L16 36 L8 44 Z",
	"boot":"M19 6 H36 L30 25 L41 34 L38 39 L15 33 L13 27 Z M0 10 H16 L14 15 H6 Z M2 18 H14 L12 22 H8 Z M13 36 L38 42 L36 45 L12 40 Z",
	"bolt":"M26 2 H40 L26 19 H39 L10 47 L20 27 H9 Z",
	"stakes":"M5 38 V18 L10 7 L15 18 V38 Z M19 38 V13 L24 2 L29 13 V38 Z M33 38 V18 L38 7 L43 18 V38 Z M2 40 H46 V44 H2 Z",
	"seal":"M24 0 L29 18 L46 24 L29 30 L24 48 L19 30 L2 24 L19 18 Z M7 4 L17 13 L14 16 Z M41 4 L34 16 L31 13 Z M7 44 L14 32 L17 35 Z M41 44 L31 35 L34 32 Z",
	"heart":"M24 44 L6 26 C-8 7 15 -2 24 13 C33 -2 56 7 42 26 Z",
	"ring":"M24 12 A16 16 0 1 1 23.99 12 M24 17 A11 11 0 1 0 24.01 17 M14 6 L19 1 H29 L34 6 L24 15 Z",
	"charm":"M5 3 H13 L24 16 L35 3 H43 L28 19 L37 29 L24 46 L11 29 L20 19 Z"
}
static var textures = {}
var bold = FontVariation.new()
var game
var ornament = false

func _ready():
	bold.base_font=FONT
	bold.variation_embolden=0.7

func icon(key,p,size,tint=GOLD):
	if not textures.has(key):
		var img = Image.new()
		img.load_svg_from_string('<svg width="48" height="48" xmlns="http://www.w3.org/2000/svg"><path fill="white" fill-rule="evenodd" d="'+PATHS[key]+'"/></svg>',2)
		textures[key]=ImageTexture.create_from_image(img)
	draw_texture_rect(textures[key],Rect2(p-Vector2.ONE*size/2,Vector2.ONE*size),false,tint)

func diamond(p,r,fill=NIGHT,edge=GOLD):
	var pts = PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r,p+Vector2.UP*r])
	draw_colored_polygon(pts,fill)
	draw_polyline(pts,edge,1.7,true)

func caption(s,p,w,n,c=PAPER):
	draw_string_outline(bold,p,s,HORIZONTAL_ALIGNMENT_CENTER,w,n,5,NIGHT)
	draw_string(bold,p,s,HORIZONTAL_ALIGNMENT_CENTER,w,n,c)

func gauge(p,w,v):
	draw_rect(Rect2(p-Vector2(4,4),Vector2(w+8,20)),NIGHT)
	draw_rect(Rect2(p-Vector2(4,4),Vector2(w+8,20)),GOLD,false,1)
	draw_rect(Rect2(p,Vector2(w,12)),Color("482139"))
	draw_rect(Rect2(p,Vector2(w*v,12)),RUBY)
	draw_rect(Rect2(p,Vector2(w*v,3)),Color("ff7972"))
	diamond(p+Vector2(w+4,6),5,GOLD)

func _draw():
	if ornament:
		for side in [-1,1]:
			draw_line(Vector2(side*26,0),Vector2(side*194,0),GOLD,1,true)
			diamond(Vector2(side*205,0),4,GOLD)
		icon("lily",Vector2.ZERO,32)
		return
	var g = game
	draw_colored_polygon(PackedVector2Array([Vector2(453,49),Vector2(493,23),Vector2(947,23),Vector2(987,49),Vector2(947,75),Vector2(493,75)]),Color("081329ed"))
	for y in [23,75]: draw_line(Vector2(493,y),Vector2(947,y),GOLD,1)
	for x in [459,981]: diamond(Vector2(x,49),6)
	caption("W A V E   %02d"%g.wave,Vector2(476,57),210,22)
	gauge(Vector2(771,43),180,g.keep.hp/460.0)
	var shield = PackedVector2Array([Vector2(688,16),Vector2(720,10),Vector2(752,16),Vector2(747,62),Vector2(720,87),Vector2(693,62),Vector2(688,16)])
	draw_colored_polygon(shield,Color("14274a"))
	draw_polyline(shield,GOLD,2,true)
	icon("lily",Vector2(720,44),38)
	gauge(Vector2(86,738),228,g.hp/100.0)
	diamond(Vector2(65,744),35)
	diamond(Vector2(65,744),29,NIGHT,Color("a98655"))
	icon("heart",Vector2(65,744),31,Color("ff5963"))
	caption(str(g.hp)+" / 100",Vector2(98,725),110,17)
	if g.cd[3]>0: caption("Vault   %.1f"%g.cd[3],Vector2(201,725),115,16)
	var keys = ["hammer" if g.weapon=="hammer" else "sword","boot","bolt","seal" if g.sacred else "stakes"]
	for j in 4:
		var i = [0,1,2,4][j]
		var p = Vector2(1100+j*90,714)
		var time = g.cd[i]
		diamond(p,42)
		diamond(p,37,Color("122340"),Color("846e52"))
		icon(keys[j],p,37,GOLD if time<=0 else Color("55637d"))
		if time>0:
			draw_arc(p,25,-PI/2,-PI/2+TAU*time/[4,5,12,3][j],48,GOLD,2,true)
			caption("%.1f"%time,p+Vector2(-32,7),64,19)
		caption(["Q","E","R","B"][j],p+Vector2(-25,69),50,21)
	if g.offers.is_empty() or not g.show_loot: return
	for i in g.offers.size():
		var item = g.offers[i]
		var info = g.ITEMS[item[0]]
		var y = 234+i*104
		draw_rect(Rect2(974,y,435,100),Color("081329f5"))
		draw_line(Vector2(974,y),Vector2(1409,y),GOLD)
		diamond(Vector2(1017,y+39),31)
		icon(item[0] if info[0]=="weapon" else info[0],Vector2(1017,y+39),30)
		caption(str(i+1),Vector2(995,y+91),44,18)

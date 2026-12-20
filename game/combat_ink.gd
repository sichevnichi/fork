extends "res://benchmark/spell.gd"
# World-space brush strokes, keyed by simulation IDs. Life comes from the host.
var arena
var active={}
var last_serial=-1
var blast
var last_lance=-1
var impact_age=10.
var source=Vector3.ZERO
var caster=0

func attach(stage):
	arena=stage
	camera=stage.cam
	blast=preload("res://benchmark/spell.gd").new()
	add_child(blast)
	var a=OmniLight3D.new()
	var b=OmniLight3D.new()
	a.omni_range=5.
	b.omni_range=3.
	a.light_color=Color("ff8019")
	b.light_color=Color("ac38da")
	blast.add_child(a)
	blast.add_child(b)
	blast.build(camera,Vector3.ZERO,a,b)
	blast.visible=false

func mark(id,cell,hue,p,w,h,ang,strength,fade=0.,flat=false):
	var key=str(id)+"/"+str(cell)
	if not planes.has(key):
		sheet(key,cell,hue,8 if flat else 15+cell)
		if cell in [3,4,5] and hue!=AETHER:
			planes[key].material_override.set_shader_parameter("monochrome",true)
	active[key]=true
	draw_mark(key,p,w,h,ang,strength,fade,flat)

func tick(s,dt,tips):
	active.clear()
	if last_serial!=s.serial:
		last_serial=s.serial
		last_lance=-1
		impact_age=10.
		for plane in planes.values(): plane.queue_free()
		planes.clear()
	for b in s.shots:
		var mag=b.get("magic",false)
		var d=b.v.normalized()
		var p=arena.xyz(b.p,1.14 if mag else .78)
		var angle=-(camera.unproject_position(arena.xyz(b.p+d,p.y-arena.xyz(b.p).y))-camera.unproject_position(p)).angle()
		if b.get("kind","")=="slash_wave":
			var wave_hue=Vector3(4.,.68,.22)
			mark(b.id,3,wave_hue,p,1.9,1.85,angle+PI,1.,0.,false)
			mark(b.id,2,HOT,p,1.0,1.0,angle,.85,0.,false)
			continue
		var hue=AETHER if mag else Vector3(3.9,.26,.23) if b.enemy else Vector3(3.9,1.46,.41)
		mark(b.id,5,hue,p-Vector3(d.x,0.,d.y)*.56,1.83,.56 if mag or b.enemy else .23,angle,1.)
		mark(b.id,4,hue,p,.68 if b.enemy else .41,.63,angle,.98)
	for e in s.fx:
		var f=e.life/e.total
		var t=1.-f
		var pos=arena.xyz(e.p,.93)
		var floor_pos=arena.xyz(e.p,.085)
		var size=1.-f*f*f
		var show=minf(1.,f*2.7)
		var spin=e.id*1.135+t*.37
		match e.k:
			"lance":
				if e.id==last_lance: continue
				last_lance=e.id
				caster=int(e.msg)
				source=tips.get(caster,pos)
				var dir=e.p.direction_to(e.to)
				var length=10.
				for m in s.foes.values():
					var v=m.p-e.p
					if v.dot(dir)>.15 and absf(v.cross(dir))<.89: length=minf(length,v.dot(dir))
				blast.target=arena.xyz(e.p+dir*length,.85)
				blast.floor_y=arena.xyz(e.p+dir*length).y
				impact_age=t*e.total
			"gore":
				var span=(.4+size*1.53)*e.r
				mark(e.id,7,Vector3(.93,.22,.21),pos+camera.basis.y*.27*size,span,span,spin,show,t*.45)
			"spark","critical","arc_hit":
				var span=(.56+size*1.51)*e.r
				var hue=AETHER if e.k=="arc_hit" else HOT
				mark(e.id,2,hue,pos,span*1.49,span*1.2,spin,show,t*.72)
				mark(e.id,1,hue,pos,span,span*.68,.18,show*f,t)
			"debris","dust":
				var span=(.57+size*1.34)*e.r
				mark(e.id,6,Vector3(.5,.32,.26),floor_pos+Vector3.UP*(.33+t*.47),span,span*.85,spin,.66*f)
			"slash":
				var direction=e.to.rotated(camera.rotation.y)
				var tilt=-direction.angle()
				var signum=-1. if e.msg=="2" else 1.
				var center=arena.xyz(e.p+e.to*(e.r*.48),.82)
				var red=e.c in ["ff5142","ff5842","ff6555"]
				var hue=Vector3(4.,.68,.22) if red else Vector3(3.5,2.52,1.06)
				mark(e.id,3,hue,center,-e.r*1.26,e.r*signum*1.84,tilt-.28+signum*(t-.5)*.81,show,t*.69,true)
				mark(e.id,2,HOT,center,2.1,1.14,tilt,.72*f,t)
			"beam","bolt","link":
				var end=arena.xyz(e.to,1.) if e.k!="bolt" else pos+Vector3(.57,3.8,0.)
				var delta=camera.unproject_position(end)-camera.unproject_position(pos)
				var w=delta.length()*camera.size/get_viewport().get_visible_rect().size.y
				mark(e.id,5,Vector3(3.4,.42,.24) if e.k=="beam" else HOT,(pos+end)*.5,w*1.3,.19 if e.k=="link" else .62,-delta.angle(),show,t*.58)
			"burst","smash","quake","ring":
				var span=e.r*(.23+size*1.86)
				var color=Color(e.c)
				var hue=Vector3(color.r,color.g,color.b)*2.1
				mark(e.id,8,hue,floor_pos,span,span*1.55,0.,show*.79,t*.51,true)
				if e.k!="ring":
					mark(e.id,0,HOT,pos,span*.78,span*.56,.13*sin(spin),show*.91,t*.85)
					mark(e.id,2,HOT,pos,span,span*.85,spin,show,t*.64)
	for key in planes.keys():
		if key not in active:
			planes[key].queue_free()
			planes.erase(key)
	blast.visible=impact_age<1.46
	if blast.visible:
		blast.render(THROW+impact_age,tips.get(caster,source))
		impact_age+=dt

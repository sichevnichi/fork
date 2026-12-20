extends RefCounted

# Full-body action track, plus a travel track filtered at the hips.
var tree: AnimationTree
var clips: AnimationPlayer
var current=""
var stamp=0
var remain=0.
var previous=Vector2.ZERO
var gait=""
var amount=0.
var action=""
var pace=1.
var alternate=false
const TRAVEL=["Step","Reverse","Left","Right"]
const ACT=["Dart","Focus","Blink","Well","Tempest"]

func _init(body,pos):
	previous=pos
	clips=body.find_children("*","AnimationPlayer",true,false)[0]
	tree=AnimationTree.new()
	body.add_child(tree)
	tree.anim_player=tree.get_path_to(clips)
	tree.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var graph=AnimationNodeBlendTree.new()
	var mix=AnimationNodeBlend2.new()
	mix.filter_enabled=true
	var clip=clips.get_animation("Step")
	for i in clip.get_track_count():
		var path=clip.track_get_path(i)
		if path.get_subname_count() and String(path.get_subname(0)).get_slice("_",0) in ["Thigh","Calf","Hem","Stole"]:
			mix.set_filter_path(path,true)
	graph.add_node("Stride",mix)
	for lane in ["Body","Feet"]:
		var cross=AnimationNodeTransition.new()
		cross.xfade_time=.048 if lane=="Body" else .082
		graph.add_node(lane,cross)
		var count=0
		for k in clips.get_animation_list():
			if k=="RESET" or lane=="Feet" and not k in TRAVEL: continue
			var clip_node=AnimationNodeAnimation.new()
			clip_node.animation=k
			if k in TRAVEL or k in ["Idle","Dazed"]: clips.get_animation(k).loop_mode=Animation.LOOP_LINEAR
			cross.add_input(k)
			cross.set_input_reset(count,true)
			graph.add_node(lane+k,clip_node)
			graph.connect_node(lane,count,lane+k)
			count+=1
		graph.add_node(lane+"Rate",AnimationNodeTimeScale.new())
		graph.connect_node(lane+"Rate",0,lane)
	graph.connect_node("Stride",0,"BodyRate")
	graph.connect_node("Stride",1,"FeetRate")
	graph.connect_node("output",0,"Stride")
	tree.tree_root=graph
	tree.active=true
	tree.set("parameters/Feet/transition_request","Step")
	tree.set("parameters/Body/transition_request","Idle")
	tree.advance(0.)

func step(p,dt):
	var delta=p.p-previous
	previous=p.p
	var speed=minf(6.,p.motion.length() if p.walk else delta.length()/maxf(dt,.001))
	var moving=p.walk and p.hp>0 and speed>.2
	var dir=p.motion.normalized()
	var gait_new=("Step" if p.dir.dot(dir)>0 else "Reverse") if absf(p.dir.dot(dir))>.68 else ("Right" if p.dir.cross(dir)<0 else "Left")
	if moving and gait!=gait_new:
		gait=gait_new
		tree.set("parameters/Feet/transition_request",gait)
	if p.stamp!=stamp:
		stamp=p.stamp
		action=ACT[p.act]
		if p.act==0:
			if p.hero==1:
				if p.chain>=3 or p.get("flurry",0.)>0: action="Flurry"
				elif p.chain==2: action="Slash_L"
				else: action="Slash_R"
			else:
				if alternate: action="Lash"
				alternate=not alternate
		pace=1.0 if action=="Flurry" else (clampf(p.rate,1.,1.85) if p.act==0 else 1.)
		remain=clips.get_animation(action).length/pace
	var next="Idle"
	if p.hp<=0: next="Death"
	elif p.stagger>0: next="Dazed"
	elif remain>0: next=action
	elif p.flash>0: next="Hurt"
	elif moving: next=gait
	if current!=next:
		current=next
		tree.set("parameters/Body/transition_request",next)
	var step_rate=clampf(speed/4.86,.28,1.31)
	tree.set("parameters/BodyRate/scale",step_rate if current in TRAVEL else pace if current==action else 1.)
	tree.set("parameters/FeetRate/scale",step_rate)
	amount=move_toward(amount,1. if moving and next not in ["Blink","Death","Dazed"] else 0.,dt*14.)
	tree.set("parameters/Stride/blend_amount",amount)
	if p.stop>0 and p.hp>0: return
	tree.advance(dt)
	remain-=dt

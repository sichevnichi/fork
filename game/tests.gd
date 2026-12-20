extends SceneTree
const Run=preload("res://run.gd")
var g=Run.new()
var checks=0
var failures=0

func check(ok,msg):
	checks+=1
	if not ok:
		push_error(msg)
		failures+=1

func _init():
	g.rng.seed=1234
	for i in range(1,6): g.join(i)
	check(g.s.party.size()==4,"Party size")
	g.command(1,"select",1)
	check(g.s.party[1].hero==0,"Unique heroes")
	g.command(2,"select",0)
	check(g.s.party[1].hero==1 and g.s.party[2].hero==0,"Consensual swap in full lobby")
	g.command(1,"select",0)
	g.command(2,"select",1)
	check(g.s.party[1].hero==0 and g.s.party[2].hero==1,"Swap back")
	g.command(1,"select",3)
	g.depart(4)
	check(not g.s.party[1].has("swap"),"Drop clears proposal")
	g.join(4)
	g.start_run()
	var s=g.s
	for i in 240:
		g.generate()
		var reached=[0]
		var j=0
		while j<reached.size():
			for d in Run.DIR:
				var n=s.rooms.find(s.rooms[reached[j]]+d)
				if n>=0 and n!=s.boss and not reached.has(n): reached.append(n)
			j+=1
		check(reached.size()==10 and s.secret in reached and s.shop!=s.shrine and s.shop in reached,"Locked layout")
	for id in s.party:
		for a in 5:
			var p=s.party[id]
			g.enter(0,-1)
			p.dir=Vector2.UP
			g.spawn(p.p+Vector2.UP,0)
			g.cast(id,p,a,Vector2.ZERO,Vector2.ZERO)
			check(p.cd[a]>0,"Cooldown")
			for i in 14: g.tick(1.0/60)
			p.hp=p.maxhp
	var knight=s.party[1]
	var mage=s.party[4]
	mage.hp=0
	knight.gold=100
	g.enter(s.shop,0)
	knight.p=Run.SHRINE
	s.lock=0
	g.command(1,"use")
	g.command(1,"buy",-4)
	check(mage.hp==mage.maxhp*0.6 and knight.gold==65,"Resurrection")
	g.command(1,"buy",0)
	g.command(1,"buy",0)
	check(knight.gold==10 and knight.forge>=0,"One weapon")
	g.command(1,"use")
	knight.picks=[1,2,3]
	var stat=knight.rate
	g.command(1,"pick",1)
	check(knight.rate>stat,"One choice")
	for p in s.party.values():
		p.maxhp=5000.0
		p.hp=p.maxhp
	for turn in 30:
		g.enter(s.boss,0)
		check(s.foes.size()==1 and s.foes.values()[0].k==5,"Boss spawn")
		for i in 240: g.tick(1.0/60)
		for m in s.foes.values(): g.damage(m,999999)
		for ally in s.party.values():
			ally.hp=ally.maxhp
			ally.pending=0
			ally.picks.clear()
		for ally in s.party.values(): ally.p=Vector2.ZERO
		s.lock=0
		s.portal=true
		g.tick(.016)
		check(s.loc==1+(turn+1)%10 and s.world==1+int((turn+1)/10.0),"Next location")
	for p in s.party.values(): p.hp=0
	for i in 90: g.tick(0.016)
	check(s.hub and s.run==2,"Wipe")
	g.start_run()
	check(s.party[1].items.is_empty() and s.party[1].gold==0 and s.party[1].lv==1,"Run reset")
	traverse()
	annex()
	test_entry()
	test_samurai_combo()
	print("Assertions: ",checks," failures: ",failures)
	quit(failures)


func samurai_setup():
	var sim=Run.new()
	sim.rng.seed=17
	sim.join(1)
	sim.command(1,"select",1)
	sim.start_run()
	var s=sim.s
	var p=s.party[1]
	p.crit=-1.0
	s.foes.clear()
	s.reserve.clear()
	s.traps=[]
	s.waves=1
	sim.spawn(p.p+Vector2(2.,0.),0)
	sim.spawn(p.p+Vector2(4.2,0.),0)
	var ids=s.foes.keys()
	var m=s.foes[ids[0]]
	var far=s.foes[ids[1]]
	for target in [m,far]:
		target.hp=100000.
		target.maxhp=100000.
		target.stun=100000.
		target.cd=100000.
	return [sim,p,m,far]

func test_samurai_combo():
	var setup=samurai_setup()
	var sim=setup[0]
	var p=setup[1]
	var m=setup[2]
	var far=setup[3]
	check(p.hero==1 and p.chain==0,"Samurai starts clean")
	var chain_order=[]
	var last_chain=p.chain
	var flurry_hits=0
	var flurry_started=false
	var flurry_end=-1
	var cd_at_end=0.
	var next_chain=-1
	var locked=true
	var hp_flurry=0.
	var far_hits=0
	var far_damage=0.
	for i in 300:
		var was_flurry=p.flurry>0
		var before_hp=m.hp
		var before_far=far.hp
		var before_pos=p.p
		var look=p.p+Vector2.RIGHT*3.
		sim.inputs[1]={move=Vector2.RIGHT if was_flurry else Vector2.ZERO,aim=look,mask=1}
		sim.tick(1./60.)
		if was_flurry and p.p.distance_to(before_pos)>.0001: locked=false
		if m.hp<before_hp and (p.flurry>0 or p.chain==3):
			flurry_hits+=1
			hp_flurry+=before_hp-m.hp
		if far.hp<before_far:
			far_hits+=1
			far_damage+=before_far-far.hp
		if p.chain!=last_chain:
			chain_order.append(p.chain)
			last_chain=p.chain
		if p.chain==3 and not flurry_started:
			flurry_started=true
		if flurry_started and flurry_end<0 and p.chain==0 and p.flurry==0.:
			flurry_end=i
			cd_at_end=p.cd[0]
		if flurry_end>=0 and i>flurry_end and p.chain==1:
			next_chain=i
			break
	check(flurry_started,"Samurai flurry starts")
	check(flurry_hits==5 and hp_flurry>0.,"Flurry fires five cutting waves")
	check(far_hits==5 and is_equal_approx(far_damage,5*Run.FLURRY_DAMAGE),"Cutting waves pierce far targets")
	check(locked,"Samurai stays planted through flurry")
	check(flurry_end>=0 and cd_at_end>=.99,"One second rest after flurry")
	check(next_chain-flurry_end>=52 and next_chain-flurry_end<=76,"Holding LMB restarts after rest")
	check(chain_order.size()>=5 and chain_order[0]==1 and chain_order[1]==2 and chain_order[2]==3 and chain_order[3]==0 and chain_order[4]==1,"Cuts go right, left, flurry, rest, restart")
	# Releasing LMB after the opening cut cancels the chain.
	setup=samurai_setup()
	sim=setup[0]; p=setup[1]; m=setup[2]
	var hp0=m.hp
	sim.inputs[1]={move=Vector2.ZERO,aim=p.p+Vector2.RIGHT*3.,mask=1}
	sim.tick(1./60.)
	check(p.chain==1,"Opening cut starts")
	sim.inputs[1]={move=Vector2.ZERO,aim=p.p+Vector2.RIGHT*3.,mask=0}
	for i in 40: sim.tick(1./60.)
	check(p.chain==0 and p.flurry==0.,"Released combo resets")
	check(m.hp<hp0 and is_equal_approx(hp0-m.hp,Run.SAMURAI_SLASH_DAMAGE),"Only the opening cut lands")

func traverse():
	check(preload("res://forge/pilot.gd").new().play(4,451),"Four players through a whole location")
	var sim=Run.new()
	sim.rng.seed=64
	sim.join(1)
	sim.join(2)
	sim.start_run()
	var s=sim.s
	for variant in 2:
		for kind in Run.Layout.SHAPES.size():
			s.kinds[0]=kind
			sim.enter(0,-1)
			var probe={kind=kind,layout=variant,rocks=[]}
			Run.Layout.populate(probe)
			var grid=Run.Layout.grid(probe)
			for d in 4:
				var goal=sim.slide(sim.gate_pos(d))
				var cell=Run.Layout.anchor(grid,goal)
				check(not grid.get_point_path(Vector2i.ZERO,cell).is_empty(),"No path to door %s,%s,%s"%[kind,variant,d])
	s.foes.clear()
	s.reserve.clear()
	sim.clear_room()
	var exit_dir=0
	while not sim.open(sim.neighbor(exit_dir)): exit_dir+=1
	var gate=sim.gate_pos(exit_dir)
	s.lock=0
	s.party[1].p=sim.slide(gate)
	sim.inputs[1]={move=Run.DIR[exit_dir],aim=gate,mask=0}
	sim.tick(.016)
	check(s.room==0,"Separated party")
	s.party[2].p=gate-Run.DIR[exit_dir]
	sim.command(1,"use")
	check(s.room==0,"E must not change room")
	sim.tick(.016)
	check(s.room!=0,"Walk across door")
	sim.enter(s.boss,0)
	var boss=s.foes.values()[0]
	boss.hp=boss.maxhp*.6
	boss.cd=0
	var p=s.party[1]
	p.p=boss.p+Vector2.DOWN*2.
	sim.inputs[1].move=Vector2.ZERO
	sim.tick(.017)
	check(boss.tier==2 and s.foes.has(boss.seal),"Phase two")
	var hp=boss.hp
	sim.damage(boss,30.)
	sim.damage(boss,512.,p)
	check(boss.hp==hp,"Boss protection")
	if s.foes.has(boss.seal): sim.damage(s.foes[boss.seal],9999.,p)
	sim.damage(boss,128.,p)
	check(boss.hp<hp,"Break protection")
	for i in range(16,40): sim.buff(p,i)
	sim.cast(1,p,2,p.p,Vector2.RIGHT)
	for t in 27: sim.tick(1./60)
	check(s.zones.size()>=4,"Dash synergy")
	p.hp=1.
	p.inv=0.
	sim.hurt(p,50.,-1)
	check(p.hp>0 and not p.revenant,"Second wind")
	p.rage=0.
	p.stop=0.
	boss.stop=0.
	sim.damage(boss,1.,p,true,1.)
	check(p.stop>=.04 and p.stop<=.1 and s.party[2].stop==0.,"Hitstop is local")
	for h in 4:
		var actor=sim.player(h)
		var unique={}
		for i in 21:
			actor.pending=1
			sim.offer(actor)
			check(actor.picks.size()==3,"Three choices")
			var chosen=actor.picks[0]
			sim.buff(actor,chosen)
			actor.picks.clear()
			unique[chosen]=true
		check(unique.size()>=20,"At least twenty distinct options")

	var win=Run.new()
	win.join(1)
	win.command(1,"oath")
	check(not win.s.oath,"Difficulty is initially locked")
	win.start_run()
	win.enter(win.s.boss,-1)
	win.damage(win.s.foes.values()[0],999999)
	win.s.lock=0
	win.s.portal=true
	win.s.party[1].p=Run.RETURN
	win.s.party[1].pending=0
	win.tick(.016)
	check(win.s.hub and win.s.unlocked,"Cash out after a victory")
	win.command(1,"oath")
	check(win.s.oath,"Optional oath")

func test_entry():
	for h in 4:
		var sim=Run.new()
		sim.rng.seed=451
		sim.join(1)
		sim.command(1,"select",h)
		sim.command(1,"start")
		check(sim.s.arrival and sim.s.party[1].hero==h and sim.s.foes.is_empty(),"Entry hero")
		sim.inputs[1]={aim=Vector2.UP,move=Vector2.ZERO,mask=0}
		for t in 100: sim.tick(1.0/60)
		check(sim.s.arrival and sim.s.tm==0.0,"No hits during lineup")
		sim.inputs[1].mask=1
		sim.tick(1.0/60)
		check(not sim.s.arrival and not sim.s.foes.is_empty() and sim.s.party[1].cd[0]>0,"First attack")
		for d in 4:
			var gate=sim.gate_pos(d)
			check(sim.slide(gate).distance_to(gate)<.48,"Reachable gate")


func annex():
	var sim=Run.new()
	sim.join(1)
	sim.rng.seed=6659
	sim.start_run()
	var s=sim.s
	for d in 4:
		var root_id=s.rooms.find(s.rooms[s.secret]-Run.DIR[d])
		if root_id<0: continue
		sim.enter(root_id,-1)
		s.foes.clear()
		s.reserve.clear()
		sim.clear_room()
		check(not sim.open(s.secret),"Secret hidden from a distance")
		s.lock=0
		var p=s.party[1]
		p.p=sim.slide(sim.gate_pos(d))
		sim.inputs[1]={move=Run.DIR[d],mask=0,aim=p.p}
		sim.pass_gate()
		check(s.room==s.secret and p.gold==18 and p.picks.size()==3,"Enter annex by walking")
		check(sim.progress()==1 and not sim.open(s.boss),"Annex never skips boss lock")
		sim.command(1,"pick",0)
		sim.enter(root_id,-1)
		sim.enter(s.secret,-1)
		check(p.gold==18 and p.picks.is_empty(),"No infinite secret loot")
		return
	check(false,"Missing secret entrance")

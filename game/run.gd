extends RefCounted

const HERO = ["Тяжёлый рыцарь","Самурай","Лис-арбалетчик","Маг"]
const ROLE = ["Танк   /   Контроль","Скорость   /   Комбо","Дистанция   /   Ловкость","Магия   /   Поддержка"]
const KEYS = ["ЛКМ","ПКМ","SPACE","Q","R"]
const SKILL = [
	["Взмах меча","Сокрушение • удерживай","Таран плечом","Ударная волна","Неуязвимость и ярость"],
	["Комбо катаной","Парирование и ответ","Рывок","Сквозной выпад","Тысяча разрезов"],
	["Выстрел","Сквозной болт","Перекат","Взрывная ловушка","Шквал болтов"],
	["Сфера","Луч энергии","Телепорт","Воронка","Грозовая туча"]]
const CD = [[0.56,2.4,2.5,6.0,23.0],[20.0/60.0,2.1,1.35,4.0,17.0],[0.42,2.6,1.7,5.0,17.0],[0.48,3.0,2.2,6.0,21.0]]
# Samurai LMB chain: right cut, left cut, then five piercing waves and a one second rest.
const FLURRY_TIME=0.60
const FLURRY_HITS=[0.05,0.15,0.25,0.35,0.45]
const SAMURAI_STRIKE_TIME=9.0/60.0
const SAMURAI_SLASH_RADIUS=3.2
const SAMURAI_SLASH_ANGLE=-0.05
const SAMURAI_SLASH_DAMAGE=28.0
const FLURRY_SPEED=23.0
const FLURRY_RANGE=0.36
const FLURRY_RADIUS=0.55
const FLURRY_DAMAGE=14.0
const COLORS = ["ffe3a2","ff5842","ffc24c","ca88ff"]
const WORLDS = ["Кузни погибели","Склепы инея","Багровая бездна"]
const TITLES = ["Привратник","Звонарь","Глашатай чумы","Костолом","Пепельный жрец","Пожиратель","Слепой палач","Пастырь","Чёрный герцог","Владыка печати"]
const DIR = [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]
const GATES = [Vector2(0,-6),Vector2(10,0),Vector2(0,6),Vector2(-10,0)]
const Relics=preload("res://relics.gd")
const PERK = [
	["Острый край","Урон +16%"],["Алое сердце","Здоровье +24 и лечение"],["Ритм охоты","Скорость атак +14%"],
	["Каменная кожа","Входящий урон −9%"],["Знак ворона","Шанс крита +9%"],["Быстрый шаг","Скорость бега +8%"],
	["Песочные часы","Откат навыков −10%"],["Жажда крови","Лечение за убийство +2"],
	["Солнечная сталь","Оружие • урон +28%"],["Латы стража","Броня • защита +14%"],
	["Яд василиска","Атаки отравляют врагов"],["Сердце грозы","Крит бьёт по площади"],
	["Сосуд жизни","Всем живым +35% ОЗ"],["Серп луны","Атаки лечат при крите"],
	["Око тирана","Крит наносит +45% урона"],["Печать воли","Навыки на 22% сильнее"]]+Relics.LIST
const FORGE = [
	["Клинок титана","Катана рассвета","Арбалет гончей","Посох кометы"],
	["Громовой меч","Катана молнии","Громобой","Посох грозы"],
	["Палач","Катана крови","Шип охоты","Посох жатвы"]]
const ENCHANT = ["Оружие • урон +28%","Темп +18%, крит +6%","Урон +14%, вампиризм +2"]
const RELICS = [14,15,7,13,11,10,6,2,4,0]
const Layout=preload("res://layout.gd")
var nav
var nav_cache={}
var wipe_time=0.
const RETURN=Vector2(0,-5.7)
const SHRINE = Vector2(0,-1.7)
var s = {secret=-1,discovered=false,practice=false,passive=false,rays=[],unlocked=false,oath=false,reserve=[],delay=0.,heat=0.,cycle=0,portal=false,kind=0,half=Vector2(9,9),crates=[],traps=[],wave=0,waves=1,next_wave=0.,arrival=false,hub=true,party={},foes={},shots=[],zones=[],fx=[],loot=[],rocks=[],rooms=[],done=[],room=-1,shop=-1,boss=-1,shrine=-1,loc=1,world=1,run=1,serial=0,tm=0.0,notice="",ttl=0.0,summary="",kills=0,lock=0.0}
var rng = RandomNumberGenerator.new()
var inputs = {}
var uid = 0

func _init():
	rng.randomize()

func join(id):
	if not s.hub or s.party.size()>=4: return
	for h in 4:
		if available(h):
			s.party[id] = {hero=h}
			return

func depart(id):
	if not s.party.has(id): return
	var role=s.party[id].hero
	if s.hub: cancel_swaps(role)
	s.party.erase(id)
	inputs.erase(id)
	for group in [s.shots,s.zones,s.rays]:
		for item in group.duplicate():
			if item.get("owner",0)==id and not item.get("enemy",false) and item.get("k","")!="eruption": group.erase(item)
	if not s.hub: notice(HERO[role]+" покидает отряд")

func cancel_swaps(h):
	for p in s.party.values():
		if p.hero==h or p.get("swap",-1)==h: p.erase("swap")

func select_hero(p,h):
	if p.hero==h or available(h):
		cancel_swaps(p.hero)
		p.hero=h
		return
	for partner in s.party.values():
		if partner.hero!=h: continue
		if partner.get("swap",-1)==p.hero:
			cancel_swaps(p.hero)
			cancel_swaps(h)
			partner.hero=p.hero
			p.hero=h
		elif p.get("swap",-1)==h: p.erase("swap")
		else: p.swap=h
		return

func available(h):
	for p in s.party.values():
		if p.hero==h: return false
	return true

func player(h):
	var hp = [185.0,118.0,105.0,110.0][h]
	return {hero=h,p=Vector2.ZERO,dir=Vector2.UP,hp=hp,maxhp=hp,cd=[0.0,0.0,0.0,0.0,0.0],
		speed=[4.5,6.0,5.65,5.0][h],forge=-1,power=1.0,rate=1.0,guard=0.88 if h==0 else 1.0,crit=0.06,
		mult=1.8,haste=1.0,skill=1.0,leech=0,items={},gold=0,xp=0,lv=1,need=48,
		picks=[],pending=0,store=false,bought=[],blessed=false,combo=0,chain=0,chain_t=0.0,flurry=0.0,flurry_hit=0,strike=0.0,strike_kind=0,charge=0.0,inv=0.0,
		revenant=true,hits=0,reprisal=false,origin=Vector2.ZERO,focus=Vector2.ZERO,stamp=0,windup=0.0,queued=-1,buffer=0.0,recover=0.0,locked=Vector2.UP,force=0.0,runup=0.0,rolled=0.0,combo_t=0.0,rammed=[],stop=0.0,stagger=0.0,motion=Vector2.ZERO,rage=0.0,parry=0.0,dash=0.0,velocity=Vector2.ZERO,walk=false,anim=0.0,act=0,flash=0.0}

func start_run():
	if not s.hub or s.party.is_empty(): return
	wipe_time=0.
	s.hub=false
	s.summary=""
	s.world=1
	s.loc=1
	s.kills=0
	s.tm=0.0
	inputs.clear()
	for id in s.party: s.party[id]=player(s.party[id].hero)
	generate()

# A separate local simulation. It never writes to the campaign or its counters.
func laboratory():
	join(1)
	s.party[1].hero=3
	rng.seed=8764
	start_run()
	s.practice=true
	s.rooms=[Vector2.ZERO]
	s.kinds=[0]
	s.secret=-1
	s.done=[]
	s.waves=1
	s.reserve.clear()
	s.rocks.clear()
	s.crates.clear()
	s.foes.clear()
	s.fx.clear()
	s.ttl=0
	s.party[1].p=Vector2(-1,1.58)
	s.party[1].dir=Vector2.RIGHT
	nav=Layout.grid(s)
	training_wave()

func training_wave():
	s.wave=1
	var spots=[Vector2(2.42,1.5),Vector2(4.53,1.6),Vector2(6.5,1.45),Vector2(1.,-2.),Vector2(-4,-2.62),Vector2(-5.6,2.4)]
	for i in spots.size():
		spawn(spots[i],[0,2,1,3,0,1][i])
		var m=s.foes[uid]
		m.cd=1.5+i*.38
		m.dir=m.p.direction_to(s.party[1].p)
		m.hp=310.
		m.maxhp=m.hp

func arrival():
	s.arrival=true
	s.foes.clear()
	s.rocks.clear()
	s.ttl=0
	for p in s.party.values():
		p.p=[Vector2(.31,1.02),Vector2(-2.11,-.94),Vector2(2.78,-1.32),Vector2(.68,-2.42)][p.hero]
		p.dir=[Vector2(.125,-1),Vector2(-1,.39),Vector2(1,.51),Vector2(.34,1)][p.hero].normalized()
		if s.party.size()==1: p.p=Vector2(0,0.12)

func wake():
	s.arrival=false
	enter(0,-1)

func wipe():
	s.arrival=false
	s.summary="Забег %d завершён    •    Мир %d    /    Локация %d    •    Убито %d" % [s.run,s.world,s.loc,s.kills]
	s.run+=1
	s.kind=0
	s.half=Layout.HALF[0]
	s.reserve=[]
	s.saved={}
	s.crates=[]
	s.traps=[]
	s.portal=false
	s.hub=true
	s.serial+=1
	s.room=-1
	s.ttl=0
	for id in s.party: s.party[id]={hero=s.party[id].hero}
	for a in [s.rays,s.shots,s.zones,s.rocks,s.fx,s.loot,s.rooms,s.done]: a.clear()
	s.foes.clear()
	inputs.clear()

func generate():
	s.rooms=[Vector2.ZERO]
	s.done=[]
	while s.rooms.size()<10:
		var v=s.rooms[rng.randi_range(0,s.rooms.size()-1)] + DIR[rng.randi_range(0,3)]
		if abs(v.x)<=2 and abs(v.y)<=2 and not s.rooms.has(v): s.rooms.append(v)
	# The final node of a breadth-first traversal can never cut off another room.
	var queue=[0]
	var index=0
	while index<queue.size():
		for d in DIR:
			var n=s.rooms.find(s.rooms[queue[index]]+d)
			if n>=0 and not queue.has(n): queue.append(n)
		index+=1
	s.boss=queue.back()
	s.saved={}
	s.shop=rng.randi_range(1,9)
	while s.shop==s.boss: s.shop=rng.randi_range(1,9)
	s.shrine=rng.randi_range(1,9)
	while s.shrine in [s.boss,s.shop]: s.shrine=rng.randi_range(1,9)
	s.kinds=[]
	var order=[1,2,3,4,6,1+int(rng.randi()%4)]
	for i in range(order.size()-1,0,-1):
		var j=rng.randi_range(0,i)
		var tmp=order[j]
		order[j]=order[i]
		order[i]=tmp
	for i in 10:
		if i==s.boss: s.kinds.append(5)
		elif i==s.shop: s.kinds.append(7)
		elif i in [0,s.shrine]: s.kinds.append(0)
		else: s.kinds.append(order.pop_back() if order.size() else rng.randi_range(1,4))
	# A secret is a dead end. It never counts towards the boss lock.
	var branches=[]
	for root in 10:
		if root==s.boss: continue
		for dir in DIR:
			var candidate=s.rooms[root]+dir
			if candidate in s.rooms: continue
			var count=0
			for axis in DIR:
				if candidate+axis in s.rooms: count+=1
			if count==1: branches.append(candidate)
	s.secret=-1
	s.discovered=false
	if not branches.is_empty():
		s.secret=s.rooms.size()
		s.rooms.append(branches[rng.randi_range(0,branches.size()-1)])
		s.kinds.append(8)
	s.forge=rng.randi_range(0,2)
	s.goods=[8,9,[10,11,13,14,15][rng.randi_range(0,4)],12]
	for p in s.party.values():
		p.bought=[]
		p.blessed=false
	enter(0,-1)
	notice("Мир %d   •   %s   /   %d" % [s.world,WORLDS[(s.world-1)%3],s.loc])

func neighbor(i):
	return s.rooms.find(s.rooms[s.room]+DIR[i])

# First step of a shortest route through already cleared rooms.
func guide(rescue=false):
	if not s.room in s.done or s.room==s.boss: return -1
	if rescue and s.room==s.shop: return -1
	var queue=[s.room]
	var first={}
	var i=0
	while i<queue.size():
		var room=queue[i]
		i+=1
		for d in 4:
			var n=s.rooms.find(s.rooms[room]+DIR[d])
			if n<0 or n in queue or n==s.secret or not open(n): continue
			first[n]=d if room==s.room else first[room]
			if (n==s.shop if rescue else n not in s.done): return first[n]
			if n in s.done: queue.append(n)
	return -1

func progress():
	return s.done.size()-int(s.secret in s.done)

func open(n):
	return n>=0 and (n!=s.secret or s.discovered) and s.room in s.done and s.foes.is_empty() and (n!=s.boss or progress()>=9)

func depth():
	return (s.world-1)*10+s.loc-1

func enter(n,side):
	s.room=n
	s.serial+=1
	s.lock=0.35
	s.layout=s.saved[n].layout if n in s.saved else rng.randi()
	s.kind=s.kinds[n]
	s.wave=0
	s.waves=1 if n in [s.boss,s.shop,s.shrine,s.secret] else 3+mini(3,int((progress()+1)/2.))
	s.reserve=[]
	s.heat=2.3
	s.cycle=0
	s.portal=false
	s.next_wave=0.
	s.foes.clear()
	for a in [s.rays,s.shots,s.zones,s.fx,s.loot,s.rocks]: a.clear()
	Layout.populate(s)
	var cache_key=s.kind*2+s.layout%2
	if not nav_cache.has(cache_key): nav_cache[cache_key]=Layout.grid(s)
	nav=nav_cache[cache_key]
	var j=0
	for p in s.party.values():
		var offset=j-(s.party.size()-1)*0.5
		p.p=Vector2(offset,3.7) if side<0 else slide(-gate_pos(side)+DIR[side]*1.42+DIR[side].orthogonal()*offset*.68)
		p.store=false
		p.revenant=not n in s.done
		p.chain=0
		p.chain_t=0.0
		p.flurry=0.0
		p.flurry_hit=0
		p.strike=0.0
		p.strike_kind=0
		p.charge=0.0
		p.stop=0.0
		p.recover=0.0
		p.windup=0.0
		p.motion=Vector2.ZERO
		p.queued=-1
		p.dash=0.0
		p.inv=1.2
		j+=1
	if s.saved.has(n):
		s.crates=s.saved[n].crates.duplicate()
		s.layout=s.saved[n].layout
		s.loot=s.saved[n].loot.duplicate()
	if n==s.secret and n not in s.done:
		for p in s.party.values():
			if p.hp<=0: continue
			p.gold+=18
			p.pending+=1
			offer(p)
		notice("Тайник   •   18 монет и дар для каждого выжившего")
	if n in [s.shop,s.shrine,s.secret] or n in s.done:
		clear_room()
		return
	if n==s.boss:
		spawn(Vector2.ZERO,5)
		s.ttl=0
	else: wave()

func living():
	var count=0
	for p in s.party.values():
		if p.hp>0: count+=1
	return count

const Director=preload("res://director.gd")
func wave():
	s.wave+=1
	Director.plan(self)

func spawn_point():
	var best=Vector2.ZERO
	var score=-INF
	for attempt in 30:
		var pos=Vector2(rng.randf_range(-s.half.x,s.half.x),rng.randf_range(-s.half.y,s.half.y))
		if not slide(pos).is_equal_approx(pos): continue
		var distance=nearest(pos).p.distance_to(pos)
		var fitness=-absf(distance-8.)
		for m in s.foes.values():
			if pos.distance_to(m.p)<1.9: fitness-=6
		if fitness>score:
			best=pos
			score=fitness
	return best

func spawn(pos,k):
	uid+=1
	var scale_hp=(1.0+0.12*depth()+0.003*depth()*depth())
	var hp=[138,96,196,93,126,3880][k]*scale_hp*(1.0+(living()-1)*(.79 if k==5 else .28))
	s.foes[uid]={id=uid,state="move",rest=0.,repath=0.,way=pos,seal=0,ward=false,captain=false,salvo=2.7,tier=1,arc=0.,rupture=0.,elite=0,duration=1.,p=slide(pos),k=k,hp=hp,maxhp=hp,dir=Vector2.DOWN,cd=rng.randf_range(0.7,1.6),wind=0.0,
		target=pos,pattern=0,stun=0.0,poison=0.0,dot=0.0,flash=0.0,anim=0.0,walk=false,phase=0,stop=0.0,kick=Vector2.ZERO,marked=0.0,source=-1}

func clear_room():
	if not s.done.has(s.room):
		s.done.append(s.room)
		s.saved[s.room]={crates=s.crates.duplicate(),layout=s.layout,loot=s.loot.duplicate()}
	s.shots.clear()
	s.zones.clear()

func notice(msg):
	s.notice=msg
	s.ttl=3.0

func fx(kind,pos,hue,r=1.0,life=0.3,end=Vector2.ZERO,msg=""):
	uid+=1
	s.fx.append({id=uid,k=kind,p=pos,c=hue,r=r,life=life,total=life,to=end,msg=msg})

func nearest(pos):
	var best=null
	for p in s.party.values():
		if p.hp>0 and (best==null or p.p.distance_squared_to(pos)<best.p.distance_squared_to(pos)): best=p
	return best

func gate_pos(d):
	return DIR[d]*s.half

func limit(v):
	return Layout.bound(s.kind,v)

func slide(pos):
	pos=limit(pos)
	for v in s.rocks:
		if pos.distance_squared_to(v)<1.21:
			pos=v+((pos-v).normalized() if pos!=v else Vector2.RIGHT)*1.1
	return limit(pos)

func breakable(pos,r):
	for v in s.crates.duplicate():
		if pos.distance_to(v)<r+.5:
			s.crates.erase(v)
			fx("debris",v,"b1784d",1.3,.54,v-pos)
			if s.saved.has(s.room): s.saved[s.room].crates=s.crates.duplicate()

func offer(p):
	if p.pending>0 and p.picks.is_empty():
		Relics.choices(self,p)
		p.pending-=1

func buff(p,i):
	p.items[i]=p.items.get(i,0)+1
	match i:
		0: p.power+=0.16
		1:
			p.maxhp+=24
			p.hp+=24
		2: p.rate+=0.14
		3: p.guard*=0.91
		4: p.crit=minf(1,p.crit+0.09)
		5: p.speed+=0.4
		6: p.haste*=0.9
		7: p.leech+=2
		8:
			p.forge=s.forge
			match s.forge:
				0: p.power+=0.28
				1:
					p.rate+=0.18
					p.crit+=0.06
				2:
					p.power+=0.14
					p.leech+=2
		9: p.guard*=0.86
		12: heal(0.35)
		14: p.mult+=0.45
		15: p.skill+=0.22
	fx("ring",p.p,"ffcc61",1.3)

func heal(ratio):
	for p in s.party.values():
		if p.hp>0:
			p.hp=minf(p.maxhp,p.hp+ratio*p.maxhp)
			fx("ring",p.p,"6cffa6",1.4)

func reward(m):
	s.foes.erase(m.id)
	s.kills+=1
	if s.practice:
		s.next_wave=1.3
		return
	var boss=m.k==5
	fx("burst",m.p,"ff4820",2.5 if boss else 1.0,0.45)
	for p in s.party.values():
		if p.hp<=0: continue
		p.gold+=55 if boss else rng.randi_range(1,3)
		p.hp=minf(p.maxhp,p.hp+p.leech)
		p.xp+=118 if boss else (5 if living()<3 else 3)
		while p.xp>=p.need:
			p.xp-=p.need
			p.lv+=1
			p.need=40+12*p.lv
			p.pending+=1
		if boss: buff(p,RELICS[s.loc-1])
	if m.k!=5 and (rng.randf()<0.054 or m.captain): s.loot.append(m.p)
	if s.foes.is_empty():
		if not s.reserve.is_empty(): return
		if s.room!=s.boss and s.wave<s.waves:
			s.next_wave=2.16
			s.zones.clear()
			s.shots.clear()
			return
		s.lock=.68
		clear_room()
		if s.room==s.boss:
			s.unlocked=true
			notice("Победа   •   "+PERK[RELICS[s.loc-1]][0]+"    +55 монет")
		if progress()==9 and s.room!=s.boss: notice("Врата босса открыты")

func damage(m,amount,p=null,proc=true,impact=0.0):
	if m.hp<=0: return
	if m.seal and s.foes.has(m.seal):
		fx("spark",m.p,"a6e2fc",.53,.22,m.p-p.p if p!=null else Vector2.RIGHT)
		return
	var crit=false
	if p!=null:
		amount*=p.power*(1.55 if p.rage>0 else 1.0)
		p.hits+=1
		crit=rng.randf()<p.crit or 27 in p.items and p.hits%5==0
		if p.reprisal:
			p.reprisal=false
			amount*=2.
		if 19 in p.items and m.stun>.2:
			amount*=1.43
			m.rupture=2.8
		if 23 in p.items and m.marked>0 and m.arc<=0:
			m.arc=.75
			amount+=29.
			fx("bolt",m.p,"9cceff",.15,.22,p.p)
		if crit:
			amount*=p.mult
			if 20 in p.items: zone(s.party.find_key(p),"pull",m.p,2.75,.65)
			if p.hp>0 and p.items.has(13): p.hp=minf(p.maxhp,p.hp+2*p.items[13])
		if p.items.has(10):
			m.poison=2.5
			m.dot=4.0*p.items[10]
		if p.act==0 and 30 in p.items and m.marked<=0:
			m.marked=2.3
			m.source=-1
		if m.marked>0 and p.hero!=m.source:
			amount*=1.33
			fx("link",m.p,"8fdfff",.8,.26,p.p)
		if m.k==2 and m.state=="move" and m.rupture<=0 and m.stun<.25 and m.dir.dot(m.p.direction_to(p.p))>.26 and impact<.64:
			amount*=.23
			fx("spark",m.p,"b5cdde",.73,.27,p.p-m.p)
		if impact>0:
			var force=clampf(impact+(.25 if crit else 0),.15,1)
			var pause=lerpf(.04,.10,force)
			m.stop=maxf(m.stop,pause)
			p.stop=maxf(p.stop,pause)
			m.kick=p.p.direction_to(m.p)*force*(2.2 if m.k==5 else 13.0)
			if m.k!=5 and force>=.65: m.stun=maxf(m.stun,.36)
			if force>.55 or m.stun>.2:
				m.source=p.hero
				m.marked=1.65
			fx("impact",m.p,COLORS[p.hero],force,.2,p.p,str(p.hero))
		elif p.hero==3 or p.hero==2 and p.act==3:
			m.source=p.hero
			m.marked=1.6
	if p!=null and p.hero==3 and amount>0:
		m.stop=maxf(m.stop,.057 if amount>=29 else .028)
		if amount>=29 and m.k!=5: m.kick=p.p.direction_to(m.p)*3.2
		fx("arc_hit",m.p,"e39aff",clampf(amount/46.,.32,1.4),.27,p.p)
	if amount>0:
		var steel=m.k in [2,5]
		fx("spark" if steel else "gore",m.p,"ffd99d" if steel else "b71613",clampf(amount/46.,.48,1.8),.31,m.p-p.p if p!=null else Vector2.RIGHT)
		if crit: fx("critical",m.p,"ffe9a3",1.25,.18)
	if m.k==5 and s.loc==1 and p!=null and m.tier<3:
		amount=minf(amount,maxf(0,m.hp-m.maxhp*(.675 if m.tier==1 else .315)))
	m.hp-=amount
	if p!=null and 21 in p.items and m.k!=5 and m.hp<m.maxhp*.14: m.hp=0.
	m.flash=0.13
	fx("number",m.p,"ffcc39" if crit else "ffebda",1.0,0.52,Vector2.ZERO,str(ceili(amount)))
	if m.hp<=0:
		if p!=null and p.hero==1 and (p.act==3 or p.combo==0): p.cd[2]=0.0
		reward(m)
		if p!=null and proc: Relics.on_kill(self,m,p)
	if crit and proc and p.items.has(11):
		fx("ring",m.p,"8fdfff",2.4)
		for other in s.foes.values():
			if other!=m and other.p.distance_to(m.p)<2.4: damage(other,amount*0.45*p.items[11])

func hurt(p,amount,attacker):
	if p.inv>0 or p.rage>0 or p.hp<=0: return
	if p.parry>0:
		if s.foes.has(attacker): damage(s.foes[attacker],amount*4,p)
		if 36 in p.items:
			area(p,p.p,3.9,68.,.42)
			fx("slash",p.p,"ff6555",3.9,.26,p.dir)
		p.inv=0.35
		fx("burst",p.p,"fff3bd",1.8)
		return
	if amount>=22 and p.windup<=0 and p.dash<=0: p.stagger=.18
	p.hp=maxf(0,p.hp-amount*p.guard*(1+0.046*depth()))
	p.inv=0.42
	if 34 in p.items: p.cd[4]=maxf(0,p.cd[4]-amount*.28)
	if 28 in p.items:
		area(p,p.p,2.62,36.,.18)
		fx("ring",p.p,"ff6022",2.62)
	if s.practice: p.hp=maxf(1.,p.hp)
	if p.hp<=0 and p.revenant and 22 in p.items:
		p.revenant=false
		p.hp=p.maxhp*.3
		p.inv=1.65
		fx("critical",p.p,"ffec9f",1.82,.33)
	p.flash=0.2
	fx("burst",p.p,"ff2335")
	if p.hp<=0:
		p.store=false
		p.queued=-1
		p.windup=0.
		p.charge=0.
		p.stop=0.
		p.chain=0
		p.chain_t=0.0
		p.flurry=0.0
		p.flurry_hit=0
		p.strike=0.0
		p.strike_kind=0
		p.motion=Vector2.ZERO
		notice(HERO[p.hero]+" пал  •  Воскрешение в лавке")

const PRICE = [55,40,48,24]
func command(id,what,i=0):
	if i < -2147483647 or i>2147483647: return
	if not s.party.has(id): return
	var p=s.party[id]
	if s.hub:
		if what=="oath" and id==1 and s.unlocked: s.oath=not s.oath
		if what=="select" and i in range(4): select_hero(p,i)
		if what=="start" and id==1:
			start_run()
			arrival()
		return
	if s.arrival:
		if what=="use": wake()
		return
	if p.hp<=0: return
	if what=="pick" and i>=0 and i<p.picks.size():
		buff(p,p.picks[i])
		p.picks=[]
		offer(p)
		return
	if not p.picks.is_empty(): return
	if what=="buy" and p.store and s.room==s.shop:
		if i<0:
			var fallen=s.party.get(-i)
			if fallen!=null and fallen.hp<=0 and p.gold>=35:
				p.gold-=35
				fallen.hp=fallen.maxhp*0.6
				fallen.p=slide(p.p+Vector2.RIGHT)
				fallen.inv=1.8
				fallen.store=false
				fallen.stagger=0.
				notice(HERO[fallen.hero]+" снова в строю")
		elif i<4 and not i in p.bought and p.gold>=PRICE[i]:
			p.gold-=PRICE[i]
			p.bought.append(i)
			buff(p,s.goods[i])
	if what!="use" or s.lock>0: return
	if p.store:
		p.store=false
		return
	if p.p.distance_to(SHRINE)<2.6:
		if s.room==s.shop:
			p.store=true
			return
		if s.room==s.shrine and not p.blessed:
			p.blessed=true
			p.pending+=1
			offer(p)
			return

func pass_gate():
	if s.lock>0 or not s.room in s.done: return
	var group=[]
	for id in s.party:
		var p=s.party[id]
		if p.hp<=0: continue
		if p.store or not p.picks.is_empty(): return
		group.append(id)
	if group.is_empty(): return
	if s.room==s.boss and s.portal and group.all(func(id): return s.party[id].p.distance_to(RETURN)<1.76):
		var summary="Победа   •   %s   •   %02d:%02d   •   Убито %d" % [TITLES[s.loc-1],int(s.tm/60),int(s.tm)%60,s.kills]
		wipe()
		s.summary=summary
		return
	if s.room==s.boss and group.all(func(id): return s.party[id].p.length()<=2.3):
		if not s.portal: return
		s.loc+=1
		if s.loc>10:
			s.world+=1
			s.loc=1
			heal(1)
			for ally in s.party.values():
				if ally.hp>0:
					ally.gold+=100
					buff(ally,15)
			generate()
			notice("Мир пройден  •  Печать воли, лечение и 100 монет")
		else: generate()
		return
	for d in 4:
		var n=neighbor(d)
		if n>=0 and n==s.secret and not s.discovered and group.any(func(id): return s.party[id].p.distance_to(gate_pos(d))<4.4):
			s.discovered=true
			notice("Сломанная печать   •   Тайный проход открыт")
		if not open(n): continue
		var crossed=false
		var together=true
		for id in group:
			var delta=gate_pos(d)-s.party[id].p
			if delta.length()>3.8: together=false
			if absf(delta.cross(DIR[d]))<1.17 and delta.dot(DIR[d])<.47 and inputs.get(id,{}).get("move",Vector2.ZERO).dot(DIR[d])>.35: crossed=true
		if crossed and together:
			enter(n,d)
			return

func shoot(owner,pos,dir,speed,amount,c,pierce=false,hostile=false):
	uid+=1
	s.shots.append({id=uid,owner=owner,p=pos,v=dir*speed,dmg=amount,c=c,pierce=pierce,enemy=hostile,hit=[],life=2.2})

func area(p,pos,r,amount,stun=0.0,angle=-1.1,impact=0.0):
	breakable(pos,r)
	for m in s.foes.values():
		var v=m.p-pos
		if v.length()<r+(0.5 if m.k==5 else 0.0) and (v.length()<0.65 or v.normalized().dot(p.dir)>angle):
			if m.k!=5: m.stun=maxf(m.stun,stun)
			damage(m,amount,p,true,impact)

func zone(id,k,pos,r,t):
	uid+=1
	s.zones.append({id=uid,k=k,owner=id,p=pos,r=r,life=t,duration=t,tick=0.0})

func cast(id,p,a,aim,move):
	if p.flurry>0: return
	var h=p.hero
	var c=COLORS[h]
	var dir=p.dir
	var pos=p.p
	var bonus=p.skill
	p.cd[a]=CD[h][a]*(1.0/p.rate if a==0 else p.haste)
	p.anim=0.29
	p.act=a
	p.stamp+=1
	p.locked=dir
	fx("skill"+str(h)+str(a),pos,c,1,.32,dir)
	if h==3 and a!=2:
		p.focus=limit(aim)
		p.windup=[6.,17.,0.,14.,19.][a]/60.0/(clampf(p.rate,1.,1.85) if a==0 else 1.)
		p.recover=p.windup+[.088,.18,0.,.162,.18][a]
		return
	if h==0 and a in [0,1,3]:
		if a==0:
			p.combo=(p.combo+1)%3 if p.combo_t>0 else 1
			p.combo_t=1.1
		p.force=minf(1,p.charge/1.1)
		p.charge=0
		p.windup=(.225 if p.combo==0 else .14)/minf(1.85,p.rate) if a==0 else (.21 if a==1 else .32)
		p.recover=p.windup+(.19 if a==0 else .31)
		return
	if a==2: p.origin=pos
	if h==1 and a!=0:
		p.chain=0
		p.chain_t=0.0
		p.strike_kind=0
		p.strike=0.0
	Relics.cast(self,id,p,a,dir)
	match a:
		0:
			match h:
				1:
					if p.chain==0:
						p.chain=1
						p.chain_t=0.0
						p.strike_kind=1
						p.strike=SAMURAI_STRIKE_TIME/clampf(p.rate,1.,1.85)
					elif p.chain==1:
						p.chain=2
						p.chain_t=0.0
						p.strike_kind=2
						p.strike=SAMURAI_STRIKE_TIME/clampf(p.rate,1.,1.85)
					else:
						p.chain=3
						p.chain_t=0.0
						p.strike_kind=0
						p.strike=0.0
						p.flurry=FLURRY_TIME
						p.flurry_hit=0
						p.cd[0]=FLURRY_TIME+1.0
						fx("ring",pos,c,2.15,.36)
						fx("burst",pos,c,1.15,.3)
				2:
					fx("shot",pos,c,0.12,0.12)
					shoot(id,pos,dir,21,33*(1.65 if p.rolled>0 else 1.0),c)
					p.rolled=0.0
		1:
			match h:
				1:
					p.parry=0.65
					fx("ring",pos,c,1.3,0.65)
				2: shoot(id,pos,dir,25,82*bonus,c,true)
		2:
			var d=dir if move==Vector2.ZERO else move
			p.inv=0.4
			p.rammed=[]
			p.windup=0.0
			p.recover=.21
			p.charge=0.0
			if h==2: p.rolled=1.9
			if h!=3: fx("dust",pos,"ccb194",1.0,.38,-d)
			if h==3:
				zone(id,"arcane",pos,1.6,2.2)
				p.p=slide(pos+d*4.2)
				if 38 in p.items: zone(id,"pull",p.p,3.61,2.45)
				Relics.finish_dash(self,id,p)
				fx("blink",pos,c,1.,.51,p.p,str(id))
				p.recover=.109
				p.motion=move*p.speed
			else:
				p.dash=0.23
				p.velocity=d*[16,21,17][h]
			if h!=3: fx("burst",pos,c)
		3:
			match h:
				1:
					p.p=slide(pos+dir*6.0)
					p.inv=0.33
					fx("beam",pos,c,0.16,0.35,p.p)
					for m in s.foes.values():
						if Geometry2D.get_closest_point_to_segment(m.p,pos,p.p).distance_to(m.p)<1.3: damage(m,96*bonus,p)
				2: zone(id,"trap",limit(pos+dir*1.1),3.2,12.0)

		4:
			match h:
				0:
					p.rage=5
					fx("ring",pos,c,2.4)
				1: zone(id,"cuts",pos,4.4,1.1)
				2: zone(id,"rain",limit(aim),4.4,4.2)


func samurai_strike(p,kind):
	var c=COLORS[1]
	var dir=p.locked
	fx("slash",p.p,c,SAMURAI_SLASH_RADIUS,.26,dir,"2" if kind==2 else "")
	area(p,p.p,SAMURAI_SLASH_RADIUS,SAMURAI_SLASH_DAMAGE,.11,SAMURAI_SLASH_ANGLE,.12)


func flurry_strike(id,p,i):
	var c=COLORS[1]
	var dir=p.locked
	shoot(id,p.p+dir*.9,dir,FLURRY_SPEED,FLURRY_DAMAGE,c,true)
	var b=s.shots.back()
	b["kind"]="slash_wave"
	b["radius"]=FLURRY_RADIUS
	b["life"]=FLURRY_RANGE
	fx("slash_shot",p.p,c,1.,.12,dir)


func advance_flurry(id,p,dt):
	p.flurry-=dt
	var elapsed=FLURRY_TIME-maxf(0.,p.flurry)
	while p.flurry_hit<FLURRY_HITS.size() and elapsed>=FLURRY_HITS[p.flurry_hit]:
		flurry_strike(id,p,p.flurry_hit)
		p.flurry_hit+=1
	if p.flurry<=0:
		p.flurry=0.0
		p.chain=0
		p.chain_t=0.0
		p.flurry_hit=0
		p.cd[0]=1.0


func invoke(id,p):
	var c=COLORS[3]
	var d=p.locked
	Relics.cast(self,id,p,p.act,d)
	match p.act:
		0:
			shoot(id,p.p,d,17.,30,c)
			s.shots.back().magic=true
			fx("cast",p.p,c,1.,.22,d,str(id))
		1:
			fx("lance",p.p,"cd83ff",1.,.33,p.p+d*18.,str(id))
			s.rays.append({owner=id,pos=p.p,dir=d,at=0.,hit=[],power=p.skill})
		3:
			zone(id,"pull",p.focus,4.,3.8)
			fx("well",p.focus,c,1.,.46,p.p,str(id))
		4:
			zone(id,"storm",p.p,5.,6.)
			s.zones.back().tick=.26
			fx("thunder",p.p,c,1.,.6,d,str(id))

func advance_rays(dt):
	for ray in s.rays.duplicate():
		var p=s.party.get(ray.owner)
		if p==null or p.hp<=0:
			s.rays.erase(ray)
			continue
		ray.at+=dt*68.
		for m in s.foes.values():
			var v=m.p-ray.pos
			var distance=v.dot(ray.dir)
			if distance<0 or distance>minf(18,ray.at) or absf(v.cross(ray.dir))>.89 or m.id in ray.hit: continue
			ray.hit.append(m.id)
			damage(m,79*ray.power,p)
			m.kick=ray.dir*(1. if m.k==5 else 6.8)
		if ray.at>=18.: s.rays.erase(ray)

func contact(id,p):
	if p.hero==3:
		invoke(id,p)
		return
	var before=s.kills
	var pos=p.p
	var dir=p.locked
	var c=COLORS[0]
	p.dir=dir
	match p.act:
		0:
			Relics.cast(self,id,p,0,dir)
			var finisher=p.combo==0
			if finisher and 39 in p.items:
				for j in [-1,0,1]: shoot(id,pos,dir.rotated(j*.48),13.,33.,c,true)
			var r=3.45 if finisher else 3.14
			var boost=1.46 if p.runup>=.55 else 1.0
			p.runup=0
			fx("slash",pos,c,r,.21,dir,str(p.combo))
			area(p,pos,r,(61 if finisher else 38)*boost,.21 if finisher else .085,-.04,.78 if finisher else .32)
		1:
			var r=2.1+p.force
			var center=pos+dir*1.52
			fx("smash",center,c,r,.48,dir)
			area(p,center,r,(56+123*p.force)*p.skill,.89,-1.1,.64+.36*p.force)
		3:
			Relics.cast(self,id,p,3,dir)
			fx("quake",pos,"ffac55",4.84,.62,dir)
			area(p,pos,4.84,75*p.skill,1.36,-1.1,.94)
	if p.stop<=0 and s.kills==before: fx("miss",pos,c,.65,.16,dir)

func step_player(id,p,dt):
	if p.hp<=0 or p.store:
		p.walk=false
		return
	var inp=inputs.get(id,{move=Vector2.ZERO,aim=p.p+p.dir,mask=0})
	var move=inp.move
	var aim=inp.aim
	var mask=inp.mask
	if not p.picks.is_empty():
		p.charge=0.0
		mask=0
		move=Vector2.ZERO
		p.queued=-1
	p.buffer-=dt
	if p.buffer<=0: p.queued=-1
	for key in [2,4,3,1,0]:
		if (mask&(1<<key))!=0 and p.cd[key]<.17 and (p.queued<0 or key!=0) and (p.queued!=2 or key==2):
			p.queued=key
			p.buffer=.195 if p.hero==3 else .17
			break
	if p.stop>0:
		p.stop-=dt
		return
	var was_dash=p.dash>0
	for key in ["inv","rage","parry","flash","anim","dash","recover","stagger","rolled","combo_t"]:
		p[key]=maxf(0,p[key]-dt)
	for a in 5: p.cd[a]=maxf(0,p.cd[a]-dt)
	if p.stagger>0: return
	if p.strike_kind>0:
		p.strike-=dt
		if p.strike<=0:
			var kind=p.strike_kind
			p.strike=0.0
			p.strike_kind=0
			samurai_strike(p,kind)
	if p.flurry>0:
		p.queued=-1
		p.walk=false
		p.motion=Vector2.ZERO
		p.charge=0.0
		advance_flurry(id,p,dt)
		return
	if p.hero==1 and p.chain in [1,2]:
		if (mask&1)!=0:
			p.chain_t=0.0
		else:
			p.chain_t+=dt
			if p.chain_t>0.45:
				p.chain=0
				p.chain_t=0.0
				p.strike_kind=0
				p.strike=0.0
	if p.windup>0:
		p.windup-=dt
		if p.windup<.00001:
			p.windup=0.
			contact(id,p)
	elif p.p.distance_to(aim)>.1: p.dir=p.p.direction_to(aim)
	var speed=p.speed*(.6 if p.charge>0 else (.44 if p.recover>0 else 1.))
	p.motion=move*speed if p.hero==3 else p.motion.move_toward(move*speed,dt*(48 if move==Vector2.ZERO else 36))
	p.walk=p.motion.length()>.24
	if p.hero==0:
		p.runup=clampf(p.runup+(dt if p.motion.length()>3.5 else -dt*.65),0,1)
	if p.dash>0:
		p.p=slide(p.p+p.velocity*dt)
		breakable(p.p,.75)
		if p.hero==0:
			for m in s.foes.values():
				if m.p.distance_to(p.p)<1.35 and not p.rammed.has(m.id):
					p.rammed.append(m.id)
					m.stun=.7 if m.k!=5 else 0.
					damage(m,42*p.skill,p,true,.48)
	else:
		if not s.crates.is_empty() and p.walk: breakable(p.p,.28)
		if was_dash: Relics.finish_dash(self,id,p)
		if was_dash: fx("dust",p.p,"e2cca9",1.4,.4,p.dir)
		var spacing=Vector2.ZERO
		if not s.foes.is_empty():
			for other in s.party.values():
				if other.hero==p.hero or other.hp<=0 or other.dash>0: continue
				var diff=p.p-other.p
				var dist=diff.length()
				if dist<1.09:
					var direction=diff/dist if dist>.01 else Vector2.RIGHT*sign(p.hero-other.hero)
					spacing+=direction*(1.09-dist)*6.5
		p.p=slide(p.p+(p.motion+spacing.limit_length(2.9))*dt)
	var a=p.queued
	if a==2 and p.cd[2]<=0 and (p.hero==3 or p.windup<=0 or p.windup>.11):
		if p.hero==3 and p.windup>0:
			p.cd[p.act]=0.
			p.windup=0.
		cast(id,p,2,aim,move)
		p.queued=-1
	elif p.recover<=0 and p.dash<=0:
		if p.hero==0 and p.cd[1]<=0 and (p.charge>0 or a==1):
			p.queued=-1
			if mask&2 and p.charge<1.12: p.charge+=dt
			else: cast(id,p,1,aim,move)
		elif a>=0 and p.cd[a]<=0:
			p.queued=-1
			cast(id,p,a,aim,move)
	for v in s.loot.duplicate():
		if p.p.distance_to(v)<1.0:
			heal(0.27)
			s.loot.erase(v)
			if s.saved.has(s.room): s.saved[s.room].loot=s.loot.duplicate()

func step_zones(dt):
	for z in s.zones.duplicate():
		if z.k=="eruption":
			z.life-=dt
			if z.life<=0:
				for ally in s.party.values():
					if ally.p.distance_to(z.p)<z.r: hurt(ally,16,z.owner)
				fx("smash",z.p,"ff4229",z.r,.42)
				s.zones.erase(z)
			continue
		var p=s.party.get(z.owner)
		if p==null or p.hp<=0:
			s.zones.erase(z)
			continue
		z.life-=dt
		z.tick-=dt
		if z.k in ["storm","cuts"]: z.p=p.p
		if z.k=="pull":
			for m in s.foes.values():
				if m.k!=5 and m.p.distance_to(z.p)<z.r:
					var pull=1.5+9.3*smoothstep(.0,.85,1.-z.life/z.duration)
					m.p=slide(m.p.move_toward(z.p,dt*pull))
		if z.tick<=0:
			z.tick=0.32
			match z.k:
				"flame","stones":
					area(p,z.p,z.r,12.,.08)
					fx("burst",z.p,"fa7c39" if z.k=="flame" else "dfbd8c",.62,.24)
				"trap":
					for m in s.foes.values():
						if m.p.distance_to(z.p)<1.65:
							fx("burst",z.p,"ffb02c",z.r)
							area(p,z.p,z.r,115*p.skill,0.7)
							z.life=0
							break
				"pull": area(p,z.p,z.r,(6. if z.duration>3. else 8.)*p.skill)
				"arcane": area(p,z.p,z.r,10*p.skill)
				"rain","storm","cuts":
					if z.k=="cuts":
						z.tick=0.14
						p.inv=0.24
						fx("slash",z.p,"ff5142",z.r,0.18,Vector2.RIGHT.rotated(rng.randf()*TAU))
					for m in s.foes.values():
						if m.p.distance_to(z.p)<z.r:
							if z.k=="storm": fx("fork",m.p,"d3acff",1.,.205,z.p)
							elif z.k=="rain": fx("bolt",m.p,COLORS[p.hero],0.07,0.16,z.p)
							damage(m,(27 if z.k=="cuts" else 19)*p.skill,p)
		if z.life<=0:
			if z.k=="pull" and z.duration>3.:
				fx("collapse",z.p,"cc78ff",z.r,.42,z.p,str(z.owner))
				area(p,z.p,z.r,36.*p.skill,.26)
			if z.k=="echo":
				area(p,z.p,z.r,48.,.45)
				fx("smash",z.p,"d096fc",z.r,.42)
			s.zones.erase(z)

func step_shots(dt):
	for b in s.shots.duplicate():
		b.p+=b.v*dt
		b.life-=dt
		if limit(b.p)!=b.p: b.life=0
		for v in s.rocks:
			if b.p.distance_to(v)<0.6: b.life=0
		if b.enemy:
			for p in s.party.values():
				if p.hp>0 and b.p.distance_to(p.p)<0.56:
					hurt(p,b.dmg,b.owner)
					b.life=0
					break
		elif s.party.has(b.owner) and s.party[b.owner].hp>0:
			breakable(b.p,.2)
			for m in s.foes.values():
				if not m.id in b.hit and b.p.distance_to(m.p)<(1.0 if m.k==5 else b.get("radius",0.64)):
					b.hit.append(m.id)
					damage(m,b.dmg,s.party[b.owner])
					m.stop=maxf(m.stop,.046 if not b.pierce else .065)
					if not b.pierce:
						b.life=0
						if 37 in s.party[b.owner].items and b.hit.size()<3:
							for target in s.foes.values():
								if target.id not in b.hit and b.p.distance_to(target.p)<5.4:
									b.v=b.p.direction_to(target.p)*20.
									b.life=.45
									b.dmg*=.72
									break
						break
		if b.life<=0: s.shots.erase(b)

func enemy(m,dt):
	if m.stop>0:
		m.stop-=dt
		return
	m.arc-=dt
	m.rupture-=dt
	m.marked=maxf(0,m.marked-dt)
	if m.kick.length_squared()>.04:
		m.p=slide(m.p+m.kick*dt)
		m.kick*=exp(-dt*9)
	m.flash=maxf(0,m.flash-dt)
	m.anim=maxf(0,m.anim-dt)
	m.stun=maxf(0,m.stun-dt)
	m.walk=false
	if m.poison>0 and not s.foes.has(m.seal):
		m.poison-=dt
		m.hp-=m.dot*dt
		if m.hp<=0:
			reward(m)
			return
	if not s.practice or not s.passive: Director.act(self,m,dt)

func tick(dt):
	if s.hub: return
	if s.arrival:
		for input in inputs.values():
			if input.move!=Vector2.ZERO or input.mask:
				wake()
				break
		if s.arrival: return
	s.ttl-=dt
	s.lock-=dt
	s.tm+=dt
	for e in s.fx.duplicate():
		e.life-=dt
		if e.life<=0: s.fx.erase(e)
	for id in s.party: step_player(id,s.party[id],dt)
	step_zones(dt)
	advance_rays(dt)
	step_shots(dt)
	for m in s.foes.values():
		if m.hp>0: enemy(m,dt)
	if s.practice:
		var mage=s.party[1]
		mage.hp=maxf(1.,mage.hp)
		s.next_wave-=dt
		if s.foes.is_empty() and s.next_wave<=0: training_wave()
		return
	if nearest(Vector2.ZERO)==null:
		wipe_time+=dt
		if wipe_time>1.38: wipe()
		return
	Director.advance(self,dt)
	if s.foes.is_empty() and s.reserve.is_empty():
		for p in s.party.values():
			if p.hp>0:
				offer(p)
				if s.room==s.boss and p.p.length()>2.4 and p.p.distance_to(RETURN)>1.85: s.portal=true
		pass_gate()

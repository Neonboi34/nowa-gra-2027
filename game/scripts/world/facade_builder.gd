class_name FacadeBuilder
extends RefCounted

const LABELS := ["BAKERY","GROCERY","PHARMACY","HAIRDRESSER","FLOWERS","KEYS","KEBAB","LIQUOR","PAWN SHOP","BUTCHER","OPTICIAN","USED CLOTHES"]
const INK := Color("242832")
const LIME := Color("f5edd6")
const STEEL := Color("4c5359")

var a: ChunkBuilder.BldAcc
var c: ChunkBuilder.BldCtx
var type: String
var seed_v: int
var longest: float
var main: bool
var broad: bool
var street: bool
var door: float
var gate_door := false
var floor_y: float
var top: float
var style: float
var tone: Color
var trim: Color
var axis: Vector3
var base_cell: int


func _init(acc: ChunkBuilder.BldAcc, cx: ChunkBuilder.BldCtx, key: String, salt: int, length: float) -> void:
	a = acc
	c = cx
	type = key
	seed_v = absi(salt)
	longest = length
	top = c.wall_top
	floor_y = c.lo
	style = a.style
	trim = c.trim_col
	if type in ["longhouse","estate","modernist"]:
		trim = INK
	elif type == "familok":
		trim = Color("99392a") if salt & 1 else Color("305747")


func _p(x: float, z: float = 0.0) -> Vector2:
	return c.p0 + c.dir * x + c.nrm2 * z


func _front(l: float, r: float, bottom: float, y: float, z: float, color: Color) -> void:
	a.r_side(_p(l,z), _p(r,z), bottom,y,c.nrm,color)


func _cap(l: float, r: float, y: float, back: float, z: float, color: Color) -> void:
	a.r_flat_quad(_p(l,back), _p(r,back), _p(r,z), _p(l,z), y,color)


func _ledge(l: float, r: float, y: float, h: float, back: float, z: float, color: Color) -> void:
	_front(l,r,y-h,y,z,color.darkened(0.12))
	_cap(l,r,y,back,z,color)


func _cheeks(l: float, r: float, y: float, high: float, back: float, z: float, color: Color) -> void:
	var side := axis if z < back else -axis
	a.r_side(_p(l,back),_p(l,z),y,high,side,color)
	a.r_side(_p(r,back),_p(r,z),y,high,-side,color)


func _skin(l: float, r: float, low: float, high: float, z: float, col: Color, cell: int, count: int, mode: float = -1.0) -> void:
	if r-l < 0.01 or high-low < 0.01:
		return
	var tint := ChunkBuilder._shade(col, c.shade, c.seed_a)
	var p := _p(l,z)
	var q := _p(r,z)
	a.style = mode if mode >= 0.0 else style
	a.gable_flag = 16.0 if count == 0 else 0.0
	a.w_quad(p,q,low,high,c.nrm,float(cell),float(cell + maxi(count,1)),tint,tint,count == 0,false)
	a.gable_flag = 0.0
	if count > 0 and low <= floor_y and high > floor_y + c.fh * 0.55:
		a.window_pools(p,q,cell,cell+count,c.nrm2,high,tint)
	a.style = style


func _panel(l: float, r: float, low: float, high: float, z: float, col: Color, kind: int) -> void:
	BuildingVariety.panel(a,_p(l,z),_p(r,z),low,high,c.nrm,col,kind)


func wall() -> void:
	main = c.i == (c.door_i if c.door_i >= 0 else c.main_i)
	street = main or c.i in c.fronts
	broad = c.ln >= longest * 0.84 or street
	door = -50.0
	gate_door = false
	if main and c.door_i >= 0:
		door = (c.door_pos - c.p0).dot(c.dir)
	elif main and c.ln > 3.2 and c.kid not in [4,6]:
		door = c.ln * 0.5
	tone = c.wall_col
	axis = Vector3(c.dir.x,0,c.dir.y)
	base_cell = roundi(c.u0)
	var x := c.ln
	var v := ChunkBuilder._v3(c.p0,a.lo)
	var w := ChunkBuilder._v3(c.p1,a.lo)
	v.y = c.base_y
	w.y = c.base_y
	var up := Vector3.UP * (top - c.base_y)
	a.faces.append_array(PackedVector3Array([v,w,w+up,v,w+up,v+up]))
	if x < 2.4:
		_skin(0,x,c.base_y,top,0,tone,0,0)
	elif c.kid == 1:
		_block()
	elif c.kid == 2:
		_tenement()
	elif c.kid == 3:
		_retail()
	elif c.kid in [4,6]:
		_industry()
	elif c.kid == 7:
		_public()
	else:
		_house()
	if door >= 0.0:
		_entry()
	if x < 3.0:
		return
	if c.kid not in [3,4,6]:
		var plinth := tone.lerp(STEEL,0.6)
		var y := floor_y + (0.44 if c.kid in [0,1] else 0.23)
		if door >= 0.0:
			var half := 1.24 if c.enter else 0.76
			if door > half:
				_ledge(0,door-half,y,y-c.base_y,0,0.085,plinth)
			if door+half < x:
				_ledge(door+half,x,y,y-c.base_y,0,0.085,plinth)
		else:
			_ledge(0,x,y,y-c.base_y,0,0.085,plinth)
		if c.kid in [0,1] and x > 6.0 and type not in ["estate","longhouse","podlasie"]:
			for j in mini(6, int(x/4.0)):
				var mid := (j+0.5)*x/float(mini(6,int(x/4.0)))
				if absf(mid-door) > 1.7:
					_front(mid-0.42,mid+0.42,y-0.32,y-0.07,0.13,INK)
	if c.pitched == 0 and broad and x > 5.0:
		var pipe := STEEL if seed_v & 1 else Color("8b8981")
		a.r_box(_p(x-0.32,0.23),c.dir,0.07,0.07,floor_y+0.12,top+0.18,pipe,pipe)


func _entry() -> void:
	var mid := c.door_pos if c.door_i >= 0 else _p(door)
	var half := InteriorLayout.DOOR_W*0.5 if c.enter else 0.73
	var high := floor_y + (InteriorLayout.DOOR_H if c.enter else minf(2.58,top-floor_y-0.12))
	if c.enter:
		ChunkBuilder._enter_door(a,c,mid)
	elif gate_door:
		ChunkBuilder._door_steps(a,c,mid,1.5)
	else:
		var paint := ChunkBuilder._pick(ChunkBuilder.DOOR_COLS, seed_v)
		_front(door-half,door+half,floor_y,high,0.07,paint)
		_front(door-half+0.12,door+half-0.12,high-1.08,high-0.15,0.11,Color("344855"))
		_front(door+0.4,door+0.46,floor_y+0.9,floor_y+1.25,0.15,Color("cca658"))
		ChunkBuilder._door_steps(a,c,mid,0.86)
	if c.kid == 0 and c.door_i < 0:
		a.doors.append([mid,c.nrm2])
	if c.ln < 3.2:
		return
	var depth := 1.46 if type in ["villa","podlasie","community","school"] else 0.85
	var finish := trim if c.kid != 1 else c.accent_col
	if type != "station":
		_ledge(door-half-0.32,door+half+0.32,high+0.23,0.17,0.0,depth,finish)
		_cheeks(door-half-0.32,door+half+0.32,high+0.06,high+0.23,0.0,depth,finish.darkened(0.2))
	for side: int in [-1,1]:
		var xx := door+(half+0.09)*side
		if type in ["villa","podlasie","community"]:
			a.r_box(_p(xx,depth-0.14),c.dir,0.115,0.115,floor_y-0.24,high+0.06,finish,finish)
		elif c.kid in [0,1,7]:
			var extend := 0.43 if c.kid == 1 else 0.22
			_front(xx-0.09,xx+0.09,floor_y,high+0.06,extend,finish)
			a.r_side(_p(xx+0.09*side),_p(xx+0.09*side,extend),floor_y,high+0.06,axis*side,finish.darkened(0.22))
	if c.kid in [0,1] and door+half+0.95 < c.ln:
		var x := door+half+0.63
		a.r_box(_p(x,0.16),c.dir,0.24,0.13,floor_y+0.56,floor_y+1.12,Color("c68a2d"),Color("e4b450"))
		_front(x-0.14,x+0.14,floor_y+0.92,floor_y+0.99,0.33,STEEL)


func _opening(l: float, r: float, low: float, high: float, cell: int, width: float, col: Color, depth: float = 0.21, offset: float = 0.0) -> void:
	var x := (l+r)*0.5
	var half := (r-l)*width*0.5
	var left := x-half
	var right := x+half
	var back := offset-depth
	var frame := trim if type not in ["farmhouse","kostka"] else LIME
	_skin(l,left,low,high,offset,col,cell,0)
	_skin(right,r,low,high,offset,col,cell,0)
	_cheeks(left,right,low,high,offset,back,col.darkened(0.34))
	var first := maxi(0,roundi((low-floor_y)/c.fh))
	var prev := low
	for fl in range(first,c.nf):
		var y := floor_y+c.fh*fl
		var sill := y+minf(0.92,c.fh*0.26)
		var head := y+c.fh*0.79
		if type == "longhouse":
			sill = y+0.45
		_skin(left,right,prev,sill,offset,col,cell,0)
		_cap(left,right,head,back,offset,col.darkened(0.4))
		_ledge(left-0.08,right+0.08,sill,0.085,back,offset+0.14,frame)
		_glass(left,right,sill,head,back,cell,fl,frame)
		if fl == 0:
			_front(x-0.04,x+0.04,sill,head,back+0.055,frame)
		if c.kid in [0,2]:
			_dress(left,right,sill,head,back,offset,cell,fl,frame)
		prev = head
	_skin(left,right,prev,high,offset,col,cell,0)


func _dress(l: float, r: float, sill: float, head: float, back: float, offset: float, cell: int, fl: int, frame: Color) -> void:
	var roll := ChunkBuilder._window_random(cell,fl+11,seed_v)
	var rural := type in ["farmhouse","foothills","villa","kostka"]
	var look := seed_v % 3
	if look == 0:
		_ledge(l-0.03,r+0.03,head+0.02,0.18,back,offset+0.1,frame.lerp(STEEL,0.35))
	if look == 0 and roll < 40 or look == 1 and roll < 55:
		var top_y := head-0.16 if look == 0 else head
		var low := top_y-(head-sill)*(0.16+0.09*(roll % 4))
		var cloth: Color = [Color("d8d2c0"),Color("8a6a4a"),Color("6f7f86"),Color("9c4f3c")][(seed_v >> 3) % 4]
		_front(l,r,low,top_y,back+0.085,cloth)
		_front(l,r,low-0.05,low,back+0.095,cloth.darkened(0.35))
	elif look == 2 and rural and type != "kostka":
		var paint: Color = [Color("35603f"),Color("6a4329"),Color("40618f"),Color("8a3a2c")][(seed_v >> 2) % 4]
		var wide := minf(0.3,(r-l)*0.4)
		for side: float in [-1.0,1.0]:
			var near := l-0.05 if side < 0.0 else r+0.05
			var x0 := minf(near,near+wide*side)
			var x1 := maxf(near,near+wide*side)
			_front(x0,x1,sill,head,offset+0.045,paint)
			_front(x0+0.05,x1-0.05,sill+0.09,head-0.09,offset+0.06,paint.darkened(0.22))
	if rural and fl == 0 and roll >= 68:
		_ledge(l+0.03,r-0.03,sill-0.09,0.15,offset,offset+0.25,Color("6b452d"))
		_front(l+0.07,r-0.07,sill-0.09,sill+0.04,offset+0.22,Color("3f6b2f"))
		var bloom: Color = [Color("c0322f"),Color("d96f9c"),Color("e0b32c"),Color("e9e6d8")][(seed_v >> 4) % 4]
		for i in 3:
			var at := lerpf(l+0.14,r-0.14,i/2.0)
			_front(at-0.06,at+0.06,sill,sill+0.1,offset+0.235,bloom)


func _glass(l: float, r: float, low: float, high: float, z: float, cell: int, fl: int, frame: Color) -> void:
	var p := _p(l,z)
	var q := _p(r,z)
	var col := ChunkBuilder._shade(frame, c.shade, c.seed_a)
	var count := a.wv.size()
	a.style = 1000.0 + fposmod(style,10.0)
	a.w_quad(p,q,low,high,c.nrm,cell,cell+1,col,col,false,false)
	a.style = style
	for i in 6:
		a.wu[count+i] = Vector2(cell + (1.0 if i in [1,2,4] else 0.0),fl + (1.0 if i in [2,4,5] else 0.0))
	if fl == 0:
		a.window_pools(p,q,cell,cell+1,c.nrm2,high,col)


func _house() -> void:
	var x := c.ln
	var count := c.cells
	if main and count % 2 == 0:
		count += 1
	var step := x / count
	if broad or type == "podlasie":
		for i in count:
			var mid := (i+0.5)*step
			if absf(mid-door) < step*0.39+1.2:
				_skin(i*step,(i+1)*step,c.base_y,top,0,tone,base_cell+i,0)
				continue
			var width := 0.74 if type in ["longhouse","community"] else (0.43 if type == "podlasie" else 0.55)
			_opening(i*step,(i+1)*step,c.base_y,top,base_cell+i,width,tone)
			if type == "podlasie":
				var y := floor_y+minf(0.92,c.fh*0.26)
				var high := floor_y+c.fh*0.79
				for sign_i: int in [-1,1]:
					var center := mid+step*0.33*sign_i
					_panel(center-step*0.092,center+step*0.092,y,high,0.095,trim,6)
				_ledge(mid-step*0.44,mid+step*0.44,high+0.18,0.15,0,0.19,trim)
	else:
		_skin(0,x,c.base_y,top,0,tone,base_cell,count)
	if type == "podlasie":
		_front(0,0.18,c.base_y,top,0.075,trim)
		_front(x-0.18,x,c.base_y,top,0.075,trim)
	if type == "longhouse":
		_panel(0.04,minf(0.53,x*0.13),floor_y,top,0.08,Color("a57347"),4)
	if type == "kostka":
		_ledge(0,x,top+0.15,0.28,0,0.24,trim)
	if type in ["kostka","foothills"] and broad and not main and x > 5.0:
		_balcony(x*0.5,minf(2.5,x*0.36),floor_y+(c.fh if c.nf>1 else 0.48),0.0,1.35,1)
	if c.i == (c.main_i+1)%c.n and seed_v%4 == 0:
		ChunkBuilder._ac_unit(a,_p(0.85),c.dir,c.nrm2,floor_y+0.72)


func _block() -> void:
	var x := c.ln
	if not broad and type in ["panel","tower","retrofit"] and x < longest*0.52:
		_skin(0,x,c.base_y,top,0,tone,base_cell,0)
		_front(x*0.15,x*0.35,floor_y+0.45,top,0.07,c.accent_col)
		_front(x*0.35,x*0.68,top-c.fh*2.0,top-c.fh,0.07,c.accent_col)
		return
	var sections := maxi(1,roundi(x/17.0))
	var span := x/sections
	var total := maxi(3,roundi(float(c.cells)/sections))
	if span < 7.5 or not broad:
		_skin(0,x,c.base_y,top,0,tone,base_cell,c.cells)
		return
	for s in sections:
		var l := span*s
		var r := l+span
		var key := seed_v+s*79
		var count := total + (1 if key%3==0 else 0)
		var step := span/count
		var stair := count/2
		var col := tone if s%2==0 else tone.lerp(c.accent_col,0.27)
		var accent := c.accent_col if s%3 != 1 else c.accent_col.lightened(0.26)
		if type == "estate":
			accent = Color("373b42") if s%2==0 else Color("996742")
		if type == "familok":
			accent = col.darkened(0.18)
		var cell := base_cell+s*(total+1)
		for j in count:
			var start := l+j*step
			var mid := start+step*0.5
			var end := start+step
			var entry := absf(mid-door) <= step*0.5
			if j == stair or entry:
				var lower := floor_y+c.fh if c.nf>1 else top
				_skin(start,end,c.base_y,lower,0,accent,cell+j,0)
				if c.nf>1:
					_opening(start,end,lower,top,cell+j,0.42,accent,0.34)
				if not entry and absf(door-mid)>step and type != "school":
					_front(mid-0.7,mid+0.7,floor_y,floor_y+2.42,0.11,INK)
					_ledge(mid-1.13,mid+1.13,floor_y+2.69,0.21,0,1.1,trim)
				continue
			var balcony := j in [0,count-1] and c.nf>1 and type not in ["familok","school"]
			if type == "walkup":
				balcony = j==count-1 and c.nf>1
			var setback := 0.0
			var closed := type in ["tower","retrofit"] and (j==0 or key%2==0)
			var inner := maxf(start,0.03)
			var outer := minf(end,x-0.03)
			if balcony and closed:
				setback = -0.95
				_cheeks(inner,outer,floor_y+c.fh,top,0,setback,accent.darkened(0.34))
				_skin(start,end,c.base_y,floor_y+c.fh,0,col,cell+j,1)
				_skin(start,end,floor_y+c.fh,top,setback,col.darkened(0.27),cell+j,1,1100.0)
			elif balcony and type == "estate":
				setback = -0.42
				_cheeks(inner,outer,c.base_y,top,0,setback,INK)
				_skin(start,end,c.base_y,top,setback,accent,cell+j,1,1100.0)
			elif type in ["school","familok"] or (not balcony and j==stair-1 and c.nf <= 5):
				_opening(start,end,c.base_y,top,cell+j,0.46 if type == "familok" else 0.73,col)
			else:
				_skin(start,end,c.base_y,top,0,col,cell+j,1,1100.0 if balcony else style)
			if balcony:
				for fl in range(1,c.nf):
					var rand_i := ChunkBuilder._window_random(cell+j,fl,key)
					var mode := 2 if type == "estate" else (1 if type == "walkup" else 0)
					if rand_i<19 and type not in ["estate","walkup"] and fl+1<c.nf:
						mode = 3
					var depth := 0.32 if closed else (1.45 if type == "estate" else 1.05)
					_balcony(mid,step*0.455,floor_y+fl*c.fh,setback,depth,mode)
					if rand_i < 5 and fl == 2:
						ChunkBuilder._dish(a,_p(mid+step*0.24,depth),c.nrm2,floor_y+fl*c.fh+0.86,LIME)
			elif j == 1 and c.nf > 1 and key%3==0:
				ChunkBuilder._ac_unit(a,_p(mid),c.dir,c.nrm2,floor_y+c.fh+0.28)
		if type != "familok":
			_ledge(l,r,top+0.49+0.16*(s%2),0.38,0,0.24,accent)
			if s>0:
				_front(l-0.07,l+0.07,floor_y+0.45,top,0.09,STEEL)
	if type == "school":
		for fl in range(1,c.nf):
			_ledge(0,x,floor_y+fl*c.fh,0.32,0,0.24,c.accent_col)


func _balcony(mid: float, half: float, y: float, back: float, z: float, mode: int) -> void:
	var l := mid-half
	var r := mid+half
	var slab := c.slab_col.lightened(0.28)
	var key := ChunkBuilder._window_random(roundi(mid*4.0),roundi(y*3.0),seed_v)
	var front: Color = c.accent_col.lerp(LIME,0.24) if key < 68 else ChunkBuilder.BALC_GLASS[key%4]
	if mode == 2:
		front = Color("617e8a")
	_ledge(l,r,y+0.06,0.2,back,z,slab)
	_cheeks(l,r,y-0.14,y+0.06,back,z,slab.darkened(0.2))
	_cheeks(l+0.05,r-0.05,y+0.06,y+1.06,back,z-0.06,front.darkened(0.16))
	if mode == 1:
		_panel(l+0.05,r-0.05,y+0.11,y+1.04,z-0.06,INK,7)
	else:
		_panel(l+0.05,r-0.05,y+0.15,y+0.99,z-0.06,front,8 if mode==2 else 9)
	_front(l,r,y+0.99,y+1.08,z,INK)
	if mode == 3:
		_panel(l+0.04,r-0.04,y+1.08,y+c.fh-0.14,z-0.06,LIME if key%2==0 else STEEL,3)
		_cheeks(l+0.05,r-0.05,y+1.08,y+c.fh-0.14,back,z-0.06,Color("6d818f"))
	elif key < 16:
		_front(l+0.15,mid,y+0.83,y+1.03,z+0.09,Color("904e36"))
		_front(l+0.19,mid-0.04,y+1.03,y+1.22,z+0.055,Color("407238"))


func _tenement() -> void:
	var x := c.ln
	var classic := type != "modernist"
	var sections := maxi(1, roundi(x/17.5))
	var span := x/sections
	if not broad and classic and (seed_v+c.i)%3 == 0:
		_skin(0,x,c.base_y,top,0,FacadeTypes.paint("brick",seed_v),0,0,20.0)
		_ledge(0,x,top+0.67,0.7,-0.16,0.08,STEEL)
		return
	if not broad or x < 6.0 or c.nf < 2:
		_skin(0,x,c.base_y,top,0,tone,base_cell,c.cells)
		_ledge(0,x,top,0.3,0,0.26,trim)
		return
	for s in sections:
		var l := span*s
		var r := l+span
		var key := seed_v+s*47+c.i*7
		var col := tone if s%2==0 else FacadeTypes.paint("ochre",key)
		var count := maxi(3, roundi(float(c.cells)/sections)+key%2)
		var cell := base_cell+s*(count+1)
		var step := span/count
		var line := floor_y+c.fh
		var bay := count/2
		var left := l+step*bay
		var right := left+step
		var cap := top + (0.53+0.42*(s%3) if c.pitched==0 else -0.06)
		_skin(l,left,line,top,0,col,cell,bay)
		_skin(right,r,line,top,0,col,cell+bay+1,count-bay-1)
		var offset := 0.73 if classic and key%3 != 0 else 0.0
		if offset > 0.0:
			_cheeks(left,right,line,top-0.24,0,offset,col.darkened(0.21))
			_ledge(left-0.09,right+0.09,top-0.22,0.2,0,offset+0.18,trim)
			_cap(left,right,line,0,offset,trim)
			_skin(left,right,top-0.24,top,0,col,cell+bay,0)
		_opening(left,right,line,top-(0.24 if offset>0 else 0.0),cell+bay,0.56 if classic else 0.82,col,0.26,offset)
		if classic:
			for u: float in [l+0.21,r-0.21]:
				_front(u-0.14,u+0.14,line,top-0.17,0.14,trim)
				_cheeks(u-0.14,u+0.14,line,top-0.17,0,0.14,col)
			_ledge(l,r,cap-0.34,0.12,0,0.22,trim)
		else:
			for fl in range(2,c.nf):
				_ledge(l,r,floor_y+fl*c.fh,0.2,0,0.26,trim)
		if cap > top+0.45:
			_front(l,r,top,cap-0.19,0.12,col)
			_cheeks(l,r,top,cap-0.19,-0.3,0.12,col)
		_ledge(l,r,cap,0.23,-0.28,0.43,trim)
		_ledge(l,r,line+0.03,0.24,0,0.35,trim)
		var gate := (main or key%3==1) and span > 9.0
		var center := (l+r)*0.5
		if door >= l and door <= r:
			center = clampf(door,l+1.54,r-1.54)
			gate = true
			gate_door = not c.enter
		if gate:
			var half := 1.5
			_gate(center,half,line-0.29,col,key)
			_front(center-half,center+half,line-0.29,line,0,trim)
			_ground_floor(l,center-half,line,key,cell,bay,col)
			_ground_floor(center+half,r,line,key+5,cell+bay+1,count-bay-1,col)
		else:
			_ground_floor(l,r,line,key,cell,count,col)
		if s>0 and c.pitched==0:
			a.r_box(_p(l,-1.65),c.dir,0.13,1.9,top,cap+0.28,col,STEEL)


func _ground_floor(l: float, r: float, line: float, key: int, cell: int, count: int, col: Color) -> void:
	if street:
		_store(l,r,line,key,cell)
	else:
		_skin(l,r,c.base_y,line,0,col,cell,maxi(1,count))


func _gate(center: float, half: float, high: float, col: Color, key: int) -> void:
	var back := -0.55
	var l := center-half
	var r := center+half
	var paint: Color = ChunkBuilder._pick(ChunkBuilder.DOOR_COLS,key)
	_cheeks(l,r,c.base_y,high,0,back,col.darkened(0.35))
	_front(l,r,c.base_y,high,back,trim.darkened(0.25))
	_cap(l,r,high,back,0,trim.darkened(0.3))
	_front(l,r,c.base_y,floor_y+0.05,0,STEEL)
	_cap(l,r,floor_y+0.05,back,0,STEEL.lightened(0.12))
	var top_door := minf(floor_y+2.75,high-0.5)
	for side: float in [-1.0,1.0]:
		var a0 := center+side*0.03
		var a1 := center+side*(half-0.16)
		var x0 := minf(a0,a1)
		var x1 := maxf(a0,a1)
		_front(x0,x1,floor_y+0.05,top_door,back+0.06,paint)
		_front(x0+0.16,x1-0.16,floor_y+0.3,floor_y+1.0,back+0.1,paint.darkened(0.25))
		_front(x0+0.16,x1-0.16,floor_y+1.2,top_door-0.2,back+0.1,Color("344855"))
		_front(center+side*0.13-0.03,center+side*0.13+0.03,floor_y+0.95,floor_y+1.35,back+0.15,Color("cca658"))
	_front(l+0.16,r-0.16,top_door+0.1,high-0.12,back+0.08,Color("344855"))


func _retail() -> void:
	if not street and type != "kiosk":
		_skin(0,c.ln,c.base_y,top,0,tone,0,0)
		if broad:
			_ledge(0,c.ln,top+0.12,0.55,0,0.2,c.accent_col)
			_back_doors()
		return
	var count := maxi(1,roundi(c.ln/10.5))
	for j in count:
		var l := c.ln*j/count
		var r := c.ln*(j+1)/count
		var high := minf(top,floor_y+4.4)
		_store(l,r,high,seed_v+3*j+c.i,base_cell+j*4)
		_skin(l,r,high,top,0,tone,0,0)
	var band := c.accent_col if type != "kiosk" else Color("e67725")
	var depth := 1.2 if type == "kiosk" else 0.38
	_ledge(0,c.ln,top+0.12,0.55,0,depth,band)


func _back_doors() -> void:
	var count := maxi(1,roundi(c.ln/14.0))
	for j in count:
		var mid := c.ln*(j+0.5)/count
		var high := minf(floor_y+2.2,top-0.4)
		_front(mid-0.52,mid+0.52,c.base_y,high,0.06,STEEL)
		_front(mid-0.42,mid+0.42,floor_y+0.12,high-0.1,0.09,STEEL.lightened(0.14))
		_front(mid+0.24,mid+0.3,floor_y+0.9,floor_y+1.15,0.13,INK)
		for side: float in [-1.0,1.0]:
			var x := mid+side*2.1
			if x > 0.9 and x < c.ln-0.9 and floor_y+3.0 < top-0.3:
				_front(x-0.62,x+0.62,floor_y+2.25,floor_y+2.85,0.05,STEEL)
				_front(x-0.54,x+0.54,floor_y+2.33,floor_y+2.77,0.08,Color("344855"))


func _store(l: float, r: float, line: float, key: int, cell: int) -> void:
	if r-l < 2.4 or line-floor_y < 2.8:
		_skin(l,r,c.base_y,line,0,tone,0,0)
		return
	var mid := (l+r)*0.5
	var edge := 0.36 if type != "kiosk" else 0.16
	var y := line-1.18
	var base := tone.lerp(STEEL,0.35)
	var count := maxi(1,roundi((r-l)/2.45))
	var kind := a.kind_id
	a.kind_id = 3.0
	_skin(l,l+edge,c.base_y,line,0,base,cell,0,10.0)
	_skin(r-edge,r,c.base_y,line,0,base,cell,0,10.0)
	_cheeks(l+edge,r-edge,c.base_y,line,0,-0.3,base.darkened(0.4))
	_skin(l+edge,r-edge,c.base_y,y,-0.3,INK,cell,count,1200.0)
	_ledge(l+edge,r-edge,floor_y+0.25,0.27,-0.3,0.06,base)
	_front(l+edge,r-edge,y,line,0,base)
	a.kind_id = kind
	var mode := key%5
	var paint := ChunkBuilder._pick(ChunkBuilder.SIGN_COLS,key)
	var half := (r-l-2.0*edge)*0.48
	var name_text: String = LABELS[(key>>2)%LABELS.size()]
	if half<1.6:
		name_text = "KEYS"
	var fy := y+0.42
	if mode != 4:
		_ledge(mid-half,mid+half,fy+0.37,0.74,0,0.17,paint)
		_cheeks(mid-half,mid+half,fy-0.37,fy+0.37,0,0.17,paint)
		_letters(name_text,_p(mid,0.22),c.dir,c.nrm,fy,half*1.86,mode,INK if paint.v>0.8 else LIME)
	else:
		_letters(name_text,_p(mid,-0.21),c.dir,c.nrm,y-0.61,half*1.79,4,LIME)
	if mode == 3 and r-l > 5.0:
		var center := _p(l+0.19,0.96)
		a.r_box(center,c.nrm2,0.93,0.08,fy-0.46,fy+0.08,paint,STEEL)
		_letters("KEYS",center+c.dir*0.13,c.nrm2,axis,fy-0.18,1.6,0,LIME)
		_letters("KEYS",center-c.dir*0.13,c.nrm2,-axis,fy-0.18,1.6,0,LIME)
	if mode == 2:
		_front(mid-half,mid+half,fy-0.36,fy-0.29,0.225,Color(1.0,0.2,0.14,0.55))
	if (key%3==0 or type=="pavilion") and absf(door-mid)>half+1.0:
		var cloth := ChunkBuilder._pick(ChunkBuilder.AWNING_COLS,key>>3)
		var v0 := ChunkBuilder._v3(_p(l+edge),y+0.03)
		var v1 := ChunkBuilder._v3(_p(r-edge),y+0.03)
		var v2 := ChunkBuilder._v3(_p(r-edge,1.2),y-0.38)
		var v3 := ChunkBuilder._v3(_p(l+edge,1.2),y-0.38)
		cloth.a = 0.62
		a.r_pitch_tri(v0,v1,v2,cloth,c.dir,c.nrm2)
		a.r_pitch_tri(v0,v2,v3,cloth,c.dir,c.nrm2)
		_front(l+edge,r-edge,y-0.55,y-0.38,1.2,Color(cloth,1.0))


func _letters(label: String, center: Vector2, tangent: Vector2, normal: Vector3, y: float, width: float, mode: int, ink: Color) -> void:
	var right := tangent * signf(tangent.dot(Vector2(normal.z,-normal.x)))
	var size := minf(width/PixelFont.width(label,1),0.074)
	var origin := center-right*(PixelFont.width(label,1)*size*0.5)
	var up := Vector3.UP*7.0*size
	for j in label.length():
		if label[j]==" ":
			continue
		var glyph: String = PixelFont.GLYPHS[label[j]]
		var packed := 0
		for row in 7:
			packed |= glyph.substr(row*2,2).hex_to_int() << (row*5)
		var info := Vector2(-1-(packed & 0xfffff), (packed>>20) | (mode<<15))
		var v := ChunkBuilder._v3(origin+right*(j*PixelFont.ADVANCE*size),y-up.y*0.5)
		var w := v+ChunkBuilder._v3(right,0)*5.0*size
		a.wv.append_array(PackedVector3Array([v,w,w+up,v,w+up,v+up]))
		a.wn.append_array(PackedVector3Array([normal,normal,normal,normal,normal,normal]))
		a.wu.append_array(PackedVector2Array([Vector2.DOWN,Vector2.ONE,Vector2.RIGHT,Vector2.DOWN,Vector2.RIGHT,Vector2.ZERO]))
		a.wu2.append_array(PackedVector2Array([info,info,info,info,info,info]))
		a.wc.append_array(PackedColorArray([ink,ink,ink,ink,ink,ink]))


func _industry() -> void:
	var x := c.ln
	var garage := type in ["garages","blaszak"]
	var service := type in ["warehouse","hall","osp"]
	var gate_wall := broad if garage else (main or c.i==c.short_i and c.kid==6)
	_skin(0,x,c.base_y,top,0,tone,base_cell,c.cells if service and not garage and type!="osp" else 0)
	if type=="cowshed" and not main:
		for j in c.cells:
			var xx := x*(j+0.5)/c.cells
			_front(xx-0.64,xx+0.64,top-1.42,top-0.71,0.07,INK)
			_ledge(xx-0.73,xx+0.73,top-1.43,0.11,0,0.18,LIME)
	if service:
		_ledge(0,x,top-0.05,0.47,0,0.21,Color("be3027") if type=="osp" else c.accent_col)
	if not gate_wall:
		return
	var count := c.cells if garage else (clampi(int(x/6.0),1,5) if service else 1)
	var span := x/count
	var half := minf(span*0.43,2.1)
	var y := minf(top-0.32,floor_y+(2.32 if garage else 3.65))
	for j in count:
		var mid := (j+0.5)*span
		if absf(door-mid) < half+1.25:
			continue
		var col := ChunkBuilder._pick(ChunkBuilder.DOCK_COLS, seed_v+j*7)
		if type == "osp":
			col = Color("b82923")
		_panel(mid-half,mid+half,floor_y,y,0.085,col,1 if service or type=="blaszak" else 4)
		_ledge(mid-half-0.08,mid+half+0.08,y+0.13,0.13,0,0.72 if service else 0.21,STEEL)
		if type=="osp":
			_panel(mid-half+0.24,mid+half-0.24,y-1.4,y-0.8,0.145,INK,2)
		if type=="garages":
			_front(mid-0.04,mid+0.04,floor_y,y,0.15,INK)
			if j>0 and j%3==0:
				a.r_box(_p(mid-span*0.5,-0.75),c.dir,0.12,0.98,floor_y,top+0.63,tone,STEEL)


func _public() -> void:
	_skin(0,c.ln,c.base_y,top,0,tone,base_cell,c.cells)
	if type=="station":
		_ledge(0,c.ln,top-0.06,0.36,0,0.34,LIME)
		if broad:
			var y := minf(top-0.18,floor_y+3.68)
			_ledge(0,c.ln,y,0.22,0,2.08,STEEL)
			for i in c.cells:
				if i%2==0:
					a.r_box(_p(0.35+c.ln*i/c.cells,1.82),c.dir,0.07,0.07,c.base_y,y,STEEL,STEEL)
	elif type=="church":
		for i in range(1,c.cells):
			var x := c.ln*i/c.cells
			if absf(x-door)>1.65:
				a.r_box_solid(_p(x,0.27),c.dir,0.33,0.36,c.base_y,top-0.8,tone.darkened(0.12),STEEL)


func rooftop(cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float, ridge: float) -> void:
	if hw < 1.65:
		return
	if type == "osp":
		var center := cen+ux*(hl-1.54)
		var high := top+6.6
		a.r_box(center,ux,1.38,1.38,top-0.08,high,tone,STEEL)
		a.r_box(center,ux,1.48,1.48,high-1.42,high-0.64,INK,STEEL)
		a.r_box(center,ux,1.64,1.64,high-0.28,high+0.23,Color("bb3528"),STEEL)
		a.r_box(center,ux,0.045,0.045,high,high+3.2,INK,INK)
	if type == "silo" and hl>3.5:
		var center := cen+ux*(hl-1.8)
		BuildingVariety._prism(a,center,1.55,top-0.1,ridge+2.7,Color("b1b6b8"),STEEL,12)
		for j in 12:
			var p := center+Vector2.from_angle(j*TAU/12)*1.6
			var q := center+Vector2.from_angle((j+1)*TAU/12)*1.6
			a.r_pitch_tri(ChunkBuilder._v3(p,ridge+2.72),ChunkBuilder._v3(q,ridge+2.72),ChunkBuilder._v3(center,ridge+3.6),STEEL,ux,wx)
	if c.kid == 2:
		var center := cen+ux*hl*0.64
		a.r_box(center,ux,0.57,0.33,top-0.13,ridge+1.09,tone.darkened(0.3),INK)
		a.r_box(center,ux,0.65,0.43,ridge+1.09,ridge+1.23,STEEL,INK)
	if c.kid in [1,2,7] and seed_v%3 != 0:
		a.r_box(cen-ux*hl*0.7,wx,0.045,0.045,top-0.12,ridge+2.8,STEEL,STEEL)


func eaves(cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float, ridge: float, ov: float) -> void:
	var y := top-ov*(ridge-top)/hw
	var col := c.roof_col.darkened(0.38)
	for side: int in [-1,1]:
		var edge := cen+wx*side*(hw+ov)
		a.r_side(edge-ux*(hl+ov),edge+ux*(hl+ov),y-0.17,y,Vector3(wx.x,0,wx.y)*side,col)
		var end := cen+ux*hl*side
		var nrm := Vector3(ux.x,0,ux.y)*side
		if c.pitched == 1 and ridge-top > 1.2:
			var v := end+ux*side*0.085
			a.r_side(v-wx*0.38,v+wx*0.38,top+0.24,top+0.84,nrm,INK)
			a.r_side(v-wx*0.46,v+wx*0.46,top+0.17,top+0.24,nrm,trim)
		if c.pitched == 2:
			var e := end+ux*side*ov
			a.r_side(e-wx*(hw+ov),e+wx*(hw+ov),y-0.17,y,nrm,col)
		if hw>2.0 and side==1:
			var out := wx*side
			a.r_box(edge+out*0.065,ux,hl+ov,0.065,y-0.15,y-0.04,STEEL,STEEL)
			ChunkBuilder._downpipe(a,cen+wx*hw+ux*(hl-0.25),out,floor_y,y,ov+0.07,STEEL)

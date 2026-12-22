"""Blender 5.3 --background --factory-startup --python-exit-code 1 --python tools/coachwork.py"""
import bpy
import json
import sys
from pathlib import Path
from math import sin, cos, pi, sqrt
from mathutils import Vector

root = Path(__file__).resolve().parents[1]
out = root / 'game/data/coachwork'
if '--preview-json' in sys.argv:
    out = root / 'debug_snaps' / 'coachwork'
out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
palette = dict(trim='24252a', dark='101318', glass='304353', chrome='b7bdc2',
               light='fff2ce', red='ba261a', amber='fa8b1c', white='eeeeea', gold='cf923d')

P, G, T, D, C = 'paint', 'glass', 'trim', 'dark', 'chrome'


def face(role, points, hint, panel=False):
    a, b, c = map(Vector, points[:3])
    if (b-a).cross(c-a).dot(Vector(hint)) < 0:
        points = points[::-1]
    groups[int(panel)].append((role, points))


def box(role, x, y, z, width, length, height, panel=False):
    center = Vector((x,y,z))
    dims = (width,length,height)
    if min(dims) >= .033 and max(dims) >= .105:
        from itertools import product
        bevel = min(.029, min(dims)*.24)
        def corner(signs, axis):
            return tuple(center[i]+signs[i]*(dims[i]*.5-(0 if i==axis else bevel))
                         for i in range(3))
        for axis in range(3):
            u,v = (axis+1)%3,(axis+2)%3
            for sign in (-1,1):
                n = [0,0,0]
                n[axis] = sign
                panel_pts = []
                for a,b in [(-1,-1),(1,-1),(1,1),(-1,1)]:
                    q = n.copy()
                    q[u],q[v] = a,b
                    panel_pts.append(corner(q,axis))
                face(role,panel_pts,n,panel)
                for other in (-1,1):
                    edge = n.copy()
                    edge[u] = other
                    pts = []
                    for t,k in [(-1,axis),(1,axis),(1,u),(-1,u)]:
                        q = edge.copy()
                        q[v] = t
                        pts.append(corner(q,k))
                    face(role,pts,edge,panel)
        for q in product((-1,1),repeat=3):
            face(role,[corner(q,k) for k in range(3)],q,panel)
        return
    for k in range(3):
        for side in (-1,1):
            n = [0,0,0]
            n[k] = side
            pts = []
            for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]:
                q = n.copy()
                q[(k+1)%3],q[(k+2)%3] = u,v
                pts.append(tuple(center + Vector([a*b/2 for a,b in zip(q,(width,length,height))])))
            face(role,pts,n,panel)


def ellipse(role, x,y,z, rx,rz, tilt=0):
    pts = [(x+rx*cos(i*pi/10),y+tilt*rz*sin(i*pi/10),z+rz*sin(i*pi/10)) for i in range(20)]
    face(role,pts,(0, -1 if y<0 else 1, tilt))


def lamp_bucket(x,y,z,rx,rz,tilt):
    direction = 1 if y>0 else -1
    for i in range(20):
        pts = []
        for j,depth in [(i,0),(i+1,0),(i+1,.32),(i,.32)]:
            angle = j*pi/10
            scale = 1-depth*.55
            pts.append((x+scale*rx*cos(angle), y+tilt*rz*sin(angle)-depth*direction,
                        z+scale*rz*sin(angle)))
        mid = (i+.5)*pi/10
        face(P,pts,(cos(mid),0,sin(mid)))


def interp(rows,y):
    for a,b in zip(rows,rows[1:]):
        if y <= b[0]+1e-6:
            t = (y-a[0])/(b[0]-a[0])
            return [u+(v-u)*t for u,v in zip(a[1:],b[1:])]
    return rows[-1][1:]


def hull(stations, axle, radius, opening, arch, tyre=None, wings=False, cladding=False):
    start,end = opening
    ys = {start,end,*[s[0] for s in stations]}
    for sign in (-1,1):
        if tyre:
            for edge in (-1,1):
                ys.add(sign*axle+edge*(radius+.025))
        for i in range(25):
            y = sign*axle+radius*cos(i*pi/24)
            ys.add(y if tyre else round(y,5))
    ys = sorted(ys)
    def section(y,side):
        w,h,crown = interp(stations,y)
        d = abs(abs(y)-axle)/radius
        arc = sqrt(max(0,1-d*d))
        low = .35 + (radius+.035)*arc
        if tyre and d<1.00001:
            low = tyre+radius*arc
        if wings:
            h += .107*max(0,1-(d*.55)**2)
        flare = arch*arc
        outer = w+flare
        lip = .018*arc
        outer -= lip
        mid = max(low+.082,(low+h)*.5) if tyre else (low+h)*.5
        return [(side*x,y,z) for x,z in [
            (outer-.075,low),(outer-.012+lip,low+.014),
            (outer+lip,low+.031),(outer+lip,low+.052),
            (outer,low+.077),(outer,mid),
            (outer+lip,h-.09),(outer+lip-.008,h-.053),
            (outer+lip-.026,h-.023),(w-.052+flare*.85,h),
            (w-.094+flare*.4,h+.026),(w-.16,h+.045),
            (w*.48,crown-.014),(0,crown)]]
    for side in (-1,1):
        for y0,y1 in zip(ys,ys[1:]):
            a,b = section(y0,side),section(y1,side)
            moving = start<=y0 and y1<=end
            for j in range(len(a)-1):
                if moving and side==1 and j<11:
                    continue
                face(T if j==0 or (cladding and j<4) else P,[a[j],b[j],b[j+1],a[j+1]],
                     (side,0,1 if j>=7 else 0), moving and j<11)
            if not moving:
                face(D,[a[0],b[0],(side*.43,y1,b[0][2]),(side*.43,y0,a[0][2])],(0,0,-1))
    for y,sign in [(ys[0],-1),(ys[-1],1)]:
        face(P,section(y,1) + section(y,-1)[-2::-1],(0,sign,0))
    box(D,0,0,.36,.91,ys[-1]-ys[0]-.12,.06)
    w,h,_ = interp(stations,end)
    box(T,-w-.012,end-.135,h-.134,.047,.19,.05,True)
    box(C,-w-.038,end-.135,h-.125,.013,.147,.019,True)
    for y in opening:
        w,h,_ = interp(stations,y)
        for side in (-1,1):
            box(T,side*w,y,(h+.32)/2,.009,.012,h-.48)


def cabin(rows, roof_roles, side_roles, door_indices):
    for side in (-1,1):
        def rails(row):
            y,w,z,base,bw,h = row
            roof = [(side*w*t,y,z+dz) for t,dz in
                    [(0,.055),(.4,.052),(.72,.043),(.88,.031),(.96,.017),(1,0)]]
            belt = (side*bw,base,h)
            mid = tuple((a+b)*.5 for a,b in zip(roof[-1],belt))
            if z-h > .12:
                mid = (mid[0]+side*.018,mid[1],mid[2])
            return roof + [mid,belt,(side*(bw+.015),base,h-.046)]
        for i,(r0,r1) in enumerate(zip(rows,rows[1:])):
            a,b = rails(r0),rails(r1)
            if i == 0 and side == 1:
                windscreen_rows.extend([a[:6], b[:6]])
            for k in range(len(a)-1):
                moving = i in door_indices and k>=5
                if moving and side==1:
                    continue
                role = roof_roles[i] if k<5 else side_roles[i] if k<7 else T
                pts = [a[k],b[k],b[k+1],a[k+1]]
                if (Vector(pts[2])-Vector(pts[1])).length < .001:
                    pts.pop(2)
                if (Vector(pts[-1])-Vector(pts[0])).length < .001:
                    pts.pop()
                if len(pts)>=3:
                    face(role,pts,(side,0,1 if k<5 else 0),moving)


def strip(role, start, end, size, panel=False):
    """Square-section moulding between two points."""
    a,b = Vector(start),Vector(end)
    axis = (b-a).normalized()
    u = axis.orthogonal().normalized()*size*.5
    v = axis.cross(u)
    corners = [u+v,v-u,-u-v,u-v]
    for i,c in enumerate(corners):
        d = corners[(i+1)%4]
        face(role,[tuple(q) for q in (a+c,b+c,b+d,a+d)],c+d,panel)


def small():
    hull([(-1.68,.652,.821,.857),(-1.627,.731,.864,.902),(-1.47,.767,.887,.932),
          (-1.04,.778,.924,.974),(-.61,.785,.945,1.003),(.533,.785,.945,1.003),
          (1.09,.781,.946,.994),(1.541,.757,.918,.971),(1.684,.681,.882,.933)],
          1.049,.409,(-.61,.533),.018)
    cabin([(-.758,.651,.987,-.758,.651,.987),(-.425,.612,1.473,-.61,.644,.989),
           (-.361,.611,1.511,-.554,.644,.989),(-.168,.614,1.523,-.23,.644,.989),
           (-.14,.614,1.524,-.201,.644,.989),(.51,.617,1.531,.533,.644,.989),
           (.594,.617,1.53,.61,.644,.989),(1.01,.611,1.511,1.196,.641,.986),
           (1.157,.601,1.469,1.462,.617,.969),(1.503,.622,.968,1.503,.622,.968)],
          [G,P,P,P,P,P,P,P,G],[P,P,G,T,G,P,G,P,P],range(1,5))
    for s in (-1,1):
        for x,y,z,x2,y2,z2 in [(.534,-1.62,.907,.56,-1.47,.932),
                               (.56,-1.47,.932,.573,-1.04,.974),
                               (.573,-1.04,.974,.588,-.757,1.0)]:
            strip(T,(s*x,y,z-.003),(s*x2,y2,z2-.004),.009)
        strip(T,(s*.644,-.762,.996),(s*.606,-.424,1.484),.021)
        strip(C,(s*.62,-.365,1.518),(s*.625,.53,1.539),.016)
        strip(C,(s*.625,.53,1.539),(s*.62,1.01,1.522),.016)
        strip(T,(s*.608,1.157,1.478),(s*.623,1.51,.973),.019)
        if s<0:
            strip(T,(-.65,-.557,.997),(-.65,.529,.997),.018,True)
        strip(T,(s*.652,.611,.998),(s*.646,1.199,.99),.016)
        for lo,hi,panel in [(-1.396,-.61,False),(-.61,.533,True),(.533,1.45,False)]:
            if panel and s>0:
                continue
            box(T,s*(.786 if panel else .78),(lo+hi)/2,.837,.014,hi-lo-.012,.012,panel)
            box(P,s*(.785 if panel else .779),(lo+hi)/2,.849,.023,hi-lo-.012,.021,panel)
        box(T,s*.474,-1.683,.733,.332,.038,.203)
        box(C,s*.474,-1.705,.734,.309,.017,.183)
        box('light',s*.474,-1.72,.734,.276,.016,.155)
        box(C,s*.479,-1.694,.587,.189,.04,.074)
        box('amber',s*.479,-1.724,.588,.161,.025,.052)
        box('#d78322',s*.786,-1.327,.814,.02,.087,.038)
        box(T,s*.573,1.689,.712,.194,.039,.296)
        box('amber',s*.573,1.718,.796,.161,.022,.091)
        box('red',s*.573,1.718,.66,.161,.022,.157)
        for i in range(7):
            y = 1.314-i*.027
            x = s*(.643-i*.0038)
            box(T,x,y,1.056+i*.041,.032,.18-i*.009,.026)
        for i in range(5):
            box(T,s*.233,1.689,.871-i*.033,.382,.021,.015)
        for i in range(7):
            box(T,s*(.114+.046*i),-.812,.994,.023,.079,.011)
        strip(T,(s*.451,1.695,.89),(s*.451,1.695,.541),.009)
    box(C,0,-1.691,.754,.313,.033,.031)
    box(C,0,-1.71,.754,.121,.023,.087)
    box('#88251d',0,-1.726,.754,.092,.012,.062)
    box(T,0,1.703,.611,.462,.035,.149)
    box('white',0,1.728,.611,.425,.022,.105)
    box(C,0,1.736,.702,.148,.029,.023)
    box(C,-.425,1.665,.314,.062,.215,.054)
    box(D,-.425,1.775,.314,.041,.013,.036)


def roundback():
    hull([(-2.28,.542,.686,.81),(-2.18,.679,.845,.954),(-1.96,.79,1.022,1.132),
          (-1.68,.814,1.119,1.205),(-1.38,.816,1.17,1.271),(-.91,.934,1.219,1.293),
          (.792,.94,1.219,1.293),(1.43,.822,1.174,1.268),(1.87,.798,1.09,1.178),
          (2.144,.694,.944,1.023),(2.29,.532,.766,.872)],1.422,.51,(-.91,.792),.045)
    cabin([(-1.41,.671,1.244,-1.41,.671,1.244),(-1.299,.681,1.46,-.91,.79,1.267),
           (-1.054,.688,1.757,-.8,.79,1.267),(-.68,.696,1.988,-.71,.79,1.267),
           (-.618,.707,2.025,-.67,.79,1.267),(-.309,.709,2.127,-.36,.79,1.267),
           (.067,.713,2.17,.085,.79,1.267),(.407,.709,2.15,.473,.79,1.267),
           (.65,.698,2.077,.792,.79,1.267),(.714,.687,2.048,.877,.777,1.264),
           (.933,.669,1.914,1.126,.728,1.249),(1.008,.643,1.844,1.4,.686,1.221),
           (1.48,.64,1.474,1.558,.675,1.204),(1.77,.673,1.178,1.77,.673,1.178)],
          [G,G,G,P,P,P,P,P,P,P,P,G,G],[P,G,G,P,G,G,G,G,T,G,P,P,P],range(1,8))
    for s in (-1,1):
        for end in (-1,1):
            box(D,s*.568,end*1.422,.68,.052,1.165,.631)
            last = None
            for i in range(19):
                a = pi*i/18
                y = end*(1.422+.637*cos(a))
                z = .43+.95*sin(a)
                w = .856+.151*sin(a)
                row = [(s*(w-.012),y,.378+.611*sin(a)),(s*w,y,z),(s*(w-.089),y,z+.097),
                       (s*(w-.234),y,z+.113),(s*(w-.351),y,max(.37,z-.28))]
                if last:
                    for j in range(4):
                        face(P,[last[j],row[j],row[j+1],last[j+1]],(s if j<2 else -s,0,0 if j==0 else 1))
                    face(T,[row[0],last[0],(s*.57,last[0][1],last[0][2]),(s*.57,y,row[0][2])],(0,0,-1))
                last = row
        lamp_bucket(s*.669,-2.085,1.022,.215,.185,.64)
        lamp_bucket(s*.677,2.149,1.018,.179,.154,-.6)
        for role,r,y in [(T,.215,-2.085),(C,.19,-2.097),('light',.159,-2.108)]:
            ellipse(role,s*.669,y,1.022,r,r*.86,.64)
        ellipse(C,s*.677,2.149,1.018,.179,.154,-.6)
        ellipse('red',s*.677,2.159,1.018,.151,.126,-.6)
        ellipse('amber',s*.65,2.189,.726,.087,.043,-.25)
        ellipse('amber',s*.687,-2.168,.713,.097,.043,.25)
    box(T,0,-2.289,.649,.858,.038,.157)
    for i in range(3):
        box('#48484a',0,-2.315,.609+i*.04,.788,.018,.012)
    box(T,0,2.297,.697,.546,.028,.163)
    box('white',0,2.314,.697,.481,.019,.119)


def phoenix():
    hull([(-2.813,.911,.86,.956),(-2.612,1.023,.949,1.035),
          (-1.748,1.042,1.012,1.073),(-.564,1.046,1.043,1.115),
          (.828,1.049,1.043,1.115),(1.744,1.043,1.062,1.127),
          (2.535,1.027,1.01,1.089),(2.803,.942,.962,1.045)],
         1.742,.547,(-.564,.828),.056)
    cabin([(-.802,.862,1.094,-.802,.862,1.094),(-.095,.731,1.663,-.564,.912,1.088),
           (-.017,.739,1.697,-.494,.912,1.088),(.791,.741,1.714,.828,.912,1.088),
           (.895,.739,1.701,.947,.912,1.089),(1.175,.71,1.602,1.637,.881,1.11),
           (1.996,.843,1.108,1.996,.843,1.108)],
          [G,P,P,P,P,G],[P,P,G,T,P,G],range(1,3))
    for s in (-1,1):
        box(D,s*.646,-2.82,.805,.502,.051,.23)
        for x in (.534,.756):
            box(C,s*x,-2.85,.811,.185,.022,.151)
            box('light',s*x,-2.866,.812,.157,.014,.116)
        box(T,s*.208,-2.826,.737,.323,.064,.28)
        for i in range(4):
            box('#55504b',s*.208,-2.862,.64+i*.06,.308,.011,.014)
        box('amber',s*.833,2.839,.878,.103,.015,.1)
        box('amber',s*.829,-2.844,.63,.127,.016,.045)
        box(P,s*.688,2.574,1.161,.099,.206,.203)
        for i in range(5):
            box(T,s*1.052,-1.056+.056*i,.816,.012,.027,.206)
    box(D,0,2.811,.866,1.793,.025,.225)
    for i in range(1,11):
        box('red',(i-5.5)*.146,2.828,.882,.108,.023,.099)
    box(P,0,2.599,1.267,1.997,.288,.082)
    box(T,0,-1.49,1.125,.461,.731,.124)
    box(P,0,-1.49,1.199,.422,.684,.052)
    for i in range(3):
        box(D,0,-1.719+i*.089,1.228,.34,.048,.009)
    def inlay(pts):
        face('gold',[(x,y,1.092+.048*(y+1.75)-.046*abs(x)) for x,y in pts],(0,0,1))
    for s in (-1,1):
        for i in range(6):
            y = -2.37+i*.135
            u = .81-i*.052
            inlay([(s*.254,y+.09),(s*u,y-.166),(s*(u-.036),y-.046),(s*.254,y+.175)])
    inlay([(0,-2.63),(.202,-2.288),(0,-1.9),(-.202,-2.288)])


def build(name, fn, paint):
    global groups, windscreen_rows
    windscreen_rows = []
    groups = [[],[]]
    layout = fn()
    for role,points in groups[1].copy():
        if role in (P,G,T):
            groups[1].append((G if role==G else T,[(x+.016,y,z) for x,y,z in reversed(points)]))
    data = []
    for idx,faces in enumerate(groups):
        verts, polygons, table = [],[],{}
        for role,points in faces:
            poly = []
            for p in points:
                key = tuple(round(v,5) for v in p)
                if key not in table:
                    table[key] = len(verts)
                    verts.append(key)
                if table[key] not in poly:
                    poly.append(table[key])
            if len(poly)>=3:
                polygons.append((role,poly))
        mesh = bpy.data.meshes.new(('Shell','LeftDoor')[idx])
        mesh.from_pydata(verts,[],[p for _,p in polygons])
        obj = bpy.data.objects.new(mesh.name,mesh)
        bpy.context.collection.objects.link(obj)
        roles = list(dict.fromkeys(r for r,_ in polygons))
        for r in roles:
            mat = bpy.data.materials.get(r) or bpy.data.materials.new(r)
            color = bytes.fromhex(paint if r==P else palette.get(r,r.strip('#')))
            mat.diffuse_color = [*(pow(c/255,2.2) for c in color),1]
            mesh.materials.append(mat)
        for p,(r,_) in zip(mesh.polygons,polygons):
            p.material_index = roles.index(r)
        mesh.update()
        mesh.calc_loop_triangles()
        data.append(dict(vertices=verts,roles=roles,faces=[
            [t.material_index,*t.vertices] for t in mesh.loop_triangles if t.area>.000006]))
        if idx:
            mod = obj.modifiers.new('RightDoor','MIRROR')
            mod.use_clip = False
    data[0]['windscreen'] = windscreen_rows
    if layout:
        data[1]['layout'] = layout
    (out/(name+'.json')).write_text(json.dumps(data,separators=(',',':')))
    if "--preview-json" not in sys.argv:
        bpy.ops.wm.save_as_mainfile(filepath=str(root/'tools'/f'{name}.blend'),compress=True)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()
    bpy.ops.outliner.orphans_purge(do_recursive=True)


def hatch_ii():
    hull([(-2.24,.835,.962,1.016),(-2.102,.928,1.013,1.072),
          (-.86,.949,1.104,1.17),(.304,.949,1.104,1.17),
          (1.85,.935,1.12,1.176),(2.226,.872,1.073,1.14)],
         1.387,.475,(-.86,.304),.028)
    cabin([(-1.0,.786,1.15,-1.0,.786,1.15),(-.436,.708,1.848,-.86,.799,1.15),
           (-.359,.716,1.898,-.789,.799,1.15),(.298,.723,1.928,.304,.799,1.15),
           (.379,.72,1.928,.395,.799,1.15),(1.172,.719,1.914,1.386,.79,1.16),
           (1.282,.71,1.905,1.486,.781,1.16),(1.63,.697,1.867,1.92,.777,1.16),
           (1.714,.695,1.816,2.095,.755,1.146),(2.1,.756,1.145,2.1,.756,1.145)],
          [G,P,P,P,P,P,P,P,G],[P,P,G,T,G,T,G,P,P],range(1,3))
    for side in (-1,1):
        for y1,h1,y2,h2 in [(-.349,1.951,.297,1.981),(.297,1.981,1.171,1.967),
                              (1.171,1.967,1.604,1.923)]:
            face('#ab2422',[(side*x,y,z) for x,y,z in
                 [(.411,y1,h1),(.531,y1,h1),(.531,y2,h2),(.411,y2,h2)]],(0,0,1))
    box(D,0,-2.253,.834,1.613,.032,.31)
    for i in range(5):
        box('#48484b',0,-2.274,.724+i*.052,1.52,.012,.022)
    box('#b42d24',0,-2.283,.985,1.55,.012,.017)
    for s in (-1,1):
        for x,r in [(.617,.142),(.347,.104)]:
            ellipse(C,s*x,-2.286,.834,r,r)
            ellipse('light',s*x,-2.302,.834,r-.021,r-.021)
        box('amber',s*.69,-2.293,.686,.129,.026,.052)
        box(D,s*.556,2.236,.906,.571,.043,.245)
        box('red',s*.519,2.263,.897,.422,.024,.154)
        box('amber',s*.776,2.264,.897,.081,.024,.154)
        for start,end,panel in [(-.86,.304,True),(.304,.897,False)]:
            if not panel or s<0:
                box(T,s*.952,(start+end)/2,.787,.023,end-start-.016,.077,panel)
        box(T,s*.953,.777,.983,.025,.166,.043)
        box(T,s*.95,.902,.778,.012,.015,.526)
    box(T,0,1.725,1.904,1.477,.19,.069)
    box(T,0,2.25,.875,.54,.04,.16)
    box('white',0,2.281,.87,.472,.027,.12)


def touring_sedan():
    hull([(-2.632,.773,.898,.974),(-2.485,.937,.989,1.061),
          (-1.71,.989,1.067,1.138),(-1.055,.99,1.112,1.179),
          (.185,.99,1.112,1.179),(1.64,.985,1.17,1.24),
          (2.454,.936,1.156,1.207),(2.634,.817,1.092,1.148)],
         1.631,.496,(-1.055,.185),.028)
    cabin([(-1.25,.824,1.151,-1.25,.824,1.151),(-.494,.73,1.837,-1.055,.841,1.16),
           (-.392,.734,1.892,-.978,.841,1.16),(.179,.744,1.95,.185,.841,1.16),
           (.253,.743,1.952,.266,.84,1.162),(.846,.728,1.929,.999,.835,1.193),
           (1.084,.709,1.855,1.436,.823,1.201),(1.173,.704,1.801,1.78,.811,1.207),
           (1.928,.803,1.207,1.928,.803,1.207)],
          [G,P,P,P,P,P,P,G],[P,P,G,T,G,G,P,P],range(1,3))
    for side in (-1,1):
        for x1,x2,color,off in [(0,.519,T,.005),(0,.48,G,.012)]:
            face(color,[(side*x,y,1.947+(y+.392)*.1016-x*.023+off) for x,y in
                        [(x1,-.324),(x2,-.324),(x2,.137),(x1,.137)]],(0,0,1))
    strip(C,(-.668,2.411,1.222),(.668,2.411,1.222),.02)
    box(T,0,-2.641,.828,.78,.043,.247)
    for i in range(4):
        box(C,0,-2.668,.742+i*.054,.667+i*.024,.013,.017)
    box(T,0,-2.617,.546,1.448,.097,.097)
    for s in (-1,1):
        box(T,s*.602,-2.641,.829,.403,.04,.188)
        box('light',s*.575,-2.667,.829,.315,.018,.14)
        box('amber',s*.765,-2.665,.828,.048,.02,.129)
        box('red',s*.62,2.649,.968,.431,.046,.202)
        box('amber',s*.633,2.678,.987,.309,.017,.041)
        if s<0:
            box(C,s*.843,-.428,1.166,.021,1.201,.021,True)
        box(C,s*.839,.701,1.176,.019,.998,.019)
        box(P,s*.992,.918,1.011,.032,.174,.046)
        box(T,s*.984,1.105,.897,.012,.012,.451)
        for i in range(2):
            box(C,s*(.63+i*.087),2.647,.391,.073,.135,.067)
    box(C,0,2.656,1.077,.695,.041,.039)
    box(T,0,2.645,.927,.57,.036,.171)
    box('white',0,2.67,.931,.491,.024,.122)


def mewa_sport():
    hull([(-2.146,.626,.682,.791),(-2.015,.805,.787,.91),
          (-1.728,.89,.878,.977),(-1.268,.919,.933,1.003),
          (-.557,.924,.949,1.014),(.767,.924,.949,1.014),
          (1.315,.916,.942,1.018),(1.923,.809,.848,.93),(2.143,.632,.747,.829)],
         1.335,.457,(-.557,.767),.044)
    roof='#efe1be'
    cabin([(-.704,.766,.996,-.704,.766,.996),(-.193,.663,1.562,-.557,.769,.995),
           (-.124,.666,1.617,-.487,.769,.995),(.74,.672,1.65,.767,.769,.995),
           (.829,.662,1.641,.841,.769,.995),(1.105,.624,1.526,1.39,.757,.993),
           (1.751,.679,.957,1.751,.679,.957)],
          [G,roof,roof,roof,roof,G],[P,C,G,C,G,roof],range(1,3))
    for role,rx,rz,y in [(C,.464,.15,-2.15),(T,.434,.126,-2.173)]:
        ellipse(role,0,y,.576,rx,rz)
    for i in range(-4,5):
        box(C,i*.081,-2.187,.575,.016,.009,.202-.006*i*i)
    for s in (-1,1):
        lamp_bucket(s*.655,-2.102,.816,.176,.175,.42)
        ellipse(C,s*.655,-2.106,.816,.176,.175,.42)
        ellipse('light',s*.655,-2.123,.816,.144,.143,.42)
        ellipse('amber',s*.513,-2.152,.67,.057,.044)
        lamp_bucket(s*.614,2.118,.731,.127,.123,-.36)
        ellipse(C,s*.614,2.12,.731,.127,.123,-.36)
        ellipse('red',s*.614,2.14,.731,.102,.1,-.36)
        ellipse('amber',s*.438,2.158,.747,.047,.039,-.36)
        for i in range(5):
            box(T,s*.276,-.84-i*.049,1.011,.329,.024,.014)
        for i in range(3):
            box(C,s*.929,-.726+i*.055,.821,.016,.019,.13)
    box(C,0,2.157,.799,.589,.038,.023)
    box('white',0,2.168,.692,.434,.018,.092)


def long_roof(model):
    end,w,ax,a,b,h,z,rake = {
        'klin': (2.407,1.016,1.485,-.934,.235,1.157,1.964,.442),
        'szlak': (2.636,1.003,1.627,-1.055,.185,1.112,1.985,.287),
        'szlak_x': (2.775,1.053,1.711,-1.13,.221,1.196,2.025,.531),
    }[model]
    hatch = model == 'klin'
    classic = model == 'szlak'
    u,v = w-.15,w-.262
    tail = end-rake
    pillar = ax-(.26 if hatch else .14)
    slope = .56 if classic else .72
    rise = .032 if classic else .079
    hull([(-end,w-.161,h-.191,h-.12),(-end+.191,w-.043,h-.107,h-.042),
          (-ax,w-.008,h-.041,h+.021),(a,w,h,h+.067),(b,w,h,h+.067),
          (ax,w,h+rise,h+rise+.064),(end-.17,w-.026,h+rise,h+rise+.064),
          (end,w-.114,h-.033,h+.029)],ax,.528 if model=='szlak_x' else .507,(a,b),.038)
    cabin([(a-.19,u-.02,h+.037,a-.19,u-.02,h+.037),
           (a+slope,v-.018,z-.104,a,u,h+.046),
           (a+slope+.105,v,z-.042,a+.071,u,h+.046),
           (b-.05,v,z,b,u,h+.046),(b+.042,v,z,b+.093,u,h+.051),
           (pillar-.161,v,z,pillar,u,h+rise+.036),
           (pillar-.059,v,z-.007,pillar+.099,u,h+rise+.04),
           (tail-.251,v-.012,z-.039,end-.382,u-.031,h+rise+.05),
           (tail,v-.027,z-.096,end-.162,u-.058,h+rise+.041),
           (end-.094,u-.078,h+rise+.024,end-.094,u-.078,h+rise+.024)],
          [G,P,P,P,P,P,P,P,G],[P,P,G,T,G,P if hatch else T,P if hatch else G,P,P],range(1,3))
    if model=='szlak_x':
        for lo,hi in [(.082,.867),(.951,1.654)]:
            box(T,0,(lo+hi)/2,z+.057,1.176,hi-lo,.027)
            box(G,0,(lo+hi)/2,z+.072,1.094,hi-lo-.081,.011)
    if classic:
        for y in (.186,1.582):
            box(T,0,y,z+.145,1.549,.087,.052)
        for side in (-1,1):
            box(C,side*.294,.899,z+.055,.017,1.388,.009)
    if hatch:
        box(T,0,1.423,z+.026,1.32,.343,.048)
        box(P,0,tail,z-.024,1.51,.252,.069)
        box(T,0,tail+.118,z-.049,1.44,.061,.036)
    else:
        for side in (-1,1):
            for y in (.02,pillar,tail-.35):
                box(T,side*(v-.063),y,z+.051,.065,.132,.107)
            box(T if classic else C,side*(v-.063),(tail-.35)/2,z+.112,.061,tail-.151,.054)
    box(D,0,-end-.012,.854,1.65,.038,.233 if classic else .161)
    for i in range(4 if classic else 1):
        box(C,0,-end-.036,.778+i*.05 if classic else .893,.779,.014,.017)
    box(T,0,-end-.016,.704,1.49 if hatch else 1.21,.051,.081)
    box(T,0,end+.009,.87,.601,.038,.182)
    box('white',0,end+.036,.87,.497,.022,.121)
    if model=='szlak_x':
        box('#84212a',0,end+.021,1.041,1.57,.034,.052)
    for side in (-1,1):
        box('light',side*.587,-end-.044,.862,.347,.026,.153 if classic else .083)
        box('amber',side*.788,-end-.045,.862,.048,.024,.126 if classic else .078)
        if not classic:
            box('light',side*.724,-end-.045,.804,.073,.021,.068)
        if classic:
            box('red',side*.728,end+.021,.925,.241,.045,.303)
            box('amber',side*.728,end+.049,.951,.223,.016,.063)
        else:
            box('red',side*.568,end+.039,1.042,.524,.043,.095)
            box('red',side*.739,end+.039,.961,.182,.043,.091)
            box('amber',side*.753,end+.067,.982,.133,.019,.032)
        box(T,side*(w+.003),pillar-.22,.889,.012,.014,.493)
        box(P,side*(w+.013),pillar-.346,h-.103,.039,.171,.044)
        if classic:
            box(T,side*w,(pillar-.22+b)/2,.774,.025,pillar-.22-b,.061)
            if side<0:
                box(T,-w,(a+b)/2,.774,.025,b-a-.013,.061,True)


series = {
    4: [('bis','slat','stack','d47b26','vents'), ('piatka','square','block','b53231','rubber'), ('szostka','oval','arc','e3bb2c','lip')],
    5: [('tik','square','stack','58a190','rubber'), ('lipa','slat','block','266892','rubber'), ('zajac','round','block','de8c32','bright')],
    6: [('beskid','flush','band','dda234','skirts'), ('plus','oval','stack','466cb3','lip'), ('mis','split','tower','9bb854','rails')],
    7: [('kant','quad','block','eddfbd','bright'), ('kant_k','quad','stack','92362c','rack'), ('jamnik','quad','block','254456','bright')],
    8: [('borewicz','quad','band','c34a30','rubber'), ('mazur','slat','arc','437e6c','lip'), ('stratos','twin','band','dfae38','wing')],
    9: [('mazur_s','slat','block','346194','bright'), ('mazur_k','slat','tower','8b353c','rails'), ('bursztyn','flush','stack','308787','rails')],
    10: [('fala','flush','arc','338e9c','lip'), ('fala_s','slat','block','963854','rubber'), ('kropka','oval','tower','dfb424','lip')],
    11: [('szosa','slat','band','982934','bright'), ('perla','blade','arc','5b778c','bright'), ('smuga','shield','dots','b32536','lip')],
    12: [('bawaria','kidney','arc','234675','rails'), ('morawa_rs',None,None,'7eb745',None), ('luk','shield','hook','978b79','bright')],
    13: [('grot','twin','band','b8251f','stripes'), ('zar_am','hidden','band','282531','scoop'), ('stolica_gt',None,None,'48769a',None)],
    14: [('morawa','slat','block','49799a','plain'), ('iskra','blade','hook','32a095','rails'), ('trakt','shield','arc','485566','bright')],
    15: [('wektor','flush','band','843848','plain'), ('step','square','stack','275748','rails'), ('kropla','round','stack','f5d894','bright')],
    16: [('odra','quad','block','c8612c','rack'), ('mewa','round','stack','74b6bf','bright'), ('bosto','round','stack','dda950','bright')],
    17: [('garbuska','round','dots','753637','bright'), ('stolica','round','block','497488','bright'), ('vistula','round','stack','63947c','rack')],
    18: [('tarpan','square','block','b5412a','plain'), ('puszcza','round','stack','596340','plain')],
}

fleet14 = {car[0] for n in range(14,19) for car in series[n]}


def fascia(model, nose, lamps, end, w, h):
    y = -end
    z = h-.264 if nose in ('hidden','twin') else h-.239
    modern = nose in ('shield','blade','split','kidney')
    span = w-.145
    if nose=='oval':
        ellipse(T,0,y-.018,z-.047,.238,.068)
        for i in range(-2,3):
            box(C,i*.056,y-.026,z-.048,.014,.013,.087)
    elif nose=='hidden':
        box(D,0,y-.024,z-.073,span*1.89,.041,.092)
    elif modern:
        for side in (-1,1):
            box(T,side*.723*span,y-.019,z,.466*span,.033,.162)
    else:
        box(D,0,y-.012,z,span*2,.034,.226)
    box(T,0,y-.018,.696,1.31*w,.052,.072)
    if nose in ('quad','round','slat','square'):
        for i in range(4):
            box(C if nose=='quad' else '#66676b',0,y-.034,z-.083+i*.052,
                span*(.72 if nose=='quad' else .94),.013,.014)
    if nose=='shield':
        for k,r in [(1,C),(.895,D)]:
            face(r,[(u*k,y-.04+(k-1)*.12,z+v*k) for u,v in
                 [(-.395,.092),(.395,.092),(.326,-.121),(0,-.224),(-.326,-.121)]],(0,-1,0))
        if model=='luk':
            box(C,0,y-.064,z-.04,.636,.021,.029)
            ellipse(C,0,y-.078,z-.04,.066,.066)
            ellipse(T,0,y-.083,z-.04,.051,.051)
        else:
            for i in range(3):
                box(T,0,y-.06,z-.107+i*.057,.477+i*.056,.015,.021)
    if nose=='kidney':
        for side in (-1,1):
            ellipse(C,side*.176,y-.048,z-.016,.165,.141)
            ellipse(D,side*.176,y-.055,z-.016,.146,.124)
            for i in range(-2,3):
                box('#626875',side*.176+i*.047,y-.063,z-.016,.015,.011,.217-.023*abs(i))
    if nose=='split':
        width = .52
        box(C,0,y-.035,z-.018,width,.025,.253)
        box(D,0,y-.052,z-.018,width-.042,.017,.217)
        for i in range(-5,6):
            box(T,i*width/12,y-.066,z-.018,.018,.013,.20)
        box(P,0,y-.076,z-.018,.041,.018,.254)
    if nose=='blade':
        box(T,0,y-.021,z-.11,.8,.034,.17)
        box(C,0,y-.037,z+.052,span*1.86,.015,.024)
        for i in range(3):
            box('#555960',0,y-.049,z-.166+i*.045,.73,.019,.013)
    for s in (-1,1):
        x = s*span
        if nose=='kidney':
            for k in (.588,.824):
                ellipse('light',x*k,y-.046,z,.088,.081)
                ellipse(T,x*k,y-.053,z,.061,.055)
        elif model=='mis':
            box('light',x*.716,y-.036,z,.29,.028,.213)
        elif nose in ('quad','round','oval'):
            for k in ([.54,.82] if nose=='quad' else [.742]):
                r = span*(.131 if nose=='quad' else .195)
                rx = r*1.17 if nose=='oval' and model!='plus' else r
                rz = r*.64 if nose=='oval' and model!='plus' else r
                ellipse(C,k*x,y-.036,z,rx,rz)
                ellipse('light',k*x,y-.042,z,rx-.018,rz-.018)
        elif nose=='twin':
            for k in (.52,.813):
                box('light',x*k,y-.035,z,.245*span,.018,.113)
        elif nose=='hidden':
            box(P,.72*x,y-.036,z+.041,.52*span,.026,.13)
            box('light',.72*x,y-.053,z-.061,.391*span,.019,.046)
        elif nose=='blade':
            strip('light',(x*.434,y-.044,z+.041),(x*.938,y-.044,z+.077),.043)
            strip('light',(x*.935,y-.044,z+.073),(x*.772,y-.044,z-.079),.044)
        elif model=='luk':
            ellipse('light',x*.714,y-.044,z,.194,.069,s*.08)
        elif modern or nose=='flush':
            face('light',[(s*u*span,y-.042,z+v) for u,v in
                 [(.49,.024),(.93,.083),(.905,-.042),(.632,-.065)]],(0,-1,0))
            if modern:
                box('light',.79*x,y-.052,z-.067,.223*span,.018,.027)
        else:
            box('light',x*.709,y-.035,z,span*(.32 if nose=='square' else .407),.02,.15)
        box('amber',x*.955,y-.044,z-.035,.052,.019,.087)
        rear = h-.156
        if lamps in ('stack','tower'):
            box('red',x*.869,end+.021,rear,.197,.049,.272)
            box('amber',x*.869,end+.051,rear+.045,.181,.019,.059)
            if lamps=='tower':
                box('red',x*.866,end-.062,h+.097,.116,.094,.291)
        elif lamps=='dots':
            for k in (.54,.834):
                ellipse(T,x*k,end+.019,rear,.123,.123)
                ellipse('red',x*k,end+.028,rear,.091,.091)
            box('amber',x*.69,end+.033,rear-.101,.127,.018,.039)
        else:
            thin = lamps in ('arc','hook')
            box('red',x*.69,end+.024,rear,span*.551,.05,.083 if thin else .17)
            if thin:
                box('red',x*.862,end+.024,rear-.056,.167,.049,.091)
            if lamps=='hook':
                box('red',x*.742,end+.028,rear-.107,.311,.041,.037)
            box('amber',x*.817,end+.056,rear+.018,.161,.019,.032)
    if lamps=='band':
        box('#93222c',0,end+.017,h-.156,.85*span,.034,.167)
    box(T,0,end+.018,.761,.562,.045,.157)
    box('white',0,end+.047,.761,.483,.021,.113)


profiles = {
    'bis':        (-.060,-.245,.194,.000,.128,'gutter','slots'),
    'piatka':     (-.024,-.115,.186,.035,.115,'fabric','rib'),
    'szostka':    ( .003,-.117,.261,.071,.188,'dome','fog'),
    'tik':        (-.049,-.107,.197,.025,.104,'gutter','tape'),
    'lipa':       (-.034,-.062,.224,.046,.128,'hatch','rib'),
    'zajac':      (-.066,-.153,.219,.009,.082,'gutter','rally'),
    'beskid':     (-.014,-.051,.292,.112,.226,'canopy','chin'),
    'plus':       (-.052,-.026,.291,.057,.206,'dome','fog'),
    'mis':        ( .039, .035,.166,.012,.104,'ribbed','clad'),
    'kant':       (-.044,-.111,.222,.005,.066,'gutter','bright'),
    'kant_k':     (-.034,-.085,.211,.009,.067,'load','bright'),
    'jamnik':     (-.031,-.084,.229,.000,.072,'vinyl','bright'),
    'borewicz':   (-.018,-.133,.269,.085,.124,'louvre','rally'),
    'mazur':      ( .015,-.072,.246,.076,.157,'hatch','chin'),
    'stratos':    ( .031,-.133,.295,.088,.187,'sport','vents'),
    'mazur_s':    (-.041,-.055,.221,.045,.147,'gutter','rib'),
    'mazur_k':    ( .008,-.018,.194,.026,.148,'ribbed','clad'),
    'bursztyn':   (-.012,-.083,.252,.073,.193,'load','fog'),
    'fala':       ( .013,-.092,.268,.108,.190,'dome','chin'),
    'fala_s':     (-.027,-.058,.252,.062,.197,'hatch','fog'),
    'kropka':     ( .037,-.026,.219,.121,.189,'canopy','tape'),
    'szosa':      (-.024,-.079,.242,.062,.112,'hatch','bright'),
    'perla':      ( .040,-.103,.291,.079,.218,'dome','blade'),
    'smuga':      ( .049,-.141,.311,.144,.203,'canopy','chin'),
    'bawaria':    ( .036,-.104,.263,.077,.124,'panorama','sport'),
    'luk':        ( .062,-.122,.339,.128,.187,'panorama','sport'),
    'grot':       (-.004,-.096,.354,.058,.203,'louvre','vents'),
    'zar_am':     ( .012,-.058,.328,.085,.186,'targa','gold'),
    'morawa':     ( .022, .000,.237,.075,.123,'gutter','rib'),
    'iskra':      ( .010, .000,.268,.116,.153,'panorama','chin'),
    'trakt':      ( .041, .000,.303,.093,.122,'panorama','blade'),
    'wektor':     ( .017, .000,.222,.056,.136,'hatch','plain'),
    'step':       (-.122, .000,.161,.015,.069,'hatch','field'),
    'kropla':     (-.034, .000,.283,.054,.148,'dome','plain'),
    'odra':       ( .027, .000,.178,.035,.092,'ribbed','field'),
    'mewa':       (-.070, .000,.231,.008,.163,'gutter','classic'),
    'bosto':      (-.087, .000,.185,.000,.129,'gutter','classic'),
    'garbuska':   (-.018, .000,.274,.007,.155,'gutter','classic'),
    'stolica':    (-.021, .000,.246,.024,.146,'gutter','classic'),
    'vistula':    (-.035, .000,.219,.014,.134,'gutter','classic'),
    'tarpan':     (-.123, .000,.144,.000,.055,'plain','field'),
    'puszcza':    (-.165, .000,.128,.000,.053,'plain','field'),
}


def roof_load(model, start, peak, z, v):
    """Fixed roof equipment in the same mesh as the carrier rails."""
    mid = (start+peak)/2
    if model=='kant_k':
        for i in range(-3,4):
            box('#99643b',i*.164,mid,z+.154,.124,peak-start-.244,.039)
        return
    if model=='mis':
        for x in (-.57,.57):
            box(T,x,mid,z+.142,.046,1.176,.059)
        for i in range(-2,3):
            box(T,0,mid+.278*i,z+.124,1.196,.036,.042)
        center = (.149,mid+.024,z+.215)
        def ring(i,r,h):
            return (center[0]+r*cos(i*pi/9),center[1]+r*sin(i*pi/9),center[2]+h)
        for i in range(18):
            face(T,[ring(i,.379,-.074),ring(i+1,.379,-.074),ring(i+1,.379,.063),
                    ring(i,.379,.063)],(cos(i*pi/9),sin(i*pi/9),0))
            face(D,[ring(i,.379,.063),ring(i+1,.379,.063),ring(i+1,.197,.069),
                    ring(i,.197,.069)],(0,0,1))
            face(C if i%3 else T,[ring(i,.197,.069),ring(i+1,.197,.069),ring(i,0,.068)],(0,0,1))
        box(T,-.391,mid,z+.197,.222,.842,.128)
        return
    if model=='mazur_k':
        for y in (mid-.61,mid+.61):
            box(C,0,y,z+.118,1.63,.081,.047)
        for x in (-.596,-.225):
            box('#d7d1b3',x,mid,z+.202,.049,2.185,.127)
        for i in range(-4,5):
            box('#b7b6ac',-.41,mid+.238*i,z+.192,.371,.038,.058)
        for y in (mid-.61,mid+.61):
            box('#c96c2d',-.41,y,z+.264,.496,.065,.028)
        return
    if model=='bursztyn':
        for y in (mid-.491,mid+.491):
            box(T,0,y,z+.109,v*2-.037,.081,.049)
        rows = [(-1.025,.203,.149),(-.727,.421,.261),(.036,.466,.331),
                (.771,.429,.293),(.957,.302,.179)]
        for s in (-1,1):
            def section(row):
                y,w,h = row
                return [(s*x+.077,mid+y,z+t) for x,t in
                        [(0,.106),(w,.129),(w*.861,h-.04),(0,h)]]
            for a,b in zip(rows,rows[1:]):
                lo,hi = section(a),section(b)
                for k in range(3):
                    face(T if k<2 else '#4e5761',[lo[k],hi[k],hi[k+1],lo[k+1]],(s,0,k-1))
            for r,d in [(rows[0],-1),(rows[-1],1)]:
                face(T,section(r),(0,d,0))


def greenhouse(model,rows,roles,sides):
    taper = {
        'bis':(.025,.003,.073), 'piatka':(.005,0,.008), 'szostka':(.047,.012,.104),
        'tik':(.013,.029,.016), 'lipa':(.027,0,.038), 'zajac':(.011,.005,.024),
        'beskid':(.133,.025,.089), 'plus':(.113,.016,.147), 'mis':(.024,.012,.014),
        'kant':(.014,0,.015), 'kant_k':(.013,0,.007), 'jamnik':(.049,0,.038),
        'borewicz':(.038,0,.119), 'mazur':(.073,.008,.076), 'stratos':(.028,.047,.142),
        'mazur_s':(.019,.011,.068), 'mazur_k':(.011,0,.008), 'bursztyn':(.043,0,.033),
        'fala':(.062,.019,.106),'fala_s':(.074,0,.038),'kropka':(.102,.011,.036),
        'szosa':(.031,0,.079),'perla':(.084,.017,.127),'smuga':(.075,.019,.162),
        'bawaria':(.025,0,.064),'luk':(.114,.026,.188),
        'grot':(.021,0,.14),'zar_am':(.062,0,.066),
        'morawa':(.034,.009,.094), 'iskra':(.081,.012,.139),
        'trakt':(.083,.017,.127), 'wektor':(.036,0,.057),
        'kropla':(.136,.008,.142)
    }
    front,center,rear = taper[model]
    first,last = rows[0][0],rows[-1][0]
    for i,(y,w,z,base,bw,h) in enumerate(rows):
        t = (y-first)/(last-first)
        width = center+(front-center)*max(0,1-2*t)**2+(rear-center)*max(0,2*t-1)**2
        inset = width*min(1,max(0,(z-h)*2.5))
        rows[i] = (y,w-inset,z,base,bw,h)
    if model=='plus':
        for i in range(1,len(rows)-1):
            y,w,z,base,bw,h = rows[i]
            rows[i] = (y,w,z+.109-.298*((y-.235)/1.397)**2,base,bw,h)
    if model in ('beskid','luk','smuga','plus','perla','fala'):
        for i in range(1,len(rows)-1):
            y,w,z,base,bw,h = rows[i]
            bow = .085*(abs(2*(y-first)/(last-first)-1)**2)
            rows[i] = (y,w,z-bow,base,bw,h)
    for i,role in enumerate(roles):
        if role!=P:
            continue
        if model=='kant':
            roles[i] = '#f6edce'
        elif model=='jamnik' and rows[i][0]>.19:
            roles[i] = '#423934'
        elif model=='beskid':
            roles[i] = G
        elif model=='smuga':
            roles[i] = T
        elif model=='fala':
            roles[i] = '#d8d6ca'
        elif model=='mazur_s':
            roles[i] = '#383743'
        elif model=='luk':
            roles[i] = G if i not in (2,len(roles)-3) else T
    if model in ('smuga','kropka','plus'):
        sides[-2] = T


def roof_details(model, rows, finish, start, peak, z, v):
    roof = [row[:3] for row in rows[1:-1]]
    def panel(role, x1,x2,y1,y2,offset):
        def at(x,y):
            width,height = interp(roof,y)
            return (x*width,y,height+.055-.013*abs(x)/.77+offset)
        stops = [y1]+[y for y,_,_ in roof if y1<y<y2]+[y2]
        for lo,hi in zip(stops,stops[1:]):
            for side in (-1,1):
                face(role,[at(side*x,y) for x,y in [(x1,lo),(x2,lo),(x2,hi),(x1,hi)]],(0,0,1))
    first,last = start+.082,peak-.145
    span = last-first
    if model=='grot':
        panel(T,.171,.634,first,last,.011)
    if model=='stratos':
        panel('#bf2c22',0,.175,first,last,.012)
        panel(T,.207,.261,first,last,.011)
    if model=='zajac':
        panel('#edddbe',.458,.651,first,last,.011)
    if model=='szostka':
        panel('#efede4',.274,.621,first,last,.009)
        panel('#bc372c',.648,.706,first,last,.009)
    if model=='mazur':
        panel(T,0,.746,first+.62*span,last,.008)
    if model=='szosa':
        panel('#927e64',0,.731,first+.604*span,last,.008)
    if model=='kropka':
        for lo,hi in [(.02,.46),(.549,.98)]:
            panel(G,.0,.721,first+lo*span,first+hi*span,.011)
    if model=='luk':
        panel(P,0,.09,first,last,.009)
    if model=='tik':
        for i in range(4):
            y = last-.091*i
            panel(T,0,.612,y-.045,y,.011)
    if finish in ('panorama','canopy','targa','hatch','fabric','sport') and model not in ('kropka','beskid','luk','smuga','stratos'):
        left,right = {
            'panorama': (.0,.89), 'canopy': (.0,1.), 'targa': (.05,.71),
            'hatch': (.09,.48), 'fabric': (.08,.94), 'sport': (.03,.59)
        }[finish]
        low,high = first+span*left, first+span*right
        panel(T,0,.739,low,high,.006)
        if finish!='fabric':
            panel(G,.067 if finish=='targa' else 0,.695,low+.031,high-.031,.011)
        if finish=='panorama':
            panel(T,0,.72,low+.45*(high-low),low+.45*(high-low)+.039,.016)
        if finish=='fabric':
            for i in range(3):
                panel('#4b4945',0,.724,high-.043*i-.023,high-.043*i,.013)
    if finish in ('ribbed','load'):
        for i in (.13,.36,.59):
            panel('#434447' if finish=='load' else T,i,i+.028,first+.25, last,.006)
    if finish in ('gutter','vinyl','load'):
        for s in (-1,1):
            for r,t in zip(roof[1:],roof[2:]):
                strip(C,(s*r[1],r[0],r[2]+.006),(s*t[1],t[0],t[2]+.006),.017)
    if finish=='louvre':
        rear = rows[-1]
        for i in range(7):
            t = (i+1)/8
            y = peak*(1-t)+rear[0]*t
            height = rows[-2][2]*(1-t)+rear[2]*t
            box(T,0,y,height+.059,2*(v-.048),.061,.026)
    if finish in ('dome','hatch','ribbed','sport','panorama'):
        y = last-.039
        top = interp(roof,y)[1]+.055
        strip(T,(0,y,top),(0,y+.142,top+.137),.018)
        box(T,0,y,top+.012,.066,.094,.035)


def equipment(model, detail, profile, ax, radius, a,b,w,h):
    end = profile[-1][0]
    def bonnet(x,y):
        width,_,crown = interp(profile,y)
        return (x,y,crown-.014*abs(x)/(.48*width)+.009)
    for s in (-1,1):
        if model in ('szostka','zajac','stratos'):
            lo,hi,color = {'szostka':(.274,.621,'#efede4'), 'zajac':(.458,.651,'#edddbe'),
                           'stratos':(0,.175,'#bf2c22')}[model]
            for p,q in [(-end+.177,-ax),(-ax,a-.253)]:
                face(color,[bonnet(s*x*w*.69,y) for x,y in [(lo,p),(hi,p),(hi,q),(lo,q)]],(0,0,1))
        if detail in ('vents','slots','gold'):
            for i in range(5):
                y = -ax-.153+i*.079
                strip(T if detail!='gold' else 'gold',bonnet(s*.186,y),bonnet(s*.402,y-.056),.026)
        if detail in ('bright','rib','blade','sport'):
            x = s*w*.421
            for y1,y2 in [(-end+.246,-ax),(-ax,a-.156)]:
                strip(C if detail=='bright' else T,bonnet(x,y1),bonnet(x,y2),.013)
        if detail in ('rally','fog'):
            x = s*(.276 if detail=='rally' else .569)
            z = .769 if detail=='rally' else .72
            r = .113 if detail=='rally' else .066
            ellipse(T,x,-end-.062,z,r,r)
            ellipse('#ffe3a2',x,-end-.069,z,r*.794,r*.794)
            if detail=='rally':
                strip(C,(x,-end-.056,.619),(x,-end-.056,.72),.032)
        if detail in ('sport','blade','chin'):
            box(D,s*(w-.326),-end-.031,.719,.286,.043,.115)
            box(C if detail=='blade' else '#555860',s*(w-.326),-end-.057,.722,.223,.014,.026)
        if detail in ('sport','chin','gold','vents','clad'):
            for lo,hi,moving in [(a,b,True),(b,ax-radius,False)]:
                if (moving and s>0) or hi-lo<.025:
                    continue
                box(T,s*w,(lo+hi)/2,.436,.048,hi-lo-.012,.128 if detail=='clad' else .068,moving)
                if detail in ('gold','vents'):
                    box('gold' if detail=='gold' else '#bc3027',s*(w+.026),(lo+hi)/2,.444,.009,hi-lo-.012,.019,moving)
        if detail=='tape':
            for i,color in enumerate(('#323336','#c33928')):
                if s<0:
                    box(color,-w-.011,(a+b)/2,.665+i*.046,.018,b-a-.019,.034,True)
                box(color,s*(w+.009),(b+ax-radius)/2,.665+i*.046,.018,ax-radius-b-.019,.034)
        if detail in ('clad','rally','vents'):
            for center in (-ax,ax):
                for i in range(12):
                    def arch(j):
                        y = center+radius*cos(j*pi/12)
                        x = interp(profile,y)[0]+.028*sin(j*pi/12)
                        return (s*x,y,.417+(radius+.035)*sin(j*pi/12))
                    strip(T,arch(i),arch(i+1),.027)
        if detail in ('gold','sport','vents','blade'):
            for x in (.574,.677):
                ellipse(C,s*x,end+.053,.401,.049,.043)
                ellipse(D,s*x,end+.06,.401,.036,.031)
        if model in ('kant','kant_k','jamnik'):
            box(T,s*.514,-end-.067,.588,.061,.041,.203)
            box(T,s*.514,end+.065,.588,.061,.041,.203)
    if detail in ('sport','blade','vents','gold','chin'):
        box(T,0,-end-.015,.422,1.76*w,.123,.062)
    if model=='zar_am':
        for i in range(3):
            box(T,0,end+.054,h-.208+i*.058,1.625,.011,.014)
    if model=='grot':
        box('#93222c',0,end+.036,h-.156,.76,.012,.152)
    if model=='szosa':
        box(C,0,-end-.05,h-.132,.766,.022,.021)


def stolica_gt():
    hull([(-2.76,.759,.845,.923),(-2.665,.948,.934,1.006),
          (-2.404,1.033,1.026,1.055),(-1.72,1.092,1.133,1.104),
          (-1.046,1.024,1.038,1.118),(-.755,1.02,1.032,1.115),
          (.185,.996,1.036,1.12),(.753,1.02,1.083,1.164),
          (1.312,1.095,1.173,1.223),(1.72,1.103,1.206,1.254),
          (2.257,1.09,1.173,1.194),(2.581,1.004,1.142,1.168),
          (2.739,.842,1.041,1.115)],1.718,.535,(-.755,.753),.048)
    cabin([(-.885,.844,1.095,-.885,.844,1.095),
           (-.543,.736,1.404,-.816,.852,1.083),
           (-.029,.634,1.696,-.755,.87,1.078),
           (.079,.619,1.743,-.655,.872,1.078),
           (.495,.608,1.777,.43,.854,1.103),
           (.697,.601,1.758,.753,.866,1.129),
           (.803,.587,1.732,.852,.873,1.143),
           (1.106,.546,1.654,1.37,.875,1.224),
           (1.73,.516,1.391,1.971,.826,1.235),
           (2.049,.541,1.196,2.049,.541,1.196)],
          [G,G,P,P,P,P,G,G,G],[P,P,P,G,G,P,P,P,P],range(2,5))
    for y,z,y2,z2 in [(.802,1.794,1.106,1.716),(1.106,1.716,1.73,1.454),
                       (1.73,1.454,2.05,1.26)]:
        strip(P,(0,y,z),(0,y2,z2),.089)
        strip(C,(0,y,z+.045),(0,y2,z2+.045),.017)
    for side in (-1,1):
        sections = [(-2.562,.11,1.032,1.042),(-2.08,.264,1.084,1.18),
                    (-1.54,.327,1.117,1.232),(-.894,.432,1.122,1.136)]
        for (y,w,b,t),(yy,ww,bb,tt) in zip(sections,sections[1:]):
            face(P,[(0,y,t),(side*w,y,t-.009),(side*ww,yy,tt-.009),(0,yy,tt)],(0,0,1))
            face(P,[(side*w,y,t-.009),(side*(w+.105),y,b-.026),
                    (side*(ww+.105),yy,bb-.026),(side*ww,yy,tt-.009)],(side,0,1))
        for i in range(3):
            strip(D,(side*.431,-1.7+.111*i,1.123),(side*.751,-1.82+.111*i,1.155),.046)
        face(T,[(side*1.04,-1.116,.954),(side*1.028,-.822,.921),
                (side*1.028,-.822,.533),(side*1.046,-1.11,.708)],(side,0,0))
        for i in range(3):
            strip(C,(side*1.048,-1.074,.909-i*.078),(side*1.035,-.85,.88-i*.106),.021)
        strip(C,(side*.632,.063,1.748),(side*.607,.697,1.765),.023)
        x = side*.752
        lamp_bucket(x,-2.712,.896,.207,.19,.27)
        for role,depth,r in [(C,-2.745,.179),(T,-2.759,.155),('light',-2.778,.129)]:
            ellipse(role,x,depth,.896,r,r*.951,.27)
        box('amber',x,-2.741,.688,.18,.043,.039)
        box(T,side*.73,2.729,.906,.408,.061,.274)
        for j in range(3):
            box('red',side*(.58+j*.121),2.772,.911,.073,.035,.224-j*.03)
        box('amber',side*.713,2.775,.753,.262,.031,.034)
        ellipse(C,side*.704,2.746,.427,.126,.055)
        ellipse(D,side*.704,2.761,.427,.101,.038)
    ellipse(C,0,-2.775,.785,.562,.164)
    ellipse(D,0,-2.789,.785,.533,.143)
    for i in range(-5,6):
        box(C,i*.088,-2.801,.785,.016,.018,.247*sqrt(1-(i/6)**2))
    strip(C,(0,-2.551,1.057),(0,-2.087,1.194),.021)
    strip(C,(0,-2.087,1.194),(0,-1.539,1.246),.021)
    box(T,0,2.742,.821,.612,.046,.183)
    box('white',0,2.771,.821,.516,.028,.137)
    return [-.755,.753,1.02,.949]


def morawa_rs():
    hull([(-2.646,.902,.98,1.02),(-2.502,1.012,1.005,1.092),
          (-1.638,1.031,1.099,1.186),(-1.071,1.042,1.154,1.218),
          (.056,1.042,1.174,1.241),(1.031,1.041,1.203,1.27),
          (1.638,1.036,1.222,1.282),(2.455,1.014,1.242,1.301),
          (2.645,.914,1.214,1.274)],1.638,.522,(-1.071,.056),.033)
    cabin([(-1.429,.865,1.186,-1.429,.865,1.186),
           (-.639,.766,1.851,-1.071,.891,1.199),
           (-.542,.769,1.918,-.996,.891,1.2),
           (.032,.773,1.969,.056,.891,1.219),
           (.132,.773,1.967,.159,.89,1.222),
           (.993,.76,1.939,1.19,.882,1.255),
           (1.067,.751,1.921,1.276,.877,1.257),
           (1.263,.722,1.864,1.85,.858,1.278),
           (1.35,.711,1.81,2.11,.839,1.28),
           (2.287,.813,1.29,2.287,.813,1.29)],
          [G,P,T,T,T,T,T,P,G],[P,P,G,T,G,T,G,P,P],range(1,3))
    red = '#d42b2d'
    for s in (-1,1):
        for a,b in [((.764,-.544,1.92),(.774,.035,1.976)),
                    ((.774,.035,1.976),(.762,.992,1.948)),
                    ((.762,.992,1.948),(.723,1.265,1.872))]:
            strip(P,(s*a[0],*a[1:]),(s*b[0],*b[1:]),.061)
        box(T,s*1.044,1.083,.926,.011,.014,.512)
        box(P,s*1.053,.941,1.064,.04,.183,.042)
        for lo,hi,moving in [(-1.071,.056,True),(.056,1.108,False)]:
            if moving and s>0:
                continue
            box(T,s*1.039,(lo+hi)/2,.462,.056,hi-lo-.012,.119,moving)
            box(red,s*1.071,(lo+hi)/2,.48,.012,hi-lo-.012,.031,moving)
        face('light',[(s*x,-2.675,z) for x,z in
                       [(.491,.942),(.912,.998),(.887,.883),(.582,.847)]],(0,-1,0))
        box('amber',s*.858,-2.68,.846,.137,.025,.038)
        box(D,s*.735,-2.656,.688,.326,.047,.179)
        box('light',s*.762,-2.687,.721,.218,.019,.032)
        strip(T,(s*.506,-2.511,1.082),(s*.748,-1.554,1.161),.013)
        strip('red',(s*.361,2.674,1.115),(s*.888,2.674,1.145),.064)
        strip('red',(s*.888,2.674,1.145),(s*.694,2.674,.982),.061)
        box('amber',s*.741,2.691,1.051,.174,.017,.031)
        box(C,s*.693,2.65,.421,.237,.081,.078)
        box(D,s*.693,2.697,.421,.214,.018,.058)
    box(D,0,-2.66,.86,.956,.052,.273)
    for j in range(-6,7):
        box('#484950',j*.069,-2.694,.864,.024,.021,.252)
    box(red,0,-2.696,.754,.933,.017,.032)
    box(T,0,-2.653,.456,1.924,.119,.078)
    box(T,0,2.528,1.328,1.823,.153,.064)
    box(T,0,2.648,.872,.601,.039,.159)
    box('white',0,2.674,.872,.524,.028,.129)
    strip(T,(0,1.018,1.998),(0,1.175,2.119),.035)
    return [-1.071,.056,1.042,1.04]


def shape_overhangs(model, end, axle):
    tapers = {
        'szostka': (.097,.094), 'plus': (.167,.142), 'beskid': (.187,.063),
        'kropka': (.121,.039), 'fala': (.084,.163), 'fala_s': (.084,.047),
        'perla': (.149,.076), 'smuga': (.106,.151), 'luk': (.168,.186),
        'bawaria': (.075,.042), 'stratos': (.096,.064), 'zar_am': (.17,.063),
        'mazur': (.053,.115), 'bursztyn': (.085,.036),
        'morawa': (.066,.047), 'iskra': (.109,.069), 'trakt': (.099,.117),
        'wektor': (.123,.084), 'kropla': (.172,.158),
        'mewa': (.121,.118), 'bosto': (.096,.015), 'garbuska': (.122,.178),
        'stolica': (.092,.083), 'vistula': (.084,.023),
    }
    if model not in tapers:
        return
    front,back = tapers[model]
    def taper(p):
        x,y,z = p
        distance = min(1,max(0,(abs(y)-axle)/(end-axle)))
        amount = (front if y<0 else back)*distance**2.5
        return (x*(1-amount),y,z)
    for i,(role,points) in enumerate(groups[0]):
        groups[0][i] = role,[taper(p) for p in points]


def classic_face(model,end,w,h,lamps):
    small = model in ('mewa','bosto','kropla')
    city = model=='kropla'
    level = h-(.218 if small else .207)
    if city:
        box(C,0,-end-.027,level,.679,.033,.041)
        ellipse(C,0,-end-.053,level,.087,.086)
        ellipse('#842c39',0,-end-.061,level,.066,.066)
        box(T,0,-end-.022,.692,1.08,.054,.126)
    else:
        half = w*(.447 if small else .469)
        if small:
            ellipse(C,0,-end-.019,level-.054,half,.154)
            ellipse(D,0,-end-.026,level-.054,half-.023,.131)
            for i in range(-4,5):
                box(C,i*.069,-end-.032,level-.054,.015,.013,.236-.009*i*i)
        else:
            box(T,0,-end-.014,level-.063,2*half,.049,.309)
            for i in range(4):
                box(C,0,-end-.045,level-.19+i*.081,2*half-.046*abs(i-2),.021,.031)
            box(C,0,-end-.058,level-.064,.067,.028,.332)
    for s in (-1,1):
        x = s*(w-.269)
        r = .147 if small else .171
        lamp_bucket(x,-end-.043,level,r+.022,r+.022,.17)
        ellipse(C,x,-end-.049,level,r,r,.17)
        ellipse('light',x,-end-.058,level,r-.023,r-.023,.17)
        ellipse('amber',x,-end-.038,level-.213,.063,.042)
        x = s*(w-.231)
        if lamps=='dots':
            ellipse(C,x,end+.021,h-.228,.124,.124)
            ellipse('red',x,end+.03,h-.228,.092,.092)
            ellipse('amber',x,end+.03,h-.379,.063,.04)
        else:
            dx,dz = (.306,.148) if lamps=='block' else (.169,.261)
            box(C,x,end+.012,h-.188,dx+.034,.036,dz+.033)
            box('red',x,end+.036,h-.188,dx,.027,dz)
            box('amber',x,end+.055,h-.188+dz*.23,dx-.013,.012,.046)
    box(T,0,end+.017,.778,.532,.045,.147)
    box('white',0,end+.046,.778,.484,.017,.114)


def spare(end,h):
    cx = .17
    rings = [(.393,0),(.449,.034),(.449,.179),(.408,.213),(.261,.213),(.241,.184),(.107,.184)]
    def at(i,ring):
        radius,offset = ring
        return (cx+radius*cos(i*pi/14),end+offset,h+.128+radius*sin(i*pi/14))
    for j,(r,t) in enumerate(zip(rings,rings[1:])):
        for i in range(28):
            mid = (i+.5)*pi/14
            hint = ((t[1]-r[1])*cos(mid),r[0]-t[0],(t[1]-r[1])*sin(mid))
            face([T,D,T,D,C,'#7f8485'][j],[at(i,r),at(i+1,r),at(i+1,t),at(i,t)],hint)
    ellipse(T,cx,end+.19,h+.128,.112,.112)


def field_gear(model,rows,start,peak,v,z,h,end,w):
    if model=='step':
        spare(end,h)
        roof_details(model,rows,'hatch',start,peak,z,v)
    if model in ('step','odra'):
        for y in (start+.228,peak-.234):
            for s in (-1,1):
                box(T,s*(v-.105),y,z+.046,.078,.115,.133)
            box(C if model=='step' else T,0,y,z+.124,2*v,.079,.047)
        if model=='odra':
            for i in range(4):
                x = (i-1.5)*.298
                box(T,x,start+.206,z+.234,.243,.119,.18)
                box('#ffdd96',x,start+.144,z+.234,.192,.019,.136)
            box(P,0,-end+.819,h+.063,.588,.743,.122)
            box(T,0,-end+.438,h+.074,.475,.029,.063)
        else:
            for s in (-1,1):
                box(T,s*(v-.105),(start+peak)/2,z+.083,.052,peak-start-.238,.055)
    if model=='puszcza':
        box('#363c31',0,start+.729,z+.073,.872,.841,.06)
        box('#6e745b',0,start+.729,z+.109,.792,.766,.032)
        for s in (-1,1):
            box(T,s*.615,-end-.048,.805,.07,.07,.503)
            box(T,s*.594,peak-.566,z+.055,.134,.687,.063)
        box(T,0,-end-.059,1.043,1.29,.054,.058)
        for i in range(-3,4):
            box(T,i*.085,-end+.504,h+.028,.034,.351,.054)
        r,t = rows[:2]
        strip(P,(0,r[0],r[2]+.055),(0,t[0],t[2]+.055),.047)
    if model=='tarpan':
        for i in range(4):
            y = .601+i*.559
            box('#353831',0,y,z+.045,1.79,.041,.046)
            length = .135 if i in (1,2) else .346
            for s in (-1,1):
                box(T,s*(w+(.027 if i==2 else .002)),y,h-.045-length*.5,.04,.043,length)
        box(T,0,end+.015,h-.021,1.713,.026,.037)


def traditional_body(row,model,nose,lamps,trim,ax,tyre,radius,end,w,a,b,h,z):
    style,_,_,_,front,rear,slope,rake,corner = row[:9]
    _,_,inset,rise,drop,finish,detail = profiles[model]
    classic = detail=='classic'
    panel = style=='panel'
    hump = model=='garbuska'
    long_roof = panel or style in ('field','estate')
    v = w-inset
    u = w-.146
    profile = [(-end,w-min(.139,corner*.57),h-drop,h-drop+.064),
               (-end+corner,w-.036,h-drop*.5,h-drop*.5+.082),
               (-ax,w-.013,h-.029,h+(.095 if classic else .028)),
               (a,w,h,h+.064),(b,w,h,h+.064),(ax,w,h+rise,h+rise+.064),
               (end-.252,w-.021,h+rise,h+rise+.051),
               (end,w-(.127 if not long_roof else .067),h-(.082 if hump else .013),h+.024)]
    hull(profile,ax,radius,(a,b),.046 if classic else .048,tyre,classic,not classic)
    start = a+slope*1.14
    base = min(end-.083,rear*1.14)
    peak = base-max(.127,rake*1.14)
    wind = min(front*1.14,a-.095)
    belt = h+.046
    cowl = interp(profile,wind)[1]+.044
    cab = z-(.315 if panel else 0)
    rows = [(wind,u-.012,cowl,wind,u-.012,cowl),
            (start-.064,v-.022,cab-(.136 if classic else .068),a,u,belt),
            (start+.051,v,cab-.042,a+.088,u,belt),
            (b-.042,v,cab,b,u,belt),(b+.059,v,cab-.003,b+.097,u,belt)]
    sides = [P,P,G,T if not panel else P]
    if panel:
        rows.extend([(b+.217,v+.034,z-.056,b+.165,u,belt),
                     (b+.287,v+.034,z,b+.269,u,belt)])
        sides.extend([P,P])
    elif long_roof:
        for i in (0,.101):
            rows.append((ax-.435+i,v,z,ax-.372+i,u,belt+rise))
        sides.extend([G,P])
    if hump:
        rows.extend([(.996,v-.064,z-.142,1.317,u-.019,belt+.054),
                     (1.312,v-.113,z-.283,1.548,u-.041,belt+.061),
                     (1.778,v-.15,z-.54,1.979,u-.096,belt+.047),
                     (2.116,v-.23,z-.798,2.211,u-.193,belt),
                     (base,u-.312,h+.041,base,u-.312,h+.041)])
        sides.extend([G,P,P,P,P])
    else:
        shoulder = base-(.213 if long_roof else .365)
        rows.extend([(peak-.128,v-.01,z-(.016 if long_roof else .059),shoulder,u-.01,belt+rise),
                     (peak,v-.026,z-(.075 if long_roof else .169),base-.113,u-.045,belt+rise),
                     (base,u-.055,h+rise+.04,base,u-.055,h+rise+.04)])
        sides.extend([P if panel else G,P,P])
    roof_color = {'mewa':'#f1deb1','bosto':'#ddd6bd','stolica':'#523b32',
                  'puszcza':'#454c3d'}.get(model,P)
    roles = [G]+[roof_color]*(len(rows)-2)
    if panel:
        roles[1:4] = [P]*3
        roles[-1] = P
        if model=='tarpan':
            roles[4:] = ['#56584a']*(len(roles)-4)
            sides[4:] = ['#56584a']*(len(sides)-4)
    elif hump:
        roles[-3] = G
    else:
        roles[-1] = G
    if classic:
        for i in range(1,len(rows)-1):
            y,x,top,base_y,bw,bh = rows[i]
            bow = max(0,1-(y-start)/.64)**2 if not panel else 0
            if not long_roof:
                bow += max(0,1-(peak-y)/.72)**2 if not hump else 0
            rows[i] = (y,x-.052*bow,top-.026*bow,base_y,bw,bh)
    cabin(rows,roles,sides,range(1,3))
    if classic:
        classic_face(model,end,w,h,lamps)
        roof_details(model,rows,finish,start,peak,z,v)
        for r,t in zip(profile[:3],profile[1:4]):
            strip(C,(0,r[0],r[3]+.005),(0,t[0],t[3]+.005),.025)
        if not panel:
            for s in (-1,1):
                for i in range(1,len(sides)):
                    if sides[i]!=G or (i==2 and s>0):
                        continue
                    r,t = rows[i:i+2]
                    strip(C,(s*(r[4]+.012),r[3],r[5]-.012),(s*(t[4]+.012),t[3],t[5]-.012),.023,i==2)
        if model in ('garbuska','stolica','vistula'):
            for s in (-1,1):
                for y in (-end-.043,end+.048):
                    box(C,s*.531,y,.614,.071,.061,.284)
                for i in range(5):
                    y = -ax+.223+i*.055
                    top = interp(profile,y)[2]
                    strip(T,(s*.201,y,top-.002),(s*.403,y,top-.008),.014)
        if hump:
            for r,t in zip(rows[-3:],rows[-2:]):
                strip(C,(0,r[0],r[2]+.057),(0,t[0],t[2]+.057),.027)
        if model=='vistula':
            for y in (start+.344,peak-.381):
                box(C,0,y,z+.092,2*v,.057,.046)
                for s in (-1,1):
                    box(T,s*(v-.074),y,z+.028,.063,.097,.092)
            for s in (-1,1):
                box('#9e633c',s*.343,(start+peak)/2,z+.141,.203,peak-start-.21,.058)
    else:
        fascia(model,nose,lamps,end,w,h)
        field_gear(model,rows,start,peak,v,z,h,end,w)
    if panel:
        strip(T,(0,peak,rows[-2][2]+.055),(0,base,rows[-1][2]+.055),.021)
        box(T,0,end+.018,h-.262,.021,.027,.519)
        if model=='bosto':
            for i in range(3):
                box(C,0,b+.557+i*.463,z+.049,1.165,.046,.039)
            for s in (-1,1):
                for i in (0,.101):
                    box(P,s*(u+.02),b+.871,h+.319+i,.054,1.008,.037)
    for s in (-1,1):
        if not panel and model!='mewa':
            seam = ax-radius-.035
            box(T,s*w,seam,h-.326,.014,.017,.487)
            box(C if classic else T,s*(w+.014),seam-.131,h-.137,.043,.186,.045)
        for lo,hi,moving in [(a,b,True),(b,ax-radius-.021,False)]:
            if (moving and s>0) or hi-lo<.036:
                continue
            box(C if classic else T,s*(w+.009),(lo+hi)/2,h-.275 if classic else .429,
                .026,hi-lo-.022,.036 if classic else .105,moving)
    shape_overhangs(model,end,ax)
    if model=='step':
        for i,(role,points) in enumerate(groups[0]):
            groups[0][i] = role,[(x,y-.159*min(1,max(0,(y-ax-radius)/(end-ax-radius))),height)
                                for x,y,height in points]
    return [round(n,5) for n in (a,b,w,h-.134)]


def fleet_body(row, model, nose, lamps, trim):
    style,length,width,roof,front,rear,slope,rake,corner = row[:9]
    end,w,ax = length*.57-.038,width*.57,length*.3477
    scale_y = 1.85*1.09
    tyre = (.35 if style in ('field','panel') else max(.25,min(.32,width*.17)))*(1+scale_y)/2
    radius = tyre+.046
    new = model in fleet14
    coupe = style=='coupe'
    long_door = coupe or style in ('mini','vent','panel') or model in ('beskid','zajac','mewa','kropla')
    wagon = style in ('estate','rails')
    a = max(front*1.14,-ax+radius+.039)
    b = min(ax-radius-.054,a+(1.414 if coupe else 1.197 if long_door else 1.071))
    shoulder,roof_shift,inset,rise,drop,finish,detail = profiles[model]
    h = max(roof*1.013+shoulder,radius+.56)
    z = roof*2.0165-.332+roof_shift
    if new:
        z = .26+(roof-.26)*scale_y-.055+roof_shift
        h = max(h,tyre+radius+.223)
        if detail in ('classic','field'):
            return traditional_body(row,model,nose,lamps,trim,ax,tyre,radius,end,w,a,b,h,z)
    u,v = w-.151,w-inset
    rounded = finish in ('canopy','dome','panorama')
    nose_width = w-min(.206,corner*(.94 if rounded else .66))
    profile = [(-end,nose_width,h-drop,h-drop+.064),
          (-end+corner*.96,w-.034,h-drop*.54,h-drop*.54+.063),
          (-ax,w-.008,h-.043,h+.019),(a,w,h,h+.064),(b,w,h,h+.064),
          (ax,w,h+rise,h+rise+.061),(end-.174,w-.015,h+rise,h+rise+.061),
          (end,w-.105,h-.019,h+.037)]
    hull(profile,ax,radius,(a,b),.044 if coupe else .029,tyre if new else None,cladding=model=='iskra')
    base = min(end-.096,rear*1.14)
    peak = max(b+.37,base-rake*1.14)
    start = min(a+slope*1.14,b-.386)
    if model in ('piatka','tik','mis','kant_k','jamnik'):
        start -= .095
        peak = min(base-.105,peak+.093)
    if model in ('plus','beskid','smuga','luk','szostka'):
        peak -= min(.127,peak-b-.369)
    if model=='bis':
        peak -= .112
    if model in ('tik','mis','mazur_k','lipa'):
        peak = base-.113
    if model in ('stratos','luk','perla'):
        peak = max(b+.375,peak-.187)
    if model in ('plus','fala','kropka'):
        start = min(start+.083,b-.316)
    belt = h+.046
    windscreen = front*1.14-.058
    if model=='beskid':
        windscreen -= .29
    elif model=='plus':
        windscreen -= .245
        peak -= .157
    elif model=='szostka':
        windscreen += .067
    elif model=='luk':
        windscreen -= .176
        base += .137
    elif rounded:
        windscreen -= .107
    cowl = interp(profile,windscreen)[1]+.044
    sill = interp(profile,base)[1]+.044
    rows = [(windscreen,u-.025,cowl,windscreen,u-.025,cowl),
            (start-.068,v-.009,z-.098,a,u,belt),
            (start+.039,v,z-.033,a+.079,u,belt),
            (b-.047,v,z,b,u,belt),(b+.042,v,z,b+.084,u,belt+.005)]
    sides = [P,P,G,T]
    if wagon or style=='limo':
        mid = b+(peak-b)*.539
        for offset in (0,.081):
            rows.append((mid+offset,v,z,mid+.127+offset,u,belt+rise*.64))
        sides.extend([G,T])
    rows.extend([(peak-.117,v-.019,z-.04,base-.29,u-.021,belt+rise),
                 (peak,v-.03,z-.097,base-.121,u-.059,belt+rise),
                 (base,u-.066,sill,base,u-.066,sill)])
    sides.extend([G,P,P])
    if model in ('luk','smuga','grot','zar_am'):
        rows[-3] = (peak-.144,v-.031,z-.078,base-.481,u-.038,belt+rise)
        rows[-2] = (peak,v-.055,z-.164,base-.168,u-.067,belt+rise)
    if model in ('plus','szostka','fala','smuga','luk','kropka'):
        r = rows[-3]
        rows[-3] = (r[0]-.038,r[1]-.016,r[2]-.044,r[3]-.118,r[4],r[5]+.097)
    if rounded:
        rows[1] = (start-.068,v-.021,z-.146,a,u,belt)
        rows[2] = (start+.039,v,z-.061,a+.079,u,belt)
        if model=='smuga':
            sides[-3] = T
    roof_roles = [G]+[P]*(len(rows)-3)+[G]
    if rounded or model in ('szostka','fala','kropka'):
        r,t = rows[-2:]
        rows.insert(-1,((r[0]+t[0])*.5+.066,(r[1]+t[1])*.5,(r[2]+t[2])*.5+.028,
                        (r[3]+t[3])*.5,(r[4]+t[4])*.5,(r[5]+t[5])*.5))
        roof_roles.append(G)
        sides.append(P)
    door_indices = range(1,3)
    if rounded:
        r,t = rows[:2]
        rows.insert(1,((r[0]+t[0])*.5-.069,(r[1]+t[1])*.5+.011,(r[2]+t[2])*.5+.036,
                       (r[3]+t[3])*.5,(r[4]+t[4])*.5,(r[5]+t[5])*.5))
        roof_roles.insert(0,G)
        sides.insert(0,P)
        door_indices = range(2,4)
    greenhouse(model,rows,roof_roles,sides)
    if model=='kropla':
        roof_roles = ['#842c39' if role==P else role for role in roof_roles]
    cabin(rows,roof_roles,sides,door_indices)
    for r,t in zip(rows[door_indices.stop:],rows[door_indices.stop+1:]):
        for side in (-1,1):
            def waist(station):
                _,_,_,y,x,height = station
                return [(side*(x+.015),y,height-.046),
                        (side*(x+.014),y,interp(profile,y)[1]-.018)]
            if max(r[5]-interp(profile,r[3])[1],t[5]-interp(profile,t[3])[1])>.065:
                face(P,waist(r)+waist(t)[::-1],(side,0,0))
    roof_details(model,rows,finish,start,peak,z,v)
    roof_load(model,start,peak,z,v)
    equipment(model,detail,profile,ax,radius,a,b,w,h)
    if model=='kropla':
        for i in range(4):
            r = rows[-4]
            y = r[0]-.065-i*.065
            top = interp([p[:3] for p in rows],y)[1]
            box('#572133',0,y,top+.057,.73,.027,.014)
        classic_face(model,end,w,h,lamps)
    else:
        fascia(model,nose,lamps,end,w,h)
    if model=='morawa':
        for i in range(-5,6):
            box(C,i*.064,-end-.048,h-.24,.017,.016,.17)
        box(C,0,-end-.049,h-.134,.795,.017,.023)
    if model=='iskra':
        box(T,0,peak-.083,z-.016,1.51,.226,.059)
        box('#93222c',0,peak+.03,z-.022,.88,.014,.024)
    if model=='wektor':
        box(T,0,end-.108,h+rise+.06,1.41,.119,.052)
    seam = min(ax-radius+.009,base-.336)
    if style=='limo':
        seam = mid+.154
    for s in (-1,1):
        if not long_door:
            for edge in ([seam,ax-radius] if style=='limo' else [seam]):
                box(T,s*w,edge,h-.283,.014,.013,.388)
                box(C if row[12] else P,s*(w+.011),edge-.121,h-.127,.036,.169,.041)
        if trim in ('bright','rubber','rack','skirts'):
            metal = trim in ('bright','rack')
            for lo,hi,panel in [(a,b,True),(b,ax-radius,False)]:
                if (panel and s>0) or hi-lo<.031:
                    continue
                box(C if metal else T,s*(w+.006),(lo+hi)/2,h-.298 if trim!='skirts' else .481,
                    .019,hi-lo-.016,.028 if metal else .078,panel)
        if trim in ('rails','rack'):
            for y in (start+.167,peak-.177):
                box(T,s*(v-.051),y,z+.036,.055,.092,.13)
                if trim=='rack' and s<0:
                    box(C,0,y,z+.118,2*v,.053,.04)
            box(C if trim=='rack' else T,s*(v-.051),(start+peak)/2,z+.091,.055,peak-start-.149,.053)
        if trim=='vents':
            for j in range(4):
                box(T,s*(w-.009),ax+.212+j*.051,h-.132,.025,.025,.135)
        if trim=='stripes':
            for p,q in [(-end+corner*.96,-ax),(-ax,a)]:
                face(T,[(s*x,y,interp(profile,y)[2]+.006) for x,y in
                        [(.113,p),(.409,p),(.409,q),(.113,q)]],(0,0,1))

    if trim=='scoop':
        box(P,0,-ax,h+.04,.512,.72,.127)
        box(D,0,-ax-.364,h+.067,.421,.017,.054)
    if model=='kant_k':
        for y in (.16,.54,.92):
            box(C,0,y,z+.118,2*v,.033,.031)
    if trim in ('wing','stripes','scoop'):
        for s in (-1,1):
            box(T,s*.554,end-.141,h+.119,.081,.119,.159)
        box(P,0,end-.128,h+.218,1.79*w,.207,.064)
    if model in ('luk','perla','bawaria','smuga'):
        for side in (-1,1):
            for index in range(door_indices.start, len(rows)-2):
                moving = index in door_indices
                if moving and side>0:
                    continue
                r,t = rows[index:index+2]
                strip(C,(side*(r[4]+.01),r[3],r[5]),(side*(t[4]+.01),t[3],t[5]),.021,moving)
            if model in ('smuga','luk'):
                box(T,side*(w+.006),a-.058,h-.217,.025,.068,.129)
    if model=='bis':
        for i in range(5):
            box(T,0,end+.018,h-.041-i*.033,.74,.043,.016)
    if model=='jamnik':
        box(C,0,mid,z+.053,1.21,.039,.017)
    if model=='fala_s':
        for side in (-1,1):
            box(T,side*.472,end-.164,h+.117,.087,.094,.152)
        box(P,0,end-.167,h+.206,1.491,.213,.055)
    if model=='bis':
        for i in range(4):
            t = (i+1)/6
            box(T,0,peak+t*(base-peak),(z-.097)*(1-t)+sill*t+.054,1.082,.054,.045)
    if model=='perla':
        box(T,0,end-.159,h+.109,1.402,.146,.069)
    if trim=='lip' and model!='plus':
        y,width,height = min(rows,key=lambda row: abs(row[0]-peak))[:3]
        box(P,0,y,height+.045,width*2+.099,.178,.068)
    shape_overhangs(model,end,ax)
    return [round(n,5) for n in (a,b,w,h-.134)]


def export_series(numbers):
    import re
    source = (root/'game/scripts/vehicles/vehicle_models.gd').read_text(encoding='utf8')
    for number in numbers:
        for model,nose,lamps,color,trim in series[number]:
            if model in ('morawa_rs','stolica_gt'):
                build(model, morawa_rs if model=='morawa_rs' else stolica_gt, color)
                continue
            row = json.loads(re.search(r'"'+model+r'": (\[.*?\])',source).group(1))
            build(model,lambda: fleet_body(row,model,nose,lamps,trim),color)


if '--brzdac' in sys.argv:
    build('brzdac', small, 'e55124')
elif '--series4-13' in sys.argv:
    export_series(range(4,14))
elif '--series14-18' in sys.argv:
    export_series(range(14,19))
elif any(f'--series{i}' in sys.argv for i in series):
    export_series(i for i in series if f'--series{i}' in sys.argv)
elif '--series3' in sys.argv:
    for model,color in [('klin','246aa0'),('szlak','235549'),('szlak_x','923748')]:
        build(model, lambda: long_roof(model), color)
elif '--series2' in sys.argv:
    build('polo', hatch_ii, 'a81628')
    build('szlak_s', touring_sedan, '294e78')
    build('sport', mewa_sport, 'df382c')
else:
    build('brzdac', small, 'e55124')
    build('zuk_a', roundback, 'f2ba30')
    build('zar', phoenix, '202534')

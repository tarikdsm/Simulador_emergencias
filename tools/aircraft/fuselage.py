# SPDX-License-Identifier: GPL-3.0-only
"""Cabin, cowling, tapered tail cone and glazing with individual weather seals."""
from math import pi, sin, cos, sqrt, tau

from mesh import Part, O, X, Y, Z, add, sub, mul, mix, norm
from finish import (side_uv, ENAMEL, TRIM, METAL, MATTE, GLASS, SHELL,
                    BONE, PEARL, TEAL, ALU, SEAL, BLACK, STEEL, CHROME, SOFT, DARK)

# Longitudinal frames: station, half beam, lower skin, belt line, crown.
SECTIONS=[
    (-2.228,.359,-.189,-.021,.134),
    (-2.220,.384,-.222,-.014,.138),
    (-2.190,.408,-.256,-.003,.143),
    (-2.110,.433,-.300,.010,.151),
    (-1.960,.452,-.338,.038,.179),
    (-1.730,.467,-.368,.062,.211),
    (-1.540,.483,-.395,.085,.237),
    (-1.358,.496,-.434,.096,.254),
    (-1.212,.511,-.475,.104,.259),
    (-1.112,.521,-.5,.108,.263),
    (-.900,.541,-.531,.113,.269),
    (-.680,.557,-.559,.113,.27),
    (-.390,.568,-.574,.113,.27),
    (-.100,.572,-.58,.113,.27),
    (.200,.572,-.579,.113,.27),
    (.485,.566,-.571,.113,.27),
    (.770,.551,-.546,.113,.29),
    (1.035,.532,-.508,.114,.30),
    (1.285,.509,-.461,.117,.31),
    (1.55,.474,-.415,.122,.32),
    (1.848,.434,-.363,.127,.35),
    (2.06,.402,-.325,.130,.364),
    (2.47,.348,-.262,.135,.357),
    (2.94,.295,-.181,.144,.344),
    (3.39,.253,-.112,.156,.339),
    (3.94,.209,-.041,.168,.327),
    (4.38,.177,.013,.182,.316),
    (4.93,.143,.078,.197,.299),
    (5.29,.127,.132,.207,.291),
    (5.67,.102,.166,.219,.281),
    (5.86,.068,.183,.227,.267),
    (5.966,.022,.211,.229,.245),
    (5.98,.003,.225,.23,.234),
]
FIREWALL=-1.112
TAIL_JOIN=2.94
FRONT=-2.228
AFT=5.98


def frames(z):
    for a,b in zip(SECTIONS,SECTIONS[1:]):
        if z<=b[0]:
            t=(z-a[0])/(b[0]-a[0])
            return [a[i]+(b[i]-a[i])*t for i in range(1,5)]
    return SECTIONS[-1][1:]


def beam(z):
    return frames(z)[0]


def station(s,z,t,offset=0.):
    """t ranges from -1 on the keel to 0 on the belt and +1 on the crown."""
    w,lo,mid,hi=frames(z)
    # Rounded square engine, parallel side walls and an oval tail section.
    k=.62+.34*min(1.,max(0.,(z-1.)/1.9))
    if t>0 and z<0:
        k=.73+.402*min(1.,max(0.,(-z-1.393)/.66))
    return s*(w+offset)*cos(t*pi/2)**k,mid+((hi+offset if t>=0 else lo-offset)-mid)*sin(abs(t)*pi/2)**k,z


def stations(z0,z1):
    return [z0]+[q[0] for q in SECTIONS if z0<q[0]<z1]+[z1]


def paint(p,s,grid,target):
    p.patch(SHELL,grid,target,uv=lambda j,i,v:side_uv(s,v))


def outline(s,z,n=16):
    return [station(s,z,i/n) for i in range(-n,n+1)]


def loft(p,z0,z1,top=True):
    zz=stations(z0,z1)
    for s in (-1,1):
        grid=[[station(s,z,t/16) for t in range(-16,17 if top else 1)] for z in zz]
        paint(p,s,grid,lambda j,i,v:(v[0],v[1]-frames(v[2])[2],0.))


def close_section(p,z,forward,c):
    pts=outline(1,z)+outline(-1,z)[::-1]
    p.face(TRIM,pts,mul(Z,-1 if forward else 1),c)


def canopy(s,t,v,rear):
    """Continuous wraparound windscreen and aft luggage window.

    t goes from the centreline to a pillar. v goes from belt to roof.
    """
    z0=1.848 if rear else FIREWALL
    dz=-.462 if rear else .212
    z1=.831 if rear else -.555
    edge=1.026 if rear else -.446
    z=z0+dz*t*t
    base=station(s,z,1-t)
    # At the rear, the glass starts a little higher toward the shoulder.
    base=(base[0],base[1]+(.037*(1-t) if rear else 0.),base[2])
    top=(s*t*(.456 if rear else .48),.727-.070*t*t,z1+(edge-z1)*t*t)
    x,y,z=mix(base,top,v)
    return (x+s*t*.0135*sin(pi*v),y+(.015 if rear else .006)*sin(pi*v),
            z+(.079 if rear else -.045)*(1.-t*t)*sin(pi*v))


def wall(s,u,t):
    """Cabin sides: u follows the upper and lower window rails, t the height."""
    a=canopy(s,1.,t,False)
    b=canopy(s,1.,t,True)
    z=(1-u)*a[2]+u*b[2]
    lo=frames(z)[2]
    x0=beam(z)
    x1=.480-.024*u+.037*sin(pi*u)
    return s*((1-t)*x0+t*x1+.0135*sin(pi*t)),lo*(1-t)+t*.657,z


def glazing(root):
    glass=Part("Windows",root)
    for s in (-1,1):
        for rear in (False,True):
            sides=24
            grid=[[canopy(s,i/sides,j/8,rear) for i in range(sides+1)] for j in range(9)]
            glass.patch(GLASS,grid,lambda j,i,p:(s*i/sides,.5,1 if rear else -1))
            # Fill the small strip of compound curvature below the windshield.
            z0=1.848 if rear else FIREWALL
            base=[station(s,z0,1-i/sides) for i in range(sides+1)]
            paint(root,s,[[mix(a,b,j/5) for a,b in zip(base,grid[0])] for j in range(6)],Y)
            for row in (grid[0],grid[-1]):
                root.tube(TRIM,row,.017,SEAL,10)
                root.tube(ENAMEL,[add(p,(0.,.004,.011 if rear else -.011)) for p in row],.0125,PEARL,10)
            rail=[row[-1] for row in grid]
            root.tube(TRIM,rail,.040,SEAL,12)
            root.tube(ENAMEL,[add(p,(s*.014,0.,.013 if rear else -.013)) for p in rail],.035,PEARL,12)
            root.tube(TRIM,[add(p,(-s*.023,0.,-.014 if rear else .014)) for p in rail],.029,SOFT,10)
        for u0,u1,m,c in [(0.,.527,GLASS,"ffffff"),(.527,.576,ENAMEL,BONE),(.576,.938,GLASS,"ffffff"),(.938,1.,ENAMEL,BONE)]:
            grid=[[wall(s,u0+(u1-u0)*i/12,j/8) for i in range(13)] for j in range(9)]
            (glass if m==GLASS else root).patch(m,grid,mul(X,s),c)
            for row in (grid[0],grid[-1]):
                root.tube(TRIM,row,.021,SEAL)
                root.tube(ENAMEL,[add(q,(s*.015,-.012 if row is grid[0] else .012,0)) for q in row],.017,BONE)
            for index in (0,-1):
                root.tube(TRIM,[row[index] for row in grid],.016,SEAL)
        for u in (.552,.965):
            path=[wall(s,u,t/8) for t in range(9)]
            root.tube(ENAMEL,[add(q,(s*.006,0.,0.)) for q in path],.036,BONE,12)
            root.tube(TRIM,[add(q,(-s*.024,0.,0.)) for q in path],.033,SOFT,12)
        # Door shut line follows the lower skin at a constant parametric offset.
        front=wall(s,.015,0.)[2]
        rear=wall(s,.543,0.)[2]
        path=[station(s,front,-.514*i/14,.002) for i in range(14)]
        path+=[station(s,front+(rear-front)*i/24,-.514,.002) for i in range(25)]
        path+=[station(s,rear,-.514*i/14,.002) for i in range(13,-1,-1)]
        root.tube(TRIM,path,.0035,SEAL,6)
        for z in (front,rear):
            root.rod(METAL,(s*(beam(z)+.004),.042,z),(s*(beam(z)+.005),.093,z),.008,ALU,8)
        # Chrome latch in a painted escutcheon.
        z=rear-.175
        w=beam(z)
        root.bead(METAL,(s*w,.024,z),(.014,.029,.071),STEEL)
        root.rod(METAL,(s*(w+.013),.024,z-.053),(s*(w+.031),.024,z+.072),.011,CHROME,10,.007)
        root.rod(TRIM,(s*w,-.037,z+.043),(s*(w+.007),-.037,z+.043),.011,BLACK)
        # Interior sill mouldings and fabric door liners.
        edge=[add(wall(s,i/20,0.),(-s*.037,-.008,0.)) for i in range(21)]
        root.tube(TRIM,edge,.044,SOFT,12)
        inside=[[station(s,z,-j/18,-.019) for z in stations(FIREWALL,1.849)] for j in range(19)]
        root.patch(MATTE,inside,mul(X,-s),"82796e")
        root.box(TRIM,(s*.500,-.121,-.149),(.073,.066,.51),PANEL_GREY,.022)
        root.rod(METAL,(s*.455,-.08,-.09),(s*.455,-.069,.013),.009,STEEL)
        root.tube(TRIM,[add(wall(s,i/20,1.),(-s*.009,.008,0.)) for i in range(21)],.044,SOFT,10)
    # Roof bridge between the two main wing panels.
    grid=[]
    for j in range(9):
        row=[]
        for i in range(-24,25):
            s=-1 if i<0 else 1
            t=abs(i/24)
            p=mix(canopy(s,t,1.,False),canopy(s,t,1.,True),j/8)
            row.append(add(p,(s*.037*t*sin(j*pi/8),.023*sin(j*pi/8),0.)))
        grid.append(row)
    root.patch(ENAMEL,grid,Y,BONE)
    root.patch(MATTE,[[add(v,(0.,-.024,0.)) for v in row] for row in grid],mul(Y,-1),"8f8b82")


PANEL_GREY="393b3b"


def intake(p,s):
    # Sculpted, chamfered cooling intakes. The front frame overhangs a dark,
    # recessed radiator with individual horizontal fins.
    o=(s*.220,.006,FRONT-.006)
    a=[(-.104,-.041),(-.06,-.052),(.043,-.054),(.091,-.043),(.106,-.021),
       (.102,.012),(.079,.038),(.033,.05),(-.062,.049),(-.096,.035),(-.107,.008)]
    def ring(z,k):
        return [add(o,(s*x*k*.865,(y-.133*x)*k*.876,z)) for x,y in a]
    p.patch(ENAMEL,[ring(.013,1.22),ring(-.006,1.145),ring(-.011,1.04),ring(-.006,.995)],mul(Z,-1),BONE,wrap=True)
    p.face(MATTE,ring(.001,1.06),mul(Z,-1),"0a1013")
    for i in range(4):
        p.box(TRIM,add(o,(0.,.022-.015*i,-.003)),(.142,.003,.003),"434949")
    p.rod(METAL,add(o,(s*.026,-.041,-.003)),add(o,(s*.026,.036,-.003)),.003,STEEL,6)


def cowling():
    p=Part("engine",origin=(0.,-.024,-1.66))
    loft(p,FRONT,FIREWALL)
    close_section(p,FRONT,True,BONE)
    close_section(p,FIREWALL,False,SOFT)
    for s in (-1,1):
        intake(p,s)
        p.tube(TRIM,[station(s,z,.019,.002) for z in stations(FRONT,FIREWALL)],.0024,SEAL,6)
        p.tube(TRIM,outline(s,FIREWALL),.004,BLACK)
        p.tube(TRIM,outline(s,-2.115),.002,"afa99e")
        for i in range(6):
            z=-1.22-i*.164
            for t in (-.052,.048):
                b=station(s,z,t,.001)
                p.rod(METAL,b,add(b,(s*.005,0.,0.)),.006,STEEL,7)
        # Fasteners and exhaust pipes with visible dark bores.
        for t in (-.72,-.45,-.18,.165,.32,.62,.82):
            b=station(s,-1.154,t,.002)
            p.bead(METAL,b,(.006,.006,.006),STEEL,7,4)
        a=(s*.238,-.328,-1.44)
        b=(s*.248,-.532,-1.359)
        p.rod(METAL,a,b,.041,"7a6a5a",16,.036)
        p.rod(MATTE,b,add(b,(0.,-.004,.002)),.031,"0f1212",16)
        # Lower cowl auxiliary intake.
        p.bead(TRIM,(s*.143,-.127,FRONT-.003),(.075,.025,.01),BLACK,18,6)
    p.rod(METAL,(0.,0.,-2.207),(0.,0.,-2.307),.079,STEEL,32)
    # Dark anti-glare panel, curved tightly over the bonnet.
    for s in (-1,1):
        zz=stations(-2.077,FIREWALL)
        grid=[[station(s,z,1-i*.031*(.45+.55*(z+2.077)/.965),.004) for i in range(11)] for z in zz]
        p.patch(TRIM,grid,Y,"233639")


def body():
    root=Part("fuselage")
    loft(root,FIREWALL,1.848,False)
    loft(root,1.848,TAIL_JOIN)
    close_section(root,FIREWALL,True,STEEL)
    close_section(root,TAIL_JOIN,False,SOFT)
    glazing(root)
    cowling()
    # Blade antennas, VHF whip, tie-down ring.
    for z,h in [(1.93,.32),(2.46,.22)]:
        b=frames(z)[3]
        root.bead(ENAMEL,(0.,b,z),(.048,.024,.103),PEARL)
        root.rod(ENAMEL,(0.,b,z),(0.,b+h,z+.113),.013,PEARL,10,.004)
    root.bead(ENAMEL,(0.,.78,.671),(.119,.046,.151),PEARL)
    for s in (-1,1):
        root.rod(METAL,(s*.033,-.427,1.354),(s*.059,-.693,1.464),.006,STEEL,8,.002)
        # Step and its bracket.
        root.rod(METAL,(s*.44,-.365,-.473),(s*.7,-.594,-.423),.024,ALU,10)
        root.box(TRIM,(s*.746,-.581,-.426),(.228,.034,.183),TEAL,.013)
        for i in range(4):
            root.box(MATTE,(s*.746,-.562,-.48+.036*i),(.207,.007,.017),BLACK)
    tail=Part("tail",origin=(0.,.28,5.04))
    loft(tail,TAIL_JOIN,AFT)
    close_section(tail,TAIL_JOIN,True,SOFT)
    tail.rod(METAL,(0.,.168,5.38),(0.,.069,5.415),.012,STEEL)
    return root,tail

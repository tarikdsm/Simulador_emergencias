# SPDX-License-Identifier: GPL-3.0-only
"""Cockpit bezel, flight instruments, avionics rack, controls and placards."""
from math import pi, tau, cos, sin, radians

from mesh import Part, X, Y, Z, add, mul, mix
from finish import (ENAMEL, LENS, MATTE, TRIM, METAL, SOFT_TOUCH, ALU, STEEL, CHROME,
                    BONE, BLACK, DARK, SEAL, PANEL, RED, TAN, GOLD, PEARL)
from dials import (DIAL, TAPE, ATTITUDE, NEEDLE, LUBBER, PANEL_PRINT, SCREENS,
                   item_uv, label_uv)

FASCIA=-.676
GAUGE=-.654
PILOT=-.235
STACK=.063
ABS="21282d"
VINYL="484944"
GRAPHITE="2e3537"
SLATE="50595a"
GASKET="151a1b"
SAND="b5a590"
LEATHER="634932"


def screw(p,x,y,z,r=.0034):
    a=(x,y,z)
    p.rod(METAL,a,(x,y,z+.0019),r,STEEL,8)
    p.box(MATTE,(x,y,z+.0021),(r*1.55,r*.24,.0004),BLACK)
    p.box(MATTE,(x,y,z+.0021),(r*.24,r*1.55,.0004),BLACK)


def engraved(p,x,y,z,w,h,rect):
    p.plate(PANEL_PRINT,(x,y,z),w,h,label_uv(*rect))


def bezel(p,x,y,idx):
    # Four captive screws, countersunk square base, spun bezel, recess and lip.
    p.box(TRIM,(x,y,FASCIA+.006),(.116,.116,.011),ABS,.0047,steps=1)
    p.revolve(TRIM,(x,y,FASCIA+.011),Z,[(0.,.056),(.004,.0555),(.008,.0535),
              (.010,.0515),(.010,.0485),(.006,.0475)],GASKET,44,False)
    p.revolve(METAL,(x,y,FASCIA+.013),Z,[(.005,.055),(.0063,.0545),(.007,.053)],"697276",44,False)
    for sx in (-1,1):
        for sy in (-1,1):
            screw(p,x+sx*.0488,y+sy*.0488,FASCIA+.0117)
    if idx in (-1,1,3):
        p.revolve(TRIM,(x-.037,y-.045,FASCIA+.01),Z,[(0.,.008),(.008,.007),(.017,.008),(.020,.006)],BLACK,12)
        p.disc(METAL,(x-.037,y-.045,FASCIA+.0302),.003,STEEL,n=10)
    return (x,y,FASCIA+.016)


def indicator(p,name,x,y,scale=1.,z=GAUGE,short=False):
    q=(x,y,z)
    n=Part(name,p,q)
    w=.0031 if short else .0018
    h=.028 if short else .042
    pts=[(-w*.5,-.012),(-w*1.2,-.010),(-w*.95,.018),(-w*1.15,h*.77),
         (0.,h),(w*1.15,h*.77),(w*.95,.018),(w*1.2,-.010),(w*.5,-.012)]
    n.face(NEEDLE,[add(q,(a*scale,b*scale,0.)) for a,b in pts],Z)
    if short:
        n.face(MATTE,[add(q,(a*scale,b*scale,.00015)) for a,b in [(-.001,0.),(0.,h*.75),(.001,0.)]],Z,BLACK)
    p.rod(TRIM,(x,y,z+.0003),(x,y,z+.0026),.0057,BLACK,14)
    p.rod(METAL,(x,y,z+.0026),(x,y,z+.003),.0033,STEEL,12)


def mini_airplane(p,x,y,z,front_view):
    q=(x,y,z)
    if front_view:
        p.box(NEEDLE,q,(.064,.0038,.001))
        p.box(NEEDLE,(x,y+.006,z),(.0028,.011,.001))
        p.box(NEEDLE,(x,y+.007,z),(.024,.0025,.001))
        p.disc(NEEDLE,(x,y,z+.0006),.005,n=12)
    else:
        pts=[(0.,.021),(-.002,.017),(-.002,.007),(-.019,.001),(-.019,-.002),(-.002,.001),
             (-.001,-.012),(-.008,-.014),(-.008,-.016),(0.,-.015)]
        pts+=[(-a,b) for a,b in reversed(pts[1:-1])]
        # A silhouette is star shaped as viewed from the centre.
        for i,point in enumerate(pts):
            p.face(LUBBER,[q,add(q,(*point,0.)),add(q,(*pts[i-1],0.))],Z)


def gauges(p):
    for idx,x,y,key in [(0,-.361,.172,"indicated"),(-1,PILOT,.172,"attitude"),(1,-.109,.172,"altitude"),
                         (2,-.361,.047,"turn"),(3,PILOT,.047,"compass"),(4,-.109,.047,"vertical"),
                         (5,.235,.172,"tach"),(6,.36,.172,"fuel_quantity"),(7,.235,.047,"bus"),(8,.36,.047,"flow")]:
        q=bezel(p,x,y,idx)
        p.disc(LENS,(x,y,GAUGE+.004),.0473,n=40)
        if idx==-1:
            p.disc(ATTITUDE,q,.0488,n=64,uv=lambda u,v:(.5+.498*u,.5-.25*v))
            for a in (-60,-45,-30,-20,-10,0,10,20,30,45,60):
                theta=radians(a)
                d=(sin(theta),cos(theta),0.)
                t=(cos(theta),-sin(theta),0.)
                major=a%30==0
                p.box(NEEDLE,add((x,y,GAUGE),mul(d,.044)),(.0019 if major else .0012,.007 if major else .004,.0004),basis=(t,d,Z))
            for sign in (-1,1):
                p.box(TRIM,(x+sign*.022,y,GAUGE),(.025,.005,.001),BLACK)
                p.box(LUBBER,(x+sign*.022,y,GAUGE+.0007),(.024,.0025,.0006))
                p.box(LUBBER,(x+sign*.011,y-.002,GAUGE+.0007),(.002,.006,.0006))
            p.disc(LUBBER,(x,y,GAUGE+.0007),.0025,n=12)
            bank=Part("bank_index",p,q)
            bank.face(LUBBER,[(x-.0035,y+.033,GAUGE),(x,y+.04,GAUGE),(x+.0035,y+.033,GAUGE)],Z)
            continue
        card=Part(key,p,q) if idx==3 else p
        card.disc(DIAL,q,.0488,n=64,uv=lambda u,v:item_uv(idx,u,v))
        if idx==2:
            turn=Part("turn",p,q)
            mini_airplane(turn,x,y,GAUGE,True)
            b=(x,y-.0176,GAUGE)
            ball=Part("slip",p,b)
            ball.bead(METAL,b,(.0037,.0037,.0016),"161819",12,6)
        elif idx==3:
            mini_airplane(p,x,y,GAUGE,False)
            p.face(LUBBER,[(x-.004,y+.048,GAUGE),(x,y+.04,GAUGE),(x+.004,y+.048,GAUGE)],Z)
        else:
            if idx==1:
                indicator(p,"thousands",x,y,z=GAUGE-.0012,short=True)
            indicator(p,key,x,y)


def vent(p,x,y):
    p.revolve(TRIM,(x,y,FASCIA),Z,[(0.,.032),(.015,.031),(.019,.028),(.02,.024)],SEAL,20)
    p.disc(MATTE,(x,y,FASCIA+.0204),.0235,BLACK,n=24)
    for i in range(-2,3):
        p.box(TRIM,(x,y+.007*i,FASCIA+.021),(.041-.002*i*i,.003,.004),SLATE)


def knob(p,x,y,z,r,depth,c=BLACK):
    q=(x,y,z)
    p.revolve(TRIM,q,Z,[(0.,r*.81),(depth*.14,r),(depth*.82,r),(depth,r*.82)],c,18)
    p.disc(METAL,(x,y,z+depth+.0001),r*.69,"51565b",n=16)
    p.box(MATTE,(x,y+r*.44,z+depth+.0003),(.0018,r*.7,.0004),BONE)
    for i in range(10):
        a=tau*i/10
        p.rod(TRIM,(x+.975*r*cos(a),y+.975*r*sin(a),z+depth*.21),
              (x+.975*r*cos(a),y+.975*r*sin(a),z+depth*.83),.00064,SLATE,5)


def rack(p):
    # A single viewport feeds these three independent glass screens.
    p.box(TRIM,(STACK,.098,FASCIA+.004),(.211,.271,.019),BLACK,.007,steps=1)
    for i,(y,h) in enumerate([(.162,.135),(.06,.065),(-.004,.054)]):
        p.box(TRIM,(STACK,y,FASCIA+.016),(.206,h,.013),GRAPHITE,.004,steps=1)
        for s in (-1,1):
            screw(p,STACK+s*.097,y+h/2-.006,FASCIA+.023)
    for y,h,v0,v1 in [(.161,.108,0.,.6),(.060,.043,.60,.844),(-.004,.028,.844,1.)]:
        p.box(MATTE,(STACK,y,GAUGE+.0014),(.155,h+.006,.0055),BLACK,.002,steps=1)
        p.plate(SCREENS,(STACK,y,GAUGE+.0045),.148,h,(0.,v0,1.,v1))
    for s in (-1,1):
        x=STACK+s*.089
        for i in range(5):
            p.box(TRIM,(x,.204-.016*i,GAUGE+.003),(.012,.009,.007),SEAL,.002,steps=1)
            p.box(MATTE,(x,.204-.016*i,GAUGE+.007),(.006,.001,.0005),PEARL)
        for y in (.113,.054):
            knob(p,x,y,GAUGE,.010,.012)
        p.disc(NEEDLE,(x,-.004,GAUGE+.001),.003,n=10)
    engraved(p,STACK,.222,GAUGE+.001,.053,.011,(670,0,570,130))
    for y in (.095,.026):
        p.box(TRIM,(STACK,y,GAUGE),(.201,.002,.003),BLACK)
    for i in range(7):
        p.box(TRIM,(STACK+(i-3)*.019,.100,GAUGE+.001),(.015,.006,.006),BLACK,.001,steps=1)


def controls(p):
    for i,label in enumerate(["bat","alt","avionics","nav","taxi","heat","pump"]):
        x=-.435+.035*i
        y=-.127
        q=(x,y,GAUGE)
        p.box(MATTE,q,(.032,.044,.012),BLACK,.003,steps=1)
        key=Part("switch_"+label,p,add(q,(0.,0.,.008)))
        key.box(TRIM,add(q,(0.,0.,.008)),(.028,.038,.015),RED if i<2 else PEARL,.004,steps=1)
        key.box(TRIM,add(q,(0.,.011,.016)),(.018,.002,.001),SLATE)
        engraved(p,x,y+.037,GAUGE,.031,.021,(188*i,148,188,125))
    for i in range(6):
        x=-.444+i*.035
        p.rod(TRIM,(x,-.181,FASCIA),(x,-.181,GAUGE+.004),.010,BLACK,10)
        p.disc(MATTE,(x,-.181,GAUGE+.005),.006,STEEL,n=10)
    # Twin push-pull controls with different shapes and colours.
    for i,name in enumerate(("throttle","mixture")):
        x=-.019+.086*i
        y=-.113
        q=(x,y,GAUGE)
        engraved(p,x,y+.05,GAUGE,.069,.022,(330*i,285,330,102))
        p.rod(TRIM,(x,y,FASCIA),q,.032,SEAL,24)
        p.rod(METAL,q,(x,y,GAUGE+.012),.024,STEEL,20)
        k=Part(name,p,q)
        k.rod(METAL,(x,y,GAUGE-.079),(x,y,GAUGE+.038),.009,CHROME,12)
        k.revolve(TRIM,q,Z,[(.025,.018),(.03,.023),(.049,.025),(.054,.022)],BLACK if not i else RED,20)
        if i:
            for a in range(9):
                b=tau*a/9.
                k.rod(TRIM,(x+.023*cos(b),y+.023*sin(b),GAUGE+.032),
                       (x+.023*cos(b),y+.023*sin(b),GAUGE+.049),.004,RED,6)
            k.rod(METAL,(x,y,GAUGE+.054),(x,y,GAUGE+.061),.009,ALU,16)
        else:
            k.disc(TRIM,(x,y,GAUGE+.0545),.015,"33373b",n=20)
    x=.149
    engraved(p,x,-.063,GAUGE,.067,.022,(660,285,330,102))
    engraved(p,x-.014,-.129,GAUGE,.021,.094,(1560,415,211,430))
    p.box(TRIM,(x+.008,-.129,FASCIA+.014),(.015,.093,.024),BLACK,.006,steps=1)
    lever=Part("flaps",p,(x+.008,-.094,GAUGE))
    lever.rod(METAL,(x+.008,-.094,GAUGE),(x+.008,-.094,GAUGE+.031),.005,ALU,10)
    lever.box(TRIM,(x+.008,-.094,GAUGE+.033),(.037,.011,.029),BONE,.005)
    # Magneto key and dimmer.
    engraved(p,-.142,-.073,GAUGE,.068,.023,(990,285,330,102))
    p.rod(METAL,(-.142,-.123,FASCIA),(-.142,-.123,GAUGE),.026,STEEL,24)
    key=Part("ignition",p,(-.142,-.123,GAUGE))
    key.box(TRIM,(-.142,-.116,GAUGE+.019),(.018,.035,.022),BLACK,.004,steps=1)
    for i in range(6):
        a=radians(-100.+i*40.)
        p.disc(MATTE,(-.142+.03*sin(a),-.123+.03*cos(a),GAUGE+.001),.002,PEARL,n=8)
    knob(p,-.074,-.120,GAUGE,.019,.026)


def dashboard(cabin):
    p=Part("panel",cabin)
    p.box(TRIM,(0.,.006,-.811),(1.02,.434,.237),GRAPHITE,.066,steps=3)
    p.box(TRIM,(0.,.015,FASCIA-.017),(.986,.464,.043),GRAPHITE,.02,steps=3)
    for x,w in [(-.237,.397),(.297,.26)]:
        p.box(TRIM,(x,.111,FASCIA-.008),(w,.267,.018),SLATE,.008,steps=2)
    for s in (-1,1):
        vent(p,s*.464,.137)
        for i in range(3):
            knob(p,s*.451,.062-i*.035,FASCIA,.012,.021)
    # Raised anti-glare brow with a stitched edge, curved into the side rails.
    rim=[]
    for i in range(33):
        x=(i-16)/16.
        rim.append((x*.515,.256-.056*x**12,-.653-.072*x**8))
    grid=[]
    for j in range(10):
        t=j/9.
        row=[]
        for a in rim:
            u=abs(a[0]/.515)
            q=(a[0]*.954,.274-.142*u**3,-1.10+.18*u*u)
            row.append(mix(a,q,t))
        grid.append(row)
    p.patch(MATTE,grid,Y,"282d2e")
    p.tube(SOFT_TOUCH,rim,.013,"22272a",12)
    p.tube(TRIM,[add(a,(0.,-.004,.0122)) for a in rim],.0012,"827f73",5)
    for s in (-1,1):
        edge=[row[0 if s<0 else -1] for row in grid]
        p.tube(TRIM,edge,.023,GRAPHITE,10)
        p.patch(TRIM,[edge,[(x,y-.267,z) for x,y,z in edge]],mul(X,s),GRAPHITE)
    for i in range(96):
        x=-.43+i*.009
        p.rod(SOFT_TOUCH,(x,.261,-.6408),(x+.0045,.261,-.6408),.0007,"a0927d",5)
    # Card compass on a low bracket, clear of the pilot's approach sightline.
    x=.204
    p.box(TRIM,(x,.268,-.764),(.143,.017,.095),BLACK,.007,steps=2)
    p.rod(METAL,(x,.272,-.763),(x,.288,-.763),.041,"555954",20)
    p.box(SOFT_TOUCH,(x,.319,-.767),(.127,.085,.113),ABS,.02,steps=3)
    p.box(TRIM,(x,.323,-.712),(.113,.065,.022),GRAPHITE,.009,steps=2)
    p.box(MATTE,(x,.320,-.699),(.099,.045,.011),BLACK,.005,steps=1)
    p.plate(TAPE,(x,.321,-.6931),.092,.035,(-.088,0.,.088,1.))
    p.box(TRIM,(x,.318,-.6925),(.0018,.038,.0008),"e6a051")
    p.face(LUBBER,[(x-.005,.340,-.692),(x+.005,.340,-.692),(x,.334,-.692)],Z)
    for s in (-1,1):
        screw(p,x+s*.047,.346,-.700,.0028)
        screw(p,x+s*.047,.299,-.700,.0028)
    gauges(p)
    rack(p)
    controls(p)
    # Glove box, placards and column holes.
    p.box(TRIM,(.329,-.112,FASCIA+.008),(.256,.146,.014),SEAL,.006,steps=1)
    p.box(TRIM,(.329,-.112,FASCIA+.015),(.247,.137,.011),PANEL,.005,steps=1)
    engraved(p,.352,-.113,GAUGE,.165,.083,(0,413,1072,570))
    p.rod(METAL,(.231,-.116,FASCIA),(.231,-.116,GAUGE+.012),.012,STEEL)
    for x in (-.235,.235):
        p.rod(TRIM,(x,-.056,FASCIA),(x,-.056,GAUGE),.028,BLACK,24)
    engraved(p,-.368,-.055,GAUGE,.106,.025,(0,0,611,147))
    return p

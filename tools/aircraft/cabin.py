# SPDX-License-Identifier: GPL-3.0-only
"""Interior trim, control columns, pedals, seats and rails."""
from math import pi, sin, cos

from mesh import Part, X, Y, Z, add, mul, norm, cross, mix, sub
from finish import (TRIM, MATTE, METAL, SOFT_TOUCH, SEAL, PANEL, BLACK,
                    ALU, STEEL, CHROME, BONE, RED, TEAL, COPPER)
from panel import GAUGE, GRAPHITE, LEATHER, SAND, ABS, SLATE, screw, engraved


def steering(panel,x,key):
    y,z=-.056,-.501
    q=(x,y,z)
    yoke=Part("yoke_"+key,panel,q)
    yoke.rod(METAL,(x,y,GAUGE-.095),q,.016,CHROME,20)
    yoke.revolve(TRIM,q,Z,[(-.036,.038),(-.012,.052),(.037,.052),(.044,.048)],BLACK,32)
    yoke.box(TRIM,(x,y,z+.049),(.118,.078,.034),GRAPHITE,.014,steps=2)
    yoke.box(TRIM,(x,y,z+.069),(.092,.058,.011),BLACK,.005,steps=1)
    # Enamel medallion and a pair of visible fasteners.
    yoke.disc(METAL,(x,y,z+.0747),.023,ALU,24)
    yoke.disc(MATTE,(x,y,z+.0751),.021,TEAL,24)
    for off,c in ((.0,BONE),(-.007,COPPER)):
        yoke.face(MATTE,[(x-.016,y-.002+off,z+.0756),(x,y+.010+off,z+.0756),
                         (x+.016,y-.002+off,z+.0756),(x,y+.004+off,z+.0756)],Z,c)
    for s in (-1,1):
        screw(yoke,x+s*.034,y,z+.0747)
        path=[add(q,(s*px,py,pz)) for px,py,pz in [(.036,.0,.008),(.062,-.025,.0),(.088,-.049,-.003),
              (.119,-.056,-.001),(.137,-.049,.004),(.15,-.026,.008),(.154,.0,.009),
              (.152,.046,.007),(.143,.088,.001)]]
        yoke.tube(TRIM,path,.019,BLACK,12)
        yoke.tube(TRIM,[add(v,(0.,-.004,.0180)) for v in path[:6]],.0028,SLATE,7)
        yoke.bead(SOFT_TOUCH,(x+s*.152,y+.048,z+.008),(.022,.068,.025),"25272a",14,8)
        for i in range(5):
            yy=y+.006+.014*i
            yoke.bead(TRIM,(x+s*.152,yy,z+.016),(.020,.006,.018),GRAPHITE,10,4)
        yoke.box(TRIM,(x+s*.144,y+.106,z+.009),(.048,.045,.046),ABS,.012,steps=2)
        yoke.rod(METAL,(x+s*.141,y+.119,z+.003),(x+s*.141,y+.13,z+.003),.012,STEEL,12)
        yoke.rod(TRIM,(x+s*.141,y+.129,z+.003),(x+s*.141,y+.137,z+.003),.009,RED if s<0 else BLACK,12)
        for i in (-1,1):
            yoke.box(TRIM,(x+s*.144+i*.007,y+.103,z+.033),(.009,.016,.005),STEEL,.002,steps=1)
        # Rudder and toe brake pivot. The two sets move in parallel.
        a=(x+s*.093,-.407,-.855)
        pedal=Part("pedal_"+key+("_l" if s<0 else "_r"),panel,a)
        pedal.rod(METAL,add(a,(0.,-.073,-.082)),a,.015,STEEL,10)
        pedal.box(METAL,add(a,(0.,.054,-.007)),(.127,.119,.024),"65706f",.007,steps=1)
        pedal.box(MATTE,add(a,(0.,.063,.007)),(.116,.104,.012),BLACK,.005,steps=1)
        for i in range(6):
            pedal.box(TRIM,add(a,(0.,.022+i*.015,.016)),(.103,.006,.006),SLATE)
        pedal.rod(METAL,add(a,(-.065,.0,.005)),add(a,(.065,.0,.005)),.014,ALU,10)


def seat(p,x,z,front):
    # Two-tone vinyl cushions with contrasting welts and raised ribbing.
    tilt=.126
    v=(0.,cos(tilt),sin(tilt))
    basis=(X,v,cross(X,v))
    cushion=(x,-.24,z)
    back=(x,.053,z+.212)
    p.box(SOFT_TOUCH,cushion,(.414,.165,.477),LEATHER,.068,steps=3)
    p.box(SOFT_TOUCH,add(cushion,(0.,.052,-.04)),(.325,.087,.341),"be996f",.036,steps=2)
    p.box(SOFT_TOUCH,back,(.425,.636,.147),LEATHER,.063,basis,3)
    p.box(SOFT_TOUCH,add(back,(0.,.035,-.055)),(.323,.512,.094),"b28d65",.042,basis,2)
    for s in (-1,1):
        xx=x+s*.173
        p.bead(SOFT_TOUCH,(xx,.053,z+.174),(.045,.298,.074),"906740",12,8,basis)
        p.tube(SOFT_TOUCH,[(x+s*.141,.053+t,z+.107+.126*t) for t in (-.212,-.050,.114,.258)],.0033,SAND,6)
        p.rod(METAL,(x+s*.052,.351,z+.254),(x+s*.052,.426,z+.262),.008,STEEL,10)
        if front:
            p.box(METAL,(x+s*.112,-.397,z-.017),(.033,.046,.742),"525655",.012,steps=1)
            p.box(TRIM,(x+s*.112,-.347,z),(.03,.123,.27),ABS,.011,steps=1)
    for i in range(5):
        a=.115-.057*i
        p.rod(SOFT_TOUCH,(x+a,-.157,z+.087),(x+a,.312,z+.144),.007,"af8860",7)
        p.rod(SOFT_TOUCH,(x+a,-.151,z-.175),(x+a,-.151,z+.103),.006,"b18d66",7)
    p.box(SOFT_TOUCH,(x,.427,z+.263),(.285,.171,.144),"89603f",.061,basis,3)
    p.box(SOFT_TOUCH,(x,.427,z+.223),(.248,.134,.083),"b58d63",.039,basis,2)
    p.box(SOFT_TOUCH,(x,.096,z+.285),(.322,.229,.035),"6c513a",.014,basis,1)
    # Webbing runs along the door side down to the seat buckle.
    sign=1 if x>0 else -1
    p.box(MATTE,(x+sign*.159,.088,z+.105),(.041,.497,.009),"363639",.004,basis,1)
    p.box(TRIM,(x-sign*.197,-.13,z+.034),(.044,.079,.059),BLACK,.01,steps=1)
    p.box(TRIM,(x-sign*.197,-.091,z+.034),(.031,.008,.041),RED,.003,steps=1)


def console(p):
    p.box(TRIM,(0.,-.34,-.528),(.157,.283,.321),GRAPHITE,.025,steps=2)
    p.box(TRIM,(0.,-.428,-.193),(.141,.09,.42),ABS,.024,steps=2)
    # Trim wheel and fuel shutoff.
    shaft=(.0,-.308,-.355)
    p.revolve(TRIM,shaft,X,[(-.021,.086),(-.018,.091),(.018,.091),(.021,.086)],BLACK,32)
    for i in range(28):
        t=i*pi/14
        o=add(shaft,(0.,.091*cos(t),.091*sin(t)))
        p.rod(TRIM,add(o,(-.017,0.,0.)),add(o,(.017,0.,0.)),.003,SLATE,6)
    engraved(p,.05,-.271,-.364,.044,.014,(1140,925,308,77))
    p.rod(METAL,(0.,-.397,-.127),(0.,-.377,-.127),.044,STEEL,24)
    selector=Part("fuel_selector",p,(0.,-.372,-.127))
    selector.box(TRIM,(0.,-.368,-.13),(.027,.033,.095),RED,.009,steps=1)
    p.rod(METAL,(0.,-.385,-.019),(0.,-.336,-.019),.013,CHROME)
    p.bead(TRIM,(0.,-.34,-.019),(.044,.018,.018),RED,12,6)


def cockpit(cabin,panel):
    for s,key in ((-1,"l"),(1,"r")):
        steering(panel,s*.235,key)
    p=Part("upholstery",cabin)
    p.box(MATTE,(0.,-.441,-.026),(.713,.036,1.736),"303131",.016,steps=1)
    for s in (-1,1):
        p.box(MATTE,(s*.402,-.302,-.207),(.135,.214,1.157),"49443c",.044,steps=2)
        p.box(SOFT_TOUCH,(s*.482,-.175,-.208),(.058,.337,1.19),"78644d",.026,steps=2)
        p.box(SOFT_TOUCH,(s*.447,-.129,-.198),(.041,.082,.524),"584333",.017,steps=2)
        seat(p,s*.235,-.017,True)
        seat(p,s*.210,.744,False)
        # Roof grab rail and sun visor.
        p.tube(TRIM,[(s*.429,.608,.268),(s*.419,.563,.256),(s*.414,.563,.053),(s*.429,.608,.032)],.011,SAND,8)
        p.box(MATTE,(s*.241,.659,-.301),(.352,.023,.172),"7d7b73",.01,steps=1)
        p.rod(TRIM,(s*.093,.661,-.381),(s*.424,.661,-.381),.014,ALU)
        # Ribbed demister slots, just above the glare shield.
        for i in range(8):
            x=s*(.176+i*.017)
            p.box(MATTE,(x,.263,-.801),(.007,.003,.052),BLACK,.001,steps=1)
    p.box(TRIM,(0.,.677,.053),(.162,.045,.398),"a59a85",.019,steps=2)
    p.bead(TRIM,(0.,.648,.071),(.057,.019,.068),"c2b590",16,6)
    p.box(SOFT_TOUCH,(0.,-.014,1.262),(.866,.431,.028),"877864",.012,steps=2)
    console(p)

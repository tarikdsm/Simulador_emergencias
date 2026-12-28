# SPDX-License-Identifier: GPL-3.0-only
"""End ribs, engine mount and systems exposed by a structural separation."""
from math import pi, sin, cos

from mesh import Part, X, Y, Z, add, mul
from finish import TRIM, MATTE, METAL, ALU, BLACK, STEEL, SEAL, COPPER
from fuselage import FIREWALL, TAIL_JOIN, station
from foils import main_point


def firewall(root):
    p=Part("break_engine",root)
    z=FIREWALL-.015
    for s in (-1,1):
        # Steel tubular engine mount. The lower legs support the nose strut.
        for y in (.125,-.339):
            corner=(s*.332,y,z)
            p.box(METAL,corner,(.093,.085,.032),"737a79",.009,steps=1)
            p.rod(METAL,corner,(s*.243,y*.45-.10,z-.251),.019,"62645f",9)
            for i in (-1,1):
                a=(s*.332+i*.034,y,z)
                p.rod(METAL,a,add(a,(0.,0.,-.024)),.009,ALU,6)
        p.rod(METAL,(s*.304,-.315,z),(0.,-.301,z-.285),.023,"5c6058",10)
        p.rod(METAL,(s*.243,-.26,z-.251),(.0,-.301,z-.285),.019,"5c6058",10)
        p.rod(METAL,(s*.201,.056,z),(s*.032,-.28,z-.227),.016,"656862",8)
        for i in range(12):
            b=station(s,FIREWALL,-.86+1.72*i/11)
            o=(b[0]*.938,b[1]*.938,z+.015)
            p.rod(METAL,o,add(o,(.0,.0,-.014)),.0085,STEEL,7)
        # Severed pressure lines of unequal length.
        for i,color in enumerate([SEAL,"733529","866f4d"]):
            x=s*(.144+.034*i)
            p.tube(MATTE,[(x,.093,z),(x,.087,z-.119),(x+s*.04,.071-.02*i,z-.184),
                   (x+s*.053,.06-.043*i,z-.23-.064*i)],.009,color,8)
    p.box(TRIM,(.121,-.083,z-.049),(.225,.207,.106),"303631",.012,steps=1)
    for i in range(5):
        p.box(METAL,(.121,-.15+.031*i,z-.105),(.203,.009,.006),"93948c")
    p.rod(METAL,(-.177,-.236,z-.092),(-.177,.048,z-.092),.073,"777269",16)
    for y in (-.19,-.027):
        p.rod(METAL,(-.177,y,z-.092),(-.177,y+.021,z-.092),.076,"464844",16)
    p.rod(TRIM,(.0,-.309,z-.284),(0.,-.273,z-.284),.067,SEAL,12)


def rib(root,s,key):
    p=Part("break_wing_"+key,root)
    upper=[main_point(s,.423,i/18,1) for i in range(19)]
    lower=[main_point(s,.423,i/18,-1) for i in range(19)]
    p.patch(METAL,[lower,upper],mul(X,s),"635f54")
    p.tube(METAL,upper,.007,STEEL,6)
    p.tube(METAL,lower,.007,STEEL,6)
    for i in range(9):
        t=.083+i*.089
        b=main_point(s,.423,t,0.)
        r=.058 if i<5 else .026
        p.rod(MATTE,b,add(b,(s*.005,0.,0.)),r,BLACK,14)
        if i in (1,5):
            p.box(METAL,b,(.22,.101,.084),"6e685c",.009,steps=1)
            p.box(TRIM,add(b,(s*.11,0.,.0)),(.009,.071,.058),SEAL)
    for i in range(3):
        a=main_point(s,.447,.44+.043*i,0.)
        p.tube(MATTE,[a,add(a,(s*.14,-.04,-.01)),add(a,(s*.203,-.14-.043*i,.046))],.007,
               COPPER if i==1 else SEAL,7)


def aft(root):
    p=Part("break_tail",root)
    z=TAIL_JOIN+.009
    axis=(0.,.084,z)
    p.rod(MATTE,axis,add(axis,(0.,0.,.013)),.200,BLACK,24)
    for i in range(8):
        a=i*pi/4
        o=(.241*cos(a),.084+.211*sin(a),z)
        p.rod(METAL,o,add(o,(0.,.02*cos(17*a),.091+.06*sin(a))),.012,"656a67",6)
    for i in (-1,0,1):
        p.tube(TRIM,[(.04*i,.17,z),(.066*i,.162,z+.19),(.07*i,.095,z+.28),
               (.048*i,-.009+.033*i,z+.35)],.008,SEAL if i else COPPER,6)


def build(root):
    firewall(root)
    rib(root,-1,"l")
    rib(root,1,"r")
    aft(root)

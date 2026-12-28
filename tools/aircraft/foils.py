# SPDX-License-Identifier: GPL-3.0-only
"""Cambered main wing and symmetric tail surfaces with separate controls."""
from math import sqrt, cos, sin, pi

from mesh import Part, O, X, Y, Z, add, sub, mul, norm, cross, mix
from finish import (wing_uv, side_uv, AERO, SHELL, ENAMEL, TRIM, MATTE, METAL,
                    RED_NAV, GREEN_NAV, FLASH, BEACON, LAMP, BONE, TEAL, BLACK, ALU,
                    PEARL, STEEL, SEAL, DARK, COPPER)


def thickness(t):
    """NACA 4-digit thickness polynomial, retaining a finite trailing edge."""
    return .2969*sqrt(t)-.126*t-.3516*t*t+.2843*t**3-.1015*t**4


def camber(t):
    return .125*(.8*t-t*t) if t<.4 else (.2+.8*t-t*t)/18.


def wing_section(x):
    k=min(1.,max(0.,(x-2.37)/2.94))
    lead=-.633+.158*k
    trail=.971-.220*k
    tip=max(0.,(x-5.305)/.196)
    f=1.-.95*tip**3
    lead+=.274*(1.-f)
    trail-=.242*(1.-f)
    return lead,trail-lead,.778+.029*(x-.46),f


def main_point(s,x,t,k):
    lead,chord,h,f=wing_section(x)
    y=h+chord*(camber(t)+(k*.60*thickness(t))*f+(.4-t)*(.027-.021*(x-.46)/5.04))
    return s*x,y,lead+chord*t


def stabilizer(s,x,t,k):
    a=(x-.046)/1.685
    tip=min(1.,max(0.,(x-1.592)/.137))**3
    lead=4.484+.29*a+.155*tip
    chord=1.212-.364*a-.287*tip
    return (s*x,.23+k*chord*.488*thickness(t)*(1.-.94*tip),lead+chord*t)


def fin(s,y,t,k):
    # Dorsal fillet blends into the top of the tail cone. Hinge sweeps aft.
    a=max(0.,min(1.,(y-.29)/1.14))
    fillet=.558*max(0.,(.683-y)/.415)**3
    tip=min(1.,max(0.,(y-1.347)/.086))**3
    lead=4.372+.727*a-fillet+.100*tip
    trail=5.949-.234*a-.05*tip
    return (k*(trail-lead)*.472*thickness(t)*(1.-.7*tip),y,lead+(trail-lead)*t)


def panel(part,s,section,span,start,end,steps=14):
    """Close all faces of a foil segment, including the visible cut at the hinge."""
    u=[.5-.5*cos(pi*i/steps) for i in range(steps+1)]
    vert=section==fin
    normal=X if vert else Y
    rows=[]
    for k in (-1,1):
        grid=[]
        for d in span:
            t0=start(d) if callable(start) else start
            t1=end(d) if callable(end) else end
            grid.append([section(s,d,t0+(t1-t0)*t,k) for t in u])
        rows.append(grid)
        if section==main_point:
            part.patch(AERO,grid,mul(normal,k),uv=lambda j,i,p:wing_uv(p,k<0))
        elif vert:
            part.patch(SHELL,grid,mul(normal,k),uv=lambda j,i,p:side_uv(k,p))
        else:
            def paint(j,i,p):
                if abs(p[0])>1.676:
                    return COPPER
                if abs(p[0])>1.562:
                    return TEAL
                return BONE
            part.patch(ENAMEL,grid,mul(normal,k),paint)
    # A narrow seam shadows adjacent control surfaces, capped in a darker finish.
    for idx in (0,-1):
        if not idx and start==0.:
            continue
        edge=[[line[idx] for line in grid] for grid in rows]
        part.patch(TRIM,edge,mul(Z,-1 if idx==0 else 1),SEAL if end!=1. or idx==0 else PEARL)
    for j in (0,-1):
        part.patch(TRIM,[grid[j] for grid in rows],mul(Y if vert else X,(-1 if j==0 else 1)*s),PEARL if j==-1 else TEAL)


def wing_center(cabin):
    # The wing carry-through forms the cabin ceiling. The lower skin blends
    # into the upholstered window rails before reaching the root rib.
    for s in (-1,1):
        panel(cabin,s,main_point,[0.,.212,.376,.412],0.,1.,28)
        for x in (.393,.425):
            path=[main_point(s,x,i/28,1) for i in range(1,29)]
            cabin.tube(TRIM,path,.002,"878b82",6)
        rail0=[(s*.507,.655,-.435+1.383*t/12.) for t in range(13)]
        rail1=[main_point(s,.525,.12+.845*t/12.,-1) for t in range(13)]
        cabin.patch(ENAMEL,[rail0,rail1],(s*.7,-.7,.0),BONE)
        cabin.tube(ENAMEL,rail0,.023,BONE,8)


def wing(s,key):
    w=Part("wing_"+key,origin=(s*2.91,.853,.084))
    ss=[.412,.556,.666,1.02,1.45,1.85,2.184,2.37,2.59,2.79,3.036,3.3,3.62,4.04,4.42,4.81,5.128,5.301]
    panel(w,s,main_point,ss,0.,.739,24)
    panel(w,s,main_point,ss[:3],.739,1.,8)
    panel(w,s,main_point,[5.301,5.34,5.38,5.42,5.45,5.47,5.485,5.495],0.,1.,25)
    # Control origins correspond to points on the swept, inclined hinge line.
    for name,span in (("flap",[.673,1.02,1.45,1.85,2.184,2.37,2.59,2.79,3.029]),
                      ("aileron",[3.043,3.30,3.62,4.04,4.42,4.81,5.128,5.294])):
        pivot=main_point(s,span[0],.742,0.)
        part=Part(name+"_"+key,w,pivot)
        panel(part,s,main_point,span,.745,1.,10)
        for i in (0,len(span)//2,-1):
            x=span[i]+(.063 if i==0 else -.063 if i==-1 else 0.)
            p=main_point(s,x,.728,-1)
            w.bead(ENAMEL,add(p,(0.,.003,.0)),(.026,.02,.065),PEARL,10,5)
            w.rod(METAL,add(p,(0.,-.004,-.03)),add(p,(0.,-.017,.05)),.007,STEEL,8)
        for i in range(1,int((span[-1]-span[0])/.107)):
            x=span[0]+i*.107
            # Flutings pressed into the aluminium trailing-edge skin.
            path=[main_point(s,x,.761+j*.036,1) for j in range(7)]
            part.tube(ENAMEL,path,.0033,PEARL,5)
    # Airfoil-shaped lift strut. The chord axis is approximately fore and aft.
    base=(s*.526,-.35,-.523)
    tip=main_point(s,3.32,.27,-1)
    up=norm(sub(tip,base))
    side=norm(cross(up,Z))
    fore=norm(cross(side,up))
    grid=[]
    for frac,wid in ((0.,1.33),(.056,1.),(.42,.98),(.95,.84),(1.,1.04)):
        row=[]
        for i in range(20):
            t=i*pi/10.
            row.append(add(mix(base,tip,frac),add(mul(side,.020*wid*cos(t)*(1.-.22*sin(t))),mul(fore,.079*wid*sin(t)))))
        grid.append(row)
    w.patch(ENAMEL,grid,lambda j,i,p:add(mul(side,cos(i*pi/10)),mul(fore,sin(i*pi/10))),BONE,wrap=True)
    for pos,radii in ((base,(.093,.066,.124)),(tip,(.104,.069,.135))):
        w.bead(ENAMEL,pos,radii,PEARL,16,8)
    # Filler caps, retaining rings, inspection port.
    for x0,t,r in ((1.357,.273,.069),(.903,.363,.041)):
        pos=main_point(s,x0,t,1)
        w.rod(METAL,add(pos,(0.,-.005,0.)),add(pos,(0.,.008,0.)),r,STEEL,24)
        w.rod(TRIM,add(pos,(0.,.008,0.)),add(pos,(0.,.012,0.)),r*.76,SEAL,24)
        w.box(METAL,add(pos,(0.,.015,0.)),(.017,.01,r*1.1),STEEL,.003,steps=1)
    # Tip, strobes and coloured navigation lamps.
    lamp=main_point(s,5.475,.128,0)
    w.bead(METAL,lamp,(.037,.046,.142),STEEL,16,8)
    w.bead(RED_NAV if s==-1 else GREEN_NAV,add(lamp,(s*.016,.0,-.045)),(.035,.033,.088))
    w.bead(FLASH,add(lamp,(s*.015,.0,.081)),(.029,.029,.052),n=12,k=6)
    if s<0:
        # Pitot tube under left panel.
        pos=main_point(s,2.102,.19,-1)
        w.bead(ENAMEL,pos,(.053,.025,.071),BONE)
        w.rod(METAL,pos,add(pos,(0.,-.176,.036)),.014,STEEL,12,.011)
        w.rod(METAL,add(pos,(0.,-.176,.036)),add(pos,(0.,-.174,-.218)),.012,ALU,12,.007)
        w.rod(TRIM,add(pos,(0.,-.174,-.220)),add(pos,(0.,-.174,-.231)),.006,BLACK,8)
        pos=main_point(s,3.61,.017,0)
        w.box(TRIM,pos,(.36,.104,.055),SEAL,.019)
        for dx in (-.081,.081):
            p=add(pos,(dx,0.,-.027))
            w.rod(METAL,p,add(p,(0.,0.,-.004)),.049,ALU,24)
            w.bead(LAMP,add(p,(0.,0.,-.004)),(.042,.041,.012))
    return w


def empennage(tail):
    elevator=Part("elevator",tail,(0.,.23,5.212))
    for s in (-1,1):
        span=[.046,.161,.285,.485,.695,.92,1.126,1.39,1.537,1.592,1.647,1.688,1.708,1.724]
        def split(x):
            lead=stabilizer(s,x,0.,0.)[2]
            trail=stabilizer(s,x,1.,0.)[2]
            return (5.212-lead)/(trail-lead)
        panel(tail,s,stabilizer,span,0.,split,18)
        panel(elevator,s,stabilizer,span,lambda x:split(x)+.01,1.,12)
        for x in (.31,.92,1.54):
            tail.rod(METAL,(s*x-.035,.214,5.216),(s*x+.035,.214,5.216),.015,STEEL)
        for i in range(15):
            x=.182+i*.094
            a=split(x)+.043
            path=[stabilizer(s,x,a+(.985-a)*j/5,1.) for j in range(6)]
            elevator.tube(ENAMEL,path,.0026,PEARL,5)
        # Static wicks and V-shaped radio antenna.
        for x in (1.526,1.62):
            pos=stabilizer(s,x,.98,0.)
            elevator.rod(TRIM,pos,add(pos,(0.,0.,.117)),.004,BLACK,6,.0025)
        tail.rod(METAL,(0.,1.30,5.33),(s*.49,1.30,5.61),.005,ALU,8,.003)
    def hinge(y):
        z=5.231+.132*(y-.29)
        lead=fin(1,y,0.,0.)[2]
        trail=fin(1,y,1.,0.)[2]
        return (z-lead)/(trail-lead)
    span=[.262,.31,.377,.433,.508,.58,.668,.77,.90,1.03,1.16,1.287,1.347,1.394,1.418,1.432]
    panel(tail,1,fin,span,0.,hinge,18)
    rudder=Part("rudder",tail,(0.,.29,5.231))
    panel(rudder,1,fin,span,lambda y:hinge(y)+.012,1.,12)
    for y in (.36,.92,1.336):
        p=fin(1,y,hinge(y),0.)
        tail.rod(METAL,add(p,(0.,-.024,-.003)),add(p,(0.,.024,.003)),.022,STEEL)
    for s in (-1,1):
        for i in range(10):
            y=.39+.091*i
            u=hinge(y)+.05
            path=[fin(1,y,u+(.977-u)*j/6,s) for j in range(7)]
            rudder.tube(ENAMEL,path,.0034,DARK,5)
    tail.bead(TRIM,(0.,1.422,5.33),(.047,.023,.084),SEAL)
    tail.bead(BEACON,(0.,1.442,5.33),(.035,.029,.049))
    tail.bead(LAMP,(0.,.233,5.974),(.023,.019,.028),n=12,k=6)

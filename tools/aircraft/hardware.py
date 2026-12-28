# SPDX-License-Identifier: GPL-3.0-only
"""Fixed tricycle gear, compression pivots, wheel pants and twisted propeller."""
from math import cos, sin, pi, tau, radians
from mesh import Part, X, Y, Z, add, norm, mul, sub, mix, cross
from finish import (ENAMEL, TRIM, MATTE, METAL, BONE, TEAL, DARK, COPPER,
                    GOLD, BLACK, RUBBER, SEAL, STEEL, ALU, CHROME, RED, PEARL)


def wheel_assembly(key,s):
    nose=s==0
    radius=.165 if nose else .203
    width=.113 if nose else .152
    pos=(s*1.27,-1.25+radius,-1.27 if nose else .38)
    mount=(s*.401,-.287,-1.415 if nose else .219)
    base=Part("gear_"+key,origin=mount)
    spring=Part("spring_"+key,base,mount)
    truck=Part("bogie_"+key,base,pos)
    tire=Part("wheel_"+key,truck,pos)
    if nose:
        a=(0.,-.48,-1.377)
        b=(0.,-.715,-1.324)
        spring.rod(METAL,mount,a,.071,ALU,20)
        spring.rod(ENAMEL,a,b,.055,BONE,20)
        spring.rod(METAL,b,pos,.037,CHROME,20)
        spring.rod(METAL,b,mix(b,pos,.12),.063,STEEL,20)
        for j in (-1,1):
            truck.rod(METAL,(0.,-.839,-1.279),(j*.076,-.91,-1.225),.025,ALU)
            truck.rod(METAL,(j*.076,-.91,-1.225),(j*.074,-1.081,-1.27),.022,ALU)
        spring.tube(METAL,[b,(0.,-.771,-1.201),(0.,-.858,-1.286)],.013,STEEL)
    else:
        a=add(mount,(s*.113,-.133,.012))
        b=add(pos,(-s*.143,.121,-.008))
        # Streamlined leg fairing with an oval leading edge, a brake hose
        # and a flexible joint where the spring enters the fuselage.
        side=norm(cross(sub(b,a),Z))
        rows=[]
        for t,w in ((0.,1.48),(.125,1.06),(.81,.87),(.97,.80),(1.,.84)):
            v=mix(a,b,t)
            rows.append([add(v,add(mul(side,w*.045*cos(i*pi/8)),mul(Z,w*.1*sin(i*pi/8)))) for i in range(16)])
        spring.patch(ENAMEL,rows,lambda j,i,p:add(mul(side,cos(i*pi/8)),mul(Z,sin(i*pi/8))),BONE,wrap=True)
        spring.bead(ENAMEL,a,(.115,.09,.168),PEARL)
        spring.rod(METAL,b,add(pos,(-s*.087,.0,0.)),.034,STEEL)
        spring.rod(TRIM,add(a,(0.,-.01,.111)),add(b,(0.,0.,.083)),.006,BLACK,6)
        truck.rod(METAL,add(pos,(-s*.144,.0,0.)),pos,.041,STEEL)
        truck.bead(ENAMEL,b,(.09,.066,.133),BONE)
    section=[(-.48,.442),(-.53,.64),(-.51,.79),(-.47,.883),(-.38,.959),(-.29,.998)]
    for t in (-.186,0.,.186):
        section.extend([(t-.032,1.),(t-.018,.978),(t+.018,.978),(t+.032,1.)])
    section.extend([(.29,.998),(.38,.959),(.47,.883),(.51,.79),(.53,.64),(.48,.442)])
    tire.revolve(MATTE,pos,X,[(x*width,t*radius) for x,t in section],RUBBER,40)
    for j in (-1,1):
        axis=mul(X,j)
        def p(t):
            return add(pos,mul(axis,width*t))
        tire.rod(METAL,p(.392),p(.53),radius*.457,ALU,24)
        tire.rod(TRIM,p(.53),p(.536),radius*.36,SEAL,20)
        tire.rod(METAL,p(.536),p(.588),radius*.19,ALU,20,radius*.145)
        for i in range(6):
            q=add(p(.535),(0.,radius*.268*sin(i*pi/3),radius*.268*cos(i*pi/3)))
            tire.rod(METAL,q,add(q,mul(axis,.009)),.008,STEEL,6)
        # A short stripe is useful for judging rotation and braking.
        tire.box(ENAMEL,add(p(.522),(0.,-.136 if nose else -.158,0.)),(.004,.041,.012),PEARL)
    # Wheel pant lofted along Z. Open bottom exposes the contacting tread.
    def spat(t):
        result=[]
        for dz,w,lo,hi in [(-1.48,.03,.15,.18),(-1.43,.27,.0,.52),(-1.266,.51,-.122,.852),
                            (-1.06,.640,-.196,1.056),(-.68,.686,-.234,1.17),
                            (-.225,.696,-.233,1.237),(.224,.689,-.219,1.204),
                            (.71,.634,-.163,1.048),(1.146,.531,-.042,.838),
                            (1.51,.374,.105,.682),(1.79,.206,.245,.54),(1.96,.002,.405,.409)]:
            # The first and second side walls blend smoothly into the crown.
            theta=t*1.84
            for_y=(cos(theta)-cos(1.84))/(1.-cos(1.84))
            result.append(add(pos,(.94*w*radius*sin(theta),radius*(lo+(hi-lo)*for_y),radius*dz)))
        return result
    for j in (-1,1):
        for a,b,c,k in [(0.,.465,BONE,6),(.465,.51,COPPER,2),(.51,.568,BONE,2),
                         (.568,.803,TEAL,5),(.803,.845,GOLD,2),(.845,1.,DARK,3)]:
            rows=[spat(j*(a+(b-a)*i/k)) for i in range(k+1)]
            truck.patch(ENAMEL,rows,lambda r,i,p:(p[0]-pos[0],p[1]-pos[1]-.322*radius,0.),c)
        truck.tube(TRIM,spat(j),.004,SEAL,6)
        for z in (-.131,.115):
            p=add(pos,(j*.656*radius,.056,z))
            truck.rod(METAL,p,add(p,(j*.006,0.,0.)),.006,STEEL,6)


def propeller():
    pivot=(0.,0.,-2.30)
    hub=Part("prop",origin=pivot)
    # Polished spinner blends forward into the pointed nose.
    hub.revolve(METAL,pivot,Z,[(-.187,.005),(-.18,.032),(-.165,.052),(-.131,.080),
        (-.077,.105),(-.036,.118),(.03,.127),(.071,.127)],CHROME,40)
    hub.revolve(ENAMEL,pivot,Z,[(.062,.132),(.073,.132)],DARK,40)
    blade=Part("blades",hub,pivot)
    for side in (-1,1):
        blade.rod(METAL,pivot,(0.,side*.155,-2.30),.052,STEEL,16)
        # span, chord, depth, twist in degrees, sweep
        stations=[(.109,.087,.083,42.,.0),(.157,.111,.057,39.,.005),
                  (.265,.147,.038,33.,.009),(.398,.155,.026,27.,.008),
                  (.559,.143,.021,21.,.003),(.735,.12,.016,17.,-.006),
                  (.826,.104,.014,14.,-.013),(.868,.098,.013,13.,-.016),
                  (.886,.095,.012,12.,-.017),(.942,.081,.010,11.,-.019),
                  (.961,.048,.008,10.,-.016),(.965,.005,.005,10.,-.016)]
        def ring(frame):
            span,chord,depth,angle,sweep=frame
            theta=radians(angle)
            result=[]
            for i in range(16):
                a=i*pi/8
                x=.5*chord*cos(a)
                z=.5*depth*sin(a)
                result.append((side*(sweep+x*cos(theta)+z*sin(theta)),side*span,-2.30+z*cos(theta)-x*sin(theta)))
            return result
        for start,end,c in ((0,6,BLACK),(6,7,BONE),(7,8,BLACK),(8,11,COPPER)):
            frames=stations[start:end+1]
            grid=[ring(q) for q in frames]
            blade.patch(ENAMEL,grid,lambda j,i,p:sub(p,(side*frames[j][-1],p[1],-2.3)),c,wrap=True)
        for i in range(6):
            t=(i+.5)*pi/3
            hub.bead(METAL,(.127*cos(t),.127*sin(t),-2.264),(.005,.005,.005),ALU,7,4)

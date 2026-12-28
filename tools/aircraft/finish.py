# SPDX-License-Identifier: GPL-3.0-only
"""Original enamel finish and stencils. Coordinates of the livery are in metres."""
from functools import lru_cache
from math import sin, cos, pi
from random import Random
from PIL import Image, ImageDraw, ImageFont

from mesh import ART, material

BONE="f5f4ea"
PEARL="e9e7de"
TEAL="0b3b47"
DARK="072b35"
MINT="4c9b99"
COPPER="d57136"
GOLD="efaa55"
SEAL="202932"
BLACK="13181c"
PANEL="343d41"
STEEL="a8b0b0"
ALU="d1d4ce"
CHROME="d2d9d9"
RED="c62d28"
TAN="ac8260"
RUBBER="1c2023"
SOFT="454443"

# Vertex colour provides small variations of tone without fragmenting batches.
ENAMEL=material("Enamel","bab9b4",rough=.33,metal=.13)
TRIM=material("Trim",rough=.54,metal=.08)
METAL=material("Aluminium",rough=.30,metal=.7)
MATTE=material("Matte",rough=.81)
SOFT_TOUCH=material("Upholstery",rough=.69)
GLASS=material("Glazing","417a85",.10,.18,.35,double=True)
SHELL=material("Fuselage","bcbab3",rough=.33,metal=.13,texture="enamel.png",double=True)
AERO=material("Airfoil","bcbab3",rough=.34,metal=.11,texture="wings.png",double=True)
LENS=material("Lens","8d9c99",.16,.18,.054,double=True)
RED_NAV=material("Port","ff2313",.18,.1,light=1.)
GREEN_NAV=material("Starboard","0aff94",.18,.1,light=1.)
LAMP=material("Taxi","fff4d7",.16,.1,light=.88)
FLASH=material("Strobe","f8fcff",.12,.1,light=1.)
BEACON=material("Beacon","ff3520",.17,.1,light=1.)


@lru_cache(None)
def font(size,condensed=True):
    face="BarlowCondensed-SemiBold.ttf" if condensed else "Barlow-SemiBold.ttf"
    return ImageFont.truetype(str(ART.parent/"fonts"/face),size)


def side_uv(s,p):
    return ((p[2]+2.48)/8.64, ((1.52-p[1])/2.16 + (1 if s==1 else 0))*.5)


def wing_uv(p,under=False):
    return (abs(p[0])/5.6,((p[2]+.80)/1.90 + int(under))*.5)


def arc(points,n=72):
    """Cubic Bézier segment, in the same space as the input control points."""
    def coord(t,a,b,c,d):
        return a*(1-t)**3+3*b*t*(1-t)**2+3*c*t*t*(1-t)+d*t**3
    return [tuple(coord(i/n,*q) for q in zip(*points)) for i in range(n+1)]


def fuselage():
    # Two side projections. Only the alphanumeric stencils need flipping.
    canvas=Image.new("RGB",(4096,2048),"#"+BONE)
    d=ImageDraw.Draw(canvas)
    for side in (-1,1):
        def pt(z,y):
            u,v=side_uv(side,(0.,y,z))
            return round(u*4096),round(v*2048)
        def poly(points,c):
            d.polygon([pt(*xy) for xy in points],"#"+c)
        def line(points,c,w=1):
            d.line([pt(*xy) for xy in points],"#"+c,width=w)
        def stamp(z,y,string,size,c,slope=0,skew=.0,condensed=False):
            img=Image.new("RGBA",(size*12,size*2))
            ImageDraw.Draw(img).text((img.width/2,img.height/2),string,font=font(size,condensed),fill="#"+c,anchor="mm")
            if skew:
                img=img.transform(img.size,Image.Transform.AFFINE,(1,skew,-skew*size,0,1,0),Image.Resampling.BICUBIC)
            if side>0:
                img=img.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            if slope:
                img=img.rotate(slope,Image.Resampling.BICUBIC,expand=True)
            x,y=pt(z,y)
            canvas.paste(img,(x-img.width//2,y-img.height//2),img)
        # Keel, broad rising ribbon, contrasting pinline and a copper spear.
        ridge=arc([(-2.46,-.076),(-.70,-.32),(1.54,-.26),(5.46,.23)])
        poly(ridge+[(6.10,.14),(6.10,-.636),(-2.46,-.636)],TEAL)
        poly(arc([(-2.46,-.17),(.56,-.53),(2.5,-.03),(5.6,.208)])+
             [(6.10,.14),(6.10,-.636),(-2.46,-.636)],DARK)
        upper=arc([(-2.46,-.003),(-.15,-.192),(2.20,-.13),(5.46,.24)])
        poly(upper+list(reversed([(z,y+.04) for z,y in ridge])),TEAL)
        line([(z,y-.012) for z,y in upper],MINT,2)
        poly(arc([(-2.46,-.062),(-.2,-.17),(2.83,-.28),(5.4,.30)])+
             list(reversed(arc([(-2.46,-.073),(.95,-.40),(2.84,-.16),(5.4,.30)]))),COPPER)
        line(arc([(-2.46,-.062),(-.2,-.17),(2.83,-.28),(5.4,.30)]),GOLD,5)
        # Sweep on the empennage, crossing the rudder hinge.
        poly(arc([(3.47,-.002),(4.78,.10),(5.29,.74),(5.96,1.41)])+
             [(6.12,1.38),(6.12,.025),(5.76,.135),(3.47,-.008)],TEAL)
        poly(arc([(4.05,.101),(5.43,.22),(5.99,.99),(6.14,1.0)])+
             [(6.14,-.25),(4.05,-.25)],DARK)
        poly(arc([(4.36,.258),(4.76,.356),(5.38,.74),(5.87,1.40)])+
             list(reversed(arc([(4.36,.258),(4.86,.323),(5.49,.73),(6.,1.22)]))),COPPER)
        line(arc([(4.45,.28),(4.84,.36),(5.41,.76),(5.93,1.29)]),GOLD,6)
        # Faceted serra motif, split by a glimpse of clear sky.
        poly([(4.60,1.455),(6.14,1.455),(6.14,1.054),(5.72,.84),(5.37,1.075),(5.15,.947)],TEAL)
        poly([(5.105,1.156),(5.37,1.285),(5.65,1.144),(5.48,1.193),(5.37,1.238)],BONE)
        poly([(5.34,1.19),(5.48,1.252),(5.765,1.067),(5.465,1.20),(5.365,1.17)],GOLD)
        poly([(4.68,.655),(5.04,1.455),(5.1,1.455),(4.76,.65)],GOLD)
        poly([(4.96,1.477),(6.14,1.477),(6.14,1.388),(4.96,1.388)],COPPER)
        # Skin seams and raised rivet highlights. Restrained contrast survives mipmaps.
        for z,top in [(-1.68,.287),(-1.15,.298),(1.70,.40),(2.15,.328),(3.86,.32),(4.47,.40)]:
            line([(z,top),(z,-.1)],"bcbcb8")
            line([(z,-.105),(z,-.62)],"203e45")
            for j in range(26):
                y=top-j*.041
                if y<-.626:
                    break
                x0,y0=pt(z+.015,y)
                d.ellipse((x0-1,y0-1,x0+1,y0+1),fill="#9ca5a4" if y>-.065 else "#173038")
                d.point((x0,y0-1),fill="#e4e7db" if y>-.065 else "#748183")
        stamp(2.97,.162,"PT-SDV",142,TEAL,2.2,.20)
        stamp(-1.49,.048,"SERRA",36,TEAL,0,.2)
        stamp(-1.488,-.002,"D O    V E N T O",14,TEAL)
        stamp(.72,-.075,"EXPERIMENTAL",17,TEAL,condensed=True)
        stamp(5.58,.585,"BRASIL",28,BONE)
        # Small Brazilian tricolour next to the access door.
        z,y=.72,.014
        poly([(z-.084,y-.053),(z+.084,y-.053),(z+.084,y+.053),(z-.084,y+.053)],"137447")
        poly([(z-.071,y),(z,y+.045),(z+.071,y),(z,y-.045)],"f4c84c")
        cx,cy=pt(z,y)
        d.ellipse((cx-12,cy-12,cx+12,cy+12),fill="#1b3a6a")
        line([(z-.024,y+.004),(z+.022,y-.004)],BONE,2)
    canvas.save(ART/"enamel.png")


def wings():
    canvas=Image.new("RGB",(2048,1024),"#"+BONE)
    d=ImageDraw.Draw(canvas)
    for under in (False,True):
        def pt(x,z):
            u,v=wing_uv((x,0.,z),under)
            return round(u*2048), round(v*1024)
        def poly(points,c):
            d.polygon([pt(*xy) for xy in points],"#"+c)
        def line(points,c,w=1):
            d.line([pt(*xy) for xy in points],"#"+c,width=w)
        for i in range(12):
            x=.62+i*.394
            line([(x,-.79),(x,.99)],"9da8a2",2)
            line([(x+.004,-.79),(x+.004,.99)],"fffef4")
            for j in range(38):
                z=-.74+j*.044
                a,b=pt(x+.016,z)
                d.line((a,b,a+1,b),fill="#99a39f")
        for z in (-.45,-.12,.31,.486):
            line([(0.,z),(5.5,z)],"9da5a4",2)
        # Tank and inspection doors.
        if not under:
            d.rounded_rectangle([pt(.65,-.40),pt(2.03,.172)],radius=10,outline="#9ba4a3",width=2)
            for i in range(2):
                d.text(pt(1.55,-.28+i*.041),["AVGAS 100LL","   100 L"][i],font=font(11),fill="#a94c32")
        else:
            for i in range(4):
                x=.88+i*.86
                d.ellipse([pt(x-.071,.19),pt(x+.071,.33)],outline="#9eaaa9",width=2)
        for i in range(2):
            x=2.44+i*1.4
            d.text(pt(x,.39),"NÃO PISE",font=font(13),fill="#8a938b",anchor="mm")
        # Scalloped wing tip blocks. Port and starboard share a mirrored atlas.
        poly(arc([(4.65,-.79),(5.35,-.35),(5.21,.42),(5.085,1.07)])+
             [(5.6,1.07),(5.6,-.79)],TEAL)
        poly(arc([(5.11,-.79),(5.42,-.29),(5.40,.49),(5.21,1.07)])+
             [(5.6,1.07),(5.6,-.79)],COPPER)
        for i in range(2):
            a=.05*i
            line(arc([(4.54+a,-.79),(5.24+a,-.35),(5.10+a,.42),(4.975+a,1.07)]),
                 COPPER if i==0 else GOLD,10 if i==0 else 4)
    canvas.save(ART/"wings.png")


def grain():
    """Tileable three-channel grain field for paint, vinyl and glazing."""
    sequence=Random(172)
    def octave(n):
        buf=bytes(sequence.randrange(256) for i in range(n*n))
        if n==512:
            return Image.frombytes("L",(n,n),buf)
        pixels=bytes(buf[(j%n)*n+(i%n)] for j in range(-2,n+2) for i in range(-2,n+2))
        tile=Image.frombytes("L",(n+4,n+4),pixels)
        return tile.resize((512,512),Image.Resampling.BICUBIC,box=(2,2,n+2,n+2))
    detail=Image.merge("RGB",(octave(512),octave(91),octave(17)))
    detail.save(ART/"grain.png")

# SPDX-License-Identifier: GPL-3.0-only
"""Print artwork for the 3D instrument panel. No photos or scanned gauges."""

from math import cos, radians, sin

from finish import font
from mesh import ART, material
from PIL import Image, ImageDraw

DIAL = material("InstrumentPrint", rough=0.88, light=0.65, texture="instruments.png")
ATTITUDE = material("Horizon", rough=0.85, light=0.66, texture="attitude.png")
NEEDLE = material("Pointers", "f7f7e6", rough=0.66, light=0.84)
LUBBER = material("Lubber", "ffad3a", rough=0.61, light=0.74)
PANEL_PRINT = material("Lettering", rough=0.76, light=0.11, texture="placards.png")
SCREENS = material("Avionics", "0e191b", rough=0.64)
TAPE = material("MagneticCompass", rough=0.87, light=0.52, texture="compass.png")
SCALE = 512
INK = "#111719"
WHITE = "#fffcf1"
PALE = "#c7d5cc"
GREY = "#748386"
GOLD = "#edb34f"
RED = "#ff4437"
GREEN = "#38cc78"
BLUE = "#66c6ce"


def polar(r, degrees, x=256, y=256):
    return round(x + r * sin(radians(degrees))), round(y - r * cos(radians(degrees)))


def item_uv(index, u, v):
    x, y = index % 4, index // 4
    return ((x + 0.50 + 0.49 * u) / 4, (y + 0.50 - 0.49 * v) / 4)


def label_uv(x, y, w, h):
    return (x / 2048, y / 1024, (x + w) / 2048, (y + h) / 1024)


class Dial:
    def __init__(self):
        self.image = Image.new("RGB", (SCALE, SCALE), INK)
        self.draw = ImageDraw.Draw(self.image)
        self.ring(239, 3, "#384244")

    def text(self, x, y, value, size=33, c=WHITE):
        self.draw.text((x, y), str(value), font=font(size), fill=c, anchor="mm")

    def ring(self, r, w, c, first=0, last=360):
        self.draw.arc((256 - r, 256 - r, 256 + r, 256 + r), first - 90, last - 90, c, width=w)

    def mark(self, angle, r, extension, w, c):
        self.draw.line((polar(r, angle), polar(r - extension, angle)), fill=c, width=w)

    def triangle(self, angle, r=220, w=3.0, height=20, c=GOLD):
        self.draw.polygon([polar(r, angle), polar(r - height, angle - w), polar(r - height, angle + w)], c)

    def scale(self, start, stop, step, fn, major, fmt=str, r=223, number=150, wide=5, fontsize=42, minor=13):
        for v in range(start, stop + 1, step):
            a = fn(v)
            large = v % major == 0
            self.mark(a, r, 31 if large else minor, wide + 2 if large else wide - 2, WHITE)
            if large and fmt(v):
                self.text(*polar(number, a), fmt(v), fontsize)

    def window(self, x, y, w, h, text, c=WHITE):
        self.draw.rounded_rectangle(
            (x - w / 2, y - h / 2, x + w / 2, y + h / 2), radius=6, fill="#060a0e", outline=GREY, width=2
        )
        self.text(x, y - 3, text, h - 6, c)


def airspeed():
    d = Dial()

    def angle(v):
        return -24 + 1.78 * v

    d.ring(234, 16, GREEN, angle(48), angle(129))
    d.ring(234, 16, GOLD, angle(129), angle(163))
    d.ring(216, 11, WHITE, angle(40), angle(85))
    d.scale(0, 180, 5, angle, 20, r=201, number=136, fontsize=39)
    d.mark(angle(163), 241, 70, 11, RED)
    d.text(256, 211, "KNOTS", 31)
    d.text(256, 302, "IAS", 24, PALE)
    d.text(203, 69, "KT", 21, GREY)
    return d.image


def altimeter():
    d = Dial()
    d.scale(0, 98, 2, lambda t: t * 3.6, 10, lambda t: t // 10, r=230, number=161, fontsize=50)
    d.text(256, 186, "ALT", 40)
    d.text(256, 303, "FEET", 27, PALE)
    d.text(256, 341, "× 1000", 24, PALE)
    d.window(339, 255, 75, 32, "1013")
    d.text(338, 281, "hPa", 17, GREY)
    d.ring(111, 3, GREY, 145, 215)
    return d.image


def turn():
    d = Dial()
    for sign in (-1, 1):
        d.mark(sign * 90, 218, 40, 13, WHITE)
        d.mark(sign * 111, 218, 42, 13, WHITE)
        d.text(256 + sign * 149, 350, "L" if sign < 0 else "R", 42)
    d.text(256, 130, "TURN", 36)
    d.text(256, 164, "COORDINATOR", 29, PALE)
    d.text(256, 396, "2 MIN", 31)
    d.text(256, 430, "NO PITCH INFORMATION", 18, GREY)
    pts = [(x, 347 - 0.00103 * (x - 256) ** 2) for x in range(137, 376)]
    for w, c in [(45, "#5c696d"), (37, "#e4e9d8")]:
        d.draw.line(pts, fill=c, width=w)
    for x in (231, 281):
        d.draw.line((x, 324, x, 370), fill=INK, width=5)
    return d.image


def direction():
    d = Dial()
    d.ring(223, 2, GREY)
    for angle in range(0, 360, 5):
        d.mark(
            angle,
            225,
            35 if angle % 30 == 0 else 21 if angle % 10 == 0 else 12,
            7 if angle % 30 == 0 else 4,
            WHITE,
        )
        if angle % 30:
            continue
        label = {0: "N", 90: "E", 180: "S", 270: "W"}.get(angle, str(angle // 10))
        size = 53 if angle % 90 == 0 else 44
        stamp = Image.new("RGBA", (85, 67))
        ImageDraw.Draw(stamp).text(
            (42, 30), label, font=font(size), anchor="mm", fill=GOLD if angle % 90 == 0 else WHITE
        )
        stamp = stamp.rotate(-angle, Image.Resampling.BICUBIC, expand=True)
        x, y = polar(155, angle)
        d.image.paste(stamp, (x - stamp.width // 2, y - stamp.height // 2), stamp)
    d.ring(115, 2, GREY)
    return d.image


def vertical_speed():
    d = Dial()
    d.scale(-20, 20, 1, lambda v: -90 + 8 * v, 5, lambda v: abs(v) if v else "0", number=144, fontsize=41)
    d.text(256, 200, "VERTICAL", 25, PALE)
    d.text(256, 223, "SPEED", 25, PALE)
    d.text(256, 305, "100 FT/MIN", 25)
    d.text(64, 204, "UP", 20, WHITE)
    d.text(67, 307, "DN", 20, WHITE)
    return d.image


def tachometer():
    d = Dial()

    def angle(v):
        return -133 + v * 9.0

    d.ring(234, 15, GREEN, angle(19), angle(24))
    d.ring(234, 8, GREEN, angle(24), angle(27))
    d.scale(0, 30, 1, angle, 5, r=213, number=148, fontsize=44)
    d.mark(angle(27), 241, 60, 11, RED)
    d.text(256, 208, "RPM", 38)
    d.text(256, 300, "× 100", 26)
    d.text(256, 395, "ENGINE", 22, PALE)
    return d.image


def auxiliary(kind):
    d = Dial()
    if kind == "fuel":
        name, unit, start, stop, step, major = "FUEL", "LITROS", 0, 200, 10, 50
        zones = [(0, 20, RED), (20, 42, GOLD), (42, 200, GREEN)]
    elif kind == "bus":
        name, unit, start, stop, step, major = "BUS", "VOLTS", 0, 32, 1, 4
        zones = [(0, 20, RED), (20, 25, GOLD), (25, 29, GREEN), (29, 32, RED)]
    else:
        name, unit, start, stop, step, major = "FLOW", "L / H", 0, 60, 2, 10
        zones = [(0, 4, GOLD), (4, 49, GREEN), (49, 60, GOLD)]

    def angle(v):
        return -126.0 + v * 252.0 / stop

    for a, b, c in zones:
        d.ring(231, 16, c, angle(a), angle(b))
    d.scale(start, stop, step, angle, major, number=143, r=207, fontsize=39)
    d.text(256, 193, name, 30)
    d.text(256, 338, unit, 34, PALE)
    d.text(256, 389, "TOTAL" if kind == "fuel" else "DC" if kind == "bus" else "FUEL", 24, GREY)
    return d.image


def horizon():
    # The moving texture extends beyond the window so pitch can shift it
    # vertically while the glass and miniature aeroplane remain fixed.
    image = Image.new("RGB", (512, 1024), "#4d92c0")
    d = ImageDraw.Draw(image)
    d.rectangle((0, 512, 512, 1024), fill="#9d5937")
    d.line((0, 512, 512, 512), WHITE, width=6)
    for n in range(-75, 76, 5):
        if not n:
            continue
        y = 512 - n * 6.5
        w = 48 if n % 10 else 78
        d.line((256 - w, y, 256 + w, y), WHITE, width=4)
        if n % 10 == 0:
            for s in (-1, 1):
                d.text((256 + s * 105, y - 2), str(abs(n)), font=font(29), fill=WHITE, anchor="mm")
    image.save(ART / "attitude.png")


def plate_text():
    """Larger black panel pads and engraved switch legends, 2048 x 1024."""
    img = Image.new("RGB", (2048, 1024), "#252c30")
    d = ImageDraw.Draw(img)

    def text(x, y, txt, size=42, c=WHITE, condensed=True):
        d.text((x, y), txt, font=font(size, condensed), fill=c, anchor="mm")

    d.rounded_rectangle((3, 3, 606, 144), 12, "#21292e", WHITE, width=4)
    text(305, 67, "P T - S D V", 112)
    for x, label in enumerate(["BAT", "ALT", "AVIO", "NAV", "LUZ", "PITOT", "BOMBA"]):
        text(94 + 188 * x, 181, label, 46)
        text(94 + 188 * x, 258, "ON", 21, PALE)
    for i, label in enumerate(["POTÊNCIA", "MISTURA", "FLAPS", "MAGNETOS", "FREIO"]):
        text(165 + 330 * i, 333, label, 48)
    for i, label in enumerate(["0", "10", "20", "30"]):
        text(1630, 468 + i * 109, label, 56)
        d.line([(1700, 470 + i * 109), (1760, 470 + i * 109)], fill=WHITE, width=5)
    # A limitation card and matching metal type plate above the glove box.
    d.rounded_rectangle((5, 417, 1066, 975), radius=14, fill="#172025", outline="#8d9693", width=5)
    text(536, 491, "SERRA  DO  VENTO    /    172", 70, WHITE, False)
    d.line([(44, 563), (1020, 563)], fill=GOLD, width=6)
    for i, (label, number) in enumerate(
        [
            ("COMBUSTÍVEL UTILIZÁVEL", "200,6 L"),
            ("MOTOR", "180 HP"),
            ("ROTAÇÃO MÁXIMA", "2700 RPM"),
            ("FLAPS", "0°     10°     20°     30°"),
        ]
    ):
        d.text((58, 630 + 91 * i), label, font=font(48), fill=PALE, anchor="lm")
        d.text((1013, 630 + 91 * i), number, font=font(48), fill=WHITE, anchor="rm")
    for i, label in enumerate(["MOTOR", "VOLTS", "FUEL", "FIRE", "PITOT", "BOMBA"]):
        text(1158 + 180 * (i % 2), 484 + 101 * (i // 2), label, 44)
    text(1295, 814, "L   BOTH   R", 48)
    text(1300, 889, "CORTAR", 44, GOLD)
    text(1300, 962, "TRIM", 49, WHITE)
    text(950, 69, "SDV  ·  NAV", 59, WHITE, False)
    text(1390, 69, "ELÉTRICO", 52, WHITE, False)
    img.save(ART / "placards.png")


def build():
    atlas = Image.new("RGB", (2048, 2048), INK)
    imgs = [
        airspeed(),
        altimeter(),
        turn(),
        direction(),
        vertical_speed(),
        tachometer(),
        auxiliary("fuel"),
        auxiliary("bus"),
        auxiliary("flow"),
    ]
    for i, img in enumerate(imgs):
        atlas.paste(img, ((i % 4) * 512, (i // 4) * 512))
    atlas.save(ART / "instruments.png")
    horizon()
    plate_text()
    tape = Image.new("RGB", (4096, 208), "#13191b")
    d = ImageDraw.Draw(tape)
    for degree in range(-5, 371, 5):
        x = round(degree / 360 * 4096)
        gap = 57 if degree % 30 == 0 else 33 if degree % 10 == 0 else 23
        d.line((x, 170 - gap, x, 170), fill=PALE, width=8 if degree % 30 == 0 else 5)
        if degree % 30 == 0:
            name = {0: "N", 90: "E", 180: "S", 270: "W"}.get(degree % 360, str((degree % 360) // 10))
            d.text((x, 52), name, font=font(106), anchor="mm", fill=GOLD if degree % 90 == 0 else WHITE)
    d.line((0, 174, 4096, 174), fill=GREY, width=4)
    tape.save(ART / "compass.png")

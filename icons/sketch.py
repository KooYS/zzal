"""Draws the pencil-sketch icon candidates (9-16) as SVG. Run from the project folder."""
import math
import random

LEAD = '#2E2D33'


def line(*pts):
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = max(2, int(math.hypot(x1 - x0, y1 - y0) / 14))
        out += [(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n) for i in range(n)]
    return out + [pts[-1]]


def curve(a, b, c, d, n=36):
    def at(t, k):
        return (1-t)**3*a[k] + 3*(1-t)**2*t*b[k] + 3*(1-t)*t*t*c[k] + t**3*d[k]
    return [(at(i/n, 0), at(i/n, 1)) for i in range(n + 1)]


def oval(cx, cy, rx, ry, a0=0, a1=360, n=70):
    return [(cx + rx*math.cos(math.radians(a0 + (a1-a0)*i/n)), cy + ry*math.sin(math.radians(a0 + (a1-a0)*i/n))) for i in range(n + 1)]


def path(pts):
    return 'M' + ' L'.join(f'{x:.1f},{y:.1f}' for x, y in pts)


def pencil(pts, width=26, color=LEAD, passes=None):
    """A bundle of thin wobbly strokes: dense in the middle, frayed at the edges and ends."""
    out = []
    for _ in range(passes or max(5, int(width * .6))):
        ox, oy = random.gauss(0, width / 4), random.gauss(0, width / 4)
        p, q, amp = random.uniform(0, 6), random.uniform(0, 6), width * .1
        cut = slice(random.randint(0, 1), len(pts) - random.randint(0, 1))
        wobble = [(x + ox + amp*math.sin(i*.35 + p), y + oy + amp*math.sin(i*.29 + q)) for i, (x, y) in enumerate(pts)][cut]
        out.append(f'<path d="{path(wobble)}" fill="none" stroke="{color}" stroke-width="{random.uniform(3, 7):.1f}" '
                   f'stroke-opacity="{random.uniform(.35, .75):.2f}" stroke-linecap="round" stroke-linejoin="round"/>')
    return ''.join(out)


clips = 0


def hatch(shape, color, gap=15, width=8, slope=1.0, opacity=.6):
    """Back-and-forth shading clipped loosely to a shape."""
    global clips
    clips += 1
    xs, ys = [p[0] for p in shape], [p[1] for p in shape]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    span, out, x = (y1 - y0) / slope, [], x0 - (y1 - y0) / slope
    while x < x1:
        j = lambda: random.uniform(-7, 7)
        out.append(f'<path d="M{x+j():.1f},{y1+8:.1f} L{x+span+j():.1f},{y0-8:.1f}" stroke="{color}" stroke-width="{width*random.uniform(.7, 1.3):.1f}" '
                   f'stroke-opacity="{opacity*random.uniform(.7, 1.2):.2f}" stroke-linecap="round"/>')
        x += gap * random.uniform(.7, 1.3)
    return f'<clipPath id="c{clips}"><path d="{path(shape)} Z"/></clipPath><g clip-path="url(#c{clips})">{"".join(out)}</g>'


def icon(name, seed, draw):
    random.seed(seed)
    grain = ''.join(f'<circle cx="{random.uniform(110, 914):.0f}" cy="{random.uniform(110, 914):.0f}" r="{random.uniform(1, 2.6):.1f}" '
                    f'fill="#8A7A5C" fill-opacity="{random.uniform(.08, .28):.2f}"/>' for _ in range(700))
    with open(f'icons/{name}.svg', 'w') as f:
        f.write('<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
                '<clipPath id="paper"><rect x="100" y="100" width="824" height="824" rx="185"/></clipPath>'
                '<g clip-path="url(#paper)"><rect x="100" y="100" width="824" height="824" fill="#FBF6E9"/>'
                f'{grain}{draw()}</g><rect x="103" y="103" width="818" height="818" rx="182" fill="none" stroke="#D9CFB8" stroke-width="6"/></svg>\n')


def kk_face():
    head = oval(512, 512, 325, 318, -100, 275)
    mouth = line((335, 575), (690, 575)) + curve((690, 575), (685, 700), (610, 755), (512, 755)) + curve((512, 755), (414, 755), (340, 700), (335, 575))
    tongue = oval(512, 708, 88, 38)
    eyes = ''.join(pencil(line((x, 345), (x + 125, 345), (x + 125, 495)), 34) + pencil(line((x, 418), (x + 125, 418)), 34) for x in (315, 585))
    return hatch(head, '#FFC928', 17, 13, 1.1, .75) + pencil(head, 28) + eyes + hatch(mouth, LEAD, 11, 10, 1.4, .8) + hatch(tongue, '#F0525F', 9, 9, .9, .9) + pencil(mouth, 26)


def zz_face():
    z = lambda x: line((x, 325), (x + 165, 325), (x, 505), (x + 165, 505))
    tongue = line((455, 650), (625, 650), (625, 740)) + oval(540, 740, 85, 85, 0, 180) + line((455, 740), (455, 650))
    return pencil(z(265), 42) + pencil(z(595), 42) + hatch(tongue, '#F0525F', 11, 10, 1.2, .8) + pencil(tongue, 20) + pencil(line((540, 665), (540, 750)), 10) + pencil(curve((290, 650), (430, 636), (600, 660), (735, 645)), 42)


def cat():
    head = (line((235, 570), (245, 265), (400, 370)) + curve((400, 370), (470, 350), (555, 350), (624, 370)) + line((624, 370), (779, 265), (789, 570))
            + curve((789, 570), (780, 745), (650, 805), (512, 805)) + curve((512, 805), (374, 805), (244, 745), (235, 570)))
    patch = line((245, 265), (400, 370)) + curve((400, 370), (400, 470), (320, 500), (238, 470)) + line((238, 470), (245, 265))
    out = hatch(patch, '#F59A2E', 14, 12, 1.1, .8) + pencil(head, 28)
    for cx in (390, 634):
        out += hatch(oval(cx, 535, 50, 52, 0, 180), LEAD, 8, 9, 1.3, .9) + pencil(line((cx - 72, 530), (cx + 72, 530)), 28)
    out += hatch([(475, 618), (549, 618), (512, 660)], '#F0525F', 8, 9, 1, .95)
    out += pencil(curve((445, 725), (480, 675), (545, 675), (580, 725)), 24)
    for side in (-1, 1):
        for dy in (0, 45):
            out += pencil(line((512 + side*200, 640 + dy), (512 + side*345, 622 + dy*1.6)), 9)
    return out


def bubble_shape():
    return (line((330, 235), (695, 235)) + curve((695, 235), (800, 240), (815, 290), (815, 370)) + line((815, 370), (815, 560))
             + curve((815, 560), (810, 660), (770, 690), (690, 692)) + line((690, 692), (510, 692), (365, 815), (372, 692), (320, 690))
             + curve((320, 690), (225, 680), (208, 640), (208, 555)) + line((208, 555), (208, 360)) + curve((208, 360), (212, 260), (250, 238), (330, 235)))


def bubble():
    shape = bubble_shape()
    out = hatch(shape, '#8FC7FF', 18, 12, 1.1, .6) + pencil(shape, 28)
    for x in (300, 385 + 145):
        out += pencil(line((x, 355), (x + 185, 355)), 38) + pencil(curve((x + 92, 360), (x + 92, 450), (x + 50, 520), (x - 2, 565)), 38) + pencil(curve((x + 92, 440), (x + 105, 500), (x + 145, 545), (x + 190, 565)), 38)
    return out


icon('9-sketch-kk', 3, kk_face)
icon('10-sketch-zz', 5, zz_face)
icon('11-sketch-cat', 8, cat)
icon('12-sketch-bubble', 2, bubble)


def zzal(scale=1.0, cx=512, cy=512):
    """Strokes of the syllable 짤, centred on (cx, cy)."""
    strokes = []
    for x in (212, 412):
        strokes += [line((x, 285), (x + 165, 285)),
                    curve((x + 83, 290), (x + 83, 375), (x + 45, 445), (x - 8, 490)),
                    curve((x + 83, 370), (x + 95, 425), (x + 130, 465), (x + 172, 488))]
    strokes += [line((700, 222), (700, 540)), line((700, 375), (815, 375)),
                line((290, 590), (702, 590), (702, 690), (292, 690), (292, 795), (725, 795))]
    return [[(cx + (x - 512)*scale, cy + (y - 510)*scale) for x, y in stroke] for stroke in strokes]


def zzal_pencil():
    return ''.join(pencil(stroke, 46) for stroke in zzal())


def zzal_yellow():
    page = line((90, 90), (934, 90), (934, 934), (90, 934), (90, 90))
    return hatch(page, '#FFC928', 19, 15, 1.1, .8) + ''.join(pencil(stroke, 48) for stroke in zzal())


def zzal_bubble():
    shape = bubble_shape()
    return hatch(shape, '#8FC7FF', 18, 12, 1.1, .6) + pencil(shape, 28) + ''.join(pencil(stroke, 32) for stroke in zzal(.6, 512, 460))


def zzal_caption():
    """TV variety show caption: fat coloured letters with a dark outline."""
    page = line((90, 90), (934, 90), (934, 934), (90, 934), (90, 90))
    letters = zzal(.98)
    out = hatch(page, '#5BB8F5', 19, 14, 1.1, .7)
    out += ''.join(pencil(stroke, 66) + f'<path d="{path(stroke)}" fill="none" stroke="{LEAD}" stroke-width="92" stroke-linecap="round" stroke-linejoin="round"/>' for stroke in letters)
    out += ''.join(f'<path d="{path(stroke)}" fill="none" stroke="#FFD93B" stroke-width="50" stroke-linecap="round" stroke-linejoin="round"/>' for stroke in letters)
    return f'<g transform="rotate(-5 512 512)">{out}</g>'


icon('13-zzal-pencil', 4, zzal_pencil)
icon('14-zzal-yellow', 6, zzal_yellow)
icon('15-zzal-bubble', 2, zzal_bubble)
icon('16-zzal-caption', 7, zzal_caption)

#!/usr/bin/env python3
"""Papatya Apartmanı logosu — tüm varyantları üretir.

Konsept: gökyüzü ve çimen üzerinde 8 katlı apartman (2×4 pencere + kapı);
arkasında güneş gibi doğan papatya.
Çalıştırma:  python3 assets/brand/generate_logo.py   (rsvg-convert ile PNG'ler de üretilir)
Ardından ikonlar için:  dart run flutter_launcher_icons
"""
import os
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
NAVY1, NAVY2 = '#5B7099', '#34435E'
YEL1, YEL2, YEL3 = '#FFE083', '#FFC53D', '#F29A1F'
SKY1, SKY2 = '#6FA8E8', '#CFE6FB'

DEFS = f'''<defs>
  <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{SKY1}"/><stop offset="1" stop-color="{SKY2}"/></linearGradient>
  <linearGradient id="navy" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{NAVY1}"/><stop offset="1" stop-color="{NAVY2}"/></linearGradient>
  <radialGradient id="yel" cx="0.38" cy="0.32" r="0.8"><stop offset="0" stop-color="{YEL1}"/><stop offset="0.55" stop-color="{YEL2}"/><stop offset="1" stop-color="{YEL3}"/></radialGradient>
  <linearGradient id="pet" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset="0.7" stop-color="#FFFFFF"/><stop offset="1" stop-color="#DDE5F1"/></linearGradient>
  <linearGradient id="petB" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#EEF2F9"/><stop offset="1" stop-color="#C9D4E6"/></linearGradient>
  <filter id="sh" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="10" stdDeviation="14" flood-color="#101828" flood-opacity="0.28"/></filter>
  <filter id="shs" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="4" stdDeviation="6" flood-color="#101828" flood-opacity="0.25"/></filter>
  <clipPath id="round"><rect width="1024" height="1024" rx="230"/></clipPath>
</defs>'''


def petals(cx, cy, R, r0, n, w, fill, rot=0.0):
    """Damla biçimli yapraklar (uçta geniş, göbekte dar)."""
    L = R - r0
    d = (f'M 0 {-r0:.1f} C {w:.1f} {-(r0 + L * 0.30):.1f}, {w * 1.05:.1f} {-(R - L * 0.10):.1f}, 0 {-R:.1f} '
         f'C {-w * 1.05:.1f} {-(R - L * 0.10):.1f}, {-w:.1f} {-(r0 + L * 0.30):.1f}, 0 {-r0:.1f} Z')
    return ''.join(
        f'<path d="{d}" fill="{fill}" transform="translate({cx} {cy}) rotate({rot + 360 / n * i:.2f})"/>' for i in range(n))


def building(cx, cy, bw, bh, body, win, door):
    """8 kat: 2×4 pencere + kemerli kapı. win/door None ise o parça çizilmez (tek renk ikon maskesi için)."""
    bx, by = cx - bw / 2, cy - bh / 2
    o = [f'<rect x="{bx:.1f}" y="{by:.1f}" width="{bw:.1f}" height="{bh:.1f}" rx="{bw * 0.09:.1f}" fill="{body}"/>',
         f'<rect x="{bx - bw * 0.08:.1f}" y="{by - bh * 0.035:.1f}" width="{bw * 1.16:.1f}" height="{bh * 0.085:.1f}" '
         f'rx="{bh * 0.04:.1f}" fill="{body}"/>']
    ww, wh = bw * 0.27, bh * 0.105
    gx = (bw - 2 * ww) / 3
    top, gy = by + bh * 0.115, bh * 0.058
    for r in range(4):
        for c in range(2):
            o.append(f'<rect x="{bx + gx + c * (ww + gx):.1f}" y="{top + r * (wh + gy):.1f}" width="{ww:.1f}" '
                     f'height="{wh:.1f}" rx="{ww * 0.18:.1f}" fill="{win}"/>')
    dw, dh = bw * 0.26, bh * 0.17
    o.append(f'<path d="M {cx - dw / 2:.1f} {by + bh:.1f} v {-dh + dw / 2:.1f} a {dw / 2:.1f} {dw / 2:.1f} 0 0 1 {dw:.1f} 0 '
             f'v {dh - dw / 2:.1f} Z" fill="{door}"/>')
    return ''.join(o)


FLOWER = (512, 430, 330)  # merkez x, y, yarıçap
GROUND = ('<path d="M-600 930 Q512 860 1624 930 V1700 H-600 Z" fill="#7BC47F"/>'
          '<path d="M-600 960 Q512 900 1624 960 V1700 H-600 Z" fill="#5BAE63"/>')


def scene(ground=True):
    """Papatya + apartman (+ çimen); gökyüzü hariç."""
    cx, cy, R = FLOWER
    rc = R * 0.36
    return ('<g filter="url(#shs)">' + petals(cx, cy, R * 0.96, rc * 0.5, 14, R * 0.125, 'url(#petB)', rot=360 / 28)
            + petals(cx, cy, R, rc * 0.5, 14, R * 0.135, 'url(#pet)') + '</g>'
            + f'<circle cx="{cx}" cy="{cy}" r="{rc:.1f}" fill="url(#yel)"/>'
            + '<g filter="url(#sh)">' + building(512, 700, 300, 520, NAVY2, YEL1, YEL2) + '</g>'
            + (GROUND if ground else ''))


def mono(ink='#000'):
    """Tek renk siluet (Android temalı ikon, bildirim ikonu): pencereler delik, apartmanın çevresi boşluk."""
    cx, cy, R = FLOWER
    rc = R * 0.36
    holes = building(512, 700, 300, 520, 'none', '#000', '#000')
    return ('<mask id="mw"><rect width="1024" height="1024" fill="#fff"/>' + holes + '</mask>'
            '<mask id="mb"><rect width="1024" height="1024" fill="#fff"/>'
            '<rect x="330" y="396" width="364" height="600" rx="40" fill="#000"/></mask>'
            '<g mask="url(#mb)">' + petals(cx, cy, R, rc * 1.2, 14, R * 0.12, ink)
            + f'<circle cx="{cx}" cy="{cy}" r="{rc:.1f}" fill="{ink}"/></g>'
            + '<g mask="url(#mw)">' + building(512, 700, 300, 520, ink, ink, ink) + '</g>')


SKY = '<rect width="1024" height="1024" fill="url(#sky)"/>'
ICON = SKY + scene()


def square(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n{DEFS}\n  {body}\n</svg>\n'


def shrink(body, s, dy=0):
    return f'<g transform="translate(512 {512 + dy}) scale({s}) translate(-512 -512)">{body}</g>'


def wordmark(dark_bg=False):
    title, sub = ('#FFFFFF', '#DCE3EE') if dark_bg else (NAVY2, NAVY1)
    bg = '<rect width="1600" height="520" rx="40" fill="url(#navy)"/>' if dark_bg else ''
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="520" viewBox="0 0 1600 520">
{DEFS}
  {bg}
  <g transform="translate(50 50) scale(0.41)"><g clip-path="url(#round)">{ICON}</g></g>
  <text x="540" y="250" font-family="Noto Sans, Helvetica, Arial, sans-serif" font-size="150" font-weight="700" fill="{title}">Papatya</text>
  <text x="545" y="380" font-family="Noto Sans, Helvetica, Arial, sans-serif" font-size="92" fill="{sub}" letter-spacing="6">APARTMANI</text>
</svg>
'''


BADGE = square(f'<g clip-path="url(#round)">{ICON}</g>')  # yuvarlak köşeli rozet: her zeminde okunur

FILES = {  # dosya → (svg, png genişliği)
    'logo_icon.svg': (square(ICON), 1024),  # tam kare (mağaza, iOS, web)
    'logo_background.svg': (square(SKY), 1024),  # Android adaptive arka plan
    'logo_foreground.svg': (square(shrink(scene(), 0.94)), 1024),  # Android adaptive ön plan
    'logo_monochrome.svg': (square(shrink(mono(), 0.88, dy=-40)), 1024),  # Android 13+ temalı ikon
    'logo_mark.svg': (BADGE, 1024),  # koyu zemin (giriş ekranı)
    'logo_mark_light.svg': (BADGE, 1024),  # açık zemin (PDF, belge)
    'app_logo.svg': (BADGE, 512),  # uygulama içi (giriş ekranı, PDF başlığı)
    'app_logo_light.svg': (BADGE, 512),
    'logo_wordmark.svg': (wordmark(), 1600),  # tabela / antet (açık zemin)
    'logo_wordmark_dark.svg': (wordmark(dark_bg=True), 1600),  # koyu zemin
}

# Android kaynakları: bildirim ikonu (beyaz siluet), bildirim büyük ikonu, açılış ekranı logosu
RES = os.path.join(HERE, '..', '..', 'android', 'app', 'src', 'main', 'res')
STAT = square(shrink(mono('#FFFFFF'), 1.08, dy=-20))
ANDROID = [(STAT, f'drawable-{d}/ic_stat_papatya.png', px)
           for d, px in [('mdpi', 24), ('hdpi', 36), ('xhdpi', 48), ('xxhdpi', 72), ('xxxhdpi', 96)]]
ANDROID += [(BADGE, 'drawable-nodpi/notif_logo.png', 256), (BADGE, 'drawable-nodpi/splash_logo.png', 320)]

if __name__ == '__main__':
    for content, rel, px in ANDROID:
        subprocess.run(['rsvg-convert', '-w', str(px), '-o', os.path.join(RES, rel)], input=content.encode(), check=True)
        print('✓ android', rel)
    for name, (content, width) in FILES.items():
        path = os.path.join(HERE, name)
        with open(path, 'w') as f:
            f.write(content)
        png = path[:-4] + '.png'
        subprocess.run(['rsvg-convert', '-w', str(width), path, '-o', png], check=True)
        print('✓', name, '→', os.path.basename(png))

#!/usr/bin/env python3
"""Papatya Apartmanı logosu — tüm varyantları üretir.

Konsept: papatya çiçeği; sarı göbeğinde 8 katlı apartman (2×4 pencere + kapı).
Çalıştırma:  python3 assets/brand/generate_logo.py   (rsvg-convert ile PNG'ler de üretilir)
"""
import os
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
NAVY1, NAVY2 = '#5A6E92', '#34435E'
YEL1, YEL2 = '#FFD45C', '#F5A623'
OUTLINE = '#C7CFDC'

DEFS = f'''<defs>
  <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{NAVY1}"/><stop offset="1" stop-color="{NAVY2}"/></linearGradient>
  <radialGradient id="yel" cx="0.4" cy="0.35" r="0.75"><stop offset="0" stop-color="{YEL1}"/><stop offset="1" stop-color="{YEL2}"/></radialGradient>
</defs>'''


def flower(cx, cy, R, outline=0, petals=16):
    pl, pw = R * 0.50, R * 0.145
    dist = R - pl

    def petal_set(attrs):
        return ''.join(
            f'<ellipse cx="{cx:.1f}" cy="{cy - dist:.1f}" rx="{pw:.1f}" ry="{pl:.1f}" {attrs} '
            f'transform="rotate({360 / petals * i:.2f} {cx:.1f} {cy:.1f})"/>'
            for i in range(petals)
        )

    out = []
    if outline:  # açık zemin için: önce kontur katmanı, üstüne beyaz dolgu → sadece dış hat görünür
        out.append(petal_set(f'fill="{OUTLINE}" stroke="{OUTLINE}" stroke-width="{outline}"'))
    out.append(petal_set('fill="#FFFFFF"'))

    rc = R * 0.45
    out.append(f'<circle cx="{cx}" cy="{cy + R * 0.01:.1f}" r="{rc * 1.05:.1f}" fill="#000" opacity="0.12"/>')
    out.append(f'<circle cx="{cx}" cy="{cy}" r="{rc:.1f}" fill="url(#yel)"/>')

    bw, bh = rc * 0.98, rc * 1.30
    bx, by = cx - bw / 2, cy - bh * 0.52
    out.append(f'<rect x="{bx:.1f}" y="{by:.1f}" width="{bw:.1f}" height="{bh:.1f}" rx="{rc * 0.06:.1f}" fill="{NAVY2}"/>')
    out.append(f'<rect x="{bx - rc * 0.07:.1f}" y="{by - rc * 0.08:.1f}" width="{bw + rc * 0.14:.1f}" '
               f'height="{rc * 0.12:.1f}" rx="{rc * 0.05:.1f}" fill="{NAVY2}"/>')
    cols, rows = 2, 4
    ww, wh = bw * 0.30, bh * 0.115
    gx = (bw - cols * ww) / (cols + 1)
    top, gy = by + bh * 0.08, bh * 0.05
    for r in range(rows):
        for c in range(cols):
            x, y = bx + gx + c * (ww + gx), top + r * (wh + gy)
            out.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{ww:.1f}" height="{wh:.1f}" rx="{ww * 0.12:.1f}" fill="{YEL1}"/>')
    dw, dh = bw * 0.28, bh * 0.17
    out.append(f'<rect x="{cx - dw / 2:.1f}" y="{by + bh - dh:.1f}" width="{dw:.1f}" height="{dh:.1f}" rx="{dw * 0.2:.1f}" fill="{YEL2}"/>')
    return '\n  '.join(out)


def square(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n{DEFS}\n  {body}\n</svg>\n'


def wordmark(dark_bg=False):
    title, sub = ('#FFFFFF', '#DCE3EE') if dark_bg else (NAVY2, NAVY1)
    bg = '<rect width="1600" height="520" rx="40" fill="url(#bg)"/>' if dark_bg else ''
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="520" viewBox="0 0 1600 520">
{DEFS}
  {bg}
  {flower(260, 260, 225, outline=0 if dark_bg else 10)}
  <text x="540" y="250" font-family="Noto Sans, Helvetica, Arial, sans-serif" font-size="150" font-weight="700" fill="{title}">Papatya</text>
  <text x="545" y="380" font-family="Noto Sans, Helvetica, Arial, sans-serif" font-size="92" fill="{sub}" letter-spacing="6">APARTMANI</text>
</svg>
'''


FILES = {
    'logo_icon.svg': square('<rect width="1024" height="1024" fill="url(#bg)"/>\n  ' + flower(512, 512, 410)),
    'logo_foreground.svg': square(flower(512, 512, 300)),  # Android adaptive (güvenli alan %66)
    'logo_mark.svg': square(flower(512, 512, 500)),  # koyu zemin (giriş ekranı)
    'logo_mark_light.svg': square(flower(512, 512, 480, outline=20)),  # açık zemin (PDF, belge)
    'logo_wordmark.svg': wordmark(),  # tabela / antet (açık zemin)
    'logo_wordmark_dark.svg': wordmark(dark_bg=True),  # koyu zemin
}

if __name__ == '__main__':
    for name, content in FILES.items():
        path = os.path.join(HERE, name)
        with open(path, 'w') as f:
            f.write(content)
        png = path[:-4] + '.png'
        width = '1600' if 'wordmark' in name else '1024'
        subprocess.run(['rsvg-convert', '-w', width, path, '-o', png], check=True)
        print('✓', name, '→', os.path.basename(png))

#!/usr/bin/env python3
"""
scripts/build-ios-appicon.py

AppIcon de Focus (2026-12-14) — "Orbe nocturno".

Concepto: dentro de la app, Nova es un orbe de luz vivo (NovaOrb en
SharedComponents.swift). El ícono muestra ese mismo orbe, quieto, sobre un
fondo índigo de medianoche: lo que el usuario ve en la pantalla de inicio es
exactamente lo que encuentra al abrir la app.

Composición (proporcional al lienzo, renderizado a 2048 y reducido a 1024
para antialiasing):
- Fondo: radial índigo profundo (#24277A → #12144A → #060824) con un toque
  violeta en la esquina inferior derecha.
- Halo: brillo violeta difuso detrás del orbe.
- Orbe (radio 25 % del lienzo): gradiente diagonal violeta → azul eléctrico,
  luz rebotada cian abajo a la izquierda, núcleo luminoso, especular arriba a
  la izquierda, arco de refracción en el borde inferior derecho y borde
  fresnel tenue.

Salidas (en ios-native/Focus/Assets.xcassets/AppIcon.appiconset/):
- AppIcon.png         → apariencia por defecto (y modo oscuro).
- AppIcon-Dark.png    → copia explícita para la apariencia oscura de iOS 18+.
- AppIcon-Tinted.png  → escala de grises para íconos "teñidos" (iOS 18+).

Requiere numpy y Pillow:  python3 scripts/build-ios-appicon.py
"""
import os
import numpy as np
from PIL import Image, ImageFilter
SS=2048  # supersample
def hexrgb(h): h=h.lstrip('#'); return np.array([int(h[i:i+2],16)/255 for i in (0,2,4)])
def grid():
    y,x=np.mgrid[0:SS,0:SS]+0.5
    return x/SS, y/SS
X,Y=grid()
def lerp(a,b,t): return a*(1-t)+b*t
def stops(t, cols):  # t array 0..1, cols list of (pos, rgb)
    t=np.clip(t,0,1); out=np.zeros(t.shape+(3,))
    for (p0,c0),(p1,c1) in zip(cols[:-1],cols[1:]):
        m=(t>=p0)&(t<=p1); f=((t-p0)/max(p1-p0,1e-6))[...,None]
        out[m]=lerp(c0,c1,f)[m]
    return out
def _gauss_fft(a, sigma):
    n=a.shape[0]
    fy=np.fft.fftfreq(n)[:,None]; fx=np.fft.fftfreq(n)[None,:]
    k=np.exp(-2*(np.pi**2)*(sigma**2)*(fx**2+fy**2))
    # pad by reflecting to avoid wraparound
    p=int(min(n, 3*sigma))
    ap=np.pad(a,p,mode='edge'); m=ap.shape[0]
    fy=np.fft.fftfreq(m)[:,None]; fx=np.fft.fftfreq(m)[None,:]
    k=np.exp(-2*(np.pi**2)*(sigma**2)*(fx**2+fy**2))
    out=np.real(np.fft.ifft2(np.fft.fft2(ap)*k))
    return out[p:p+n,p:p+n]
def blur(arr, r):
    a=arr if arr.ndim==3 else arr[...,None]
    f=4; small_n=SS//f
    chans=[]
    for k in range(a.shape[2]):
        im=Image.fromarray(a[...,k].astype(np.float32),'F').resize((small_n,small_n),Image.BILINEAR)
        b=_gauss_fft(np.array(im,dtype=np.float64), max(r/f/2.0,0.5))
        back=Image.fromarray(b.astype(np.float32),'F').resize((SS,SS),Image.BICUBIC)
        chans.append(np.array(back,dtype=np.float64))
    out=np.stack(chans,-1)
    return out if arr.ndim==3 else out[...,0]
def over(base, col, alpha):
    a=np.clip(alpha,0,1)[...,None]; return base*(1-a)+col*a
def orb(img, cx, cy, R, glow=1.0, rim=True, halo_col='#5B4DFF'):
    dx,dy=X-cx,Y-cy; rr=np.hypot(dx,dy)
    inside_hard=(rr<R).astype(float)
    g=blur(inside_hard, R*SS*0.60)*glow
    img=over(img, hexrgb(halo_col), g*0.80)
    g2=blur(inside_hard, R*SS*0.20)*glow
    img=over(img, hexrgb('#8FA2FF'), g2*0.30)
    # Cuerpo: gradiente diagonal (violeta arriba-izq → azul eléctrico abajo-der)
    u=np.clip(((dx+dy)/(2*R)*0.5+0.5),0,1)
    body=stops(u,[(0,hexrgb('#9C7BFF')),(0.45,hexrgb('#5B5BFF')),(0.75,hexrgb('#2F6BFF')),(1,hexrgb('#1F3FD6'))])
    # luz rebotada cian abajo-izquierda
    bx,by=cx-R*0.45,cy+R*0.55
    b=np.clip(1-np.hypot(X-bx,Y-by)/(R*0.95),0,1)**1.8
    body=over(body, hexrgb('#5FE1FF'), b*0.75)
    # núcleo luminoso (luz interior)
    core=np.clip(1-rr/(R*0.95),0,1)**2.2
    body=over(body, hexrgb('#B9C6FF'), core*0.35)
    body=blur(body, R*SS*0.06)
    # especular suave arriba-izquierda
    hx,hy=cx-R*0.34,cy-R*0.40
    h=np.clip(1-np.hypot((X-hx)*1.0,(Y-hy)*1.25)/(R*0.62),0,1)**1.7
    body=over(body, np.array([1,1,1]), h*0.80)
    # brillo nítido pequeño
    h2=np.clip(1-np.hypot(X-(cx-R*0.40),Y-(cy-R*0.46))/(R*0.16),0,1)**1.2
    body=over(body, np.array([1,1,1]), h2*0.55)
    # cáustica: arco brillante en el borde inferior-derecho (refracción)
    ang=np.arctan2(dy,dx)
    arc=np.clip((rr/R-0.78)/0.20,0,1)**1.5*np.clip(np.cos(ang-np.radians(55)),0,1)**2.5
    body=over(body, hexrgb('#D6E4FF'), arc*0.55)
    # borde (fresnel) tenue
    fres=np.clip((rr/R-0.86)/0.14,0,1)**2.0
    body=over(body, hexrgb('#E3E8FF'), fres*(0.30 if rim else 0))
    aa=np.clip((R-rr)*SS+0.5,0,1)
    return over(img, body, aa)


HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, '..', 'ios-native', 'Focus', 'Assets.xcassets', 'AppIcon.appiconset')


def bg_midnight():
    r = np.hypot(X - 0.5, (Y - 0.42) * 1.05)
    base = stops(r / 0.80, [(0, hexrgb('#24277A')), (0.45, hexrgb('#12144A')), (1, hexrgb('#060824'))])
    corner = np.clip(1 - np.hypot(X - 1.0, Y - 1.0) / 0.75, 0, 1) ** 2 * 0.45
    return over(base, hexrgb('#3A1F8F'), corner)


def to_image(arr):
    im = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8))
    return im.resize((1024, 1024), Image.LANCZOS)


def main():
    icon = orb(bg_midnight(), 0.5, 0.5, 0.25)
    light = to_image(icon)
    light.save(os.path.join(OUT_DIR, 'AppIcon.png'))
    light.save(os.path.join(OUT_DIR, 'AppIcon-Dark.png'))

    # Teñido: luminancia del ícono con el fondo llevado a negro; iOS aplica el
    # color elegido por el usuario según el brillo de cada píxel.
    lum = icon @ np.array([0.299, 0.587, 0.114])
    floor = float(np.percentile(lum, 20))
    tinted = np.clip((lum - floor) / (1 - floor), 0, 1) ** 0.9
    to_image(np.repeat(tinted[..., None], 3, axis=-1)).save(os.path.join(OUT_DIR, 'AppIcon-Tinted.png'))
    print('AppIcon generado en', os.path.normpath(OUT_DIR))


if __name__ == '__main__':
    main()

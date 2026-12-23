"""Bake periodic microrelief, roughness, albedo and the corridor reflection probe."""
from pathlib import Path
from PIL import Image
import numpy as np

OUT = Path(__file__).resolve().parents[2] / 'ios/Tuttles/Shared/Math/MathAssets/bell'
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(477)
size = 512
y, x = np.mgrid[:size, :size] / size
tau = np.pi * 2


def noise(nx, ny=None):
    ny = ny or nx
    field = rng.normal(size=(ny, nx))
    def smooth(t):
        return t * t * (3 - 2 * t)
    fx, fy = smooth(x * nx % 1), smooth(y * ny % 1)
    def row(j):
        iy, ix = ((y * ny).astype(int) + j) % ny, (x * nx).astype(int)
        return field[iy, ix] * (1-fx) + field[iy, (ix+1) % nx] * fx
    return row(0) * (1-fy) + row(1) * fy


def write(name, image):
    Image.fromarray(np.clip(image * 255, 0, 255).astype('uint8')).convert('RGB').save(OUT/(name+'.jpg'), quality=88, subsampling=0)


fine = noise(size)
grain = noise(158)
large = noise(6) * .4 + noise(14) * .28 + noise(41) * .16 + grain * .1


def bake(name, h, tone, rough):
    nx = (np.roll(h, 1, 1) - np.roll(h, -1, 1)) / 2
    ny = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2
    normal = np.stack([nx, ny, np.ones_like(h)], axis=2)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    write('surface-'+name+'-n', .5+.5*normal)
    write('surface-'+name+'-a', tone)
    write('surface-'+name+'-r', rough)


bake('grain', .33*fine+.38*grain+large, .918+.037*fine+.057*large, .88+.09*grain+.13*large)
bake('paint', .18*grain+.16*fine+.85*large, .96+.032*large+.009*fine, .84+.19*large+.04*fine)
lines = noise(6, 512)
bake('brushed', .18*lines+.07*fine, .93+.056*lines+.07*large, .8+.13*lines+.2*large)
weave = np.sin(120*tau*x)*np.sin(88*tau*y)
bake('weave', .54*weave+.17*fine, .9+.075*weave+.038*fine, .9+.045*fine)
pores = noise(6, 235)
oak = np.sin(tau*(y*30+.32*noise(4, 9)+.28*np.sin(x*tau)))
bake('oak', .22*pores+.28*oak+.1*fine, .86+.055*oak+.061*pores+.06*large, .84+.06*pores+.09*large)
chips = np.where(grain > 1, .9, np.where(grain < -1, -.9, 0))
bake('stone', .28*fine+.49*chips+.16*grain, .86+.106*chips+.08*large+.063*fine, .85+.08*grain+.18*large)
for key, nx, ny in [('brick', 5, 15), ('tile', 8, 8)]:
    dx = abs((x*nx+.5+np.floor(y*ny)*(.5 if key=='brick' else 0))%1-.5)/nx
    dy = abs((y*ny+.5)%1-.5)/ny
    grout = np.exp(-np.minimum(dx,dy)**2*105000)
    grit = 1 if key == 'brick' else .09
    bake(key, -1.9*grout+grit*(.46*grain+.19*fine),
         .94-.34*grout+grit*(.05*fine+.16*large), .8+.19*grout+.08*large)
drops = np.clip(noise(66, 44)-1.4,0,1)
bake('rain', drops*3+.21*noise(126, 7), .98-.13*drops, .7+.29*drops+.21*large)
wave = noise(18, 24)+noise(31, 36)*.31
bake('ripple', wave*2.1, .9+.071*wave, .78+.14*wave)

# Equirectangular image-based lighting. Trace the sky direction out to a
# repeating bank of windows and long fluorescent fixtures in a 8.4m hall.
lat, lon = np.mgrid[:256, :512]
lat = (.5-lat/256)*np.pi
lon = (lon/512-.5)*tau
vx, vy, vz = np.cos(lat)*np.sin(lon), np.sin(lat), np.cos(lat)*np.cos(lon)
reach = np.minimum(4.2/np.maximum(abs(vx),1e-5), np.where(vy>0,4.2,1.6)/np.maximum(abs(vy),1e-5))
px, py, pz = vx*reach, 1.6+vy*reach, vz*reach
probe = np.full((*px.shape,3), [.39,.42,.46])
probe[py < .05] = [.38,.32,.28]
probe[py > 5.75] = [.56,.55,.52]
probe[(px < -4.19)&(py>1.08)&(py<4.72)&(abs(pz%8-4)<2.16)] = [1,.965,.85]
probe[(py>5.75)&(abs(pz%3-1.5)<1)&(abs(abs(px)-1.5)<.22)] = [1,1,1]
write('surface-sky', probe)

# Courtyard panorama. Sky at the horizon matches the outdoor distance haze.
clouds = (noise(6, 17)*.63+noise(12, 34)*.31+noise(24, 68)*.21+noise(48, 136)*.11+grain*.055)[128:384]
altitude = np.clip(np.sin(lat)*1.6, 0, 1)
light = np.exp(-((vx+.32)**2+(vy-.45)**2+(vz-.83)**2)*4.1)
mist = np.array([.82, .863, .85])
blue = np.array([.24, .375, .49])
sky = mist+(blue-mist)*altitude[:,:,None]
opacity = (np.clip(clouds+.42,0,1)*.64*altitude)[:,:,None]
sky = sky*(1-opacity)+np.array([.79,.805,.83])*opacity
sky += light[:,:,None]*altitude[:,:,None]*np.array([.55,.38,.24])
write('surface-storm', sky)

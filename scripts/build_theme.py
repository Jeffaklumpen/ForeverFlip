"""Extract the approved original concept art into text-free, nine-slice WoW textures.
Run from the repo root with Pillow. The generated images are local game assets.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageChops
import sys
ref=Image.open(sys.argv[1] if len(sys.argv)>1 else 'Design/Concept.jpg').convert('RGBA')
assert ref.size==(1586,992), ref.size
out=Path('ForeverFlip/Art/Theme');out.mkdir(parents=True,exist_ok=True)
R=Image.Resampling.LANCZOS
def save(img,name):
    img.save(out/(name+'.tga'))
def scaled(img,sz):return img.resize(sz,R)

# Build a seamless nine-slice. Keep exact corners/edges from the mockup,
# use only text-free regions for the center and strips.
def panel(name,box,blank,edge=16,sx=None,sy=None):
    a=ref.crop(box); w,h=a.size; e=edge
    sx=sx or w//2;sy=sy or h//2
    dest=Image.new('RGBA',(128,128))
    d=16
    def place(coords,xy,size):dest.paste(scaled(a.crop(coords),size),xy)
    # Corners
    for px,py,dx,dy in [(0,0,0,0),(w-e,0,112,0),(0,h-e,0,112),(w-e,h-e,112,112)]:
        place((px,py,px+e,py+e),(dx,dy),(d,d))
    place((sx-5,0,sx+5,e),(16,0),(96,16))
    place((sx-5,h-e,sx+5,h),(16,112),(96,16))
    place((0,sy-5,e,sy+5),(0,16),(16,96))
    place((w-e,sy-5,w,sy+5),(112,16),(16,96))
    dest.paste(scaled(ref.crop(blank),(96,96)),(16,16))
    save(dest,name)

def button(name,box,blank,radius=7):
    a=ref.crop(box); w,h=a.size
    # Mask the outside of rounded corners at source resolution.
    mask=Image.new('L',a.size,0)
    ImageDraw.Draw(mask).rounded_rectangle((0,0,w-1,h-1),radius=radius,fill=255)
    a.putalpha(mask)
    d=Image.new('RGBA',(128,128))
    d.paste(scaled(a.crop((0,0,15,h)),(16,128)),(0,0))
    d.paste(scaled(a.crop((w-15,0,w,h)),(16,128)),(112,0))
    strip=a.crop((blank-box[0],0,blank-box[0]+5,h))
    d.paste(scaled(strip,(96,128)),(16,0))
    save(d,name)

button('ButtonGold',(37,747,269,801),65,7)
button('ButtonDark',(37,820,269,871),69,7)
button('ButtonSelected',(486,51,655,105),505,9)
button('Input',(322,320,524,365),482,6)
panel('Ornate',(18,173,286,901),(115,727,217,742),18,137,534)
panel('Outer',(0,0,1586,992),(1335,779,1510,879),16,980,365)
panel('Card',(307,168,616,271),(577,210,605,259),13,238,49)
panel('Table',(304,395,1203,895),(530,772,1060,878),14,720,399)

# A quieter category row, without a box surrounding every unchecked item.
quiet=Image.new('RGBA',(128,128))
q=scaled(ref.crop((230,320,263,361)),(128,128))
quiet.paste(q)
ImageDraw.Draw(quiet).line((12,125,115,125),fill=(79,83,56,255),width=1)
save(quiet,'Quiet')

# Exact original gold emblem and small card illustrations from the concept.
def emblem(name,box,sz):
    crop=ref.crop(box)
    # Preserve gold and remove near-black background without introducing a hard box.
    pixels=crop.load()
    for y in range(crop.height):
        for x in range(crop.width):
            r,g,b,a=pixels[x,y]
            warm=max(0,r-b)
            alpha=max(0,min(255,(warm-5)*10))
            if r>90 and g>60: alpha=max(alpha,min(255,(r-35)*4))
            pixels[x,y]=(r,g,b,alpha)
    crop.thumbnail(sz,R)
    canvas=Image.new('RGBA',sz)
    canvas.alpha_composite(crop,((sz[0]-crop.width)//2,(sz[1]-crop.height)//2))
    save(canvas,name)
emblem('Brand',(42,20,161,124),(128,128))
emblem('Profit',(332,187,372,229),(64,64))
emblem('Tag',(655,185,701,232),(64,64))
emblem('Gold',(936,183,986,231),(64,64))
# The art strip is deliberately extracted without the baked-in close button,
# text or live data; the real UI draws those independently.
hero=scaled(ref.crop((966,4,1530,139)),(512,128))
# Fade at the left into the header background.
mask=Image.new('L',hero.size,255)
p=mask.load()
for x in range(64):
    a=int(255*x/63)
    for y in range(128):p[x,y]=a
hero.putalpha(mask)
save(hero,'Header')
# Texture previews are for QA only and never used as a single flattened UI.
print('Theme:', ', '.join(p.name for p in sorted(out.glob('*.tga'))))

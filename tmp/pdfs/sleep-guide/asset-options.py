from pathlib import Path
from PIL import Image,ImageOps,ImageDraw
paths=[
"work/v83/newguns/final/volkov_pp41.png","work/v83/newguns/preview/volkov_pp41.png","work/v83/measure_new/volkov_pp41-side.png",
"work/v75/bz/bz_leap.jpg","work/v75/bz/bz_run.jpg","work/v75/berserker/model_q.png","work/v75/berserker/rip_berserker_q.png",
"work/v75/bz/bz_pine.jpg","work/v75/bz/bz_wall.jpg",
]
im=Image.new('RGB',(1080,834),"#161b18")
d=ImageDraw.Draw(im)
for i,s in enumerate(paths):
 src=Image.open(s).convert("RGB")
 print(s,src.size,src.getpixel((0,0)))
 x,y=(i%3)*360,(i//3)*278
 t=ImageOps.contain(src,(350,249))
 im.paste(t,(x+(350-t.width)//2,y))
 d.text((x+5,y+252),str(i)+' '+Path(s).name,fill='white')
im.save("tmp/pdfs/sleep-guide/final-options.jpg",quality=91)

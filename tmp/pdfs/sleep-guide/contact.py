from pathlib import Path
from PIL import Image, ImageOps, ImageDraw, ImageFont
paths=[
"game/assets/ui/menu_still.jpg","work/v44/v45_lit/sheet.jpg","work/v44/zombies/sheet_close.jpg","work/v44/zombies/sheet_front.jpg",
"work/v28/cap1/zombies-01-the-seven.png","work/v28/cap1/zombies-04-coming.png","work/v28/cap1/zombies-03-scream.png",
"work/v68/zombies_sheet.jpg","work/v68/screens/h03_lobby.jpg","work/v68/screens/h16_lucky.jpg","work/v68/lucky/model_q.png","work/v53/heavyarm/model_q.png",
"work/v54/cap3/heavy_gate_close.png","work/v54/cap3/heavy_charge_wind.png","work/v75/bz/bz_wall.jpg","work/v75/bz/bz_leap.jpg",
"work/v75/berserker/rip_berserker_q.png","work/v74/runners_sheet.jpg","work/v74/views_final/f08_ballroom.jpg","work/v75/views/r22_pool.jpg",
"work/v80/ui3/01_inventory.png","work/v79/ui/gear_doll_crop3.png","work/v79/ui/r8/01_inventory.png","work/v84/r4a/ar15_aim_side.jpg",
"work/v84/r6/glock17_kneel_side.jpg","work/v84/r3/cyclone_aa12_aim_side.jpg","work/v84/r3/glacier_awm_aim_side.jpg",
"work/v84/r4a/stinger_mp7_aim_side.jpg","work/v84/sent/attachments.jpg","website/assets/favicon-64.png",
"docs/warren-v18/warren-7-yard.png","docs/nichols-v21/nichols-6-foyer-flashlight.png","work/v75/views/r08_yellow.jpg"
]
out=Image.new("RGB",(1100,((len(paths)+3)//4)*166),"#15161b")
draw=ImageDraw.Draw(out)
for i,p in enumerate(paths):
    if not Path(p).exists(): print('missing',p); continue
    im=Image.open(p).convert('RGBA')
    im=ImageOps.contain(im,(267,142))
    x=(i%4)*275
    y=(i//4)*166
    out.paste(im,(x+(272-im.width)//2,y),im.getchannel("A"))
    draw.text((x+4,y+143),f"{i:02d}  {Path(p).name}",fill="white")
out.save("tmp/pdfs/sleep-guide/assets.jpg",quality=89)

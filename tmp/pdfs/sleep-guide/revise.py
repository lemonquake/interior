from pathlib import Path
p=Path("tmp/pdfs/sleep-guide/guide.py")
s=p.read_text(encoding="utf-8-sig")
s=s.replace("""photo("game/assets/ui/menu_still.jpg",0,0,W,580,center=(.62,.38),dim=1.26)
for i in range(110):
    c.setFillAlpha(max(0.01,i/110)**1.75*.96)
    box(0,245+i*3.08,W,3.12,DARK)
c.setFillAlpha(1)
box(0,583,W,209,DARK)""","""cover = ImageOps.fit(open_image("game/assets/ui/menu_still.jpg").convert("RGB"),
                     (2*W, 1160), method=Image.Resampling.LANCZOS, centering=(.62,.42))
cover = ImageEnhance.Brightness(cover).enhance(1.34)
shade = Image.new("L", cover.size)
shade.putdata([int(255*min(1,max(0,(y-318)/831))**1.08)
               for y in range(cover.height) for _ in range(cover.width)])
cover = Image.composite(Image.new("RGB",cover.size,DARK),cover,shade)
cover_io = io.BytesIO()
cover.save(cover_io, "JPEG", quality=92, optimize=True)
cover_io.seek(0)
c.drawImage(ImageReader(cover_io), 0, H-580, W, 580)""")
s=s.replace("""photo("work/v75/bz/bz_leap.jpg",M,589,233,138,center=(.48,.43),dim=1.2)""","""box(M,589,233,138,DARK)
art("work/v75/berserker/rip_berserker_q.png",M+4,589,82,138,True)
photo("work/v75/bz/bz_leap.jpg",M+90,589,143,138,center=(.5,.44),dim=1.32)""")
s=s.replace("""    icon = ICONS / f"weapon_{id}.png"
    if not icon.exists():
        icon = Path(f"work/v83/newguns/final/{id}.png")""","""    icon = ICONS / f"weapon_{id}.png"
    clean = Path(f"tmp/pdfs/sleep-guide/model-icons/weapon_{id}.png")
    if clean.exists():
        icon = clean
    elif not icon.exists():
        icon = Path(f"work/v83/newguns/preview/{id}.png")""")
s=s.replace("Fuel-drum blasts and grenades bypass his usual bullet resistance. Shoot during the daze, favoring the head. Take his lanyard key and unlock the rear gate.",
            "Set off a drum while he is within 4.6 m, or use grenades. He takes more bullet damage while dazed. Take his lanyard key to open the rear gate.")
s=s.replace("Rifle includes SMGs. Attachment effects are fixed and apply to the fitted weapon model.",
            "Rifle includes SMGs. In co-op, gunfire still uses the weapon slot's hearing range.")
s=s.replace('box(M,679,CW,51,DARK)','txt(M,670,"Android", "bold", 9.2, GREEN)\ntxt(M+91,670,"Tap Bag for inventory, Swap for weapons and Light for the flashlight. Hold Medkit to heal.", "body", 9.3)\nbox(M,679,CW,51,DARK)')
p.write_text(s,encoding="utf-8")

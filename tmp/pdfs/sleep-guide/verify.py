from pathlib import Path
from PIL import Image, ImageOps, ImageDraw
import pdfplumber, pypdf
from data import WEAPONS, SOLO, GEAR, ATT

folder=Path("tmp/pdfs/sleep-guide")
pages=sorted(folder.glob("page-*.png"))
assert len(pages)==19, len(pages)
def is_color(c):
    return c is not None
for start in range(0,len(pages),6):
    comp=Image.new("RGB",(1140,1024),"#343832")
    d=ImageDraw.Draw(comp)
    for i,file in enumerate(pages[start:start+6]):
        img=ImageOps.contain(Image.open(file).convert("RGB"),(366,478),Image.Resampling.LANCZOS)
        x=12+(i%3)*377
        y=13+(i//3)*506
        comp.paste(img,(x,y))
        d.text((x,y+483),f"{start+i+1:02d}",fill="white")
    comp.save(folder/f"layout-{start//6+1}.jpg",quality=92)
pdf=next(Path("output/pdf").glob("Sleep_Infected_Weapons*.pdf"))
with pdfplumber.open(pdf) as doc:
    texts=[" ".join(page.extract_text().split()) for page in doc.pages]
    spans={key:" ".join(texts[lo-1:hi]) for key,lo,hi in
           (("weapons",10,15),("solo",8,9),("gear",16,16),("attachments",17,17))}
    for key,names in {"weapons":[x["name"] for x in WEAPONS.values()],
                      "solo":[x["label"] for x in SOLO.values()],
                      "gear":[x["name"] for x in GEAR.values()],
                      "attachments":list(ATT.values())}.items():
        missing=[name for name in names if name not in spans[key]]
        assert not missing,(key,missing)
    assert len(texts)==19
    for index,page in enumerate(doc.pages):
        bad=[(x["text"],round(x["x0"]),round(x["top"])) for x in page.chars
             if x["x0"]<35 or x["x1"]>577 or x["top"]<12 or x["bottom"]>781]
        assert not bad,(index+1,bad)
        print(f"page {index+1:02d}: {len(texts[index].split())} words, {len(page.images)} images, {len(page.annots or [])} links")
reader=pypdf.PdfReader(pdf)
assert len(reader.outline)==19
assert len(reader.pages[1]["/Annots"])==16
assert sum(len(p.get("/Annots",[])) for p in reader.pages)==35
print("All 54 firearms, 13 solo variants, 22 gear pieces and 13 attachments found in their sections.")
print(f"{len(reader.outline)} bookmarks checked, {pdf.stat().st_size:,} bytes.")

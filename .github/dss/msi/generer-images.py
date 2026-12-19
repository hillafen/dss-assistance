from PIL import Image, ImageDraw, ImageFont
import sys
icon = Image.open(sys.argv[1]).convert("RGBA")
out = sys.argv[2]
NAVY=(0,4,87); GREEN=(31,122,46); LIGHT=(231,245,234); WHITE=(255,255,255)
SOUS_TITRE="Assistance à distance"
if "--technicien" in sys.argv:
    # DSS-Technicien : rouge #c0392b (accent) et #fdecea (fond clair), comme les alertes de DSS Gestion
    GREEN=(192,57,43); LIGHT=(253,236,234); SOUS_TITRE="Version technicien"
bold="/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
reg="/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

def on_white(img):
    bg = Image.new("RGBA", img.size, WHITE+(255,))
    bg.alpha_composite(img); return bg.convert("RGB")

# Dialog 493x312 : panneau gauche 164 px (WiX affiche le texte à droite, sur fond blanc)
d = Image.new("RGBA",(493,312),WHITE+(255,))
dr = ImageDraw.Draw(d)
for y in range(312):  # dégradé vertical vert clair -> blanc dans le panneau
    t=y/311
    c=tuple(int(LIGHT[i]*(1-t)+WHITE[i]*t) for i in range(3))
    dr.line([(0,y),(163,y)],fill=c+(255,))
dr.rectangle([160,0,163,311],fill=GREEN+(255,))
logo = icon.resize((120,120),Image.LANCZOS)
d.alpha_composite(logo,(20,70))
f1=ImageFont.truetype(bold,15); f2=ImageFont.truetype(reg,11)
def ctext(y,s,f,col):
    w=dr.textlength(s,font=f); dr.text(((160-w)/2,y),s,font=f,fill=col)
ctext(205,"DSS-Informatique",f1,NAVY)
ctext(226,SOUS_TITRE,f2,GREEN)
on_white(d).save(f"{out}/WixUIDialogBmp.bmp")

# Bannière 493x58 : texte WiX à gauche sur blanc, logo à droite
b = Image.new("RGBA",(493,58),WHITE+(255,))
br = ImageDraw.Draw(b)
br.rectangle([0,55,492,57],fill=GREEN+(255,))
b.alpha_composite(icon.resize((46,46),Image.LANCZOS),(440,4))
on_white(b).save(f"{out}/WixUIBannerBmp.bmp")

# Aperçu agrandi
prev = Image.new("RGB",(493,312+20+58),(200,200,200))
prev.paste(Image.open(f"{out}/WixUIDialogBmp.bmp"),(0,0))
prev.paste(Image.open(f"{out}/WixUIBannerBmp.bmp"),(0,332))
prev.resize((986,780),Image.LANCZOS).save(f"{out}/apercu.png")

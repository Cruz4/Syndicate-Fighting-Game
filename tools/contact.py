import sys, glob, os
from PIL import Image, ImageDraw
d = sys.argv[1]; out = sys.argv[2]; cols = int(sys.argv[3]) if len(sys.argv) > 3 else 2
files = sorted(glob.glob(os.path.join(d, "shot_*.png")))
ims = [Image.open(f).convert("RGB") for f in files]
w, h = 800, 450
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (w * cols, h * rows))
dr = ImageDraw.Draw(sheet)
for i, im in enumerate(ims):
    t = im.resize((w, h), Image.LANCZOS)
    sheet.paste(t, ((i % cols) * w, (i // cols) * h))
    dr.text(((i % cols) * w + 8, (i // cols) * h + 430), os.path.basename(files[i]), fill=(255, 255, 0))
sheet.save(out)
print(sheet.size, len(ims))

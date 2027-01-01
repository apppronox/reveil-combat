"""Recadre les portraits autour du visage (format 4:5). Aucune identification, seulement du cadrage."""
import pathlib, sys
import cv2

out = pathlib.Path(sys.argv[1])
faces = cv2.CascadeClassifier(cv2.data.haarcascades + 'haarcascade_frontalface_default.xml')
found = 0
files = sorted((out / 'a-recadrer').glob('*'))
for p in files:
    img = cv2.imread(str(p))
    if img is None:
        print('illisible', p.name); p.unlink(); continue
    h, w = img.shape[:2]
    gray = cv2.equalizeHist(cv2.cvtColor(img, cv2.COLOR_BGR2GRAY))
    side = int(min(h, w) * 0.1)
    boxes = [b for b in faces.detectMultiScale(gray, 1.08, 8, minSize=(side, side)) if b[1] + b[3] / 2 < h * 0.62]
    if boxes:
        x, y, fw, fh = max(boxes, key=lambda b: b[2])
        ch = min(h, w * 1.25, fh * 2.7); cw = ch * 0.8
        cx, top = x + fw / 2, y + fh / 2 - ch * 0.38
        found += 1
    else:
        ch = min(h, w * 1.25); cw = ch * 0.8
        cx, top = w / 2, 0
    x0 = int(max(0, min(w - cw, cx - cw / 2))); y0 = int(max(0, min(h - ch, top)))
    crop = img[y0:y0 + int(ch), x0:x0 + int(cw)]
    cv2.imwrite(str(out / 'photos' / p.name), cv2.resize(crop, (480, 600), interpolation=cv2.INTER_AREA), [cv2.IMWRITE_JPEG_QUALITY, 82])
    p.unlink()
(out / 'a-recadrer').rmdir()
print(f'{len(files)} photos recadrées, visage trouvé sur {found}')

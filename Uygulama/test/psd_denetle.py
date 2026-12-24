import sys, json, glob, numpy as np
from psd_tools import PSDImage
from PIL import Image
k = sys.argv[1]; hata = 0
def kontrol(ad, ok, d=''):
    global hata; print('GEÇTİ' if ok else 'KALDI', '', ad, d); hata += not ok
f = glob.glob(k + '/salon-standin-*.ps?')
if not f: print('KALDI  PSD yok'); sys.exit(1)
p = PSDImage.open(f[0]); foto = np.array(Image.open(k + '/salon.png').convert('RGB')).astype(int)
for l in p.descendants(): print('   ', l.kind, l.name, l.blend_mode, l.bbox, 'kırpılı' if l.clipping else '')
kontrol('arka plan dosyayla birebir', (np.array(p[0].topil().convert('RGB')).astype(int) == foto).all(), p[0].name)
adlar = [l.name for l in p.descendants()]
kontrol('katmanlar yerinde', all(a in adlar for a in ['Düşen gölge', 'Temas gölgesi', 'Obje', 'Işık']), str(adlar))
s = json.load(open(k + '/sonuc.json'))
m = np.array(p.topil().convert('RGB')).astype(int)
if 'onizleme' in s:
    x, y, w, h, b = s['onizleme']; o = np.fromfile(k + '/onizleme.rgbx', 'u1').reshape(h, b)[:, :w * 4].reshape(h, w, 4)[..., :3].astype(int)
    d = abs(o - m[y:y + h, x:x + w]); kontrol('önizleme PSD ile aynı', d.max() <= 1, f'en büyük fark {d.max()}')
Image.fromarray(m.astype('u1')).save(k + '/8-psd.png')
# Katmanları bağımsız bir okuyucu birleştirince de aynı görüntü çıkmalı (psd-tools ayar katmanlarını yaklaşık uygular).
try:
    c = np.array(p.composite(force=True).convert('RGB')).astype(int); d = abs(c - m); print('    katmanlardan birleştirme: ortalama fark %.3f, %%99,9 %.0f, en büyük %d' % (d.mean(), np.percentile(d, 99.9), d.max()))
except Exception as e: print('    bağımsız birleştirme yapılamadı:', e)
sys.exit(1 if hata else 0)

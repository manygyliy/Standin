#!/bin/bash
# Uygulamayı gerçek pencerede yürütür, PSD'yi bağımsız okuyucuyla denetler.
set -uo pipefail
cd "$(dirname "$0")"
C=$PWD/build/cikti; rm -rf $C; mkdir -p $C; cp test/*.png $C/
python3 -m venv build/venv && build/venv/bin/pip -q install psd-tools numpy pillow scipy scikit-image tifffile imagecodecs 2>&1 | tail -2
build/venv/bin/python -c "from PIL import Image; Image.MAX_IMAGE_PIXELS=None; Image.open('$C/salon.png').resize((12000,6786),Image.BICUBIC).save('$C/buyuk.jpg',quality=90)"
build/venv/bin/python - "$C" <<'P'
import sys, numpy as np, tifffile
from PIL import Image
k = sys.argv[1]; a = np.array(Image.open(k + '/salon.png').convert('RGB')).astype('u2') * 257
a += np.random.default_rng(0).integers(0, 200, a.shape, dtype='u2') * (a < 65000)
Image.open(k + '/salon.png').convert('RGB').resize((400, 226)).save(k + '/dolu.png')
from psd_tools import PSDImage
import struct
# Photoshop'un şeffaf dosyası: negatif katman sayısı, birleşik görüntüde dördüncü kanal saydamlık
im = Image.open(k + '/kadin.png').convert('RGBA'); p = PSDImage.new('RGBA', im.size); p.create_pixel_layer(im, name='Kadin')
p._record.layer_and_mask_information.layer_info.layer_count = -1; p.save(k + '/dekupe.psd')
b = open(k + '/dekupe.psd', 'rb').read(); i = 26
for _ in range(3): i += 4 + struct.unpack('>I', b[i:i + 4])[0]
open(k + '/dekupe.psd', 'wb').write(b[:i] + b'\0\0' + np.array(im).transpose(2, 0, 1).tobytes())
tifffile.imwrite(k + '/adobe16.tif', a, photometric='rgb', iccprofile=open('/System/Library/ColorSync/Profiles/AdobeRGB1998.icc', 'rb').read())
P
build/Standin.app/Contents/MacOS/Standin --senaryo "$C" > $C/gunluk.txt 2>&1 & P=$!
for i in $(seq 1 300); do kill -0 $P 2>/dev/null || break; sleep 1; done
kill -9 $P 2>/dev/null && echo "KALDI zaman aşımı" >> $C/gunluk.txt
wait $P; H=$?
if [ $H -gt 1 ]; then
  echo "KALDI uygulama çöktü (çıkış $H)" >> $C/gunluk.txt
  for i in $(seq 1 20); do R=$(ls -t ~/Library/Logs/DiagnosticReports/Standin*.ips 2>/dev/null | head -1); [ -n "$R" ] && break; sleep 1; done
  [ -n "${R:-}" ] && python3 - "$R" >> $C/gunluk.txt <<'P'
import json, sys
j = json.loads(open(sys.argv[1]).read().split('\n', 1)[1]); print(j.get('exception'), j.get('termination'), j.get('asi'))
t = j['threads'][j['faultingThread']]
for f in t['frames'][:25]: print('  ', j['usedImages'][f['imageIndex']].get('name'), f.get('symbol'), f.get('symbolLocation'), f.get('sourceFile'), f.get('sourceLine'))
P
fi
cat $C/gunluk.txt
build/venv/bin/python test/psd_denetle.py "$C" | tee -a $C/gunluk.txt; [ ${PIPESTATUS[0]} = 0 ] || H=1
exit $H

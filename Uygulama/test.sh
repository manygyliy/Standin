#!/bin/bash
# Uygulamayı gerçek pencerede yürütür, PSD'yi bağımsız okuyucuyla denetler.
set -uo pipefail
cd "$(dirname "$0")"
C=$PWD/build/cikti; rm -rf $C; mkdir -p $C; cp test/*.png $C/
python3 -m venv build/venv && build/venv/bin/pip -q install psd-tools numpy pillow scipy scikit-image 2>&1 | tail -2
build/venv/bin/python -c "from PIL import Image; Image.MAX_IMAGE_PIXELS=None; Image.open('$C/salon.png').resize((12000,6786),Image.BICUBIC).save('$C/buyuk.jpg',quality=90)"
build/Standin.app/Contents/MacOS/Standin --senaryo "$C" > $C/gunluk.txt 2>&1 & P=$!
for i in $(seq 1 300); do kill -0 $P 2>/dev/null || break; sleep 1; done
kill -9 $P 2>/dev/null && echo "KALDI zaman aşımı" >> $C/gunluk.txt
wait $P; H=$?
cat $C/gunluk.txt
build/venv/bin/python test/psd_denetle.py "$C" | tee -a $C/gunluk.txt; [ ${PIPESTATUS[0]} = 0 ] || H=1
exit $H

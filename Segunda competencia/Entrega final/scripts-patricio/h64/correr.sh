#!/bin/bash
# Corre experimentos uno atras del otro y sube cada resultado al bucket. Si uno falla, sigue con el proximo.
# uso:  bash correr_fijos.sh C2-A1-sin_prestamos C2-A2-sin_internet_mobile
#       APAGAR=1 bash correr_fijos.sh ...   (apaga la VM al terminar todo)
cd "$(dirname "$0")" || exit 1
export R_LIBS_USER=~/R/libs
BUCKET="${BUCKET:?falta BUCKET}"
mkdir -p ~/exp_epic
[ $# -ge 1 ] || { echo "falta el nombre del experimento"; exit 1; }
for nom in "$@"; do [ -f "config-$nom.yaml" ] || { echo "no existe config-$nom.yaml"; exit 1; }; done
for nom in "$@"; do
  RUN=~/fijos/run_$nom; mkdir -p "$RUN"
  if [ ! -f ~/exp_epic/$nom/tb_metricas_last.txt ]; then
    cp wf-epic.R "$RUN/"; cp "config-$nom.yaml" "$RUN/config-epic.yaml"
    echo "$(date '+%F %T') arranca $nom"
    ( cd "$RUN" && Rscript wf-epic.R > corrida.log 2>&1 )
  fi
  if [ ! -f ~/exp_epic/$nom/tb_metricas_last.txt ]; then
    echo "$(date '+%F %T') FALLO $nom (ver $RUN/corrida.log)"
    gcloud storage cp "$RUN/corrida.log" "$BUCKET/corrida_$nom.log"
    continue
  fi
  cp "$RUN/corrida.log" ~/exp_epic/$nom/ 2>/dev/null
  rm -f ~/$nom.zip
  (cd ~/exp_epic && zip -qr ~/$nom.zip $nom -x "$nom/modelitos/*" -x "*modelito.txt")
  if gcloud storage cp ~/$nom.zip $BUCKET/; then echo "$(date '+%F %T') listo y subido $nom"; else echo "AVISO: no subio $nom"; fi
done
echo "$(date '+%F %T') fin"
if [ "$APAGAR" = "1" ]; then
  META="http://metadata.google.internal/computeMetadata/v1/instance"
  VM=$(curl -s -H "Metadata-Flavor: Google" $META/name)
  ZONA=$(curl -s -H "Metadata-Flavor: Google" $META/zone | awk -F/ '{print $NF}')
  gcloud compute instances stop "$VM" --zone="$ZONA" --quiet || echo "AVISO: no se pudo apagar la VM, apagala desde la consola"
fi

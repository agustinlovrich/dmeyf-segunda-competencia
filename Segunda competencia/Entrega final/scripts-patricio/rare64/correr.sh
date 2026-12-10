#!/bin/bash
# Produccion 202108: corre las corridas una atras de otra y sube cada resultado al bucket. Si una falla, sigue con la proxima.
# Nombres:  C2P-...           -> wf-epic.R con config-<nombre>.yaml   (H64, A9, G1000)
#           rare64prod-<prim> -> rare64_prod.R <prim> con config_rare64_prod.yaml
# uso:  BUCKET=gs://... bash correr.sh C2P-H64-p238591 rare64prod-238591 ...
#       APAGAR=1 delante: apaga la VM al terminar todo
cd "$(dirname "$0")" || exit 1
PAQ=$(pwd)
export R_LIBS_USER=~/R/libs
BUCKET="${BUCKET:?falta BUCKET}"
mkdir -p ~/exp_epic ~/exp
[ $# -ge 1 ] || { echo "falta el nombre de la corrida"; exit 1; }
for nom in "$@"; do
  case "$nom" in
    rare64prod-*) [ -f config_rare64_prod.yaml ] || { echo "no existe config_rare64_prod.yaml"; exit 1; } ;;
    *)            [ -f "config-$nom.yaml" ] || { echo "no existe config-$nom.yaml"; exit 1; } ;;
  esac
done
for nom in "$@"; do
  RUN=~/produccion/run_$nom; mkdir -p "$RUN"
  case "$nom" in
    rare64prod-*) P=${nom#rare64prod-}; DIR=rare64prod_$P; BASE=~/exp; LISTO=~/exp/$DIR/resumen_produccion.csv ;;
    *)            DIR=$nom; BASE=~/exp_epic; LISTO=~/exp_epic/$nom/tb_metricas_last.txt ;;
  esac
  if [ ! -f "$LISTO" ]; then
    echo "$(date '+%F %T') arranca $nom"
    case "$nom" in
      rare64prod-*) cp "$PAQ/rare64_prod.R" "$PAQ/config_rare64_prod.yaml" "$RUN/"
                    ( cd "$RUN" && Rscript rare64_prod.R "$P" > corrida.log 2>&1 ) ;;
      *)            cp "$PAQ/wf-epic.R" "$RUN/"; cp "$PAQ/config-$nom.yaml" "$RUN/config-epic.yaml"
                    ( cd "$RUN" && Rscript wf-epic.R > corrida.log 2>&1 ) ;;
    esac
  fi
  if [ ! -f "$LISTO" ]; then
    echo "$(date '+%F %T') FALLO $nom (ver $RUN/corrida.log)"
    gcloud storage cp "$RUN/corrida.log" "$BUCKET/corrida_$nom.log"
    continue
  fi
  cp "$RUN/corrida.log" "$BASE/$DIR/" 2>/dev/null
  rm -f ~/$nom.zip
  (cd "$BASE" && zip -qr ~/$nom.zip "$DIR" -x "$DIR/modelitos/*" -x "*modelito*.txt")
  if gcloud storage cp ~/$nom.zip "$BUCKET/"; then echo "$(date '+%F %T') listo y subido $nom"; else echo "AVISO: no subio $nom"; fi
done
echo "$(date '+%F %T') fin"
if [ "$APAGAR" = "1" ]; then
  META="http://metadata.google.internal/computeMetadata/v1/instance"
  VM=$(curl -s -H "Metadata-Flavor: Google" $META/name)
  ZONA=$(curl -s -H "Metadata-Flavor: Google" $META/zone | awk -F/ '{print $NF}')
  gcloud compute instances stop "$VM" --zone="$ZONA" --quiet || echo "AVISO: no se pudo apagar la VM, apagala desde la consola"
fi

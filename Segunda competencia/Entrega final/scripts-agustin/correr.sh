#!/bin/bash
# correr.sh
# Corre en la VM una lista de corridas, una atras de otra, y sube el resultado de cada una al bucket.
# Autor: Agustin Lovrich (equipo Jarmoluk - Lovrich).
#
# Tipos de corrida segun el nombre:
#   C2P-... (o C2-...)   wf-epic.R con config-<nombre>.yaml      (H64)
#   rare64prod-<prim>    rare64_prod.R <prim> con config_rare64_prod.yaml
# Uso:  BUCKET=gs://... bash correr.sh C2P-H64-p238591 rare64prod-238591 ...
#       con APAGAR=1 adelante apaga la VM cuando termina todo (lo pone lanzar.sh)
#
# Cada corrida se ejecuta en su propia carpeta ~/produccion/run_<nombre>, con su log corrida.log.
# Si una falla sigue con la proxima, y si una ya habia terminado (por ejemplo al relanzar despues
# de un corte) no la repite.
# Me paro en la carpeta del paquete; ahi estan los scripts y los yaml.
cd "$(dirname "$0")" || exit 1
PAQ=$(pwd)
# Librerias de R instaladas en la VM.
export R_LIBS_USER=~/R/libs
BUCKET="${BUCKET:?falta BUCKET}"
mkdir -p ~/exp_epic ~/exp
# Antes de arrancar controlo que existan todos los yaml pedidos, para no descubrir
# un error de tipeo horas despues.
[ $# -ge 1 ] || { echo "falta el nombre de la corrida"; exit 1; }
for nom in "$@"; do
  case "$nom" in
    rare64prod-*) [ -f config_rare64_prod.yaml ] || { echo "no existe config_rare64_prod.yaml"; exit 1; } ;;
    *)            [ -f "config-$nom.yaml" ] || { echo "no existe config-$nom.yaml"; exit 1; } ;;
  esac
done
# Corridas, una por una.
for nom in "$@"; do
  # Carpeta de trabajo de la corrida.
  RUN=~/produccion/run_$nom; mkdir -p "$RUN"
  # LISTO es el archivo que el script escribe al final: si existe, la corrida termino bien.
  case "$nom" in
    rare64prod-*) P=${nom#rare64prod-}; DIR=rare64prod_$P; BASE=~/exp; LISTO=~/exp/$DIR/resumen_produccion.csv ;;
    *)            DIR=$nom; BASE=~/exp_epic; LISTO=~/exp_epic/$nom/tb_metricas_last.txt ;;
  esac
  # Si todavia no termino, copio el script y el yaml a la carpeta de trabajo y lo corro.
  # wf-epic.R siempre lee config-epic.yaml, por eso el yaml se copia con ese nombre.
  if [ ! -f "$LISTO" ]; then
    echo "$(date '+%F %T') arranca $nom"
    case "$nom" in
      rare64prod-*) cp "$PAQ/rare64_prod.R" "$PAQ/config_rare64_prod.yaml" "$RUN/"
                    ( cd "$RUN" && Rscript rare64_prod.R "$P" > corrida.log 2>&1 ) ;;
      *)            cp "$PAQ/wf-epic.R" "$RUN/"; cp "$PAQ/config-$nom.yaml" "$RUN/config-epic.yaml"
                    ( cd "$RUN" && Rscript wf-epic.R > corrida.log 2>&1 ) ;;
    esac
  fi
  # Si sigue sin el archivo final, fallo: subo el log al bucket para ver el error y sigo.
  if [ ! -f "$LISTO" ]; then
    echo "$(date '+%F %T') FALLO $nom (ver $RUN/corrida.log)"
    gcloud storage cp "$RUN/corrida.log" "$BUCKET/corrida_$nom.log"
    continue
  fi
  # Termino bien: copio el log junto a los resultados, comprimo sin los modelos (pesan mucho)
  # y subo el zip al bucket para bajarlo desde la PC.
  cp "$RUN/corrida.log" "$BASE/$DIR/" 2>/dev/null
  rm -f ~/$nom.zip
  (cd "$BASE" && zip -qr ~/$nom.zip "$DIR" -x "$DIR/modelitos/*" -x "*modelito*.txt")
  if gcloud storage cp ~/$nom.zip "$BUCKET/"; then echo "$(date '+%F %T') listo y subido $nom"; else echo "AVISO: no subio $nom"; fi
done
echo "$(date '+%F %T') fin"
# Apagado automatico: pide nombre y zona de la VM al servidor de metadatos de Google y la frena,
# asi no se sigue cobrando el tiempo de VM.
if [ "$APAGAR" = "1" ]; then
  META="http://metadata.google.internal/computeMetadata/v1/instance"
  VM=$(curl -s -H "Metadata-Flavor: Google" $META/name)
  ZONA=$(curl -s -H "Metadata-Flavor: Google" $META/zone | awk -F/ '{print $NF}')
  gcloud compute instances stop "$VM" --zone="$ZONA" --quiet || echo "AVISO: no se pudo apagar la VM, apagala desde la consola"
fi

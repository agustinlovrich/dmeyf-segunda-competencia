#!/bin/bash
# lanzar.sh (primigenias extra de rare64: 100193 y 230047)
# Produccion 202108 de rare64 sin bayesiana, con los hp_fijos de config_rare64_prod.yaml.
# Autor: Agustin Lovrich (equipo Jarmoluk - Lovrich).
#   BUCKET=gs://TU_BUCKET bash lanzar.sh todo   las dos en una VM (~25 min)
#   BUCKET=gs://TU_BUCKET bash lanzar.sh vm1    100193
#   BUCKET=gs://TU_BUCKET bash lanzar.sh vm2    230047
# Usa el mismo rare64_prod.R y el mismo correr.sh que la produccion principal.
# La VM se apaga sola al terminar (para evitarlo: APAGAR=0 delante del comando).
cd "$(dirname "$0")" || exit 1
BUCKET="${BUCKET:-gs://denicky_vm_buckito2026}"
case "$1" in
  todo) LISTA="rare64prod-100193 rare64prod-230047" ;;
  vm1)  LISTA="rare64prod-100193" ;;
  vm2)  LISTA="rare64prod-230047" ;;
  *)    echo "uso: bash lanzar.sh todo | vm1 | vm2"; exit 1 ;;
esac
# Controles: dataset, 20 GB libres, acceso al bucket y que no haya otra corrida andando.
[ -f ~/datasets/competencia_02.csv ] || [ -f ~/datasets/competencia_02_crudo.csv ] || { echo "falta el dataset en ~/datasets"; exit 1; }
LIBRE=$(df -BG --output=avail ~ | tail -1 | tr -dc 0-9)
[ "$LIBRE" -ge 20 ] || { echo "solo hay ${LIBRE} GB libres en el disco y hacen falta unos 20"; exit 1; }
gcloud storage ls "$BUCKET" > /dev/null || { echo "no puedo leer $BUCKET"; exit 1; }
pgrep -f "correr\.s[h]|file=wf-epi[c]|rare64(_prod)?\.[R]" > /dev/null && { echo "ya hay una corrida en esta VM, no lanzo otra"; exit 1; }
echo "Corridas: $LISTA"
# Arranca correr.sh en segundo plano, independiente de la terminal. Salida en ~/rare_agus.log.
BUCKET="$BUCKET" APAGAR="${APAGAR:-1}" setsid nohup bash correr.sh $LISTA > ~/rare_agus.log 2>&1 < /dev/null &
sleep 20; cat ~/rare_agus.log; echo; pgrep -af "correr.sh|rare64"

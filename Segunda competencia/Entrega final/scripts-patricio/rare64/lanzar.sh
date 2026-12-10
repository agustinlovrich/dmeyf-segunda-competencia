#!/bin/bash
# Produccion 202108, primigenias de Patricio (123457 400009 849991), entrenando hasta 202106. Uso:
#   BUCKET=gs://TU_BUCKET bash lanzar.sh rare   (solo rare64 x5, ~30 min)
#   BUCKET=gs://TU_BUCKET bash lanzar.sh rare1  (rare64 123457 400009 849991, ~18 min)
#   BUCKET=gs://TU_BUCKET bash lanzar.sh rare2  (rare64 345643 750019, ~12 min)
#   BUCKET=gs://TU_BUCKET bash lanzar.sh vm1    (H64 123457 -> H64 400009, ~1 h 20)
#   BUCKET=gs://TU_BUCKET bash lanzar.sh vm2    (H64 849991 -> rare64 x5, ~1 h)
#   BUCKET=gs://TU_BUCKET bash lanzar.sh todo   (H64 x3 + rare64 x5 en una sola VM, ~2 h 20)
# La VM se apaga sola al terminar (para que no se apague: APAGAR=0 delante del comando).
cd "$(dirname "$0")" || exit 1
BUCKET="${BUCKET:-gs://denicky_vm_buckito2026}"
VM1="C2P-H64-p123457 C2P-H64-p400009"
VM2="C2P-H64-p849991 rare64prod-123457 rare64prod-400009 rare64prod-849991 rare64prod-345643 rare64prod-750019"
case "$1" in
  vm1)   LISTA="$VM1" ;;
  vm2)   LISTA="$VM2" ;;
  todo)  LISTA="$VM1 $VM2" ;;
  rare)  LISTA="rare64prod-123457 rare64prod-400009 rare64prod-849991 rare64prod-345643 rare64prod-750019" ;;
  rare1) LISTA="rare64prod-123457 rare64prod-400009 rare64prod-849991" ;;
  rare2) LISTA="rare64prod-345643 rare64prod-750019" ;;
  *)     echo "uso: bash lanzar.sh rare | rare1 | rare2 | vm1 | vm2 | todo"; exit 1 ;;
esac
[ -f ~/datasets/competencia_02.csv ] || [ -f ~/datasets/competencia_02_crudo.csv ] || { echo "falta el dataset en ~/datasets"; exit 1; }
LIBRE=$(df -BG --output=avail ~ | tail -1 | tr -dc 0-9)
[ "$LIBRE" -ge 20 ] || { echo "solo hay ${LIBRE} GB libres en el disco y hacen falta unos 20"; exit 1; }
gcloud storage ls "$BUCKET" > /dev/null || { echo "no puedo leer $BUCKET"; exit 1; }
pgrep -f "correr\.s[h]|file=wf-epi[c]|rare64_pro[d]" > /dev/null && { echo "ya hay una corrida en esta VM, no lanzo otra"; exit 1; }
echo "Corridas:$LISTA"
BUCKET="$BUCKET" APAGAR="${APAGAR:-1}" setsid nohup bash correr.sh $LISTA > ~/prod_pato.log 2>&1 < /dev/null &
sleep 20; cat ~/prod_pato.log; echo; pgrep -af "correr.sh|wf-epic|rare64_prod"

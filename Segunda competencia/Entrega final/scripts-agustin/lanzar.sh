#!/bin/bash
# lanzar.sh
# Punto de entrada en la VM. Hace controles y deja correr.sh andando en segundo plano, asi se puede
# cerrar la terminal (o cortarse el SSH) sin que se corte la corrida.
# Autor: Agustin Lovrich (equipo Jarmoluk - Lovrich).
#
# Produccion 202108 con mis primigenias (238591, 472103, 619477), repartida en 2 VMs:
#   BUCKET=gs://TU_BUCKET bash lanzar.sh vm1    H64 238591 y H64 472103
#   BUCKET=gs://TU_BUCKET bash lanzar.sh vm2    H64 619477 y rare64 de las 3 primigenias
#   BUCKET=gs://TU_BUCKET bash lanzar.sh todo   todo en una sola VM
# Las opciones a9 y g1000 eran recetas alternativas que no entraron en la entrega final.
# La VM se apaga sola al terminar (para evitarlo: APAGAR=0 delante del comando).
cd "$(dirname "$0")" || exit 1
BUCKET="${BUCKET:-gs://denicky_vm_buckito2026}"
# Que corre cada VM. Se reparte para que las dos terminen mas o menos al mismo tiempo.
VM1="C2P-H64-p238591 C2P-H64-p472103"
VM2="C2P-H64-p619477 rare64prod-238591 rare64prod-472103 rare64prod-619477"
case "$1" in
  vm1)   LISTA="$VM1" ;;
  vm2)   LISTA="$VM2" ;;
  todo)  LISTA="$VM1 $VM2" ;;
  a9)    LISTA="C2P-A9-p238591 C2P-A9-p472103 C2P-A9-p619477" ;;
  g1000)  LISTA="C2P-G1000-p238591 C2P-G1000-p472103 C2P-G1000-p619477" ;;
  g1000a) LISTA="C2P-G1000-p238591 C2P-G1000-p472103" ;;
  g1000b) LISTA="C2P-G1000-p619477" ;;
  *)     echo "uso: bash lanzar.sh vm1 | vm2 | todo | a9 | g1000 | g1000a | g1000b"; exit 1 ;;
esac
# Controles antes de lanzar: que este el dataset, que haya 20 GB libres de disco, que se pueda
# escribir en el bucket y que no haya otra corrida andando en esta VM.
[ -f ~/datasets/competencia_02.csv ] || [ -f ~/datasets/competencia_02_crudo.csv ] || { echo "falta el dataset en ~/datasets"; exit 1; }
LIBRE=$(df -BG --output=avail ~ | tail -1 | tr -dc 0-9)
[ "$LIBRE" -ge 20 ] || { echo "solo hay ${LIBRE} GB libres en el disco y hacen falta unos 20"; exit 1; }
gcloud storage ls "$BUCKET" > /dev/null || { echo "no puedo leer $BUCKET"; exit 1; }
pgrep -f "correr\.s[h]|file=wf-epi[c]|rare64_pro[d]" > /dev/null && { echo "ya hay una corrida en esta VM, no lanzo otra"; exit 1; }
echo "Corridas:$LISTA"
# setsid + nohup: el proceso queda independiente de la terminal. La salida va a ~/produccion.log.
BUCKET="$BUCKET" APAGAR="${APAGAR:-1}" setsid nohup bash correr.sh $LISTA > ~/produccion.log 2>&1 < /dev/null &
sleep 20; cat ~/produccion.log; echo; pgrep -af "correr.sh|wf-epic|rare64_prod"

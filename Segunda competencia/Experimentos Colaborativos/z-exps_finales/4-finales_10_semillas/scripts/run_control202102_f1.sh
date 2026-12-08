#!/bin/bash
# Control: rotos SIN 202102 (7 meses sacados) en f1 (train <=202104, gap 202105, test 202106), 10 semillas (lote 1), HP fijos config 6.
# Uso:  nohup bash run_control202102_f1.sh > run_control202102_f1.log 2>&1 &
#       tail -f run_control202102_f1.log
ts() { date '+%F %T'; }
mkdir -p ~/exp
for i in 1 2 3; do
  echo "===== [$(ts)] BF_wf_s10_rotos7_f1 (intento $i de 3; retoma desde el checkpoint por semilla) ====="
  if Rscript BF_wf_s10_rotos7_f1.R && ls ~/exp/WF10_rotos7_f1/*_pred_*_por_cliente.csv >/dev/null 2>&1; then
    echo "===== [$(ts)] RESUMEN | OK ====="; exit 0
  fi
  echo "FALLO (intento $i)"; sleep 30
done
echo "===== [$(ts)] RESUMEN | FALLO ====="; exit 1

#!/bin/bash
# ============================================================================
# Comp02 - EXPERIMENTO 100 SEMILLAS - 4 finales (estilo BF_fijo, SIN BO)
#   Los HP estan FIJOS en el lgbm.fijos de cada .yaml (config 6 del BO_log:
#   num_iterations=1557, num_leaves=632, min_sum_hessian=0.02906785).
#   No se corre ninguna BO ni se lee resumen.csv.
#     BF_wf_s100_rotos_f1 / _exp_f1 / _rotos_f3 / _exp_f3
#   (100 semillas = 10 lotes x 10 distintas, desde la primigenia 100193)
#
# Uso:  nohup bash run_100semillas.sh > run_100semillas.log 2>&1 &
#       tail -f run_100semillas.log
# ============================================================================
ts() { date '+%F %T'; }
mkdir -p ~/exp

ok=(); fail=()
for s in BF_wf_s100_rotos_f1 BF_wf_s100_exp_f1 BF_wf_s100_rotos_f3 BF_wf_s100_exp_f3; do
  echo "===== [$(ts)]  ${s}  (100 semillas, HP fijos) ====="
  if Rscript "${s}.R"; then echo "  OK   ${s}"; ok+=("$s"); else echo "  FALLO ${s} (sigo)"; fail+=("$s"); fi
done
echo ""
echo "===== [$(ts)]  RESUMEN 100 semillas | OK: ${ok[*]:-ninguno} | FALLO: ${fail[*]:-ninguno} ====="
echo "  Salidas en ~/exp/{WF_rotos_f1,WF_exp_f1,WF_rotos_f3,WF_exp_f3}"

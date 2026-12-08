#!/bin/bash
cd "C:/Users/agust/Downloads/expcolabs ft denicky/10-iteraciones_poda_meses"
until grep -qE "DONE_COMP02|Ejecuci|Fatal" resultados/iter001.log; do sleep 30; done
date "+%Y-%m-%d %H:%M" > resultados/iter002.inicio
export ITER=002 ESTRATEGIA=drop_202105_202006 DROP=202105,202006 DROP_VIGENTE=202105 NSEEDS=3 NTHREAD=12 FOLDS=202106,202105,202104 FOLDS_GAP0=202106 FUTURE=1
"C:/Program Files/R/R-4.5.2/bin/Rscript.exe" run_comp02_poda_meses.R > resultados/iter002.log 2>&1

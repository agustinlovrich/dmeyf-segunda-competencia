#!/usr/bin/env python
# =====================================================================================
#  encadenar_confirmacion_bo.py  --  espera el fin de la poda secuencial (vigente_final.txt) y
#  corre la CONFIRMACION con la config pedida por el usuario (num_leaves 16, num_iterations 15,
#  min_sum_hessian 50, learning_rate 0.81; regla.md 2026-11-15 17:40), 10 primos desde 100193,
#  4 folds + prediccion de 202108, siempre contra el baseline expansiva:
#    iter 005  : vigente final (lo mejor de las iteraciones)        vs expansiva
#    iter 005b : sacar {202103, 202105} (pedido del usuario, 00:05)  vs expansiva
# =====================================================================================
import subprocess, os, time, sys
RS = r"C:\Program Files\R\R-4.5.2\bin\Rscript.exe"
os.chdir(os.path.dirname(os.path.abspath(__file__)))
def log(m):
    with open("resultados/encadenar.log", "a") as f: f.write("[%s] %s\n" % (time.strftime("%Y-%m-%d %H:%M"), m))
while not os.path.exists("resultados/vigente_final.txt"): time.sleep(60)
drop = open("resultados/vigente_final.txt").read().strip()
def correr(it, drop):
    env = dict(os.environ, ITER=it, ESTRATEGIA="confirmacion_drop_" + drop.replace(",", "_"), DROP=drop, DROP_VIGENTE="",
               NSEEDS="10", NTHREAD="12", FOLDS="202106,202105,202104", FOLDS_GAP0="202106", FUTURE="1",
               NUM_LEAVES="16", NUM_ITER="15", HESS="50", LR="0.81")
    open("resultados/iter%s.inicio" % it, "w").write(time.strftime("%Y-%m-%d %H:%M") + "\n")
    log("lanzo iter %s (confirmacion config pedida 16/15/hess50/lr0.81) DROP=%s vs expansiva" % (it, drop))
    with open("resultados/iter%s.log" % it, "w") as f:
        subprocess.run([RS, "run_comp02_poda_meses.R"], env=env, stdout=f, stderr=subprocess.STDOUT)
    subprocess.run([sys.executable, "-I", "decidir_iteracion.py", it], capture_output=True)
correr("005", drop)                                   # vigente final (lo mejor de las iteraciones) vs expansiva
correr("005b", ",".join(sorted(set(drop.split(",") + ["202103", "202105"]))))   # pedido: sacar 202103 y 202105 vs expansiva
correr("005c", "202102,202103,202104,202105")   # pedido del usuario (00:10): sacar 202102-202105
log("iter 005 termino")

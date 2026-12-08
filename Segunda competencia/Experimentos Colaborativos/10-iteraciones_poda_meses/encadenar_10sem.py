#!/usr/bin/env python
# =====================================================================================
#  encadenar_10sem.py -- pedido del usuario (2026-11-16 11:55): comparar con 10 semillas, en el
#  fold gap0 (test 202106, train <= 202105), sacar TODO 2021 (iter 008) contra sacar 202103-202105
#  (iter 009), ambas contra el vigente (sin 202105) y entre si con Wilcoxon pareado por semilla.
#  ESPERA a que la iteracion 7 termine sola (no se corta nada) y lanza 008 y 009 con
#  run_comp02_poda_meses_v2.R; al final corre run_comp02_wilcoxon_pares.R.
# =====================================================================================
import subprocess, os, time, sys
RS = r"C:\Program Files\R\R-4.5.2\bin\Rscript.exe"
os.chdir(os.path.dirname(os.path.abspath(__file__)))
def log(m):
    with open("resultados/encadenar.log", "a") as f: f.write("[%s] %s\n" % (time.strftime("%Y-%m-%d %H:%M"), m))
def esperar(it):
    while True:
        try: txt = open("resultados/iter%s.log" % it, encoding="utf-8", errors="ignore").read()
        except FileNotFoundError: txt = ""
        if "DONE_COMP02" in txt: return True
        if "Fatal" in txt or "Ejecuci" in txt: return False
        time.sleep(60)
esperar("007"); log("iter 007 termino; arranca la comparacion con 10 semillas")
def correr(it, estrategia, drop):
    env = dict(os.environ, ITER=it, ESTRATEGIA=estrategia, DROP=drop, DROP_VIGENTE="202105", NSEEDS="10", NTHREAD="12",
               FOLDS="no", FOLDS_GAP0="202106", FUTURE="0")
    open("resultados/iter%s.inicio" % it, "w").write(time.strftime("%Y-%m-%d %H:%M") + "\n")
    log("lanzo iter %s: %s (DROP=%s vs vigente 202105; 10 semillas; solo gap0)" % (it, estrategia, drop))
    with open("resultados/iter%s.log" % it, "w") as f:
        subprocess.run([RS, "run_comp02_poda_meses_v2.R"], env=env, stdout=f, stderr=subprocess.STDOUT)
    subprocess.run([sys.executable, "-I", "decidir_iteracion.py", it], capture_output=True)
    log("iter %s termino" % it)
correr("008", "sin_2021_10sem", "202101,202102,202103,202104,202105,202106")
correr("009", "sin_202103_202104_202105_10sem", "202103,202104,202105,202106")
with open("resultados/signif/wilcoxon_8_vs_9.log", "w") as f:
    subprocess.run([RS, "run_comp02_wilcoxon_pares.R"], stdout=f, stderr=subprocess.STDOUT)
log("comparacion 10 semillas terminada")

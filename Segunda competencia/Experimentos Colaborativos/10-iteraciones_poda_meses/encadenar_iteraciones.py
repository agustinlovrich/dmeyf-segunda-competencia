#!/usr/bin/env python
# =====================================================================================
#  encadenar_iteraciones.py  --  corre la poda secuencial sin pausas: espera la iteracion 2,
#  aplica la regla (decidir_iteracion.py), fija el vigente y lanza la 3 y la 4 segun regla.md:
#    iter 3: sustitucion del slot 2 -> candidata {202105, 202103} contra el vigente
#    iter 4: top-3 por Shapley     -> candidata vigente + 202011
#  Cada iteracion = run_comp02_poda_meses.R con 3 semillas, 4 folds + futuro.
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
def decidir(it):
    out = subprocess.run([sys.executable, "-I", "decidir_iteracion.py", it], capture_output=True, text=True).stdout.strip().split("\n")
    log("iter %s -> %s | vigente DROP=%s | %s" % (it, out[0], out[1], out[2])); return out[0], out[1]
def correr(it, estrategia, drop, drop_vig):
    env = dict(os.environ, ITER=it, ESTRATEGIA=estrategia, DROP=drop, DROP_VIGENTE=drop_vig, NSEEDS="3", NTHREAD="12",
               FOLDS="202106,202105,202104", FOLDS_GAP0="202106", FUTURE="1")
    open("resultados/iter%s.inicio" % it, "w").write(time.strftime("%Y-%m-%d %H:%M") + "\n")
    log("lanzo iter %s: %s (DROP=%s vs vigente %s)" % (it, estrategia, drop, drop_vig))
    with open("resultados/iter%s.log" % it, "w") as f:
        subprocess.run([RS, "run_comp02_poda_meses.R"], env=env, stdout=f, stderr=subprocess.STDOUT)
    return esperar(it)

if not esperar("002"): log("iter 002 fallo; me detengo"); sys.exit(1)
v2, vig = decidir("002")
cand3 = ",".join(sorted(set(["202105", "202103"])))
if not correr("003", "drop_202105_202103", cand3, vig): log("iter 003 fallo"); sys.exit(1)
v3, vig = decidir("003")
cand4 = ",".join(sorted(set(vig.split(",") + ["202011"])))
if not correr("004", "drop_vigente_202011", cand4, vig): log("iter 004 fallo"); sys.exit(1)
v4, vig = decidir("004")
log("poda secuencial terminada; vigente final DROP=%s" % vig)
open("resultados/vigente_final.txt", "w").write(vig + "\n")

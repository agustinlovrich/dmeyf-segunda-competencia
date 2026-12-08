#!/usr/bin/env python
# =====================================================================================
#  encadenar_extension.py  --  extension pedida por el usuario (2026-11-15 22:40): una vez
#  terminada la confirmacion (iter 005), probar con la misma modalidad sacar TODO desde
#  202103 en adelante (iter 006: 202103-202106, 4 meses); la variante desde 202102 se descarto por pedido del usuario,
#  contra el vigente final. Config liviana 256/1500, 3 semillas, 4 folds + futuro.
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
def correr(it, estrategia, drop, drop_vig):
    env = dict(os.environ, ITER=it, ESTRATEGIA=estrategia, DROP=drop, DROP_VIGENTE=drop_vig, NSEEDS="3", NTHREAD="12",
               FOLDS="202106,202105,202104", FOLDS_GAP0="202106", FUTURE="1")
    open("resultados/iter%s.inicio" % it, "w").write(time.strftime("%Y-%m-%d %H:%M") + "\n")
    log("lanzo iter %s: %s (DROP=%s vs vigente %s)" % (it, estrategia, drop, drop_vig))
    with open("resultados/iter%s.log" % it, "w") as f:
        subprocess.run([RS, "run_comp02_poda_meses.R"], env=env, stdout=f, stderr=subprocess.STDOUT)
    return esperar(it)

while True:
    try: ok = "iter 005 termino" in open("resultados/encadenar.log").read()
    except FileNotFoundError: ok = False
    if ok: break
    time.sleep(60)
vig = open("resultados/vigente_final.txt").read().strip()
if not correr("006", "desde_202103_afuera", "202103,202104,202105,202106", vig): log("iter 006 fallo"); sys.exit(1)
subprocess.run([sys.executable, "-I", "decidir_iteracion.py", "006"], capture_output=True)
# iter 007 (desde 202102) descartada por pedido del usuario (2026-11-15 22:50): solo se corre la 006.
log("extension terminada")

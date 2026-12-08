#!/usr/bin/env python
# =====================================================================================
#  decidir_iteracion.py  --  aplica MECANICAMENTE la regla de 9-conclusiones_resultados/regla.md
#  a resultados/iterNNN/poda_folds.csv y escribe resultados/iterNNN/veredicto.txt.
#    mantenido  <=>  (gap0: dif_meseta_M >= 5 y t_par >= 2)
#                 y (ningun fold gap1 AFECTADO con dif_meseta_M <= -5 y t_par <= -2)
#  "Afectado" = el fold donde el conjunto de meses de train de la candidata difiere del vigente.
#  Uso: python decidir_iteracion.py 002   -> imprime "mantenido|descartado" y el nuevo vigente (DROP)
# =====================================================================================
import csv, sys, os
it = sys.argv[1]
f = os.path.join("resultados", "iter" + it, "poda_folds.csv")
rows = list(csv.DictReader(open(f, encoding="utf-8")))
cand = [r for r in rows if r["estrategia"] != "vigente"]
vig  = {(r["test"], r["tipo"]): r for r in rows if r["estrategia"] == "vigente"}
drop_cand = cand[0]["drop"].replace(" ", ",")
drop_vig  = vig[list(vig)[0]]["drop"].replace(" ", ",")
def num(x):
    try: return float(x)
    except: return float("nan")
g0 = [r for r in cand if r["tipo"] == "gap0"]
ok_gap0 = len(g0) == 1 and num(g0[0]["dif_meseta_M"]) >= 5 and num(g0[0]["t_par"]) >= 2
malos = []
for r in cand:
    if r["tipo"] != "gap1": continue
    afectado = r["meses_train"] != vig[(r["test"], r["tipo"])]["meses_train"]
    if afectado and num(r["dif_meseta_M"]) <= -5 and num(r["t_par"]) <= -2: malos.append(r["test"])
ok_gap1 = len(malos) == 0
veredicto = "mantenido" if (ok_gap0 and ok_gap1) else "descartado"
nuevo_vig = drop_cand if veredicto == "mantenido" else drop_vig
det = "gap0: dif=%s t=%s ok=%s | gap1 afectados con dano: %s ok=%s" % (
    g0[0]["dif_meseta_M"] if g0 else "NA", g0[0]["t_par"] if g0 else "NA", ok_gap0, malos or "ninguno", ok_gap1)
open(os.path.join("resultados", "iter" + it, "veredicto.txt"), "w").write("%s\n%s\n%s\n" % (veredicto, nuevo_vig, det))
print(veredicto); print(nuevo_vig); print(det)

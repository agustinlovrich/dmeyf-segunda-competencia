#!/usr/bin/env python
# =====================================================================================
#  run_comp02_materializar_fe.py  --  Comp02, angulo "MESES DE ENTRENAMIENTO".
#  Materializa UNA SOLA VEZ el pipeline fijo del baseline (clase_ternaria por calendario,
#  DQ por mes, FE lags/deltas 1 y 2 -> 762 features, undersampling 0.1 fijo) con DuckDB,
#  fuera de memoria. Es el MISMO bloque "1) LECTURA + clase_ternaria + DQ + FE" de los
#  scripts R previos (run_comp02_*.R), reescrito en SQL porque esta maquina tiene 7 GB de
#  RAM (los scripts R necesitan ~28 GB: la VM ya no esta disponible).
#
#  NO cambia nada del baseline:
#    - clase_ternaria: BAJA+1 (no esta M+1), BAJA+2 (esta M+1, no M+2), CONTINUA; NA en los 2 ultimos meses.
#    - clase01 = BAJA+1 + BAJA+2.
#    - DQ: por foto_mes, variable con TODO 0 y SIN NA -> NA (antes de los lags).
#    - FE: lag1/lag2 por cliente (shift de fila, ordenado por foto_mes) y delta = v - lag,
#          calculados sobre la historia COMPLETA (antes de sacar meses).
#    - Undersampling 0.1: todos los BAJA + 10% de CONTINUA, fijo (hash desde la primigenia 100193).
#
#  Salidas (DATA_DIR):
#    fe_block_k.parquet        bloques de features (todos los meses, todas las filas)
#    pool_train.csv            filas undersampleadas de los meses etiquetados (762 campos + clase01)
#    pool_meta.csv             numero_de_cliente, foto_mes, clase_ternaria (mismo orden que pool_train)
#    test_<mes>.csv/_meta.csv  todas las filas del mes (features en el mismo orden) para predecir
#  Uso:  python -I run_comp02_materializar_fe.py
# =====================================================================================
import duckdb, time, os, sys

CRUDO    = os.environ.get("DMEYF_CRUDO", "C:/Users/agust/Downloads/competencia_02_crudo.csv/competencia_02_crudo.csv")
DATA_DIR = os.environ.get("DMEYF_FE", "C:/Users/agust/Downloads/comp02_fe762")
TMP      = os.environ.get("DUCK_TMP", "C:/Users/agust/AppData/Local/Temp/claude/duck_tmp")
PRIMIGENIA = 100193
US = 0.1
MESES_TEST = [202104, 202105, 202106, 202108]
NBLOQUES = 4
os.makedirs(DATA_DIR, exist_ok=True); os.makedirs(TMP, exist_ok=True)
t0 = time.time()
def log(*a): print("[%s +%5.1f min]" % (time.strftime('%H:%M:%S'), (time.time()-t0)/60), *a, flush=True)

con = duckdb.connect(os.path.join(DATA_DIR, "comp02.duckdb"))
con.execute("SET threads=6; SET memory_limit='3500MB'; SET temp_directory='%s'; SET preserve_insertion_order=false" % TMP)
def existe(t): return con.execute("select count(*) from information_schema.tables where table_name='%s'" % t).fetchone()[0] > 0
def q(c): return '"%s"' % c

# ---- 1) crudo -> tabla (todo DOUBLE salvo las 2 claves) -------------------------------------
cols = [r[0] for r in con.execute("describe select * from read_csv('%s', sample_size=100000)" % CRUDO).fetchall()]
VARS = [c for c in cols if c not in ("numero_de_cliente", "foto_mes")]
assert len(VARS) == 152, len(VARS)
if not existe("crudo"):
    sel = ", ".join(["TRY_CAST(%s AS DOUBLE) AS %s" % (q(c), q(c)) for c in VARS])
    con.execute("""CREATE TABLE crudo AS SELECT numero_de_cliente::BIGINT AS numero_de_cliente,
        foto_mes::INTEGER AS foto_mes, %s FROM read_csv('%s', sample_size=100000)""" % (sel, CRUDO))
    log("crudo cargado:", con.execute("select count(*), count(distinct foto_mes) from crudo").fetchone())
    dup = con.execute("select count(*) from (select numero_de_cliente, foto_mes from crudo group by 1,2 having count(*)>1)").fetchone()[0]
    assert dup == 0, "hay mas de una fila por cliente y mes"

# ---- 2) clase_ternaria por calendario (identico a agregar_clase_ternaria del R) ------------------
if not existe("clase"):
    con.execute("""CREATE TABLE clase AS
    WITH p AS (SELECT numero_de_cliente, foto_mes, (foto_mes//100)*12 + foto_mes%100 AS per FROM crudo),
    w AS (SELECT *, LEAD(per,1) OVER (PARTITION BY numero_de_cliente ORDER BY per) AS n1,
                    LEAD(per,2) OVER (PARTITION BY numero_de_cliente ORDER BY per) AS n2,
                    (SELECT max(per) FROM p) AS pmax FROM p)
    SELECT numero_de_cliente, foto_mes,
      CASE WHEN per > pmax-2 THEN NULL
           WHEN n1 IS NULL OR n1 <> per+1 THEN 'BAJA+1'
           WHEN n2 = per+2 THEN 'CONTINUA'
           ELSE 'BAJA+2' END AS clase_ternaria
    FROM w""")
    # tiene1 = existe M+1 (n1 = per+1); tiene2 = existe M+2: si existe M+1, M+2 solo puede ser n2.
    # Si no existe M+1 es BAJA+1 sin importar M+2 -> identico al R.
    log("clase_ternaria:", con.execute("select clase_ternaria, count(*) from clase group by 1 order by 1").fetchall())

# ---- 3) DQ: flags por (foto_mes, variable) ----------------------------------------------------
if not existe("dqflag"):
    sel = ", ".join(["(count(*) = count(%s) AND bool_and(%s = 0)) AS %s" % (q(c), q(c), q("f_" + c)) for c in VARS])
    con.execute("CREATE TABLE dqflag AS SELECT foto_mes, %s FROM crudo GROUP BY foto_mes" % sel)
    nrot = con.execute("SELECT foto_mes, " + " + ".join(["%s::INT" % q("f_" + c) for c in VARS]) + " AS n FROM dqflag ORDER BY 1").fetchall()
    log("variables todo-0-sin-NA por mes:", [(m, n) for m, n in nrot if n > 0])

# ---- 4) FE por bloques: lag1, lag2, delta1, delta2 (shift de fila por cliente) -------------------
bloques = [VARS[i::NBLOQUES] for i in range(NBLOQUES)]   # intercalado para balancear
for b, vb in enumerate(bloques):
    f = os.path.join(DATA_DIR, "fe_block_%d.parquet" % b)
    if os.path.exists(f): continue
    dq = ", ".join(["CASE WHEN d.%s THEN NULL ELSE c.%s END AS %s" % (q("f_" + c), q(c), q(c)) for c in vb])
    fe = ", ".join(["LAG(%s,1) OVER w AS %s, LAG(%s,2) OVER w AS %s, %s - LAG(%s,1) OVER w AS %s, %s - LAG(%s,2) OVER w AS %s"
                    % (q(c), q(c + "_lag1"), q(c), q(c + "_lag2"), q(c), q(c), q(c + "_delta1"), q(c), q(c), q(c + "_delta2")) for c in vb])
    con.execute("""COPY (
        WITH x AS (SELECT c.numero_de_cliente, c.foto_mes, %s FROM crudo c JOIN dqflag d USING (foto_mes))
        SELECT numero_de_cliente, foto_mes, %s, %s
        FROM x WINDOW w AS (PARTITION BY numero_de_cliente ORDER BY foto_mes)
    ) TO '%s' (FORMAT parquet, COMPRESSION zstd, ROW_GROUP_SIZE 50000)""" % (dq, ", ".join([q(c) for c in vb]), fe, f))
    log("bloque %d: %d vars -> %s (%.2f GB)" % (b, len(vb), f, os.path.getsize(f) / 1e9))

# ---- 5) seleccion de filas: pool undersampleado (fijo) + meses de test --------------------------
# undersampling fijo desde la primigenia: todos los BAJA + 10% de CONTINUA (hash determinista)
con.execute("""CREATE OR REPLACE TABLE sel AS
    SELECT numero_de_cliente, foto_mes, clase_ternaria,
           CASE WHEN clase_ternaria IN ('BAJA+1','BAJA+2') THEN 1 ELSE 0 END AS clase01,
           (clase_ternaria IS NOT NULL) AND (clase_ternaria <> 'CONTINUA'
               OR (hash(numero_de_cliente * 1000003 + foto_mes + %d) %% 1000000) < %d) AS en_pool
    FROM clase""" % (PRIMIGENIA, int(US * 1000000)))
log("pool:", con.execute("select count(*), sum(clase01) from sel where en_pool").fetchone(),
    "| por clase:", con.execute("select clase_ternaria, count(*) from sel where en_pool group by 1 order by 1").fetchall())

# orden de columnas IDENTICO al R: campos = nro_cliente, foto_mes, vars, vars_lag1, vars_lag2, (delta1_k, delta2_k)...
campos = ["numero_de_cliente", "foto_mes"] + VARS + [c + "_lag1" for c in VARS] + [c + "_lag2" for c in VARS]
for c in VARS: campos += [c + "_delta1", c + "_delta2"]
assert len(campos) == 762
with open(os.path.join(DATA_DIR, "campos.txt"), "w") as fh: fh.write("\n".join(campos))

def extraer(nombre, where_sel, con_label):
    fcsv = os.path.join(DATA_DIR, nombre + ".csv"); fmeta = os.path.join(DATA_DIR, nombre + "_meta.csv")
    if os.path.exists(fcsv) and os.path.exists(fmeta): return
    # 1) cada bloque filtrado y ordenado por (cliente, mes) en una tabla propia (memoria acotada)
    for b in range(NBLOQUES):
        con.execute("DROP TABLE IF EXISTS x%d" % b)
        con.execute("""CREATE TABLE x%d AS SELECT p.* FROM read_parquet('%s') p
                       SEMI JOIN (SELECT numero_de_cliente, foto_mes FROM sel WHERE %s) s USING (numero_de_cliente, foto_mes)
                       ORDER BY numero_de_cliente, foto_mes""" % (b, os.path.join(DATA_DIR, "fe_block_%d.parquet" % b), where_sel))
    con.execute("DROP TABLE IF EXISTS x_lab")
    con.execute("""CREATE TABLE x_lab AS SELECT numero_de_cliente, foto_mes, clase_ternaria, clase01 FROM sel WHERE %s
                   ORDER BY numero_de_cliente, foto_mes""" % where_sel)
    # 2) union POR POSICION (todas ordenadas igual) + chequeo de claves
    pj = " ".join(["POSITIONAL JOIN x%d" % b for b in range(NBLOQUES)])
    malas = con.execute("""SELECT count(*) FROM x_lab %s WHERE %s""" % (pj, " OR ".join(
        ["x_lab.numero_de_cliente <> x%d.numero_de_cliente OR x_lab.foto_mes <> x%d.foto_mes" % (b, b) for b in range(NBLOQUES)]))).fetchone()[0]
    assert malas == 0, "claves desalineadas en el join posicional: %d" % malas
    lab = ", x_lab.clase01" if con_label else ""
    sel_cols = ", ".join(["x_lab.numero_de_cliente", "x_lab.foto_mes"] + [q(c) for c in campos[2:]])
    con.execute("COPY (SELECT %s%s FROM x_lab %s) TO '%s' (FORMAT csv, HEADER true)" % (sel_cols, lab, pj, fcsv))
    con.execute("COPY (SELECT numero_de_cliente, foto_mes, clase_ternaria FROM x_lab) TO '%s' (FORMAT csv, HEADER true)" % fmeta)
    n = con.execute("select count(*) from x_lab").fetchone()[0]
    log("%s: %d filas -> %s (%.2f GB)" % (nombre, n, fcsv, os.path.getsize(fcsv) / 1e9))

extraer("pool_train", "en_pool", True)
for m in MESES_TEST: extraer("test_%d" % m, "foto_mes = %d" % m, False)
log("DONE_MATERIALIZAR_FE")

#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_meses_todo.R  —  Competencia 02. Angulo "MESES DE ENTRENAMIENTO".
#  UN SOLO SCRIPT que prueba TODO lo encontrado en la exploracion. La UNICA perilla es que meses
#  entran al train: etiquetas (BAJA+1+BAJA+2), features, undersampling, semillas y config son
#  IDENTICOS al baseline en todas las estrategias. Detalle de cada hallazgo: hallazgos_completo_comp02.md
#
#  GRUPOS DE ESTRATEGIAS (cada hallazgo traducido a "que meses"):
#   ventanas  : expansiva, v6, v12, v18, v24                      historia completa vs ventanas recientes
#   desde     : desde_202003 (26 variables cambian su relacion con la baja en 202003; muere el cierre por mora),
#               desde_201906 (sin 2019-H1: sin historia de lags + transferencias_recibidas muerta),
#               desde_202010 (esquema digital nuevo: internet se invierte), desde_202101 (periodo de
#               campana de cierres + shocks de comision)
#   aspo      : sincovid, sin2020 (CONTROLES NEGATIVOS: sacan los primeros meses que se comportan como 2021),
#               drop_etiqueta_aspo (202001-02: su etiqueta cae en la cuarentena)
#   roturas   : drop_202006, drop_202006_lags (202006-08: la rotura se propaga por lag1/lag2)
#   campana   : drop_202103, drop_202105, drop_202103_202105 (etiquetas que miran may/jul 2021, campana
#               de cierres frenada), sin_etiquetas_atipicas (+ 202001-02 y 202005-06)
#   zombis    : drop_meses_zombi (202011-202102: sus inactivos CONTINUA los cierra el banco 3-4 meses
#               despues), sin_meses_fantasma (202006 prestamos fantasma, 202011 estado de tarjeta
#               fantasma, 202012 pagos fantasma)
#   combinadas: desde_202003_limpio (desde 202003 sin etiquetas atipicas),
#               desde_202003_estricto (ademas sin meses zombi ni lags de 202006)
#   controles : estacional, mismo_trim (CONTROLES NEGATIVOS: sin evidencia de estacionalidad)
#
#  FOLDS: gap1 = test 202106/202105/202104 (train hasta T-2). gap0 = test 202106 con train hasta 202105,
#  unico fold donde 202105 entra al train (donde drop_202105 hace algo). Se reporta aparte.
#  Se compara cada estrategia contra expansiva EN EL MISMO FOLD, y tambien sin el test 202105
#  (fold atipico: su etiqueta mira julio 2021, sin cierres de inactivos).
#
#  Uso (screening, config liviana 256/1500):
#     NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=5 \
#     nohup Rscript run_comp02_meses_todo.R > comp02_meses_todo.log 2>&1 & disown
#  Solo algunos grupos:  GRUPOS=desde,campana,combinadas
#  Confirmar ganadoras con la config del baseline (mismo script):
#     NUM_LEAVES=2048 NUM_ITER=4096 HESS=0.04692781 DMEYF_EXP=exp_comp02_todo_baseline ESTRATEGIAS=expansiva,desde_202003 ...
#  Tiempo: ~24 estrategias x 4 folds (las repetidas se reusan). Con NSEEDS=5 ~ la mitad que con 10.
#  OJO MEMORIA: ~28GB. No correr en paralelo con otra corrida en la misma VM.
# =====================================================================================
suppressMessages({ library(data.table); library(lightgbm) })
options(scipen = 999, width = 250)
set_env     <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) v else def }
set_env_int <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.integer(v) else as.integer(def) }
set_env_num <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.numeric(v) else as.numeric(def) }

PRM <- list()
PRM$primigenia <- 100193L
PRM$crudo      <- set_env("DMEYF_CRUDO", "competencia_02_crudo.csv")
PRM$salida     <- set_env("DMEYF_EXP",   "exp_comp02_meses_todo")
PRM$bucket     <- set_env("GCS_BUCKET",  "gs://agustin_lovrich_buckito2026")
PRM$nthread    <- set_env_int("NTHREAD", parallel::detectCores())
PRM$nseeds     <- set_env_int("NSEEDS", 10L)
PRM$us         <- set_env_num("US", 0.1)
PRM$folds      <- as.integer(strsplit(set_env("FOLDS", "202106,202105,202104"), ",")[[1]])
PRM$folds_gap0 <- suppressWarnings(as.integer(strsplit(set_env("FOLDS_GAP0", "202106"), ",")[[1]]))   # FOLDS_GAP0=no -> sin gap0
PRM$dq_excluir <- c("numero_de_cliente", "foto_mes", "clase_ternaria")
PRM$corte_fijo <- set_env_int("CORTE_FIJO", 10000L)

GRUPOS <- list(
  ventanas   = c("expansiva", "v6", "v12", "v18", "v24"),
  desde      = c("desde_202003", "desde_201906", "desde_202010", "desde_202101"),
  aspo       = c("sincovid", "sin2020", "drop_etiqueta_aspo"),
  roturas    = c("drop_202006", "drop_202006_lags"),
  campana    = c("drop_202103", "drop_202105", "drop_202103_202105", "sin_etiquetas_atipicas"),
  zombis     = c("drop_meses_zombi", "sin_meses_fantasma"),
  combinadas = c("desde_202003_limpio", "desde_202003_estricto"),
  controles  = c("estacional", "mismo_trim"))
grupos_sel <- strsplit(set_env("GRUPOS", paste(names(GRUPOS), collapse = ",")), ",")[[1]]
PRM$estrategias <- if (nzchar(Sys.getenv("ESTRATEGIAS"))) strsplit(Sys.getenv("ESTRATEGIAS"), ",")[[1]] else
                   unique(c("expansiva", unlist(GRUPOS[grupos_sel])))      # expansiva siempre (es la referencia)

# conjuntos de meses que salen de los hallazgos
M <- list(
  covid        = c(202003L, 202004L, 202005L, 202006L),
  etq_aspo     = c(202001L, 202002L),
  rot_lags     = c(202006L, 202007L, 202008L),
  etq_atipicas = c(202001L, 202002L, 202005L, 202006L, 202103L, 202105L),
  zombi        = c(202011L, 202012L, 202101L, 202102L),
  fantasma     = c(202006L, 202011L, 202012L))

GANA_B2 <- 1072500; GANA_NO <- -27500
PRM$fijos <- list(objective = "binary", metric = "auc", boosting = "gbdt",
  boost_from_average = TRUE, feature_pre_filter = FALSE, force_row_wise = TRUE,
  deterministic = TRUE, num_threads = PRM$nthread, verbosity = -100L,
  max_bin = 31L, min_data_in_leaf = 0L,
  feature_fraction = 0.50, feature_fraction_bynode = 0.20, learning_rate = 0.005)
HIP <- list(num_leaves = set_env_int("NUM_LEAVES", 256L),
            min_sum_hessian_in_leaf = set_env_num("HESS", 0.04692781),
            num_iterations = set_env_int("NUM_ITER", 1500L))

cat(sprintf("== comp02 MESES TODO == %d estrategias | nthread=%d | nseeds=%d | us=%.2f | corte_fijo=%d ==\n",
            length(PRM$estrategias), PRM$nthread, PRM$nseeds, PRM$us, PRM$corte_fijo))
cat("estrategias:", paste(PRM$estrategias, collapse = " "), "\n")
cat("folds gap1:", paste(PRM$folds, collapse = " "), "| folds gap0:", paste(PRM$folds_gap0, collapse = " "), "\n")
cat(sprintf("CONFIG FIJA: hojas %d | hess %.8f | arboles %d\n", HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations))
dir.create(PRM$salida, showWarnings = FALSE, recursive = TRUE)

primos_en_rango <- function(a, b){ x <- rep(TRUE, b); x[1] <- FALSE
  for (i in 2:floor(sqrt(b))) if (x[i]) x[seq(i*i, b, by = i)] <- FALSE
  p <- which(x); p[p >= a] }
set.seed(PRM$primigenia)
SEMILLAS <- sample(primos_en_rango(100000L, 1000000L), 50L)[seq_len(PRM$nseeds)]
cat("semillas:", paste(SEMILLAS, collapse = " "), "\n")

yyyymm_a_idx <- function(m) as.integer(m %/% 100L) * 12L + (m %% 100L)
mes_menos    <- function(m, k){ i <- yyyymm_a_idx(m) - k; y <- (i - 1L) %/% 12L; mm <- i - 12L*y; y*100L + mm }
trim_de      <- function(m) ((m %% 100L) - 1L) %/% 3L

# meses de train por estrategia, dado el mes de test T y el horizonte h (train <= T-h)
meses_de_estrategia <- function(e, T, meses_disp, h){
  base <- sort(meses_disp[meses_disp <= mes_menos(T, h)])
  d03  <- base[base >= 202003L]
  switch(e,
    expansiva              = base,
    v6 = tail(base, 6L), v12 = tail(base, 12L), v18 = tail(base, 18L), v24 = tail(base, 24L),
    desde_202003           = d03,
    desde_201906           = base[base >= 201906L],
    desde_202010           = base[base >= 202010L],
    desde_202101           = base[base >= 202101L],
    sincovid               = setdiff(base, M$covid),
    sin2020                = base[base %/% 100L != 2020L],
    drop_etiqueta_aspo     = setdiff(base, M$etq_aspo),
    drop_202006            = setdiff(base, 202006L),
    drop_202006_lags       = setdiff(base, M$rot_lags),
    drop_202103            = setdiff(base, 202103L),
    drop_202105            = setdiff(base, 202105L),
    drop_202103_202105     = setdiff(base, c(202103L, 202105L)),
    sin_etiquetas_atipicas = setdiff(base, M$etq_atipicas),
    drop_meses_zombi       = setdiff(base, M$zombi),
    sin_meses_fantasma     = setdiff(base, M$fantasma),
    desde_202003_limpio    = setdiff(d03, M$etq_atipicas),
    desde_202003_estricto  = setdiff(d03, c(M$etq_atipicas, M$zombi, M$rot_lags)),
    estacional             = base[base %% 100L == (T %% 100L)],
    mismo_trim             = base[trim_de(base) == trim_de(T)],
    stop("estrategia desconocida: ", e))
}

gan_max_envios <- function(prob, clase){ o <- order(-prob)
  g <- cumsum(ifelse(clase[o] == "BAJA+2", GANA_B2, GANA_NO)); k <- which.max(g); list(gan = g[k] / 1e6, envios = k) }
gan_a_corte <- function(prob, clase, k){ o <- order(-prob); k <- min(k, length(o))
  sum(ifelse(clase[o][seq_len(k)] == "BAJA+2", GANA_B2, GANA_NO)) / 1e6 }
auc_mw <- function(p, y){ rr <- frank(p, ties.method = "average"); n1 <- sum(y == 1L); n0 <- length(y) - n1
  (sum(rr[y == 1L]) - n1*(n1+1)/2) / (n1*n0) }

# =====================================================================================
#  1) LECTURA + clase_ternaria + DQ generalizada + FE (identico al baseline)
# =====================================================================================
if (!file.exists(PRM$crudo)) stop("no encuentro el crudo en: ", PRM$crudo)
ds <- fread(PRM$crudo, integer64 = "double")
cat("filas:", nrow(ds), "| columnas:", ncol(ds), "\n")
meses_disp <- sort(unique(ds$foto_mes))
if (!"clase_ternaria" %in% names(ds)) {
  ds[, .per := yyyymm_a_idx(foto_mes)]
  cm <- as.numeric(ds$numero_de_cliente) * 1e5 + ds$.per
  if (anyDuplicated(cm) > 0) stop("hay mas de una fila por cliente y mes")
  tiene1 <- (cm + 1) %in% cm; tiene2 <- (cm + 2) %in% cm; pmax_ <- max(ds$.per)
  ds[, clase_ternaria := NA_character_]
  obs <- ds$.per <= (pmax_ - 2L)
  ds[obs &  tiene1 &  tiene2, clase_ternaria := "CONTINUA"]
  ds[obs &  tiene1 & !tiene2, clase_ternaria := "BAJA+2"]
  ds[obs & !tiene1,           clase_ternaria := "BAJA+1"]
  ds[, .per := NULL]; rm(cm, tiene1, tiene2); gc()
}
ds[, clase01 := as.integer(clase_ternaria %in% c("BAJA+1", "BAJA+2"))]
vars_dq <- setdiff(names(ds), c(PRM$dq_excluir, "clase01"))
ds[, (vars_dq) := lapply(.SD, function(x){ if (!anyNA(x) && all(x == 0)) NA_real_ else x }), by = foto_mes, .SDcols = vars_dq]
setorder(ds, numero_de_cliente, foto_mes)
cols_l1 <- paste0(vars_dq, "_lag1"); cols_l2 <- paste0(vars_dq, "_lag2")
cols_d1 <- paste0(vars_dq, "_delta1"); cols_d2 <- paste0(vars_dq, "_delta2")
invisible(data.table::setalloccol(ds, ncol(ds) + 4L * length(vars_dq) + 16L))
ds[, (cols_l1) := shift(.SD, 1L, type = "lag"), by = numero_de_cliente, .SDcols = vars_dq]
ds[, (cols_l2) := shift(.SD, 2L, type = "lag"), by = numero_de_cliente, .SDcols = vars_dq]
for (k in seq_along(vars_dq)) {
  set(ds, j = cols_d1[k], value = ds[[vars_dq[k]]] - ds[[cols_l1[k]]])
  set(ds, j = cols_d2[k], value = ds[[vars_dq[k]]] - ds[[cols_l2[k]]])
  if (k %% 50L == 0L) invisible(gc(verbose = FALSE))
}
gc()
campos <- setdiff(names(ds), c("clase_ternaria", "clase01"))
cat("features para entrenar:", length(campos), "\n")

# =====================================================================================
#  2) WALK-FORWARD
# =====================================================================================
sel_undersample <- function(filas, seed){ set.seed(seed)
  es_pos <- ds$clase_ternaria[filas] %in% c("BAJA+1", "BAJA+2"); filas[es_pos | runif(length(filas)) <= PRM$us] }
entrena_predice <- function(meses_train, T){
  r_tr <- sel_undersample(which(ds$foto_mes %in% meses_train & !is.na(ds$clase_ternaria)), PRM$primigenia)
  r_te <- which(ds$foto_mes == T)
  dtr <- lgb.Dataset(as.matrix(ds[r_tr, ..campos]), label = ds$clase01[r_tr], free_raw_data = FALSE,
    params = list(max_bin = PRM$fijos$max_bin, min_data_in_leaf = 0L, feature_pre_filter = FALSE, verbosity = -100L))
  mat_te <- as.matrix(ds[r_te, ..campos]); cl_te <- ds$clase_ternaria[r_te]
  P <- matrix(0, length(r_te), length(SEMILLAS))
  gs_max <- gs_fijo <- numeric(length(SEMILLAS))                 # ganancia de cada semilla sola (para medir el ruido)
  for (j in seq_along(SEMILLAS)) {
    pr <- c(PRM$fijos, list(num_leaves = HIP$num_leaves, min_sum_hessian_in_leaf = HIP$min_sum_hessian_in_leaf, seed = SEMILLAS[j]))
    m <- lgb.train(params = pr, data = dtr, nrounds = HIP$num_iterations, verbose = -1L)
    P[, j] <- predict(m, mat_te); rm(m); invisible(gc(verbose = FALSE))
    gs_max[j]  <- gan_max_envios(P[, j], cl_te)$gan
    gs_fijo[j] <- gan_a_corte(P[, j], cl_te, PRM$corte_fijo)
  }
  prob <- rowMeans(P); g <- gan_max_envios(prob, cl_te)
  list(auc = auc_mw(prob, as.integer(cl_te == "BAJA+2")), gan = g$gan, envios = g$envios,
       gan_fijo = gan_a_corte(prob, cl_te, PRM$corte_fijo),
       sd_sem_max = sd(gs_max), sd_sem_fijo = sd(gs_fijo),
       n_train = length(r_tr), n_pos = sum(ds$clase01[r_tr]), n_b2 = sum(cl_te == "BAJA+2"))
}

FOLDS <- rbind(data.table(T = PRM$folds, h = 2L, tipo = "gap1"),
               data.table(T = PRM$folds_gap0[!is.na(PRM$folds_gap0)], h = 1L, tipo = "gap0"))
grupo_de <- function(e){ g <- names(GRUPOS)[sapply(GRUPOS, function(x) e %in% x)]; if (length(g)) g[1] else "otro" }
cache <- list()
res_wf <- rbindlist(lapply(PRM$estrategias, function(est){
  cat(sprintf("\n########## ESTRATEGIA: %s (%s) ##########\n", est, grupo_de(est)))
  rbindlist(lapply(seq_len(nrow(FOLDS)), function(i){
    T <- FOLDS$T[i]; h <- FOLDS$h[i]; tipo <- FOLDS$tipo[i]
    mtr <- meses_de_estrategia(est, T, meses_disp, h)
    if (length(mtr) == 0L) { cat(sprintf("-- %s | fold %d %s | SIN MESES\n", est, T, tipo)); return(NULL) }
    clave <- paste(T, paste(mtr, collapse = "-"))
    cat(sprintf("-- %s | fold test=%d (%s) | %d meses: %s --\n", est, T, tipo, length(mtr), paste(mtr, collapse = " ")))
    t0 <- Sys.time()
    if (is.null(cache[[clave]])) cache[[clave]] <<- entrena_predice(mtr, T) else cat("   (mismos meses que otra estrategia: reuso)\n")
    r <- cache[[clave]]
    cat(sprintf("   train %d (%d pos) | test %d B2 -> AUC %.5f | gan_max %.1f M (k=%d) | gan@%d %.1f M | %.1f min\n",
                r$n_train, r$n_pos, r$n_b2, r$auc, r$gan, r$envios, PRM$corte_fijo, r$gan_fijo,
                as.numeric(difftime(Sys.time(), t0, units = "mins"))))
    data.table(grupo = grupo_de(est), estrategia = est, test = T, tipo = tipo, meses_train = length(mtr),
               meses = paste(mtr, collapse = " "), auc = round(r$auc, 5), gan_max_M = round(r$gan, 1),
               envios = r$envios, gan_fijo_M = round(r$gan_fijo, 1), n_train = r$n_train, n_pos = r$n_pos,
               sd_semilla_max_M = round(r$sd_sem_max, 2), sd_semilla_fijo_M = round(r$sd_sem_fijo, 2))
  }))
}))

ref <- res_wf[estrategia == "expansiva", .(test, tipo, gmax_ref = gan_max_M, gfijo_ref = gan_fijo_M)]
res_wf <- merge(res_wf, ref, by = c("test", "tipo"), all.x = TRUE)
res_wf[, `:=`(dif_max_M = round(gan_max_M - gmax_ref, 1), dif_fijo_M = round(gan_fijo_M - gfijo_ref, 1))][, c("gmax_ref", "gfijo_ref") := NULL]
cat("\n=== RESULTADO POR FOLD ===\n"); print(res_wf[, !"meses"])

resumir <- function(x) x[, .(folds = .N, meses_medio = round(mean(meses_train)),
  gan_fijo_media_M = round(mean(gan_fijo_M), 1), dif_fijo_vs_exp_M = round(mean(dif_fijo_M), 1),
  folds_gana_a_exp = sum(dif_fijo_M > 0), gan_max_media_M = round(mean(gan_max_M), 1),
  dif_max_vs_exp_M = round(mean(dif_max_M), 1), auc_media = round(mean(auc), 5),
  envios_medio = round(mean(envios))), by = .(grupo, estrategia)][order(-dif_fijo_vs_exp_M)]
r1 <- resumir(res_wf[tipo == "gap1"]); r2 <- resumir(res_wf[tipo == "gap1" & test != 202105L])
cat(sprintf("\n=== RESUMEN folds gap1 (diferencia vs expansiva en el mismo fold, corte fijo=%d) ===\n", PRM$corte_fijo)); print(r1)
cat("\n=== RESUMEN folds gap1 SIN el test 202105 (fold atipico) ===\n"); print(r2)
# ruido medido en este dataset: dispersion entre semillas de expansiva en cada mes de validacion.
# sd_semilla = una semilla sola; ruido_prom = aprox. del promedio de NSEEDS semillas (sd / raiz(n));
# ruido_dif = aprox. de la diferencia entre dos estrategias (ruido_prom * raiz(2))
ruido <- res_wf[estrategia == "expansiva", .(test, tipo, sd_semilla_max_M, sd_semilla_fijo_M,
  ruido_prom_fijo_M = round(sd_semilla_fijo_M / sqrt(PRM$nseeds), 2),
  ruido_dif_fijo_M  = round(sd_semilla_fijo_M * sqrt(2 / PRM$nseeds), 2))]
cat("\n=== RUIDO ENTRE SEMILLAS (expansiva, por mes de validacion) ===\n"); print(ruido)
fwrite(ruido, file.path(PRM$salida, "todo_ruido_semillas.csv"))
fwrite(res_wf, file.path(PRM$salida, "todo_folds.csv"))
fwrite(r1, file.path(PRM$salida, "todo_resumen_gap1.csv")); fwrite(r2, file.path(PRM$salida, "todo_resumen_gap1_sin202105.csv"))
if (any(res_wf$tipo == "gap0")) {
  r0 <- resumir(res_wf[tipo == "gap0"])
  cat("\n=== RESUMEN fold gap0 (test 202106 con train hasta 202105: unico donde drop_202105 actua) ===\n"); print(r0)
  fwrite(r0, file.path(PRM$salida, "todo_resumen_gap0.csv"))
}
cat(sprintf("CONFIG FIJA usada: hojas %d | hess %.8f | arboles %d\n", HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations))
if (nzchar(PRM$bucket)) for (f in list.files(PRM$salida, pattern = "\\.csv$"))
  system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/meses_todo/%s >/dev/null 2>&1", file.path(PRM$salida, f), PRM$bucket, f))
cat("DONE_COMP02_MESES_TODO\n")

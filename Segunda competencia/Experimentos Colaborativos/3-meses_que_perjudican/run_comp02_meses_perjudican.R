#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_meses_perjudican.R  --  Competencia 02. Angulo: MESES QUE PERJUDICAN LA PREDICCION.
#  SCREENING con config liviana fija (256/1500). Lo UNICO que cambia entre experimentos es que
#  meses se sacan del train: etiquetas (BAJA+1+BAJA+2), DQ, FE, undersampling y semillas = baseline.
#  Hipotesis y evidencia de cada experimento: meses_que_perjudican_comp02.md
#
#  GRUPOS:
#   ref       : expansiva (toda la historia)
#   placebo   : sacar meses sanos, sin motivo. Miden cuanto cambia la ganancia por sacar meses.
#   cuarentena: drop_cuarentena (202002-03), drop_cuarentena3 (+202004), sincovid (control)
#   saldo0    : drop_saldo0 (201905, 201910), drop_saldo0_lags (+ los 2 meses siguientes a cada uno)
#   rotos     : drop_202006, drop_202006_lags, drop_202012
#   inicio    : drop_sin_historia (201901-02), desde_201908 (ademas transferencias muertas y sin app)
#   cambio    : desde_202004 (solo meses donde el prestamo ya protege), drop_2019
#   cierres   : drop_202103, drop_salida_mayo (202103-04), drop_202105 (solo actua en gap0), drop_zombi
#   limpieza  : limpieza_total (todos los meses con defecto de datos o etiqueta)
#   lomo      : drop_<mes>, uno por mes. NO corre por defecto: GRUPOS=lomo (o sumarlo a la lista)
#
#  LECTURA: una estrategia es candidata si le gana a expansiva en al menos 2 de los 3 meses de
#  validacion y su ventaja supera a los placebos y al ruido de semillas (ambos los imprime el script).
#  El test 202106 mira agosto 2021, cuando los clientes con prestamo vuelven a irse: mirar ese fold
#  por separado (tabla DIFERENCIA POR MES DE VALIDACION).
#
#  Uso:  NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=5 \
#        nohup Rscript run_comp02_meses_perjudican.R > comp02_perjudican.log 2>&1 & disown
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
PRM$salida     <- set_env("DMEYF_EXP",   "exp_comp02_perjudican")
PRM$bucket     <- set_env("GCS_BUCKET",  "gs://agustin_lovrich_buckito2026")
PRM$nthread    <- set_env_int("NTHREAD", parallel::detectCores())
PRM$nseeds     <- set_env_int("NSEEDS", 5L)
PRM$us         <- set_env_num("US", 0.1)
PRM$folds      <- as.integer(strsplit(set_env("FOLDS", "202106,202105,202104"), ",")[[1]])
PRM$folds_gap0 <- suppressWarnings(as.integer(strsplit(set_env("FOLDS_GAP0", "202106"), ",")[[1]]))   # FOLDS_GAP0=no -> sin gap0
PRM$dq_excluir <- c("numero_de_cliente", "foto_mes", "clase_ternaria")
PRM$envios_min <- set_env_int("ENVIOS_MIN", 9000L)
PRM$envios_max <- set_env_int("ENVIOS_MAX", 14000L)

GRUPOS <- list(
  ref        = c("expansiva"),
  placebo    = c("placebo2a", "placebo2b", "placebo2c", "placebo6a", "placebo6b", "placebo6c"),
  cuarentena = c("drop_cuarentena", "drop_cuarentena3", "sincovid"),
  saldo0     = c("drop_saldo0", "drop_saldo0_lags"),
  rotos      = c("drop_202006", "drop_202006_lags", "drop_202012"),
  inicio     = c("drop_sin_historia", "desde_201908"),
  cambio     = c("desde_202004", "drop_2019"),
  cierres    = c("drop_202103", "drop_salida_mayo", "drop_202105", "drop_zombi"),
  limpieza   = c("limpieza_total"))
MESES_LOMO <- c(201901:201912, 202001:202012, 202101:202105)
GRUPOS$lomo <- paste0("drop_", MESES_LOMO)
por_defecto <- setdiff(names(GRUPOS), "lomo")
grupos_sel <- strsplit(set_env("GRUPOS", paste(por_defecto, collapse = ",")), ",")[[1]]
PRM$estrategias <- if (nzchar(Sys.getenv("ESTRATEGIAS"))) strsplit(Sys.getenv("ESTRATEGIAS"), ",")[[1]] else
                   unique(c("expansiva", unlist(GRUPOS[grupos_sel])))      # expansiva siempre (es la referencia)

# conjuntos de meses que salen de la exploracion
M <- list(
  cuarentena  = c(202002L, 202003L),                                   # positivos a 0.69 y 0.57 de lo normal
  cuarentena3 = c(202002L, 202003L, 202004L),
  covid       = c(202003L, 202004L, 202005L, 202006L),                 # control: lo que se suele sacar
  saldo0      = c(201905L, 201910L),                                   # regla falsa mcuentas_saldo == 0
  saldo0_lags = c(201905L, 201906L, 201907L, 201910L, 201911L, 201912L),
  rot_lags    = c(202006L, 202007L, 202008L),
  sin_hist    = c(201901L, 201902L),
  mayo21      = c(202103L, 202104L),                                   # salida mayo 2021 = B2 de 202103 + B1 de 202104
  zombi       = c(202011L, 202012L, 202101L, 202102L),
  # placebos: solo meses que no aparecen en ningun experimento (201903-04, 201908-09, 202001, 202005, 202009-10)
  placebo2a   = c(201908L, 201909L), placebo2b = c(202009L, 202010L), placebo2c = c(201903L, 202005L),
  placebo6a   = c(201903L, 201904L, 201908L, 201909L, 202009L, 202010L),
  placebo6b   = c(201908L, 201909L, 202001L, 202005L, 202009L, 202010L),
  placebo6c   = c(201903L, 201904L, 202001L, 202005L, 202009L, 202010L))
M$limpieza <- unique(c(M$sin_hist, M$saldo0_lags, M$cuarentena, M$rot_lags, 202012L))

GANA_B2 <- 1072500; GANA_NO <- -27500
PRM$fijos <- list(objective = "binary", metric = "auc", boosting = "gbdt",
  boost_from_average = TRUE, feature_pre_filter = FALSE, force_row_wise = TRUE,
  deterministic = TRUE, num_threads = PRM$nthread, verbosity = -100L,
  max_bin = 31L, min_data_in_leaf = 0L,
  feature_fraction = 0.50, feature_fraction_bynode = 0.20, learning_rate = 0.005)
HIP <- list(num_leaves = set_env_int("NUM_LEAVES", 256L),
            min_sum_hessian_in_leaf = set_env_num("HESS", 0.04692781),
            num_iterations = set_env_int("NUM_ITER", 1500L))

cat(sprintf("== comp02 MESES QUE PERJUDICAN == %d estrategias | nthread=%d | nseeds=%d | us=%.2f | envios %d-%d ==\n",
            length(PRM$estrategias), PRM$nthread, PRM$nseeds, PRM$us, PRM$envios_min, PRM$envios_max))
cat("estrategias:", paste(PRM$estrategias, collapse = " "), "\n")
cat("folds gap1:", paste(PRM$folds, collapse = " "), "| folds gap0:", paste(PRM$folds_gap0, collapse = " "), "\n")
cat(sprintf("CONFIG FIJA: hojas %d | hess %.8f | arboles %d\n", HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations))
dir.create(PRM$salida, showWarnings = FALSE, recursive = TRUE)
PRM$log <- set_env("LOGFILE", "comp02_perjudican.log")               # el .log del nohup, para subirlo al bucket
subir <- function(f) if (nzchar(PRM$bucket) && file.exists(f))
  system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/perjudican/%s >/dev/null 2>&1", f, PRM$bucket, basename(f)))
fwrite(data.table(parametro = c("crudo", "nthread", "nseeds", "semillas", "us", "folds", "folds_gap0", "envios_min", "envios_max",
                                "num_leaves", "min_sum_hessian", "num_iterations", "learning_rate", "estrategias", "R", "lightgbm", "inicio"),
                  valor = c(PRM$crudo, PRM$nthread, PRM$nseeds, NA, PRM$us, paste(PRM$folds, collapse = " "),
                            paste(PRM$folds_gap0, collapse = " "), PRM$envios_min, PRM$envios_max, HIP$num_leaves,
                            HIP$min_sum_hessian_in_leaf, HIP$num_iterations, PRM$fijos$learning_rate,
                            paste(PRM$estrategias, collapse = " "), R.version.string,
                            as.character(packageVersion("lightgbm")), format(Sys.time()))),
       file.path(PRM$salida, "perjudican_parametros.csv"))

primos_en_rango <- function(a, b){ x <- rep(TRUE, b); x[1] <- FALSE
  for (i in 2:floor(sqrt(b))) if (x[i]) x[seq(i*i, b, by = i)] <- FALSE
  p <- which(x); p[p >= a] }
set.seed(PRM$primigenia)
SEMILLAS <- sample(primos_en_rango(100000L, 1000000L), 50L)[seq_len(PRM$nseeds)]
cat("semillas:", paste(SEMILLAS, collapse = " "), "\n")

yyyymm_a_idx <- function(m) as.integer(m %/% 100L) * 12L + (m %% 100L)
mes_menos    <- function(m, k){ i <- yyyymm_a_idx(m) - k; y <- (i - 1L) %/% 12L; mm <- i - 12L*y; y*100L + mm }

# meses de train por estrategia, dado el mes de test T y el horizonte h (train <= T-h)
meses_de_estrategia <- function(e, T, meses_disp, h){
  base <- sort(meses_disp[meses_disp <= mes_menos(T, h)])
  if (grepl("^drop_[0-9]{6}$", e) && !e %in% c("drop_202006", "drop_202012", "drop_202103", "drop_202105"))
    return(setdiff(base, as.integer(sub("drop_", "", e))))              # leave-one-month-out
  if (grepl("^placebo", e)) return(setdiff(base, M[[e]]))
  switch(e,
    expansiva         = base,
    drop_cuarentena   = setdiff(base, M$cuarentena),
    drop_cuarentena3  = setdiff(base, M$cuarentena3),
    sincovid          = setdiff(base, M$covid),
    drop_saldo0       = setdiff(base, M$saldo0),
    drop_saldo0_lags  = setdiff(base, M$saldo0_lags),
    drop_202006       = setdiff(base, 202006L),
    drop_202006_lags  = setdiff(base, M$rot_lags),
    drop_202012       = setdiff(base, 202012L),
    drop_sin_historia = setdiff(base, M$sin_hist),
    desde_201908      = base[base >= 201908L],
    desde_202004      = base[base >= 202004L],
    drop_2019         = base[base %/% 100L != 2019L],
    drop_202103       = setdiff(base, 202103L),
    drop_salida_mayo  = setdiff(base, M$mayo21),
    drop_202105       = setdiff(base, 202105L),
    drop_zombi        = setdiff(base, M$zombi),
    limpieza_total    = setdiff(base, M$limpieza),
    stop("estrategia desconocida: ", e))
}

gan_max_envios <- function(prob, clase){ o <- order(-prob)
  g <- cumsum(ifelse(clase[o] == "BAJA+2", GANA_B2, GANA_NO)); k <- which.max(g); list(gan = g[k] / 1e6, envios = k) }
gan_ventana <- function(prob, clase){ o <- order(-prob)      # ganancia media entre ENVIOS_MIN y ENVIOS_MAX envios
  g <- cumsum(ifelse(clase[o] == "BAJA+2", GANA_B2, GANA_NO)); hi <- min(PRM$envios_max, length(g))
  mean(g[PRM$envios_min:hi]) / 1e6 }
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
  gs_max <- gs_vent <- numeric(length(SEMILLAS))                 # ganancia de cada semilla sola (para medir el ruido)
  for (j in seq_along(SEMILLAS)) {
    pr <- c(PRM$fijos, list(num_leaves = HIP$num_leaves, min_sum_hessian_in_leaf = HIP$min_sum_hessian_in_leaf, seed = SEMILLAS[j]))
    m <- lgb.train(params = pr, data = dtr, nrounds = HIP$num_iterations, verbose = -1L)
    P[, j] <- predict(m, mat_te); rm(m); invisible(gc(verbose = FALSE))
    gs_max[j]  <- gan_max_envios(P[, j], cl_te)$gan
    gs_vent[j] <- gan_ventana(P[, j], cl_te)
  }
  prob <- rowMeans(P); g <- gan_max_envios(prob, cl_te)
  gg <- cumsum(ifelse(cl_te[order(-prob)] == "BAJA+2", GANA_B2, GANA_NO)) / 1e6   # curva de ganancia del semillerio
  cortes <- seq(5000L, 15000L, 1000L)
  list(auc = auc_mw(prob, as.integer(cl_te == "BAJA+2")), gan = g$gan, envios = g$envios,
       gan_vent = gan_ventana(prob, cl_te),
       sd_sem_max = sd(gs_max), sd_sem_vent = sd(gs_vent),
       curva = setNames(round(gg[pmin(cortes, length(gg))], 1), paste0("gan_", cortes / 1000, "k")),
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
    t0 <- Sys.time(); reuso <- !is.null(cache[[clave]])
    if (!reuso) cache[[clave]] <<- entrena_predice(mtr, T) else cat("   (mismos meses que otra estrategia: reuso)\n")
    r <- cache[[clave]]; mins <- round(as.numeric(difftime(Sys.time(), t0, units = "mins")), 1)
    cat(sprintf("   train %d (%d pos) | test %d B2 -> AUC %.5f | gan_max %.1f M (k=%d) | gan_vent %.1f M | %.1f min\n",
                r$n_train, r$n_pos, r$n_b2, r$auc, r$gan, r$envios, r$gan_vent, mins))
    fila <- data.table(grupo = grupo_de(est), estrategia = est, test = T, tipo = tipo, meses_train = length(mtr),
               meses = paste(mtr, collapse = " "), auc = round(r$auc, 5), gan_max_M = round(r$gan, 1),
               envios = r$envios, gan_vent_M = round(r$gan_vent, 1), n_train = r$n_train, n_pos = r$n_pos,
               sd_semilla_max_M = round(r$sd_sem_max, 2), sd_semilla_vent_M = round(r$sd_sem_vent, 2),
               minutos = mins, reuso = reuso, as.list(r$curva))
    # guardado parcial: si la corrida se corta, lo hecho queda en el bucket junto con el log
    fwrite(fila, file.path(PRM$salida, "perjudican_parcial.csv"), append = TRUE)
    subir(file.path(PRM$salida, "perjudican_parcial.csv")); subir(PRM$log)
    fila
  }))
}))

ref <- res_wf[estrategia == "expansiva", .(test, tipo, gmax_ref = gan_max_M, gvent_ref = gan_vent_M)]
res_wf <- merge(res_wf, ref, by = c("test", "tipo"), all.x = TRUE)
res_wf[, `:=`(dif_max_M = round(gan_max_M - gmax_ref, 1), dif_vent_M = round(gan_vent_M - gvent_ref, 1))][, c("gmax_ref", "gvent_ref") := NULL]
cat("\n=== RESULTADO POR FOLD ===\n"); print(res_wf[, !"meses"])
res_wf[, fold := paste0(test, "_", tipo)]
porfold <- dcast(res_wf, grupo + estrategia ~ fold, value.var = "dif_vent_M")
cat("\n=== DIFERENCIA POR MES DE VALIDACION contra expansiva (ganancia media en la ventana de envios, millones) ===\n"); print(porfold)
fwrite(porfold, file.path(PRM$salida, "perjudican_dif_por_fold.csv"))
pla <- res_wf[grupo == "placebo", .(placebo_media_M = round(mean(dif_vent_M), 1), placebo_max_M = max(dif_vent_M), placebo_min_M = min(dif_vent_M)), by = .(test, tipo)]
cat("\n=== PLACEBOS: cuanto cambia la ganancia por sacar meses sanos ===\n"); print(pla)
fwrite(pla, file.path(PRM$salida, "perjudican_placebos.csv"))

resumir <- function(x) x[, .(folds = .N, meses_medio = round(mean(meses_train)),
  gan_vent_media_M = round(mean(gan_vent_M), 1), dif_vent_vs_exp_M = round(mean(dif_vent_M), 1),
  folds_gana_a_exp = sum(dif_vent_M > 0), gan_max_media_M = round(mean(gan_max_M), 1),
  dif_max_vs_exp_M = round(mean(dif_max_M), 1), auc_media = round(mean(auc), 5),
  envios_medio = round(mean(envios))), by = .(grupo, estrategia)][order(-dif_vent_vs_exp_M)]
r1 <- resumir(res_wf[tipo == "gap1"]); r2 <- resumir(res_wf[tipo == "gap1" & test != 202105L])
cat(sprintf("\n=== RESUMEN folds gap1 (diferencia vs expansiva en el mismo fold, ganancia media %d-%d envios) ===\n", PRM$envios_min, PRM$envios_max)); print(r1)
cat("\n=== RESUMEN folds gap1 SIN el test 202105 (fold atipico) ===\n"); print(r2)
# ruido medido en este dataset: dispersion entre semillas de expansiva en cada mes de validacion.
# sd_semilla = una semilla sola; ruido_prom = aprox. del promedio de NSEEDS semillas (sd / raiz(n));
# ruido_dif = aprox. de la diferencia entre dos estrategias (ruido_prom * raiz(2))
ruido <- res_wf[estrategia == "expansiva", .(test, tipo, sd_semilla_max_M, sd_semilla_vent_M,
  ruido_prom_vent_M = round(sd_semilla_vent_M / sqrt(PRM$nseeds), 2),
  ruido_dif_vent_M  = round(sd_semilla_vent_M * sqrt(2 / PRM$nseeds), 2))]
cat("\n=== RUIDO ENTRE SEMILLAS (expansiva, por mes de validacion) ===\n"); print(ruido)
fwrite(ruido, file.path(PRM$salida, "perjudican_ruido_semillas.csv"))
fwrite(res_wf, file.path(PRM$salida, "perjudican_folds.csv"))
fwrite(r1, file.path(PRM$salida, "perjudican_resumen_gap1.csv")); fwrite(r2, file.path(PRM$salida, "perjudican_resumen_gap1_sin202105.csv"))
if (any(res_wf$tipo == "gap0")) {
  r0 <- resumir(res_wf[tipo == "gap0"])
  cat("\n=== RESUMEN fold gap0 (test 202106 con train hasta 202105: unico donde drop_202105 actua) ===\n"); print(r0)
  fwrite(r0, file.path(PRM$salida, "perjudican_resumen_gap0.csv"))
}
# veredicto por estrategia (folds gap1): le gana a expansiva, supera a los placebos y al ruido de semillas
pla_max <- res_wf[grupo == "placebo", .(placebo_max_M = max(dif_vent_M)), by = .(test, tipo)]
ver <- merge(merge(res_wf[tipo == "gap1" & !grupo %in% c("ref", "placebo")], pla_max, by = c("test", "tipo"), all.x = TRUE),
             ruido[, .(test, tipo, ruido_dif_vent_M)], by = c("test", "tipo"), all.x = TRUE)
ver <- ver[, .(folds = .N, folds_gana = sum(dif_vent_M > 0),
               folds_supera_placebo = sum(dif_vent_M > fifelse(is.na(placebo_max_M), -Inf, placebo_max_M)),
               folds_supera_ruido = sum(dif_vent_M > ruido_dif_vent_M),
               dif_media_M = round(mean(dif_vent_M), 1), dif_202106_M = dif_vent_M[test == 202106L][1]),
           by = .(grupo, estrategia)]
ver[, candidata := folds_gana >= 2 & folds_supera_placebo >= 2 & folds_supera_ruido >= 2]
setorder(ver, -candidata, -dif_media_M)
cat("\n=== VEREDICTO (folds gap1): candidata = le gana a expansiva, supera a los placebos y al ruido en >= 2 folds ===\n"); print(ver)
fwrite(ver, file.path(PRM$salida, "perjudican_veredicto.csv"))
# curva de ganancia (diferencia contra expansiva en cada corte de envios), para ver si la ventana cambia el ranking
cc <- grep("^gan_[0-9]+k$", names(res_wf), value = TRUE)
curv <- res_wf[, c("grupo", "estrategia", "test", "tipo", cc), with = FALSE]
cref <- curv[estrategia == "expansiva", c("test", "tipo", cc), with = FALSE]; setnames(cref, cc, paste0("ref_", cc))
curv <- merge(curv, cref, by = c("test", "tipo"))
for (k in cc) set(curv, j = paste0("dif_", k), value = round(curv[[k]] - curv[[paste0("ref_", k)]], 1))
curv <- curv[, c("grupo", "estrategia", "test", "tipo", paste0("dif_", cc)), with = FALSE]
fwrite(curv, file.path(PRM$salida, "perjudican_curvas_vs_expansiva.csv"))
cat(sprintf("\nCONFIG FIJA usada: hojas %d | hess %.8f | arboles %d | entrenamientos distintos: %d | minutos totales: %.0f\n",
            HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations, length(cache), sum(res_wf[reuso == FALSE, minutos])))
for (f in list.files(PRM$salida, pattern = "\\.csv$", full.names = TRUE)) subir(f)
cat("DONE_COMP02_PERJUDICAN\n")
subir(PRM$log)

#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_walkforward.R  —  Competencia 02. Angulo "MESES DE ENTRENAMIENTO".
#  Baseline comun (PDF) + validacion WALK-FORWARD (sin bot: se compara contra si mismo).
#
#  BASELINE (fijo para todos):
#    - DQ generalizada: por foto_mes, variable con TODO en 0 y SIN NA -> NA.
#    - FE: lags y delta-lags de orden 1 y 2 sobre el CRUDO (sin ranking), via shift por cliente.
#    - Features = todas menos clase_ternaria/clase01 (incluye numero_de_cliente y foto_mes) -> ~762.
#    - undersampling 0.1 (se quedan TODOS los BAJA; 10% de los CONTINUA).
#    - Fijos LGBM: min_data_in_leaf 0, feature_fraction 0.5, feature_fraction_bynode 0.2, lr 0.005, metric auc.
#    - BO (rangos: iter 64-4096, hojas 16-2048, hess 1e-6..0.1), 1 semilla, split 70/30. CORRE UNA VEZ (BO fija).
#    - Semillerio final: 10 semillas. Ganancia BAJA+2 +1.072.500 / otro -27.500.
#
#  WALK-FORWARD (segun la lamina):
#    - Para cada mes de test T: train termina en T-2, gap en T-1, test en T. 202108 = futuro real (no se usa).
#    - Folds por defecto: 202106, 202105, 202104.
#    - La ESTRATEGIA define que meses (<= T-2) entran al train (expansiva / ventana N / sin shocks).
#    - Por estrategia x fold se reporta: AUC, ganancia maxima, cantidad de envios (k del maximo).
#      Se agregan media y desvio entre folds -> comparacion robusta sin leaderboard.
#
#  Uso:  NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv ESTRATEGIA=expansiva \
#        Rscript run_comp02_walkforward.R > comp02_expansiva.log 2>&1
#  Requiere: data.table, lightgbm y (para la BO) DiceKriging + mlrMBO + smoof + lhs + ParamHelpers.
# =====================================================================================
suppressMessages({ library(data.table); library(lightgbm) })
options(scipen = 999)
set_env     <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) v else def }
set_env_int <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.integer(v) else as.integer(def) }
set_env_num <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.numeric(v) else as.numeric(def) }

# -------------------------------------------------------------------------------------
#  PARAMETROS
# -------------------------------------------------------------------------------------
PRM <- list()
PRM$primigenia <- 100193L
PRM$crudo      <- set_env("DMEYF_CRUDO", "competencia_02_crudo.csv")
PRM$salida     <- set_env("DMEYF_EXP",   "exp_comp02_wf")
PRM$bucket     <- set_env("GCS_BUCKET",  "gs://agustin_lovrich_buckito2026")
PRM$nthread    <- set_env_int("NTHREAD", parallel::detectCores())
PRM$nseeds     <- set_env_int("NSEEDS", 10L)              # semillerio por fold
PRM$us         <- set_env_num("US", 0.1)                  # undersampling de CONTINUA
PRM$estrategias <- strsplit(set_env("ESTRATEGIAS", "expansiva,v24,v12,v6,sincovid,sin2019,sinambos,estacional"), ",")[[1]]  # se barren todas en una corrida
PRM$folds      <- as.integer(strsplit(set_env("FOLDS", "202106,202105,202104"), ",")[[1]])  # meses de test T
PRM$mes_futuro <- 202108L                                 # futuro real: no se usa en folds
PRM$horizonte  <- 2L                                      # se predice a 2 meses: train termina en T-2
PRM$dq_excluir <- c("numero_de_cliente", "foto_mes", "clase_ternaria")

# tramos de quiebre estructural (Argentina)
PRM$covid  <- c(202003L, 202004L, 202005L, 202006L)
PRM$elec19 <- c(201908L, 201909L, 201910L, 201911L, 201912L, 202001L)   # PASO/cepo/eleccion/nuevo gobierno

GANA_B2 <- 1072500; GANA_NO <- -27500

# hiperparametros FIJOS de LightGBM (baseline)
PRM$fijos <- list(objective = "binary", metric = "auc", boosting = "gbdt",
  boost_from_average = TRUE, feature_pre_filter = FALSE, force_row_wise = TRUE,
  deterministic = TRUE, num_threads = PRM$nthread, verbosity = -100L,
  max_bin = 31L, min_data_in_leaf = 0L,
  feature_fraction = 0.50, feature_fraction_bynode = 0.20, learning_rate = 0.005)

# BO: rangos del baseline + split 70/30
PRM$bo <- list(activar = TRUE, diseno = 10L, iteraciones = 20L, tope_min = 120, training_pct = 0.70,
  iter_min = 64L, iter_max = 4096L, hojas_min = 16L, hojas_max = 2048L, hess_min = 1e-6, hess_max = 0.1,
  bo_train_hasta = 202104L, bo_valid = 202106L)   # la BO fija usa el baseline: train hasta 202104

cat(sprintf("== comp02 walk-forward == estrategias=%s | nthread=%d | nseeds=%d | us=%.2f ==\n",
            paste(PRM$estrategias, collapse="/"), PRM$nthread, PRM$nseeds, PRM$us))
cat("folds (test):", paste(PRM$folds, collapse=" "), "\n")
cat("R:", R.version.string, "| lightgbm", as.character(packageVersion("lightgbm")),
    "| data.table", as.character(packageVersion("data.table")), "\n")
dir.create(PRM$salida, showWarnings = FALSE, recursive = TRUE)

# -------------------------------------------------------------------------------------
#  SEMILLAS (metodo catedra, primigenia 100193)
# -------------------------------------------------------------------------------------
primos_en_rango <- function(a, b){ x <- rep(TRUE, b); x[1] <- FALSE
  for (i in 2:floor(sqrt(b))) if (x[i]) x[seq(i*i, b, by = i)] <- FALSE
  p <- which(x); p[p >= a] }
set.seed(PRM$primigenia)
semillas_pool <- sample(primos_en_rango(100000L, 1000000L), 50L)
SEMILLAS <- semillas_pool[seq_len(PRM$nseeds)]
cat("semillas:", paste(SEMILLAS, collapse = " "), "\n")

# -------------------------------------------------------------------------------------
#  utilidades de meses
# -------------------------------------------------------------------------------------
yyyymm_a_idx <- function(m) as.integer(m %/% 100L) * 12L + (m %% 100L)            # mes -> entero consecutivo
idx_a_yyyymm <- function(i) (i %/% 12L) * 100L + (i %% 12L) + ifelse(i %% 12L == 0L, -100L + 12L, 0L)
mes_menos    <- function(m, k){ i <- yyyymm_a_idx(m) - k; y <- (i - 1L) %/% 12L; mm <- i - 12L*y; y*100L + mm }

# meses de train para una estrategia, dado el mes de test T (todos <= T-horizonte)
meses_de_estrategia <- function(estrategia, T, meses_disp){
  tope <- mes_menos(T, PRM$horizonte)                 # train termina en T-2
  base <- sort(meses_disp[meses_disp <= tope])
  ultimos <- function(n) tail(base, n)
  switch(estrategia,
    expansiva = base,
    v36 = ultimos(36L), v24 = ultimos(24L), v18 = ultimos(18L), v12 = ultimos(12L), v6 = ultimos(6L),
    sincovid  = setdiff(base, PRM$covid),
    sin2019   = setdiff(base, PRM$elec19),
    sinambos  = setdiff(base, c(PRM$covid, PRM$elec19)),
    estacional = base[base %% 100L == (T %% 100L)],   # mismo mes calendario que el test (todos los anios)
    stop("estrategia desconocida: ", estrategia))
}

# ganancia acumulada maxima (ordenando por prob desc) + k del maximo
gan_max_envios <- function(prob, clase){
  o <- order(-prob)
  g <- cumsum(ifelse(clase[o] == "BAJA+2", GANA_B2, GANA_NO))
  k <- which.max(g)
  list(gan = g[k] / 1e6, envios = k)
}
auc_mw <- function(p, y){ rr <- frank(p, ties.method = "average")
  n1 <- sum(y == 1L); n0 <- length(y) - n1
  (sum(rr[y == 1L]) - n1*(n1+1)/2) / (n1*n0) }

# =====================================================================================
#  1) LECTURA + clase_ternaria + DQ generalizada + FE (una sola vez)
# =====================================================================================
if (!file.exists(PRM$crudo)) stop("no encuentro el crudo en: ", PRM$crudo)
cat("leyendo", PRM$crudo, "...\n"); ds <- fread(PRM$crudo, integer64 = "double")
cat("filas:", nrow(ds), "| columnas:", ncol(ds), "\n")
meses_disp <- sort(unique(ds$foto_mes))
cat("meses disponibles:", min(meses_disp), "...", max(meses_disp), "(", length(meses_disp), ")\n")

# clase_ternaria (codigo calendario)
if (!"clase_ternaria" %in% names(ds)) {
  ds[, .per := yyyymm_a_idx(foto_mes)]
  cm <- as.numeric(ds$numero_de_cliente) * 1e5 + ds$.per
  if (anyDuplicated(cm) > 0) stop("hay mas de una fila por cliente y mes")
  tiene1 <- (cm + 1) %in% cm
  tiene2 <- (cm + 2) %in% cm
  pmax_ <- max(ds$.per)
  ds[, clase_ternaria := NA_character_]
  obs <- ds$.per <= (pmax_ - 2L)
  ds[obs &  tiene1 &  tiene2, clase_ternaria := "CONTINUA"]
  ds[obs &  tiene1 & !tiene2, clase_ternaria := "BAJA+2"]
  ds[obs & !tiene1,           clase_ternaria := "BAJA+1"]
  ds[, .per := NULL]; rm(cm, tiene1, tiene2); gc()
}
ds[, clase01 := as.integer(clase_ternaria %in% c("BAJA+1", "BAJA+2"))]

# DQ generalizada: por mes, columna con todo en 0 y sin NA -> NA
vars_dq <- setdiff(names(ds), c(PRM$dq_excluir, "clase01"))
cat("DQ generalizada sobre", length(vars_dq), "variables...\n")
ds[, (vars_dq) := lapply(.SD, function(x){ if (!anyNA(x) && all(x == 0)) NA_real_ else x }),
   by = foto_mes, .SDcols = vars_dq]

# FE: lags y delta-lags de orden 1 y 2 sobre el crudo (shift por cliente) -- baseline
setorder(ds, numero_de_cliente, foto_mes)
cat("FE: lags/deltas orden 1 y 2 (shift por cliente)...\n")
cols_l1 <- paste0(vars_dq, "_lag1"); cols_l2 <- paste0(vars_dq, "_lag2")
cols_d1 <- paste0(vars_dq, "_delta1"); cols_d2 <- paste0(vars_dq, "_delta2")
invisible(data.table::setalloccol(ds, ncol(ds) + 4L * length(vars_dq) + 16L))   # pre-aloca para 608 columnas nuevas
ds[, (cols_l1) := shift(.SD, 1L, type = "lag"), by = numero_de_cliente, .SDcols = vars_dq]   # lag1 de todas, 1 pasada
ds[, (cols_l2) := shift(.SD, 2L, type = "lag"), by = numero_de_cliente, .SDcols = vars_dq]   # lag2 de todas, 1 pasada
for (k in seq_along(vars_dq)) {                                                              # deltas: resta vectorizada
  set(ds, j = cols_d1[k], value = ds[[vars_dq[k]]] - ds[[cols_l1[k]]])
  set(ds, j = cols_d2[k], value = ds[[vars_dq[k]]] - ds[[cols_l2[k]]])
  if (k %% 50L == 0L) invisible(gc(verbose = FALSE))
}
gc()
campos <- setdiff(names(ds), c("clase_ternaria", "clase01"))   # features (incluye numero_de_cliente, foto_mes)
cat("features para entrenar:", length(campos), "\n")

# =====================================================================================
#  2) BO FIJA (baseline: train hasta 202104 undersampleado, split 70/30, AUC) -> bo_mejor_config.csv
# =====================================================================================
f_cfg <- file.path(PRM$salida, "bo_mejor_config.csv")
sel_undersample <- function(filas, seed){
  set.seed(seed)
  es_pos <- ds$clase_ternaria[filas] %in% c("BAJA+1", "BAJA+2")
  az <- runif(length(filas))
  filas[es_pos | az <= PRM$us]
}
if (!file.exists(f_cfg)) {
  if (!PRM$bo$activar) stop("no hay bo_mejor_config.csv y la BO esta desactivada")
  ok <- tryCatch({
    for (pk in c("DiceKriging","mlrMBO","smoof","lhs","ParamHelpers"))
      if (!requireNamespace(pk, quietly = TRUE)) install.packages(pk, repos = "https://cloud.r-project.org")
    suppressMessages({ library(DiceKriging); library(mlrMBO); library(smoof) })
    r_bo <- which(ds$foto_mes <= PRM$bo$bo_train_hasta & !is.na(ds$clase_ternaria))
    r_bo <- sel_undersample(r_bo, PRM$primigenia)
    set.seed(PRM$primigenia); corte_tr <- runif(length(r_bo)) <= PRM$bo$training_pct
    r_tr <- r_bo[corte_tr]; r_va <- r_bo[!corte_tr]
    cat(sprintf("BO: train %d (%d pos) / valida %d (split %.0f%%) | undersample %.2f\n",
                length(r_tr), sum(ds$clase01[r_tr]), length(r_va), 100*PRM$bo$training_pct, PRM$us))
    mat_tr <- as.matrix(ds[r_tr, ..campos]); y_tr <- ds$clase01[r_tr]
    mat_va <- as.matrix(ds[r_va, ..campos]); y_va <- ds$clase01[r_va]
    dbo <- lgb.Dataset(mat_tr, label = y_tr, free_raw_data = FALSE,
      params = list(max_bin = PRM$fijos$max_bin, min_data_in_leaf = 0L, feature_pre_filter = FALSE, verbosity = -100L))
    t_bo <- Sys.time(); it <- 0L
    objetivo <- function(x){
      it <<- it + 1L
      pr <- c(PRM$fijos, list(num_leaves = as.integer(x$num_leaves),
        min_sum_hessian_in_leaf = as.numeric(x$min_sum_hessian_in_leaf), seed = SEMILLAS[1]))
      m <- lgb.train(params = pr, data = dbo, nrounds = as.integer(x$num_iterations), verbose = -1L)
      a <- auc_mw(predict(m, mat_va), y_va)
      cat(sprintf("[BO %d] hojas %d | hess %.6f | arb %d -> AUC %.5f\n",
                  it, as.integer(x$num_leaves), as.numeric(x$min_sum_hessian_in_leaf), as.integer(x$num_iterations), a))
      rm(m); invisible(gc(verbose = FALSE)); a
    }
    espacio <- makeParamSet(
      makeIntegerParam("num_iterations",          lower = PRM$bo$iter_min, upper = PRM$bo$iter_max),
      makeIntegerParam("num_leaves",              lower = PRM$bo$hojas_min, upper = PRM$bo$hojas_max),
      makeNumericParam("min_sum_hessian_in_leaf", lower = PRM$bo$hess_min,  upper = PRM$bo$hess_max))
    fun  <- makeSingleObjectiveFunction(fn = objetivo, par.set = espacio, minimize = FALSE,
                                        noisy = TRUE, has.simple.signature = FALSE)
    ctrl <- setMBOControlTermination(setMBOControlInfill(makeMBOControl(), crit = makeMBOInfillCritEI()),
                                     iters = PRM$bo$iteraciones, time.budget = PRM$bo$tope_min * 60)
    surr <- makeLearner("regr.km", predict.type = "se", covtype = "matern3_2", control = list(trace = FALSE))
    set.seed(SEMILLAS[1]); dis <- ParamHelpers::generateDesign(n = PRM$bo$diseno, par.set = espacio, fun = lhs::maximinLHS)
    cat("inicio BO:", format(Sys.time(), "%X"), "| tope", PRM$bo$tope_min, "min\n")
    set.seed(SEMILLAS[1]); res <- mbo(fun = fun, design = dis, learner = surr, control = ctrl)
    fwrite(data.table(fuente = "BO_AUC", num_leaves = as.integer(res$x$num_leaves),
      min_sum_hessian_in_leaf = as.numeric(res$x$min_sum_hessian_in_leaf),
      num_iterations = as.integer(res$x$num_iterations), auc = res$y), f_cfg)
    cat("BO lista en", round(as.numeric(difftime(Sys.time(), t_bo, units="mins")),1), "min | AUC", round(res$y,5), "\n")
    rm(dbo, mat_tr, mat_va); gc(); TRUE
  }, error = function(e){ cat("*** la BO fallo:", conditionMessage(e), "***\n"); FALSE })
  if (!ok) stop("la BO fija fallo; no sigo")
} else cat("bo_mejor_config.csv ya existe: no repito la BO (fija)\n")

cfg <- fread(f_cfg)
HIP <- list(num_leaves = as.integer(cfg$num_leaves[1]),
            min_sum_hessian_in_leaf = as.numeric(cfg$min_sum_hessian_in_leaf[1]),
            num_iterations = as.integer(cfg$num_iterations[1]))
cat(sprintf("hiperparametros [%s]: hojas %d | hess %.8f | arboles %d\n",
            cfg$fuente[1], HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations))

# =====================================================================================
#  3) WALK-FORWARD: por cada fold (mes de test T) entrena la estrategia y mide en T
# =====================================================================================
entrena_predice <- function(meses_train, T){
  r_tr <- which(ds$foto_mes %in% meses_train & !is.na(ds$clase_ternaria))
  r_tr <- sel_undersample(r_tr, PRM$primigenia)
  r_te <- which(ds$foto_mes == T)
  mat_tr <- as.matrix(ds[r_tr, ..campos]); y_tr <- ds$clase01[r_tr]
  mat_te <- as.matrix(ds[r_te, ..campos]); y_te <- ds$clase01[r_te]; cl_te <- ds$clase_ternaria[r_te]
  dtr <- lgb.Dataset(mat_tr, label = y_tr, free_raw_data = FALSE,
    params = list(max_bin = PRM$fijos$max_bin, min_data_in_leaf = 0L, feature_pre_filter = FALSE, verbosity = -100L))
  P <- matrix(0, length(r_te), length(SEMILLAS))
  for (j in seq_along(SEMILLAS)) {
    pr <- c(PRM$fijos, list(num_leaves = HIP$num_leaves, min_sum_hessian_in_leaf = HIP$min_sum_hessian_in_leaf, seed = SEMILLAS[j]))
    m <- lgb.train(params = pr, data = dtr, nrounds = HIP$num_iterations, verbose = -1L)
    P[, j] <- predict(m, mat_te); rm(m); invisible(gc(verbose = FALSE))
  }
  prob <- rowMeans(P)
  g <- gan_max_envios(prob, cl_te)
  list(auc = auc_mw(prob, y_te), gan = g$gan, envios = g$envios,
       n_train = length(r_tr), n_pos = sum(y_tr), n_test = length(r_te), n_b2 = sum(cl_te == "BAJA+2"))
}

cat(sprintf("\n=== WALK-FORWARD | %d estrategias | %d folds | semillerio %d ===\n",
            length(PRM$estrategias), length(PRM$folds), PRM$nseeds))
res_wf <- rbindlist(lapply(PRM$estrategias, function(est){
  cat(sprintf("\n########## ESTRATEGIA: %s ##########\n", est))
  rbindlist(lapply(PRM$folds, function(T){
    mtr <- meses_de_estrategia(est, T, meses_disp)
    cat(sprintf("-- %s | fold test=%d | train=%d..%d (%d meses) --\n", est, T, min(mtr), max(mtr), length(mtr)))
    t0 <- Sys.time()
    r <- entrena_predice(mtr, T)
    cat(sprintf("   train %d filas (%d pos) | test %d (%d BAJA+2) -> AUC %.5f | gan_max %.1f M | envios %d | %.1f min\n",
                r$n_train, r$n_pos, r$n_test, r$n_b2, r$auc, r$gan, r$envios,
                as.numeric(difftime(Sys.time(), t0, units="mins"))))
    data.table(estrategia = est, test = T, meses_train = length(mtr),
               min_train = min(mtr), max_train = max(mtr),
               auc = round(r$auc, 5), gan_max_M = round(r$gan, 1), envios = r$envios,
               n_train = r$n_train, n_pos = r$n_pos)
  }))
}))

cat("\n=== RESULTADO POR FOLD ===\n"); print(res_wf)
resumen <- res_wf[, .(folds = .N,
  gan_media_M = round(mean(gan_max_M), 1), gan_desvio_M = round(sd(gan_max_M), 1),
  auc_media = round(mean(auc), 5), envios_medio = round(mean(envios))), by = estrategia]
setorder(resumen, -gan_media_M)
cat("\n=== RESUMEN (media/desvio entre folds, ordenado por ganancia media) ===\n"); print(resumen)
cat(sprintf("hiperparametros usados [BO fija]: hojas %d | hess %.8f | arboles %d\n",
            HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations))

fwrite(res_wf,  file.path(PRM$salida, "wf_folds.csv"))
fwrite(resumen, file.path(PRM$salida, "wf_resumen.csv"))
cat("resultados escritos en", PRM$salida, "\n")
if (nzchar(PRM$bucket)) {
  for (f in c("wf_folds.csv", "wf_resumen.csv", "bo_mejor_config.csv"))
    system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/wf/%s >/dev/null 2>&1", file.path(PRM$salida, f), PRM$bucket, f))
}
cat("DONE_COMP02_WF\n")

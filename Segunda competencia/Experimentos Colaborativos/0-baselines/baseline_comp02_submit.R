#!/usr/bin/env Rscript
# =====================================================================================
#  baseline_comp02_submit.R  —  BASELINE de comp02 para el SUBMIT (202108).
#  SOLO el baseline: toda la historia (expansiva). Sin estrategias ni walk-forward de 24.
#
#  Diferencia clave con walkforward.R: la BO valida en el 30% LIMPIO (como la catedra),
#  no sobre datos undersampleados -> config moderado y confiable (no el borde 2048/4096).
#
#  Pasos:
#    1) pipeline baseline (clase_ternaria, DQ, FE 762, undersampling 0.1)
#    2) BO estilo catedra: particion 70/30 estratificada; undersampling SOLO en el 70%;
#       valida AUC en el 30% LIMPIO (todos los CONTINUA). 12 init + 10 iter = 22 evals.
#    3) estimacion del corte (sin leak): entrena el config en <=202104, predice 202106
#       (limpio, etiquetado) -> envios optimos y ganancia esperada.
#    4) produccion: semillerio de 10 (re-sorteando el undersampling por semilla, como la
#       catedra), entrena en toda la historia <=202106, predice 202108 -> submit.
#
#  Uso:
#    NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv \
#    nohup Rscript baseline_comp02_submit.R > baseline_submit.log 2>&1 & disown
#  Requiere: data.table, lightgbm y (BO) DiceKriging + mlrMBO + smoof + lhs + ParamHelpers.
# =====================================================================================
suppressMessages({ library(data.table); library(lightgbm) })
options(scipen = 999)
set_env     <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) v else def }
set_env_int <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.integer(v) else as.integer(def) }
set_env_num <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.numeric(v) else as.numeric(def) }

PRM <- list()
PRM$primigenia  <- 100193L
PRM$crudo       <- set_env("DMEYF_CRUDO", "competencia_02_crudo.csv")
PRM$salida      <- set_env("DMEYF_EXP",   "exp_comp02_baseline_submit")
PRM$bucket      <- set_env("GCS_BUCKET",  "gs://agustin_lovrich_buckito2026")
PRM$nthread     <- set_env_int("NTHREAD", parallel::detectCores())
PRM$nseeds      <- set_env_int("NSEEDS", 10L)        # semillerio de produccion (catedra: 10)
PRM$nseeds_cut  <- set_env_int("NSEEDS_CUT", 5L)     # semillas para estimar el corte (mas barato)
PRM$us          <- set_env_num("US", 0.1)
PRM$training_pct<- set_env_num("TRAINING_PCT", 0.70) # 70/30 estilo catedra
PRM$future      <- set_env_int("FUTURE", 202108L)    # mes a predecir (submit)
PRM$val_test    <- set_env_int("VAL_TEST", 202106L)  # mes etiquetado para estimar el corte
PRM$train_desde <- set_env_int("TRAIN_DESDE", 0L)    # 0 = toda la historia (expansiva)
PRM$dq_excluir  <- c("numero_de_cliente", "foto_mes", "clase_ternaria")
PRM$cortes_rep  <- seq(9000L, 15000L, by = 500L)     # cortes de referencia a reportar
# BO (estilo catedra): 12 diseno + 10 iteraciones = 22 evaluaciones
PRM$bo <- list(diseno = 12L, iteraciones = 10L, tope_min = set_env_int("BO_TOPE_MIN", 240L),
  iter_min = 64L, iter_max = 4096L, hojas_min = 16L, hojas_max = 2048L, hess_min = 1e-6, hess_max = 0.1)

GANA_B2 <- 1072500; GANA_NO <- -27500
PRM$fijos <- list(objective = "binary", metric = "auc", boosting = "gbdt",
  boost_from_average = TRUE, feature_pre_filter = FALSE, force_row_wise = TRUE,
  deterministic = TRUE, num_threads = PRM$nthread, verbosity = -100L,
  max_bin = 31L, min_data_in_leaf = 0L,
  feature_fraction = 0.50, feature_fraction_bynode = 0.20, learning_rate = 0.005)

cat(sprintf("== baseline comp02 SUBMIT == future=%d | nthread=%d | nseeds=%d | us=%.2f ==\n",
            PRM$future, PRM$nthread, PRM$nseeds, PRM$us))
dir.create(PRM$salida, showWarnings = FALSE, recursive = TRUE)

primos_en_rango <- function(a, b){ x <- rep(TRUE, b); x[1] <- FALSE
  for (i in 2:floor(sqrt(b))) if (x[i]) x[seq(i*i, b, by = i)] <- FALSE
  p <- which(x); p[p >= a] }
set.seed(PRM$primigenia)
SEMILLAS <- sample(primos_en_rango(100000L, 1000000L), 50L)[seq_len(PRM$nseeds)]
cat("semillas:", paste(SEMILLAS, collapse = " "), "\n")

yyyymm_a_idx <- function(m) as.integer(m %/% 100L) * 12L + (m %% 100L)
mes_menos    <- function(m, k){ i <- yyyymm_a_idx(m) - k; y <- (i - 1L) %/% 12L; mm <- i - 12L*y; y*100L + mm }
gan_max_envios <- function(prob, clase){ o <- order(-prob)
  g <- cumsum(ifelse(clase[o] == "BAJA+2", GANA_B2, GANA_NO)); k <- which.max(g); list(gan = g[k] / 1e6, envios = k) }
auc_mw <- function(p, y){ rr <- frank(p, ties.method = "average"); n1 <- sum(y == 1L); n0 <- length(y) - n1
  (sum(rr[y == 1L]) - n1*(n1+1)/2) / (n1*n0) }

# =====================================================================================
#  1) PIPELINE BASELINE (identico al comun: clase_ternaria, DQ, FE 762)
# =====================================================================================
if (!file.exists(PRM$crudo)) stop("no encuentro el crudo en: ", PRM$crudo)
ds <- fread(PRM$crudo, integer64 = "double")
cat("filas:", nrow(ds), "| columnas:", ncol(ds), "\n")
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

# meses etiquetados (<=202106). Produccion = toda la historia (expansiva).
meses_lab   <- sort(unique(ds$foto_mes[!is.na(ds$clase_ternaria)]))
meses_train <- meses_lab[meses_lab >= PRM$train_desde]
meses_bo    <- meses_train                              # BO estilo catedra: misma historia, holdout 70/30 in-sample
meses_cut   <- meses_lab[meses_lab <= mes_menos(PRM$val_test, 2L)]   # <=202104: estima el corte sin tocar 202106
cat("train produccion:", min(meses_train), "..", max(meses_train), "(", length(meses_train), "meses) | future:", PRM$future, "\n")

# =====================================================================================
#  2) BO ESTILO CATEDRA: 70/30 estratificada, undersample SOLO el 70%, valida 30% LIMPIO
# =====================================================================================
f_cfg <- file.path(PRM$salida, "bo_config_submit.csv")
if (!file.exists(f_cfg)) {
  for (pk in c("DiceKriging","mlrMBO","smoof","lhs","ParamHelpers"))
    if (!requireNamespace(pk, quietly = TRUE)) install.packages(pk, repos = "https://cloud.r-project.org")
  suppressMessages({ library(DiceKriging); library(mlrMBO); library(smoof) })

  r_all <- which(ds$foto_mes %in% meses_bo & !is.na(ds$clase_ternaria))
  # particion 70/30 ESTRATIFICADA por clase_ternaria (fold 1 = train, fold 2 = validacion limpia)
  set.seed(PRM$primigenia)
  fold <- integer(length(r_all))
  for (cl in unique(ds$clase_ternaria[r_all])) {
    idx <- which(ds$clase_ternaria[r_all] == cl)
    fold[idx] <- ifelse(runif(length(idx)) <= PRM$training_pct, 1L, 2L)
  }
  # undersampling SOLO en el fold 1 (train): todos los BAJA + 10% de CONTINUA
  set.seed(PRM$primigenia)
  es_pos <- ds$clase_ternaria[r_all] %in% c("BAJA+1","BAJA+2")
  keep_tr <- fold == 1L & (es_pos | runif(length(r_all)) <= PRM$us)
  r_tr <- r_all[keep_tr]
  r_va <- r_all[fold == 2L]                              # 30% LIMPIO (sin undersampling)
  cat(sprintf("BO: train %d (%d pos, undersampleado) | valida %d (30%% LIMPIO)\n",
              length(r_tr), sum(ds$clase01[r_tr]), length(r_va)))
  mat_va <- as.matrix(ds[r_va, ..campos]); y_va <- ds$clase01[r_va]
  dbo <- lgb.Dataset(as.matrix(ds[r_tr, ..campos]), label = ds$clase01[r_tr], free_raw_data = FALSE,
    params = list(max_bin = PRM$fijos$max_bin, min_data_in_leaf = 0L, feature_pre_filter = FALSE, verbosity = -100L))

  it <- 0L
  objetivo <- function(x){
    it <<- it + 1L
    pr <- c(PRM$fijos, list(num_leaves = as.integer(x$num_leaves),
      min_sum_hessian_in_leaf = as.numeric(x$min_sum_hessian_in_leaf), seed = SEMILLAS[1]))
    m <- lgb.train(params = pr, data = dbo, nrounds = as.integer(x$num_iterations), verbose = -1L)
    a <- auc_mw(predict(m, mat_va), y_va)               # AUC en el 30% LIMPIO
    cat(sprintf("[BO %d] hojas %d | hess %.6f | arb %d -> AUC_limpio %.5f\n",
                it, as.integer(x$num_leaves), as.numeric(x$min_sum_hessian_in_leaf), as.integer(x$num_iterations), a))
    rm(m); invisible(gc(verbose = FALSE)); a
  }
  espacio <- ParamHelpers::makeParamSet(
    ParamHelpers::makeIntegerParam("num_iterations",          lower = PRM$bo$iter_min,  upper = PRM$bo$iter_max),
    ParamHelpers::makeIntegerParam("num_leaves",              lower = PRM$bo$hojas_min, upper = PRM$bo$hojas_max),
    ParamHelpers::makeNumericParam("min_sum_hessian_in_leaf", lower = PRM$bo$hess_min,  upper = PRM$bo$hess_max))
  fun  <- smoof::makeSingleObjectiveFunction(fn = objetivo, par.set = espacio, minimize = FALSE,
                                             noisy = TRUE, has.simple.signature = FALSE)
  ctrl <- mlrMBO::setMBOControlTermination(
            mlrMBO::setMBOControlInfill(mlrMBO::makeMBOControl(), crit = mlrMBO::makeMBOInfillCritEI()),
            iters = PRM$bo$iteraciones, time.budget = PRM$bo$tope_min * 60)
  surr <- mlr::makeLearner("regr.km", predict.type = "se", covtype = "matern3_2", control = list(trace = FALSE))
  set.seed(SEMILLAS[1]); dis <- ParamHelpers::generateDesign(n = PRM$bo$diseno, par.set = espacio, fun = lhs::maximinLHS)
  cat("inicio BO:", format(Sys.time(), "%X"), "| diseno", PRM$bo$diseno, "+ iters", PRM$bo$iteraciones, "\n")
  set.seed(SEMILLAS[1]); res <- mlrMBO::mbo(fun = fun, design = dis, learner = surr, control = ctrl)
  fwrite(data.table(fuente = "BO_AUC_limpio", num_leaves = as.integer(res$x$num_leaves),
    min_sum_hessian_in_leaf = as.numeric(res$x$min_sum_hessian_in_leaf),
    num_iterations = as.integer(res$x$num_iterations), auc_validacion = res$y), f_cfg)
  rm(dbo, mat_va); gc()
} else cat("bo_config_submit.csv ya existe: no repito la BO\n")

cfg <- fread(f_cfg)
HIP <- list(num_leaves = as.integer(cfg$num_leaves[1]),
            min_sum_hessian_in_leaf = as.numeric(cfg$min_sum_hessian_in_leaf[1]),
            num_iterations = as.integer(cfg$num_iterations[1]))
cat(sprintf("CONFIG elegido [%s]: hojas %d | hess %.8f | arboles %d | AUC_val %.5f\n",
            cfg$fuente[1], HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations, cfg$auc_validacion[1]))

# entrena un semillerio sobre `meses_tr` (re-sorteando el undersampling por semilla) y predice `mes_pred`
entrena_semillerio <- function(meses_tr, mes_pred, semillas){
  r_te <- which(ds$foto_mes == mes_pred)
  mat_te <- as.matrix(ds[r_te, ..campos])
  P <- matrix(0, length(r_te), length(semillas))
  for (j in seq_along(semillas)) {
    set.seed(semillas[j])                                # <-- re-sorteo del undersampling por semilla (como produccion catedra)
    r <- which(ds$foto_mes %in% meses_tr & !is.na(ds$clase_ternaria))
    es_pos <- ds$clase_ternaria[r] %in% c("BAJA+1","BAJA+2")
    r_tr <- r[es_pos | runif(length(r)) <= PRM$us]
    dtr <- lgb.Dataset(as.matrix(ds[r_tr, ..campos]), label = ds$clase01[r_tr], free_raw_data = FALSE,
      params = list(max_bin = PRM$fijos$max_bin, min_data_in_leaf = 0L, feature_pre_filter = FALSE, verbosity = -100L))
    pr <- c(PRM$fijos, list(num_leaves = HIP$num_leaves, min_sum_hessian_in_leaf = HIP$min_sum_hessian_in_leaf, seed = semillas[j]))
    m <- lgb.train(params = pr, data = dtr, nrounds = HIP$num_iterations, verbose = -1L)
    P[, j] <- predict(m, mat_te); rm(m, dtr); invisible(gc(verbose = FALSE))
    cat(sprintf("   semilla %d/%d (%d) lista\n", j, length(semillas), semillas[j]))
  }
  list(prob = rowMeans(P), rows = r_te)
}

# =====================================================================================
#  3) CORTE y ganancia esperada (sin leak): entrena <=202104, predice 202106 (etiquetado)
# =====================================================================================
cat(sprintf("\n=== estimacion de corte: train <=%d -> test %d (limpio) ===\n", max(meses_cut), PRM$val_test))
val <- entrena_semillerio(meses_cut, PRM$val_test, SEMILLAS[seq_len(PRM$nseeds_cut)])
cl_val <- ds$clase_ternaria[val$rows]
gmax <- gan_max_envios(val$prob, cl_val)
frac_corte <- gmax$envios / length(val$rows)             # fraccion optima de envios
auc_val <- auc_mw(val$prob, as.integer(cl_val %in% c("BAJA+1","BAJA+2")))
cat(sprintf("VAL %d: AUC %.5f | ganancia_max %.1f M | envios_opt %d (%.2f%% del mes)\n",
            PRM$val_test, auc_val, gmax$gan, gmax$envios, 100*frac_corte))

# =====================================================================================
#  4) PRODUCCION: entrena toda la historia <=202106, predice 202108 -> submit
# =====================================================================================
cat(sprintf("\n=== produccion: train %d..%d -> future %d (%d semillas) ===\n",
            min(meses_train), max(meses_train), PRM$future, PRM$nseeds))
prod <- entrena_semillerio(meses_train, PRM$future, SEMILLAS)
sub <- data.table(numero_de_cliente = ds$numero_de_cliente[prod$rows], prob = prod$prob)
setorder(sub, -prob)
corte <- set_env_int("CORTE", round(frac_corte * nrow(sub)))   # default: fraccion optima medida en 202106
sub[, Predicted := as.integer(.I <= corte)]
cat(sprintf("future %d: %d clientes | CORTE %d envios (%.2f%% del mes)\n",
            PRM$future, nrow(sub), corte, 100*corte/nrow(sub)))

fwrite(sub[, .(numero_de_cliente, prob)], file.path(PRM$salida, sprintf("pred_%d.csv", PRM$future)))
fwrite(sub[, .(numero_de_cliente, Predicted)], file.path(PRM$salida, sprintf("submit_%d.csv", PRM$future)))
fwrite(data.table(future = PRM$future, train_desde = min(meses_train), train_hasta = max(meses_train),
  num_leaves = HIP$num_leaves, num_iterations = HIP$num_iterations, hess = HIP$min_sum_hessian_in_leaf,
  auc_val_BO = cfg$auc_validacion[1], auc_val_mes = auc_val, ganancia_val_M = gmax$gan,
  envios_opt_val = gmax$envios, corte_submit = corte),
  file.path(PRM$salida, "resumen_submit.csv"))

cat("\n================ BASELINE SUBMIT ================\n")
cat("CONFIG (BO validacion limpia): hojas", HIP$num_leaves, "| arboles", HIP$num_iterations,
    "| hess", signif(HIP$min_sum_hessian_in_leaf, 4), "\n")
cat("Ganancia esperada (VAL 202106):", round(gmax$gan, 1), "M @", gmax$envios, "envios\n")
cat("Submit", PRM$future, ":", corte, "envios ->", file.path(PRM$salida, sprintf("submit_%d.csv", PRM$future)), "\n")

if (nzchar(PRM$bucket)) for (f in list.files(PRM$salida, pattern = "\\.csv$"))
  system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/baseline_submit/%s >/dev/null 2>&1", file.path(PRM$salida, f), PRM$bucket, f))
cat("DONE_COMP02_BASELINE_SUBMIT\n")

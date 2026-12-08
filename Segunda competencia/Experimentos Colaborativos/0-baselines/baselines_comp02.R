#!/usr/bin/env Rscript
# =====================================================================================
#  baselines_comp02.R  —  Referencia del BASELINE COMUN de comp02 y de las configs que
#  usa cada script del angulo "meses de entrenamiento".
#
#  NO entrena nada: es una referencia sourceable. Define (1) el pipeline del baseline
#  (clase_ternaria, DQ, FE 762, undersampling, ganancia) tal cual lo usan todos los
#  scripts, y (2) las tres CONFIGS de hiperparametros (catedra / walkforward / screening).
#  Doc narrativo: baselines_comp02.md
# =====================================================================================
suppressMessages(library(data.table))
options(scipen = 999)

# -------------------------------------------------------------------------------------
#  BASELINE COMUN  (identico en walkforward.R, meses_todo.R y signif_run.R; = diapositiva)
# -------------------------------------------------------------------------------------
BASE <- list(
  primigenia = 100193L,                                   # semilla primigenia (de aca salen el semillerio y el undersampling)
  dq_excluir = c("numero_de_cliente", "foto_mes", "clase_ternaria"),
  undersampling = 0.1,                                    # todos los BAJA + 10% de CONTINUA
  target = "clase01 = BAJA+1 + BAJA+2",
  n_features = 762L,                                      # todas (incl. nro_cliente y foto_mes) tras lags/deltas
  ganancia = list(baja2 = 1072500, otro = -27500),       # +1.072.500 acierto BAJA+2 / -27.500 envio equivocado

  # fijos de LightGBM (se pisan con la parte variable de la BO)
  fijos = list(objective = "binary", metric = "auc", boosting = "gbdt",
    boost_from_average = TRUE, feature_pre_filter = FALSE, force_row_wise = TRUE,
    deterministic = TRUE, verbosity = -100L,
    max_bin = 31L, min_data_in_leaf = 0L,                 # min_data_in_leaf 0 es FUNDAMENTAL
    feature_fraction = 0.50, feature_fraction_bynode = 0.20, learning_rate = 0.005),

  # bordes de la Bayesian Optimization (iguales a la catedra)
  bo_bordes = list(num_iterations = c(64L, 4096L),
                   num_leaves      = c(16L, 2048L),
                   min_sum_hessian_in_leaf = c(1e-6, 0.1))
)

# -------------------------------------------------------------------------------------
#  CONFIGS de hiperparametros  (parte variable: lo UNICO que cambia entre scripts)
# -------------------------------------------------------------------------------------
#  Las tres respetan el BASELINE COMUN de arriba; difieren solo en num_leaves/
#  num_iterations/hess y en COMO se eligieron.
CONFIGS <- list(

  # catedra (comp01): BO validada en el 30% LIMPIO -> config MODERADO.  (referencia correcta)
  catedra = list(num_leaves = 449L, num_iterations = 2637L, min_sum_hessian_in_leaf = 0.06610948,
                 origen = "BO validada en 30% limpio (comp01, semilla 585581)"),

  # walkforward.R (comp02): BO validada sobre datos UNDERSAMPLEADOS -> config EXTREMO (borde).
  #   OJO: validar sobre balanceado le miente al AUC y empuja a modelos gigantes (overfit-prone).
  walkforward = list(num_leaves = 2048L, num_iterations = 4096L, min_sum_hessian_in_leaf = 0.04692781,
                     origen = "BO validada en 30% undersampleado (comp02) -> cayo en el borde"),

  # meses_todo.R / signif_run.R: config FIJA liviana (sin BO), para rankear rapido muchas estrategias.
  screening = list(num_leaves = 256L, num_iterations = 1500L, min_sum_hessian_in_leaf = 0.04692781,
                   origen = "config fija liviana (sin BO); liviana ~ pesada en ganancia relativa")
)

# arma el param completo de LightGBM para una config dada (fijos + variable + semilla + threads)
param_lgbm <- function(config, seed, nthread = parallel::detectCores()) {
  c(BASE$fijos,
    list(num_threads = as.integer(nthread),
         num_leaves = config$num_leaves,
         min_sum_hessian_in_leaf = config$min_sum_hessian_in_leaf,
         seed = seed),
    list(num_iterations = config$num_iterations))   # num_iterations va como nrounds en lgb.train
}

# -------------------------------------------------------------------------------------
#  FUNCIONES DEL BASELINE  (el pipeline, identico en todos los scripts)
# -------------------------------------------------------------------------------------
yyyymm_a_idx <- function(m) as.integer(m %/% 100L) * 12L + (m %% 100L)

# clase_ternaria por calendario: BAJA+1 (no esta el mes que viene), BAJA+2 (esta M+1, no M+2), CONTINUA.
agregar_clase_ternaria <- function(ds) {
  ds[, .per := yyyymm_a_idx(foto_mes)]
  cm <- as.numeric(ds$numero_de_cliente) * 1e5 + ds$.per
  if (anyDuplicated(cm) > 0) stop("hay mas de una fila por cliente y mes")
  tiene1 <- (cm + 1) %in% cm; tiene2 <- (cm + 2) %in% cm; pmax_ <- max(ds$.per)
  ds[, clase_ternaria := NA_character_]
  obs <- ds$.per <= (pmax_ - 2L)
  ds[obs &  tiene1 &  tiene2, clase_ternaria := "CONTINUA"]
  ds[obs &  tiene1 & !tiene2, clase_ternaria := "BAJA+2"]
  ds[obs & !tiene1,           clase_ternaria := "BAJA+1"]
  ds[, .per := NULL]
  ds[, clase01 := as.integer(clase_ternaria %in% c("BAJA+1", "BAJA+2"))]
  invisible(ds)
}

# data quality: por foto_mes, variable con TODO en 0 y SIN NA -> NA
data_quality <- function(ds) {
  vars <- setdiff(names(ds), c(BASE$dq_excluir, "clase01"))
  ds[, (vars) := lapply(.SD, function(x){ if (!anyNA(x) && all(x == 0)) NA_real_ else x }),
     by = foto_mes, .SDcols = vars]
  invisible(ds)
}

# FE: lags y delta-lags de orden 1 y 2 (shift por cliente) -> ~762 features
fe_lags_deltas <- function(ds) {
  vars <- setdiff(names(ds), c(BASE$dq_excluir, "clase01"))
  setorder(ds, numero_de_cliente, foto_mes)
  l1 <- paste0(vars, "_lag1"); l2 <- paste0(vars, "_lag2")
  d1 <- paste0(vars, "_delta1"); d2 <- paste0(vars, "_delta2")
  invisible(data.table::setalloccol(ds, ncol(ds) + 4L * length(vars) + 16L))
  ds[, (l1) := shift(.SD, 1L, type = "lag"), by = numero_de_cliente, .SDcols = vars]
  ds[, (l2) := shift(.SD, 2L, type = "lag"), by = numero_de_cliente, .SDcols = vars]
  for (k in seq_along(vars)) {
    set(ds, j = d1[k], value = ds[[vars[k]]] - ds[[l1[k]]])
    set(ds, j = d2[k], value = ds[[vars[k]]] - ds[[l2[k]]])
    if (k %% 50L == 0L) invisible(gc(verbose = FALSE))
  }
  invisible(ds)
}

# undersampling: se quedan TODOS los BAJA + 10% de CONTINUA.
#   OJO (diferencia con produccion de la catedra): aca el seed es FIJO (primigenia) -> el
#   mismo subconjunto para todas las semillas. La catedra RE-SORTEA el undersampling por
#   semilla, por eso su ruido entre semillas (~6,9 M) es mayor que el que miden estos scripts.
sel_undersample <- function(ds, filas, seed = BASE$primigenia, us = BASE$undersampling) {
  set.seed(seed)
  es_pos <- ds$clase_ternaria[filas] %in% c("BAJA+1", "BAJA+2")
  filas[es_pos | runif(length(filas)) <= us]
}

# ganancia maxima (ordenando por prob desc) + k del maximo  /  ganancia a corte fijo  /  AUC
gan_max_envios <- function(prob, clase) {
  o <- order(-prob); g <- cumsum(ifelse(clase[o] == "BAJA+2", BASE$ganancia$baja2, BASE$ganancia$otro))
  k <- which.max(g); list(gan = g[k] / 1e6, envios = k)
}
gan_a_corte <- function(prob, clase, k = 10000L) {
  o <- order(-prob); k <- min(k, length(o))
  sum(ifelse(clase[o][seq_len(k)] == "BAJA+2", BASE$ganancia$baja2, BASE$ganancia$otro)) / 1e6
}
auc_mw <- function(p, y) {
  rr <- frank(p, ties.method = "average"); n1 <- sum(y == 1L); n0 <- length(y) - n1
  (sum(rr[y == 1L]) - n1*(n1+1)/2) / (n1*n0)
}

# semillerio: 10 primos desde la primigenia (metodo catedra)
primos_en_rango <- function(a, b){ x <- rep(TRUE, b); x[1] <- FALSE
  for (i in 2:floor(sqrt(b))) if (x[i]) x[seq(i*i, b, by = i)] <- FALSE
  p <- which(x); p[p >= a] }
semillas_desde <- function(primigenia = BASE$primigenia, n = 10L) {
  set.seed(primigenia); sample(primos_en_rango(100000L, 1000000L), 50L)[seq_len(n)]
}

# -------------------------------------------------------------------------------------
#  Si se corre directo (no sourceado), imprime el resumen de baselines
# -------------------------------------------------------------------------------------
if (sys.nframe() == 0L) {
  cat("== BASELINE COMUN comp02 ==\n")
  cat("  primigenia:", BASE$primigenia, "| undersampling:", BASE$undersampling,
      "| features:", BASE$n_features, "| target:", BASE$target, "\n")
  cat("  fijos: min_data_in_leaf 0 | ff 0.5 | ff_bynode 0.2 | lr 0.005 | max_bin 31\n")
  cat("  bordes BO: iter 64-4096 | hojas 16-2048 | hess 1e-6..0.1\n\n")
  cat("== CONFIGS (parte variable) ==\n")
  for (nm in names(CONFIGS)) {
    c0 <- CONFIGS[[nm]]
    cat(sprintf("  %-12s hojas %-5d | arboles %-5d | hess %.6f  (%s)\n",
                nm, c0$num_leaves, c0$num_iterations, c0$min_sum_hessian_in_leaf, c0$origen))
  }
  cat("\n  walkforward.R  -> CONFIGS$walkforward (BO, validacion undersampleada: borde)\n")
  cat("  meses_todo.R / signif_run.R -> CONFIGS$screening (fija 256/1500)\n")
  cat("  para el submit oficial conviene rehacer la BO estilo CONFIGS$catedra (validacion 30% limpia)\n")
}

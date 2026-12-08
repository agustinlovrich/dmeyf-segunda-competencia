#!/usr/bin/env Rscript
# =====================================================================================
#  run_comp02_shapley_meses.R  —  Comp02, angulo "MESES DE ENTRENAMIENTO".
#  Valor de SHAPLEY por mes, medido en GANANCIA. Autocontenido: parte del baseline
#  estipulado y NO cambia nada de el (clase01 = BAJA+1+BAJA+2, DQ, FE 762, undersampling
#  0.1, fijos, config liviana 256/1500, ganancia sobre BAJA+2). La UNICA perilla sigue
#  siendo que meses entran al train.
#
#  Idea: el LOMO (drop 1 mes vs total) solo mide el aporte de un mes CONTRA EL TOTAL y
#  no ve interacciones. Shapley promedia el aporte marginal de cada mes sobre muchos
#  subconjuntos aleatorios de meses:
#        phi(M) = promedio_sobre_S [ ganancia(S U M) - ganancia(S) ]
#  Un mes "perjudica" si su phi es bajo/negativo (agregarlo baja la ganancia en promedio).
#  Propiedad: suma(phi) = ganancia(todos) - ganancia(vacio).  (lo chequea al final)
#
#  Estimador: Monte-Carlo Shapley con PRIMERA POSICION ESTRATIFICADA (cada mes arranca una
#  cantidad pareja de veces) para matar la varianza del "primer-movil" (el salto base ~400 M).
#  Por defecto SIN truncado: truncar esconde la toxicidad, porque los marginales NEGATIVOS
#  de un mes malo viven en las coaliciones GRANDES (agregarlo cuando ya esta casi todo baja
#  la ganancia), y el truncado justo corta ahi. Cachea por subconjunto de meses.
#  Para que la estratificacion balancee, NPERM conviene MULTIPLO del nro de jugadores (~28).
#
#  Jugadores (meses candidatos) = los <= TARGET - H (horizonte). Opcional MES_MIN: los
#  meses anteriores a MES_MIN quedan SIEMPRE en el train (background) y no se valuan;
#  achica el problema y enfoca el computo en los meses recientes (donde el LOMO mostro
#  que esta la senal). Default MES_MIN = todos son jugadores (Shapley sobre toda la historia).
#
#  Uso (liviano):
#     NTHREAD=8 DMEYF_CRUDO=~/competencia_02_crudo.csv NSEEDS=2 NPERM=15 \
#     nohup Rscript run_comp02_shapley_meses.R > comp02_shapley.log 2>&1 & disown
#  Enfocado en meses recientes (mas barato):  MES_MIN=202001 ...
#  TARGET=202106 H=2  (baseline: train <= 202104, test 202106).
#  COSTO: cada subconjunto distinto = 1 entrenamiento (NSEEDS fits, config liviana).
#  Con truncado + cache son del orden de NPERM * (meses hasta truncar) entrenamientos.
#  Subir NPERM baja la varianza del Shapley; subir NSEEDS baja el ruido de cada ganancia.
# =====================================================================================
suppressMessages({ library(data.table); library(lightgbm) })
options(scipen = 999, width = 250)
set_env     <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) v else def }
set_env_int <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.integer(v) else as.integer(def) }
set_env_num <- function(name, def){ v <- Sys.getenv(name); if (nzchar(v)) as.numeric(v) else as.numeric(def) }

PRM <- list()
PRM$primigenia <- 100193L
PRM$crudo      <- set_env("DMEYF_CRUDO", "competencia_02_crudo.csv")
PRM$salida     <- set_env("DMEYF_EXP",   "exp_comp02_shapley")
PRM$bucket     <- set_env("GCS_BUCKET",  "gs://agustin_lovrich_buckito2026")
PRM$nthread    <- set_env_int("NTHREAD", parallel::detectCores())
PRM$nseeds     <- set_env_int("NSEEDS", 2L)     # pocas semillas: el promedio sobre permutaciones ya reduce varianza
PRM$us         <- set_env_num("US", 0.1)
PRM$target     <- set_env_int("TARGET", 202106L)  # mes a predecir (produccion). 202108 es futuro, no entra aun.
PRM$h          <- set_env_int("H", 2L)            # horizonte: train <= target - h
PRM$mes_min    <- set_env_int("MES_MIN", 0L)      # 0 = todos jugadores; si >0, meses < MES_MIN son background fijo
PRM$nperm      <- set_env_int("NPERM", 28L)   # multiplo del nro de jugadores para balancear la 1ra posicion
PRM$trunc_tol  <- set_env_num("TRUNC_TOL", 0)   # 0 = SIN truncado (recomendado; truncar esconde toxicidad). Poner p.ej. 5 solo para acelerar a costa de sesgo
PRM$dq_excluir <- c("numero_de_cliente", "foto_mes", "clase_ternaria")
PRM$corte_fijo <- set_env_int("CORTE_FIJO", 10000L)
PRM$logfile    <- path.expand(set_env("LOGFILE", "~/comp02_shapley.log"))  # se sube al bucket al terminar

GANA_B2 <- 1072500; GANA_NO <- -27500
PRM$fijos <- list(objective = "binary", metric = "auc", boosting = "gbdt",
  boost_from_average = TRUE, feature_pre_filter = FALSE, force_row_wise = TRUE,
  deterministic = TRUE, num_threads = PRM$nthread, verbosity = -100L,
  max_bin = 31L, min_data_in_leaf = 0L,
  feature_fraction = 0.50, feature_fraction_bynode = 0.20, learning_rate = 0.005)
HIP <- list(num_leaves = set_env_int("NUM_LEAVES", 256L),
            min_sum_hessian_in_leaf = set_env_num("HESS", 0.04692781),
            num_iterations = set_env_int("NUM_ITER", 1500L))

primos_en_rango <- function(a, b){ x <- rep(TRUE, b); x[1] <- FALSE
  for (i in 2:floor(sqrt(b))) if (x[i]) x[seq(i*i, b, by = i)] <- FALSE
  p <- which(x); p[p >= a] }
set.seed(PRM$primigenia)
SEMILLAS <- sample(primos_en_rango(100000L, 1000000L), 50L)[seq_len(PRM$nseeds)]

yyyymm_a_idx <- function(m) as.integer(m %/% 100L) * 12L + (m %% 100L)
mes_menos    <- function(m, k){ i <- yyyymm_a_idx(m) - k; y <- (i - 1L) %/% 12L; mm <- i - 12L*y; y*100L + mm }

gan_max_envios <- function(prob, clase){ o <- order(-prob)
  g <- cumsum(ifelse(clase[o] == "BAJA+2", GANA_B2, GANA_NO)); k <- which.max(g); list(gan = g[k] / 1e6, envios = k) }
gan_a_corte <- function(prob, clase, k){ o <- order(-prob); k <- min(k, length(o))
  sum(ifelse(clase[o][seq_len(k)] == "BAJA+2", GANA_B2, GANA_NO)) / 1e6 }

cat(sprintf("== comp02 SHAPLEY MESES == target=%d (h=%d) | nseeds=%d | nperm=%d | trunc_tol=%.1f | corte=%d ==\n",
            PRM$target, PRM$h, PRM$nseeds, PRM$nperm, PRM$trunc_tol, PRM$corte_fijo))
cat(sprintf("CONFIG FIJA: hojas %d | hess %.8f | arboles %d\n", HIP$num_leaves, HIP$min_sum_hessian_in_leaf, HIP$num_iterations))
dir.create(PRM$salida, showWarnings = FALSE, recursive = TRUE)

# =====================================================================================
#  1) LECTURA + clase_ternaria + DQ + FE  (IDENTICO al baseline / meses_todo)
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
ds[, clase01 := as.integer(clase_ternaria %in% c("BAJA+1", "BAJA+2"))]   # BAJA = BAJA+1 + BAJA+2 (fijo, baseline)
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
#  2) funcion de ganancia v(S): entrena en (background U S) y evalua en el target
# =====================================================================================
sel_undersample <- function(filas, seed){ set.seed(seed)
  es_pos <- ds$clase_ternaria[filas] %in% c("BAJA+1", "BAJA+2"); filas[es_pos | runif(length(filas)) <= PRM$us] }
r_te <- which(ds$foto_mes == PRM$target); cl_te <- ds$clase_ternaria[r_te]; mat_te <- NULL
if (sum(cl_te == "BAJA+2", na.rm = TRUE) == 0L) stop("target ", PRM$target, " sin BAJA+2 etiquetados (mes sin etiqueta o fuera de rango)")
entrena_gana <- function(meses_train){
  r_tr <- sel_undersample(which(ds$foto_mes %in% meses_train & !is.na(ds$clase_ternaria)), PRM$primigenia)
  dtr <- lgb.Dataset(as.matrix(ds[r_tr, ..campos]), label = ds$clase01[r_tr], free_raw_data = FALSE,
    params = list(max_bin = PRM$fijos$max_bin, min_data_in_leaf = 0L, feature_pre_filter = FALSE, verbosity = -100L))
  if (is.null(mat_te)) mat_te <<- as.matrix(ds[r_te, ..campos])
  P <- matrix(0, length(r_te), length(SEMILLAS))
  for (j in seq_along(SEMILLAS)) {
    pr <- c(PRM$fijos, list(num_leaves = HIP$num_leaves, min_sum_hessian_in_leaf = HIP$min_sum_hessian_in_leaf, seed = SEMILLAS[j]))
    m <- lgb.train(params = pr, data = dtr, nrounds = HIP$num_iterations, verbose = -1L)
    P[, j] <- predict(m, mat_te); rm(m); invisible(gc(verbose = FALSE))
  }
  prob <- rowMeans(P)
  list(fijo = gan_a_corte(prob, cl_te, PRM$corte_fijo), max = gan_max_envios(prob, cl_te)$gan)
}

# meses candidatos (jugadores) y background
cand  <- sort(meses_disp[meses_disp <= mes_menos(PRM$target, PRM$h)])
background <- if (PRM$mes_min > 0L) cand[cand <  PRM$mes_min] else integer(0)
players    <- if (PRM$mes_min > 0L) cand[cand >= PRM$mes_min] else cand
cat(sprintf("jugadores: %d meses (%s)\n", length(players), paste(players, collapse = " ")))
if (length(background)) cat(sprintf("background fijo (siempre en train): %s\n", paste(background, collapse = " ")))

cache <- new.env(parent = emptyenv()); nfit <- 0L
v_of <- function(S){
  meses <- sort(unique(c(background, S)))
  if (length(meses) == 0L) return(list(fijo = 0, max = 0))     # convencion v(vacio)=0
  k <- paste(meses, collapse = "-")
  hit <- cache[[k]]; if (!is.null(hit)) return(hit)
  t0 <- Sys.time(); val <- entrena_gana(meses); nfit <<- nfit + 1L
  cache[[k]] <- val
  cat(sprintf("   fit #%d | %d meses | gan@%d=%.1f | gan_max=%.1f | %.1f min\n",
              nfit, length(meses), PRM$corte_fijo, val$fijo, val$max,
              as.numeric(difftime(Sys.time(), t0, units = "mins"))))
  val
}

# =====================================================================================
#  3) Truncated Monte-Carlo Shapley
# =====================================================================================
v_full  <- v_of(players)
v_empty <- if (length(background)) v_of(integer(0)) else list(fijo = 0, max = 0)
cat(sprintf("\nganancia TOTAL (todos los jugadores) = %.1f M | vacio/background = %.1f M | a repartir = %.1f M\n",
            v_full$fijo, v_empty$fijo, v_full$fijo - v_empty$fijo))

nm  <- as.character(players)
phi_f <- setNames(numeric(length(players)), nm)   # Shapley en ganancia a corte fijo (metrica primaria)
cnt   <- setNames(integer(length(players)), nm)   # cuantas veces M tuvo un marginal REAL (no truncado)
# Pre-genero TODAS las permutaciones del stream limpio ANTES de entrenar: cada fit llama
# set.seed() internamente (undersample) y contaminaria el RNG si las sorteara dentro del loop.
# Primera posicion ESTRATIFICADA: cada mes arranca ~la misma cantidad de veces (mata la
# varianza del primer-movil). El resto de cada permutacion es aleatorio.
set.seed(PRM$primigenia + 777L)
firsts <- rep(players, length.out = PRM$nperm); firsts <- firsts[sample.int(PRM$nperm)]
perms  <- lapply(firsts, function(f){ rest <- players[players != f]; c(f, rest[sample.int(length(rest))]) })
for (t in seq_len(PRM$nperm)) {
  prevS <- integer(0); prev <- v_empty
  for (M in perms[[t]]) {
    cm <- as.character(M)
    if (abs(v_full$fijo - prev$fijo) < PRM$trunc_tol) {          # truncado: los marginales que quedan ~ 0
      mf <- 0
    } else {
      cur <- v_of(c(prevS, M)); mf <- cur$fijo - prev$fijo
      prevS <- c(prevS, M); prev <- cur
      cnt[cm] <- cnt[cm] + 1L
    }
    phi_f[cm] <- phi_f[cm] + mf
  }
  cat(sprintf("== permutacion %d/%d | fits acumulados=%d ==\n", t, PRM$nperm, nfit))
}
phi_f <- phi_f / PRM$nperm

# =====================================================================================
#  4) salida
# =====================================================================================
out <- data.table(mes = players, phi_fijo_M = round(phi_f, 2),
                   evals_reales = as.integer(cnt))[order(phi_fijo_M)]
cat("\n=== SHAPLEY POR MES (ordenado de mas TOXICO a mas valioso, en ganancia a corte fijo) ===\n")
print(out)
cat(sprintf("\nchequeo eficiencia: suma(phi_fijo)=%.1f  vs  total-vacio=%.1f  (deberian ser parecidos)\n",
            sum(phi_f), v_full$fijo - v_empty$fijo))
cat(sprintf("entrenamientos distintos: %d | nperm=%d | nseeds=%d\n", nfit, PRM$nperm, PRM$nseeds))
fwrite(out, file.path(PRM$salida, "shapley_meses.csv"))
fwrite(data.table(target = PRM$target, h = PRM$h, nseeds = PRM$nseeds, nperm = PRM$nperm,
  trunc_tol = PRM$trunc_tol, corte_fijo = PRM$corte_fijo, mes_min = PRM$mes_min,
  gan_total_M = round(v_full$fijo, 2), gan_vacio_M = round(v_empty$fijo, 2),
  n_jugadores = length(players), n_fits = nfit,
  num_leaves = HIP$num_leaves, num_iterations = HIP$num_iterations, semillas = paste(SEMILLAS, collapse = " ")),
  file.path(PRM$salida, "shapley_meta.csv"))

if (nzchar(PRM$bucket)) for (f in list.files(PRM$salida, pattern = "\\.csv$"))
  system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/shapley/%s >/dev/null 2>&1", file.path(PRM$salida, f), PRM$bucket, f))
cat("DONE_COMP02_SHAPLEY_MESES\n")
flush(stdout())   # vuelca lo escrito al .log antes de subirlo (incluye la linea DONE)
if (nzchar(PRM$bucket) && file.exists(PRM$logfile))
  system(sprintf("gcloud storage cp %s %s/dmeyf_comp02/shapley/%s >/dev/null 2>&1", PRM$logfile, PRM$bucket, basename(PRM$logfile)))

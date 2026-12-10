# rare64_prod.R
# Receta rare64, produccion 202108 sin optimizacion bayesiana.
# Competencia 02 DMEyF 2026. Autor: Agustin Lovrich (equipo Jarmoluk - Lovrich).
#
# Hasta la creacion de clase01 es igual a rare64.R (mismo data quality y mismos lags, 762 columnas).
# Despues, en lugar de la BO:
#   - toma learning_rate y min_sum_hessian_in_leaf ganadores de la BO de esa primigenia
#     (hp_fijos en config_rare64_prod.yaml, copiados del BO_log.txt de la corrida de 202106)
#   - entrena con 201901 a 202106 (train_final), 10% de los CONTINUA y todas las bajas
#   - usa las mismas 10 semillas que la corrida de 202106 (salen de la misma primigenia)
#   - predice 202108 y guarda prob_202108_por_semilla.txt
#
# Uso: Rscript rare64_prod.R <semilla_primigenia>   (lee config_rare64_prod.yaml)
#
# limpio la memoria
rm(list = ls(all.names = TRUE)) # remove all objects
gc(full = TRUE, verbose = FALSE) # garbage collection

library(data.table)
library(R.utils)
library(rlist)
library(rlang)
# library(ulimit) no esta en CRAN; solo servia para limitar la RAM.
library(primes)
library(bbotk)
library(mlr3)
library(mlr3mbo)
library(mlr3learners)
# library(paradox)
library(DiceKriging)
library(lightgbm)

# Generador de azar fijo: con la misma primigenia se repite todo (particion, undersampling, semillas).
RNGkind("L'Ecuyer-CMRG") # generador de la plantilla, fijo para todo el script
options(scipen = 999)

if( !exists("envg") ) envg <- env()  # global environment 
envg$interrupcion <- FALSE

notificar <- function( mensaje ) invisible(NULL)  # wf-rare avisaba a un canal ntfy ajeno: desactivado

# Limitar la memoria RAM
# para detectar con claridad cuando se cae el programa por RAM insuficiwente

action_abortar <- function( mensaje ){

  t0 <- format(Sys.time(), "%Y%m%d %H%M%S")
  cat( t0, "\n",
       file = "z-Rabort.txt",
       append = TRUE
  )

  arch <- "z-Rcanresume.txt"
  if( file.exists( arch ) )  file.remove( arch )

  stop( paste0("Abortando, " , mensaje ) )
}

action_limitar_memoria <- function( GB_min = 4 ) {

  MemTotal <- as.numeric(system("awk '/MemTotal/ {print $2}' /proc/meminfo", intern=TRUE))
  MemTotal <- as.integer( MemTotal/ 1024 - GB_min*1024 )
  if( MemTotal < 0 )  action_abortar( " No hay suficiente RAM para trabajar (min 4GB ) " )
  ulimit::memory_limit( MemTotal )
}

# action_limitar_memoria no se llama porque necesitaba ulimit.

t_inicio_total <- Sys.time()
tiempos <- list()
marcar_tiempo <- function(etapa, t_desde) {
  dt <- as.numeric(difftime(Sys.time(), t_desde, units = "mins"))
  tiempos[[etapa]] <<- dt
  cat(sprintf("[tiempo] %s: %.1f min\n", etapa, dt))
  invisible(Sys.time())
}


bitacora <- function( st, arch= "bitacora.txt", verbose= TRUE ) {
  t0 <- Sys.time()
  MemLibre <- as.numeric(system("awk '/MemFree/ {print $2}' /proc/meminfo", intern=TRUE)) / (1024*1024)
  
  if (!file.exists(arch))  {
    # Escribo los titulos
    linea <- "fecha\tmemLibre\tmensaje\n"
    cat(linea, file= arch)
  }

  # escribo el registro
  linea <- paste0(
    format(t0, "%Y%m%d.%H%M%S"), "\t",     # la fecha y hora
    round(MemLibre,1), "\t",
    st, "\n")

  cat(linea, file= arch, append= TRUE)  # grabo al archivo

  if (verbose) cat(linea)   # imprimo por pantalla
}

# La semilla primigenia entra por linea de comandos, asi el mismo script sirve para todas.
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 1)
PRIMIGENIA <- as.integer(args[1])
stopifnot(!is.na(PRIMIGENIA))
yaml_parametros <- normalizePath("config_rare64_prod.yaml", mustWork = TRUE)

# Leer el archivo de configuración.
config <- yaml::read_yaml(yaml_parametros,  eval.expr = TRUE)

PARAM <- list()
#directorios
# PARAM$data_dir <- config$directorios$datasets
# PARAM$exp_dir  <- config$directorios$exp

# LEEMOS DIRECCIONES RELATIVAS Y HACEMOS ABOLUTAS PARA EVITAR PROBLEMAS CON LOS "setwd()" en adelante.
PARAM$data_dir <- normalizePath(
  config$directorios$datasets, mustWork = TRUE
)
PARAM$exp_dir <- normalizePath(
  config$directorios$exp, mustWork = TRUE
)

# training y future
PARAM$semillas <- config$training$semillas
PARAM$semilla_primigenia <- PRIMIGENIA
PARAM$training_pct <- config$training$training_pct
PARAM$train <- config$training$train
PARAM$validate <- config$training$validate
PARAM$train_final <- config$training$train_final
PARAM$future <-  config$training$future
PARAM$cortes <- config$training$cortes 
PARAM$trainingstrategy$undersampling <- config$training$undersampling
PARAM$trainingstrategy$undersampling_final <- config$training$undersampling_final
PARAM$trainingstrategy$hp_conversion <- config$training$hp_conversion

# Bayesiana de rare64: 32 semillas por punto, kmaldicion 4, 12 puntos al azar y 20 elegidos
# por la bayesiana (32 evaluaciones en total).
PARAM$hyperparametertuning$kmaldicion <- config$bayesian$kmaldicion      # se va a quedar con el menor
PARAM$hyperparametertuning$ksemillerio <- config$bayesian$ksemillerio    # con 1 y 1 hay una sola particion y una sola semilla en la busqueda
PARAM$hyperparametertuning$repe <- config$bayesian$repe
PARAM$hyperparametertuning$iteraciones <-config$bayesian$iteraciones      # iteraciones bayesianas
PARAM$hyperparametertuning$init <- config$bayesian$init                   # diseno inicial de mlr3mbo (4 x 3 hiperparametros), no cuenta como iteracion

PARAM$notify <- config$notify

# chequeamos q existan directorios
if (!dir.exists(PARAM$data_dir)) {
  stop("No existe el directorio de datasets: ", PARAM$data_dir)
}

if (!dir.exists(PARAM$exp_dir)) {
  stop("No existe el directorio de experimentos: ", PARAM$exp_dir)
}

PARAM$experimento <- paste(config$bayesian$exp_name, PRIMIGENIA, sep = "_")

# Cantidad de semillas del modelo final (10).
PARAM$semillas_finales_n <- config$training$semillas_finales  

# Parametros LightGBM

# parametros fijos del LightGBM que se pisaran con la parte variable de la BO
PARAM$lgbm$param_fijos <- config$lgbm$fijos

# # Aqui se cargan los bordes de los hiperparametros de la BO

# # SEGUN BASELINE
# PARAM$hypeparametertuning$hs <- ps(
#   num_iterations = p_int(lower = 64L, upper = 4096L),
#   num_leaves = p_int(lower = 16L, upper = 2048L),
#   min_sum_hessian_in_leaf = p_dbl(lower = 1e-06, upper = 0.1)
# )
# PARAM$hypeparametertuning$hs

# Aqui se cargan los bordes de los hiperparametros de la BO

# Construir el espacio usando todas las entradas de bayesian$hs.
PARAM$hypeparametertuning$hs <- do.call(
  paradox::ps,
  config$lgbm$hs
)
# PARAM$hypeparametertuning$hs2 

# particionar agrega una columna llamada fold a un dataset
#   que consiste en una particion estratificada segun agrupa
# particionar( data=dataset, division=c(70,30),
#  agrupa=clase_ternaria, seed=semilla)   crea una particion 70, 30

particionar <- function(data, division, agrupa = "", campo = "fold", start = 1, seed = NA) {
  if (!is.na(seed)) set.seed(seed, "L'Ecuyer-CMRG")

  bloque <- unlist(mapply(
    function(x, y) {rep(y, x)}, division, seq(from = start, length.out = length(division))))

  data[, (campo) := sample(rep(bloque, ceiling(.N / length(bloque))))[1:.N], by = agrupa]
}

# logueo al archivo BO_log.txt
loguear <- function(preg, arch = NA, verbose = TRUE)
{
  t0 <- Sys.time()
  reg <- copy(preg)
  if ("feature_contri" %in% names(reg)) {
    reg$feature_contri <- reg$feature_contri[1]
  }
  archivo <- arch
  if (is.na(arch)) archivo <- paste0(folder, substitute(reg), ext)


  if (!file.exists(archivo))
  {
    # Escribo los titulos
    linea <- paste0("fecha\t",
                    paste(list.names(reg), collapse = "\t"), "\n")

    cat(linea, file = archivo)
  }

  # escribo el registro
  linea <- paste0(format(t0, "%Y%m%d.%H%M%S"), "\t",     # la fecha y hora
                  gsub(", ", "\t", toString(reg)), "\n")

  cat(linea, file = archivo, append = TRUE)  # grabo al archivo

  if (verbose) cat(linea)   # imprimo por pantalla
}

# Si no existe competencia_02.csv lo genera desde el crudo calculando clase_ternaria
# (CONTINUA, BAJA+1 y BAJA+2, igual que en wf-epic.R).
archivo_crudo    <- file.path(PARAM$data_dir, "competencia_02_crudo.csv")
archivo_ternaria <- file.path(PARAM$data_dir, "competencia_02.csv")

if (!file.exists(archivo_ternaria)) {
  if (!file.exists(archivo_crudo)) stop("No encuentro ni competencia_02.csv ni competencia_02_crudo.csv en ", PARAM$data_dir)

  dataset <- fread(archivo_crudo)

  # calculo el periodo0 consecutivo
  dsimple <- dataset[, list(
    "pos" = .I,
    numero_de_cliente,
    periodo0 = as.integer(foto_mes / 100) * 12 + foto_mes %% 100)]

  # ordeno
  setorder(dsimple, numero_de_cliente, periodo0)

  # calculo topes
  periodo_ultimo <- dsimple[, max(periodo0)]
  periodo_anteultimo <- periodo_ultimo - 1

  # calculo los leads de orden 1 y 2
  dsimple[, c("periodo1", "periodo2") :=
    shift(periodo0, n = 1:2, fill = NA, type = "lead"), numero_de_cliente]

  # assign most common class values = "CONTINUA"
  dsimple[periodo0 < periodo_anteultimo, clase_ternaria := "CONTINUA"]

  # calculo BAJA+1
  dsimple[periodo0 < periodo_ultimo &
    (is.na(periodo1) | periodo0 + 1 < periodo1),
    clase_ternaria := "BAJA+1"]

  # calculo BAJA+2
  dsimple[periodo0 < periodo_anteultimo & (periodo0 + 1 == periodo1)
    & (is.na(periodo2) | periodo0 + 2 < periodo2),
    clase_ternaria := "BAJA+2"]

  # pego el resultado en el dataset original y grabo
  setorder(dsimple, pos)
  dataset[, clase_ternaria := dsimple$clase_ternaria]
  fwrite(dataset, file = archivo_ternaria, sep = ",")
  rm(dataset, dsimple); gc()
}
cat("Uso:", archivo_ternaria, "\n")


# Carpeta de la corrida: ~/exp/<exp_name>_<primigenia>.
dir.create(file.path(PARAM$exp_dir, PARAM$experimento), showWarnings = FALSE, recursive = TRUE)
file.copy( yaml_parametros, file.path(PARAM$exp_dir, PARAM$experimento), overwrite= TRUE)
setwd(file.path(PARAM$exp_dir, PARAM$experimento))

# Lectura del dataset hasta el mes future (los meses posteriores no hacen falta).
dataset <- fread(archivo_ternaria, stringsAsFactors = TRUE)
dataset <- dataset[foto_mes <= max(PARAM$future)]
stopifnot("clase_ternaria" %in% colnames(dataset))
setorder(dataset, numero_de_cliente, foto_mes)
cat("Meses:", paste(sort(unique(dataset$foto_mes)), collapse = ", "), "|", nrow(dataset), "filas x", ncol(dataset), "columnas\n")
bitacora("Dataset lectura")

# DATA QUALITY: variables que valen 0 para todos los clientes de un mes pasan a NA en ese mes
# (no es un dato real, es que ese mes no se cargo). Detalle en data_quality_correcciones.csv.
campos_excluidos <- config$training$campos_excluidos
campos_dq <- setdiff(colnames(dataset), campos_excluidos)
campos_dq <- campos_dq[sapply(dataset[, ..campos_dq], is.numeric)]

correcciones <- list()
for (mes in sort(unique(dataset$foto_mes))) {
  filas <- which(dataset$foto_mes == mes)
  for (campo in campos_dq) {
    x <- dataset[[campo]][filas]
    if (!anyNA(x) && all(x == 0)) {
      set(dataset, i = filas, j = campo, value = NA)
      correcciones[[length(correcciones) + 1]] <- data.table(foto_mes = mes, variable = campo, filas = length(filas))
    }
  }
}
correcciones <- rbindlist(correcciones)
cat("Variables pasadas a NA por mes:", nrow(correcciones), "\n")
if (nrow(correcciones) > 0) {
  print(correcciones)
  fwrite(correcciones, "data_quality_correcciones.csv")
}

bitacora("Data Quality")

# FEATURE ENGINEERING HISTORICO: lag1, lag2, delta1 y delta2 de todas las variables numericas,
# por cliente. Aca no se saca internet: quedan 762 columnas para entrenar.
bitacora("Feature Engineering Historico START")
campos_lag <- setdiff(colnames(dataset), campos_excluidos)
campos_lag <- campos_lag[sapply(dataset[, ..campos_lag], is.numeric)]
cat("Lags y deltas para", length(campos_lag), "variables\n")

t0 <- Sys.time()
dataset[, (paste0(campos_lag, "_lag1")) := shift(.SD, n = 1, fill = NA, type = "lag"), by = numero_de_cliente, .SDcols = campos_lag]
dataset[, (paste0(campos_lag, "_lag2")) := shift(.SD, n = 2, fill = NA, type = "lag"), by = numero_de_cliente, .SDcols = campos_lag]
for (campo in campos_lag) {
  dataset[, paste0(campo, "_delta1") := get(campo) - get(paste0(campo, "_lag1"))]
  dataset[, paste0(campo, "_delta2") := get(campo) - get(paste0(campo, "_lag2"))]
}
cat("Listo en", round(as.numeric(Sys.time() - t0, units = "secs"), 1), "seg |", ncol(dataset), "columnas\n")

bitacora("Feature Engineering Historico END")

# clase01: target binario, BAJA+1 y BAJA+2 valen 1 y CONTINUA vale 0.
dataset[, clase01 := ifelse(clase_ternaria %in% c("BAJA+2", "BAJA+1"), 1L, 0L)]


# PRODUCCION: desde aca reemplaza la BO y la evaluacion de rare64.R.
# Hiperparametros de esta primigenia, sacados del yaml.
hp <- config$hp_fijos[[as.character(PRIMIGENIA)]]
if (is.null(hp)) stop("No hay hp_fijos para la primigenia ", PRIMIGENIA, " en config_rare64_prod.yaml")

# train_final: 201901 a 202106 | dfuture: 202108
dataset_train_final <- dataset[foto_mes %in% PARAM$train_final]
dfuture <- dataset[foto_mes %in% PARAM$future]
rm(dataset); gc(full = TRUE, verbose = FALSE)
# Controles: estan todos los meses de entrenamiento y con clase, y 202108 no tiene clase.
stopifnot(nrow(dfuture) > 0, all(PARAM$train_final %in% unique(dataset_train_final$foto_mes)),
          all(as.character(dataset_train_final$clase_ternaria) %in% c("CONTINUA", "BAJA+1", "BAJA+2")),
          !any(as.character(dfuture$clase_ternaria) %in% c("CONTINUA", "BAJA+1", "BAJA+2")))
cat("Entrenamiento final:", min(PARAM$train_final), "a", max(PARAM$train_final), "| future", PARAM$future, ":", nrow(dfuture), "clientes\n")

campos_buenos <- setdiff(colnames(dataset_train_final), c("clase_ternaria", "clase01", "fold", "azar", "training"))
cat("Columnas para entrenar:", length(campos_buenos), "(rare64 uso 762)\n")
# Control: tienen que ser las mismas 762 columnas que en la BO, si no los hiperparametros no aplican.
stopifnot(length(campos_buenos) == 762)

param_final <- modifyList(PARAM$lgbm$param_fijos, list(learning_rate = hp$learning_rate, min_sum_hessian_in_leaf = hp$min_sum_hessian_in_leaf))
# Mismo ajuste que rare64.R: la BO uso 3% de CONTINUA y aca se usa 10%, entonces
# min_sum_hessian_in_leaf se multiplica por 0.10 / 0.03.
if (PARAM$trainingstrategy$hp_conversion == TRUE) {
  param_final$min_sum_hessian_in_leaf <- param_final$min_sum_hessian_in_leaf *
    (PARAM$trainingstrategy$undersampling_final / PARAM$trainingstrategy$undersampling)
}
cat("HP finales: learning_rate", param_final$learning_rate, "| min_sum_hessian_in_leaf", param_final$min_sum_hessian_in_leaf,
    "| num_iterations", param_final$num_iterations, "| num_leaves", param_final$num_leaves, "\n")
bitacora("SIN Bayesian Optimization: hiperparametros fijos")

# Mismas 10 semillas finales que uso rare64.R para esta primigenia.
primos <- generate_primes(min = 100000, max = 1000000)
set.seed(PARAM$semilla_primigenia, kind = "L'Ecuyer-CMRG")
PARAM$semillas_final <- sample(primos, PARAM$semillas_finales_n)
cat("Semillas finales:", PARAM$semillas_final, "\n")

set.seed(PARAM$semilla_primigenia, kind = "L'Ecuyer-CMRG")
# Undersampling final: 10% de los CONTINUA y todas las bajas.
dataset_train_final[, azar := runif(.N)]
dataset_train_sample <- dataset_train_final[azar <= PARAM$trainingstrategy$undersampling_final | clase_ternaria %in% c("BAJA+1", "BAJA+2")]
cat("Filas de entrenamiento:", nrow(dataset_train_sample), "| positivos:", sum(dataset_train_sample$clase01), "\n")
dtrain_final <- lgb.Dataset(data = data.matrix(dataset_train_sample[, campos_buenos, with = FALSE]), label = dataset_train_sample[, clase01])
X_future <- data.matrix(dfuture[, campos_buenos, with = FALSE])
rm(dataset_train_final, dataset_train_sample); gc(full = TRUE, verbose = FALSE)

bitacora("Final Training START")
t0_prod <- Sys.time()
tb_prediccion <- dfuture[, list(numero_de_cliente, foto_mes)]
# Un modelo por semilla: se guarda el modelo y su prediccion de 202108 queda en una columna.
for (j in seq_along(PARAM$semillas_final)) {
  sem <- PARAM$semillas_final[j]
  param_semilla <- param_final
  param_semilla$seed <- sem
  modelo_final <- lgb.train(data = dtrain_final, param = param_semilla)
  lgb.save(modelo_final, paste0("modelito_s", sem, ".txt"))
  tb_prediccion[, paste0("sem", sem) := predict(modelo_final, X_future)]
  rm(modelo_final); gc(verbose = FALSE)
  bitacora(paste0("Final Training  iter= ", j))
}
# prob_final: promedio de las 10 semillas. Es lo que entra al ensamble.
tb_prediccion[, prob_final := rowMeans(.SD), .SDcols = paste0("sem", PARAM$semillas_final)]
fwrite(tb_prediccion, paste0("prob_", paste(PARAM$future, collapse = "_"), "_por_semilla.txt"), sep = "\t")
marcar_tiempo("produccion_semillerio", t0_prod)
# resumen_produccion.csv: correr.sh lo usa como aviso de que la corrida termino bien.
fwrite(data.table(primigenia = PRIMIGENIA, columnas = length(campos_buenos), clientes_future = nrow(dfuture),
                  learning_rate = param_final$learning_rate, min_sum_hessian_in_leaf = param_final$min_sum_hessian_in_leaf,
                  semillas = length(PARAM$semillas_final)), "resumen_produccion.csv")
bitacora("Fin")

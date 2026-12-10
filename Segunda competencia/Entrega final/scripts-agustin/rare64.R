# rare64.R
# Receta rare64, corrida de 202106 con optimizacion bayesiana.
# Competencia 02 DMEyF 2026. Autor de la adaptacion: Agustin Lovrich (equipo Jarmoluk - Lovrich).
#
# Base: notebook wf-rare de la catedra (repo germandasr/DMEyF_Exp_Colaborativos), que pase a script.
# Cambios sobre el notebook: la semilla primigenia entra por linea de comandos, sin avisos ntfy,
# sin graficos y sin manejador de errores (si algo falla, la corrida se corta).
#
# Uso: Rscript rare64.R <semilla_primigenia>      (lee config_rare64.yaml de la carpeta actual)
#
# Que hace:
#   1. arma clase_ternaria si hace falta y lee el dataset hasta 202106
#   2. data quality: variables en 0 todo un mes pasan a NA
#   3. lags y deltas de orden 1 y 2 (762 columnas, con internet)
#   4. BO de learning_rate y min_sum_hessian_in_leaf midiendo GANANCIA en 202104,
#      entrenando con el 70% de 201901-202102 y solo el 3% de los CONTINUA
#   5. modelo final con el mejor punto, 10% de CONTINUA, 10 semillas, predice 202106
#   6. reporta la ganancia en 202106 (resumen.csv, ganancia_por_envios.csv, curva_ganancia.csv)
#
# Diferencias con H64 (wf-epic.R): optimiza ganancia en vez de AUC, undersampling 3% en la BO,
# kmaldicion 4, 12 puntos al azar + 20 de bayesiana, deja internet y usa 10 semillas finales.
# Como H64 y rare64 aprenden distinto, sus rankings se complementan en el ensamble.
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
yaml_parametros <- normalizePath("config_rare64.yaml", mustWork = TRUE)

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

dataset_train <- dataset[foto_mes %in% PARAM$train]
dataset_validate <- dataset[foto_mes %in% PARAM$validate]
dfuture <- dataset[foto_mes %in% PARAM$future]   # datos del futuro, para aplicar el modelo
rm(dataset); gc(full = TRUE, verbose = FALSE)

dataset_train[, .N, list(foto_mes, clase_ternaria)]

# Particion estratificada por clase: 70% fold 1 (entrena la BO) y 30% fold 2.
particionar(dataset_train,
  division = c(PARAM$training_pct, 100L - PARAM$training_pct),
  agrupa = "clase_ternaria",
  seed = PARAM$semilla_primigenia # aqui se usa SU semilla
)

# Datos de entrenamiento de la BO: fold 1 (70%) de los meses de train, con el 3% de los
# CONTINUA y todas las bajas.

set.seed(PARAM$semilla_primigenia, kind = "L'Ecuyer-CMRG")
dataset_train[, azar := runif(nrow(dataset_train))]
dataset_train[, training := 0L]

dataset_train[
  foto_mes %in% PARAM$train & fold == 1 &
    (azar <= PARAM$trainingstrategy$undersampling | clase_ternaria %in% c("BAJA+1", "BAJA+2")),
  training := 1L
]

# los campos que se van a utilizar

campos_buenos <- setdiff(
  colnames(dataset_train),
  c("clase_ternaria", "clase01", "fold", "azar", "training")
)
cat("Columnas para entrenar:", length(campos_buenos), "(la diapositiva dice 762)\n")

# Esta matriz con el fold 2 queda armada, pero mas abajo se reemplaza por la de 202104:
# la BO termina midiendo en el mes 202104 completo.
validate_matrix <- data.matrix(dataset_train[fold == 2L, campos_buenos, with = FALSE])

bitacora("Training meses")

# Cada corrida de la BO arranca con un log limpio:
# si ya existe BO_log.txt, se archiva con fecha y hora en el nombre
giter <- 0

if (file.exists("BO_log.txt")) {
  archivo_viejo <- paste0("BO_log_", format(Sys.time(), "%Y%m%d_%H%M%S"), ".txt")
  file.rename("BO_log.txt", archivo_viejo)
  cat("BO_log.txt anterior archivado como", archivo_viejo, "\n")
}

# genero numeros primos
primos <- generate_primes(min = 100000, max = 1000000)

set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")  # inicializo con mi primer semilla

# Semillas de la BO: kmaldicion x ksemillerio = 4 x 32 = 128 primos sorteados con la primigenia.
sem_qty <- PARAM$hyperparametertuning$kmaldicion * PARAM$hyperparametertuning$ksemillerio
PARAM$semillas_BO <- sample(primos, sem_qty)
PARAM$semillas_BO
bitacora("Bayesian Optimization semillas")

# En el argumento x llegan los parametros de la bayesiana

# Estimar_lightgbm_one: entrena un LightGBM por semilla con los hiperparametros xs, predice 202104
# y suma las probabilidades (semillerio). Devuelve la ganancia y datos de los arboles.
Estimar_lightgbm_one <- function(xs, subiter, semillas_local) {

  # x pisa (o agrega) a param_fijos
  param_completo <- modifyList(PARAM$lgbm$param_fijos, xs)
  xx <- copy(param_completo)

  tb_pred <- copy( dvalidate[, list( gan )])
  tb_pred[, prob:= 0.0 ]

  kpi <- list()
  kpi$arb_real <- c()
  kpi$hojas_total <- c()
  kpi$vhojas <- list()

  for( isem in seq_along(semillas_local)) {

    sem <- semillas_local[isem]
    param_completo$seed <- sem
    # entreno LightGBM
    modelo <- lgb.train(
      data= dtrain,
      param= param_completo
    )

    # Topologia del arbol
    lgb.save( modelo, file= "modelito.txt")
    kpi$res <- system( paste0( "grep leaf_value ", "modelito.txt",  " | wc" ), intern=TRUE )
    kpi$res1 <- strsplit( trimws(gsub("\\s+", " ", kpi$res)), " " )
    kpi$arb_real <- c( kpi$arb_real, as.integer( kpi$res1[[1]][1] ) )
    kpi$hojas_total <- c( kpi$hojas_total, as.integer( kpi$res1[[1]][2] ) )
    kpi$res2 <- system( "grep leaf_value modelito.txt | awk '{print NF}' " , intern=TRUE )
    kpi$vhojas[[isem]] <- unlist( as.integer( strsplit( trimws(gsub("\\s+", " ", kpi$res2)), " " ) ))

    # aplico a los datos de validacion
    prediccion <- predict(
      object= modelo,
      newdata= validate_matrix,
      num_iteration= param_completo$num_iterations
    )

    tb_pred[, prob:= prob + prediccion ]  # acumulo semillerio
  }

  # Ganancia del semillerio: ordeno por probabilidad, acumulo y suavizo con media movil de 1001.
  setorder( tb_pred, -prob)
  tb_pred[, gan_acum := cumsum(gan)]
  tb_pred[, gan_suave := frollmean(gan_acum, n=1001, align="center", na.rm=TRUE)]
  ganancia_max <- tb_pred[, max(gan_suave, na.rm=TRUE)]

  # La metrica que maximiza rare64 es la ganancia maxima suavizada en 202104.
  xx$columnas <- ncol(dtrain)
  xx$registros <- nrow(dtrain)
  xx$validate <- nrow(validate_matrix)

  xx$ksemillerio <- length( semillas_local )
  xx$arbolitos <- mean(kpi$arb_real)
  xx$hojas_min <-  mean(unlist(lapply(kpi$vhojas,min)))
  xx$hojas_mean <- mean(unlist(lapply(kpi$vhojas,mean)))
  xx$hojas_max <- mean(unlist(lapply(kpi$vhojas,max)))
  xx$hojas_total <- sum(kpi$hojas_total)

  xx$subiter <- subiter
  xx$iter <- giter
  xx$metrica <-ganancia_max

  return(xx)
}

# Estimar_lightgbm: la funcion que maximiza la bayesiana. Evalua con 32 semillas; si el punto
# supera al mejor lo reevalua con 3 tandas mas y se queda con el MENOR valor (kmaldicion 4),
# para no premiar un punto que salio bien solo por suerte. Cada punto queda en BO_log.txt.
Estimar_lightgbm <- function(xs) {

  flush.console()
  giter <<- giter + 1

  semillas_local <- PARAM$semillas_BO[ seq(PARAM$hyperparametertuning$ksemillerio) ]
  res1 <- Estimar_lightgbm_one( xs, 1, semillas_local)

  cat( res1$metrica, "\t" )
  if( res1$metrica > GLOBAL_metrica_mayor &
      PARAM$hyperparametertuning$kmaldicion > 1 ) {

    menor <- res1$metrica
    for( i in 2:PARAM$hyperparametertuning$kmaldicion ) {

      desde <- PARAM$hyperparametertuning$ksemillerio * (i-1) + 1
      hasta <- desde + PARAM$hyperparametertuning$ksemillerio  - 1
      semillas_local <- PARAM$semillas_BO[ desde:hasta ]

      res <- Estimar_lightgbm_one( xs, i, semillas_local)
      cat( res$metrica, "\t" )
      if( res$metrica < menor ) {
          menor <- res$metrica
          res1 <- copy( res )
      }
    }
  }
  cat( "\n" )

  if( res1$metrica  > GLOBAL_metrica_mayor )  GLOBAL_metrica_mayor <<-  res1$metrica

  loguear(res1, "BO_log.txt")
  bitacora(paste0("Bayesian Optimization  iter= ", res1$iter ) )
  set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")  # le reordeno a mlr3MBO
  return( list( metrica = res1$metrica) )
}

# dejo los datos de training en el formato que necesita LightGBM

dtrain <- lgb.Dataset(
  data = data.matrix(dataset_train[training == 1L, campos_buenos, with = FALSE]),
  label = dataset_train[training == 1L, clase01],
  free_raw_data = FALSE
)

nrow(dtrain)
ncol(dtrain)
gc(full= TRUE, verbose= FALSE)
bitacora("dtrain creado")

dvalidate <- dataset_validate
dvalidate[, gan := ifelse(clase_ternaria == "BAJA+2", 1.0725, -0.0275)]
validate_matrix <- data.matrix(dvalidate[, campos_buenos, with = FALSE])
gc(full= TRUE, verbose= FALSE)
bitacora("validate_matrix creada")

t0_bo <- Sys.time()

# Aqui comienza la configuracion de la Bayesian Optimization

# en este archivo quedan la evolucion binaria de la BO
kbayesiana <- "bayesiana.RDATA"

funcion_optimizar <- Estimar_lightgbm # la funcion que voy a maximizar

objective <- ObjectiveRFun$new(
  fun = funcion_optimizar,
  domain = PARAM$hypeparametertuning$hs,
  codomain = ps(metrica = p_dbl(tags = "maximize")),
  id = "BO_lightgbm"
)


# Termina despues de 12 puntos al azar + 20 de bayesiana = 32 evaluaciones.
instance <- OptimInstanceBatchSingleCrit$new(
  objective = objective,
  terminator = trm("evals", n_evals = PARAM$hyperparametertuning$init + PARAM$hyperparametertuning$iteraciones)
)


# Sustituto kriging + mejora esperada, igual que en wf-epic.R.
surrogate <- srlrn(lrn("regr.km",
  optim.method = "BFGS",
  nugget.estim = TRUE,
  control = list(trace = FALSE)))

acq_function <- acqf("ei")                 # expected improvement

acq_optimizer <- acqo(
  optimizer = opt("random_search", batch_size = 1000),
  terminator = trm("evals", n_evals = 1000)
)

optimizer <- opt("mbo",
  loop_function = bayesopt_ego,
  surrogate = surrogate,
  acq_function = acq_function,
  acq_optimizer = acq_optimizer
)

bitacora("Bayesian Optimization configured")

bitacora("Bayesian Optimization START")
GLOBAL_metrica_mayor <- -Inf
# mlr3mbo no toma el init del yaml (por defecto haria 4 x 2 = 8 puntos al azar), asi que
# los 12 puntos iniciales se evaluan a mano con un diseno de hipercubo latino.
set.seed(PARAM$semilla_primigenia, kind = "L'Ecuyer-CMRG")
instance$eval_batch(paradox::generate_design_lhs(instance$search_space, n = PARAM$hyperparametertuning$init)$data)
bayesiana_salida <- optimizer$optimize(instance)
stopifnot(nrow(instance$archive$data) == PARAM$hyperparametertuning$init + PARAM$hyperparametertuning$iteraciones)
bitacora("Bayesian Optimization END")

# Control: tienen que ser 32 evaluaciones.
cat("Evaluaciones de la BO:", nrow(instance$archive$data),
    "| esperadas:", PARAM$hyperparametertuning$init + PARAM$hyperparametertuning$iteraciones, "\n")

marcar_tiempo("bayesiana", t0_bo)


# cargo los mejores hiperparametros, que son los de mayor metrica
tb_bayesiana <- fread("BO_log.txt")
tb_bayesiana <- copy( tb_bayesiana)
setorder(tb_bayesiana, -metrica)
PARAM$out$lgbm$mejores_hiperparametros <- as.list(tb_bayesiana[1])

param_final <- modifyList(PARAM$lgbm$param_fijos,
  PARAM$out$lgbm$mejores_hiperparametros)


# libero la memoria de la BO
rm(list = Filter(exists, c("dtrain", "dvalidate", "validate_matrix"))); gc(full = TRUE, verbose = FALSE)

# Ajuste por undersampling: la BO uso 3% de CONTINUA y el modelo final usa 10%, o sea 3.33 veces
# mas filas. min_sum_hessian_in_leaf se multiplica por 0.10 / 0.03 para que las hojas sigan
# teniendo un tamano equivalente.

if( PARAM$trainingstrategy$hp_conversion == TRUE ) {
  param_final$min_sum_hessian_in_leaf <- param_final$min_sum_hessian_in_leaf  *
    ( PARAM$trainingstrategy$undersampling_final / PARAM$trainingstrategy$undersampling )
}

print(tb_bayesiana[1,
  list(num_iterations, num_leaves, learning_rate,
    min_sum_hessian_in_leaf,
    metrica)])
bitacora("Final Training housekeeping")

# genero numeros primos
primos <- generate_primes(min = 100000, max = 1000000)

set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")  # inicializo con mi primer semilla

# Semillas de la BO: kmaldicion x ksemillerio = 4 x 32 = 128 primos sorteados con la primigenia.
PARAM$semillas_final <- sample(primos, PARAM$semillas_finales_n)
PARAM$semillas_final
bitacora("Final Training semillas")

bitacora("Final Training START")
X_future <- data.matrix(dfuture[, campos_buenos, with = FALSE])
prob_semillas <- matrix(NA_real_, nrow = nrow(X_future), ncol = length(PARAM$semillas_final))

t0_prod <- Sys.time()
lista_importancia <- list()
tiempos_semillas <- list()

set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")  # inicializo con mi primer semilla
# MODELO FINAL. Ojo: se entrena con los meses de train (201901 a 202102, los dos folds), no con
# train_final. El 10% de los CONTINUA y todas las bajas.
dataset_train[, azar := runif(.N)]
dataset_train_sample <- dataset_train[
  azar <= PARAM$trainingstrategy$undersampling_final | clase_ternaria %in% c("BAJA+1", "BAJA+2")
]

dtrain_final <- lgb.Dataset(
  data= data.matrix(dataset_train_sample[, campos_buenos, with = FALSE]),
  label= dataset_train_sample[, clase01]
)


# Un modelo por semilla; cada uno predice 202106 y se guarda en una columna.
for (j in seq_along(PARAM$semillas_final)) {
  sem <- PARAM$semillas_final[j]
  t1 <- Sys.time()

  param_semilla <- param_final
  param_semilla$seed <- sem

  modelo_final <- lgb.train(
    data= dtrain_final,
    param= param_semilla
  )

  imp <- lgb.importance(modelo_final)
  imp[, semilla := sem]
  lista_importancia[[j]] <- imp


  # aplico el modelo a los datos del futuro
  prob_semillas[, j] <- predict(modelo_final, X_future)
  rm(modelo_final); gc(verbose = FALSE)
  dt_semilla <- round(as.numeric(Sys.time() - t1, units = "mins"), 2)
  tiempos_semillas[[j]] <- data.table(semilla = sem, minutos = dt_semilla)
  cat("Semilla", sem, "lista en", dt_semilla, "min\n")
  bitacora(paste0("Final Training  iter= ", j ) )
}

prob_final <- rowMeans(prob_semillas)
saveRDS(prob_semillas, paste0("prob_", PARAM$future, "_por_semilla.rds"))

tb_importancia <- rbindlist(lista_importancia)
tb_importancia_prom <- tb_importancia[, list(
  Gain_prom = mean(Gain), Gain_sd = sd(Gain),
  Cover_prom = mean(Cover), Frequency_prom = mean(Frequency)
), by = Feature]

setorder(tb_importancia_prom, -Gain_prom)
fwrite(tb_importancia, "feature_importance_por_semilla.csv")
fwrite(tb_importancia_prom, "feature_importance_promedio.csv")
fwrite(rbindlist(tiempos_semillas), "tiempos_por_semilla.csv")
marcar_tiempo("produccion_semillerio", t0_prod)
bitacora("Final Training END")

# RESULTADOS EN 202106 (el mes tiene clase, asi que se puede medir).
auc_rank <- function(y, p) {
  r <- frank(p, ties.method = "average")
  n1 <- sum(y == 1); n0 <- sum(y == 0)
  (sum(r[y == 1]) - n1 * (n1 + 1) / 2) / (n1 * n0)
}

# ganancia de cada cliente del future (en el orden de dfuture)
gan_cliente <- ifelse(dfuture$clase_ternaria == "BAJA+2", 1072500, -27500)

# ganancia maxima de cada semilla, para ver la variabilidad
gan_max_semilla <- sapply(seq_along(PARAM$semillas_final), function(j) max(cumsum(gan_cliente[order(-prob_semillas[, j])])))

# calculo la ganancia en los datos del futuro para todos los cortes (ensamble de las semillas)
tb_prediccion <- dfuture[, list(numero_de_cliente, foto_mes, clase_ternaria)]
tb_prediccion[, prob := prob_final]
tb_prediccion[, gan := ifelse(clase_ternaria == "BAJA+2", 1072500, -27500)]
auc_test <- auc_rank(dfuture$clase01, prob_final)

setorder(tb_prediccion, -prob)
tb_prediccion[, ganancia_acumulada := cumsum(gan)]
tb_prediccion[, gan_suave := frollmean(ganancia_acumulada, n=1001, align="center", na.rm=TRUE)]
tb_prediccion[, pos := sequence(.N)]

# ganancia_max <- tb_prediccion[, max(ganancia_acumulada)]
ganancia_max <- tb_prediccion[, max(gan_suave, na.rm=TRUE)]
envios_max <- tb_prediccion[which.max(gan_suave), pos]

cat("\n================ resultado en el mes future ================\n")
cat("Columnas para entrenar:        ", length(campos_buenos), "\n")
cat("AUC en validacion (BO):        ", round(tb_bayesiana[1, metrica], 5), "\n")
cat("AUC en future (ensamble):      ", round(auc_test, 5), "(target BAJA+1 y BAJA+2)\n")
cat("Mejores hiperparametros:        num_iterations =", tb_bayesiana[1, num_iterations],
    "| num_leaves =", tb_bayesiana[1, num_leaves],
    "| min_sum_hessian_in_leaf =", signif(tb_bayesiana[1, min_sum_hessian_in_leaf], 4), "\n")
cat("GANANCIA MAXIMA SUAVE (ensamble):    ", format(ganancia_max, big.mark = ".", scientific = FALSE), "\n")
cat("CANTIDAD DE ENVIOS (maximo):   ", envios_max, "\n")
cat("Ganancia maxima por semilla:    media", format(round(mean(gan_max_semilla)), big.mark = ".", scientific = FALSE),
    "| desvio", format(round(sd(gan_max_semilla)), big.mark = ".", scientific = FALSE), "\n")

notificar( ganancia_max )
bitacora("Final Training Resultados Reportar")

# ganancia en los cortes de la plantilla y en el maximo
envios <- sort(unique(c(PARAM$cortes, envios_max)))
tabla_gan <- data.table(
  envios = envios,
  ganancia = sapply(envios, function(e) tb_prediccion[1:e, sum(gan)])
)
tabla_gan[, ganancia_M := ganancia / 1e6]
tabla_gan[, es_el_maximo := envios == envios_max]
print(tabla_gan)

fwrite(tabla_gan, "ganancia_por_envios.csv")
fwrite(tb_prediccion[, list(pos, prob, gan, ganancia_acumulada)], "curva_ganancia.csv")
fwrite(data.table(
  columnas = length(campos_buenos), auc_validacion_BO = tb_bayesiana[1, metrica], auc_202106 = auc_test,
  num_iterations = tb_bayesiana[1, num_iterations], num_leaves = tb_bayesiana[1, num_leaves],
  min_sum_hessian_in_leaf = tb_bayesiana[1, min_sum_hessian_in_leaf],
  ganancia_maxima = ganancia_max, envios_en_el_maximo = envios_max), "resumen.csv")
cat("\nArchivos guardados en", getwd(), "\n")

marcar_tiempo("TOTAL", t_inicio_total)
tiempos_tb <- data.table(etapa = names(tiempos), minutos = round(unlist(tiempos), 2))
fwrite(tiempos_tb, "tiempos_ejecucion.csv")
print(tiempos_tb)
bitacora("Final Training Resultados Cortes")

# Tabla de referencia: ganancia en cortes FIJOS (ensamble y por semilla) en 202106
# Ganancia en cortes fijos para el ensamble de semillas y para cada semilla por separado:
# muestra cuanto varia el resultado solo por cambiar la semilla.
cortes_ref <- sort(unique(c(PARAM$cortes, 10600, 12000)))

# ganancia acumulada de cada semilla (filas = ranking, columnas = semillas)
gan_acum_semilla <- sapply(seq_along(PARAM$semillas_final), function(j) {
  cumsum(gan_cliente[order(-prob_semillas[, j])])
})

tabla_ref <- data.table(
  envios            = cortes_ref,
  ensamble_M        = tb_prediccion$ganancia_acumulada[cortes_ref] / 1e6,
  semilla_media_M   = sapply(cortes_ref, function(e) mean(gan_acum_semilla[e, ])) / 1e6,
  semilla_sd_M      = sapply(cortes_ref, function(e) sd(gan_acum_semilla[e, ])) / 1e6,
  semilla_min_M     = sapply(cortes_ref, function(e) min(gan_acum_semilla[e, ])) / 1e6,
  semilla_max_M     = sapply(cortes_ref, function(e) max(gan_acum_semilla[e, ])) / 1e6
)

# rango de envios donde el ensamble queda a menos de 1 desvio por semilla del maximo
sd_ref <- mean(tabla_ref$semilla_sd_M)
max_ens <- max(tb_prediccion$ganancia_acumulada) / 1e6
cat("Maximo del ensamble:", round(max_ens, 2), "M | desvio medio por semilla:", round(sd_ref, 2), "M\n")
cat("Cortes a menos de 1 desvio del maximo:",
    paste(tabla_ref[ensamble_M >= max_ens - sd_ref, envios], collapse = ", "), "\n\n")

print(tabla_ref[, lapply(.SD, round, 2), .SDcols = names(tabla_ref)])
fwrite(tabla_ref, "tabla_referencia_cortes_fijos.csv")

bitacora("Fin")



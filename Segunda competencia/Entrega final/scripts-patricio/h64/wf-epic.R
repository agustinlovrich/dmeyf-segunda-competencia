# comp02_fijos: agrega sobre el wf-epic anterior -> hp_fijos (sin BO), tends (promedios 6 meses), canaritos,
# curva_arboles y corte ante errores. Todo se activa desde el yaml.
# wf-epic de la catedra (Juani) + DOS cambios: pesos por mes (bloque 'pesos' del yaml) y meses a sacar antes del FE (meses_quitar).
# Sin esos bloques (o con esquema 'ninguno') es identico al wf-epic original.
# wf-epic de la catedra (germandasr/DMEyF_Exp_Colaborativos/wf-epic), pasado a script por armar_epic.py
# instala solo lo que falta (la primera vez puede tardar)
paquetes <- c("data.table", "R.utils", "rlist", "rlang", "primes", "bbotk", "mlr3", "mlr3mbo", "mlr3learners", "DiceKriging", "lightgbm")
faltan <- paquetes[!sapply(paquetes, requireNamespace, quietly = TRUE)]
if (length(faltan) > 0) install.packages(faltan, repos = "https://cloud.r-project.org")

# limpio la memoria
rm(list = ls(all.names = TRUE)) # remove all objects
gc(full = TRUE, verbose = FALSE) # garbage collection

library(data.table)
library(R.utils)
library(rlist)
library(rlang)
library(primes)
library(bbotk)
library(mlr3)
library(mlr3mbo)
library(mlr3learners)
# library(paradox)
library(DiceKriging)
library(lightgbm)

RNGkind("L'Ecuyer-CMRG") # generador de la plantilla, fijo para todo el script
options(scipen = 999)

if( !exists("envg") ) envg <- env()  # global environment 
envg$interrupcion <- FALSE

# Inteligencia atrapar  Aborts

options(
interrupt = function() {
  cat( "interrupcion")
  envg$interrupcion <- TRUE
  cat( "\n",
   file = "z-Rinterrupt.txt",
   append = TRUE
  )
},

error = function() {
  traceback(20)
  options(error = NULL)

  cat( "\n",
   file = "z-Roptionerror.txt",
   append = TRUE
  )
  
  if( envg$interrupcion == FALSE )
  {
    t <- format(Sys.time(), "%Y%m%d %H%M%S")
    cat( t, "\n",
      file = "z-Rabort.txt",
      append = TRUE
    )

    arch <- "z-Rcanresume.txt"
    if( file.exists( arch ) )  file.remove( arch )
  }

  #stop("exiting after script error")
}
)

# AGREGADO: ante un error se corta con status 1 (el manejador de arriba dejaba seguir el script)
options(error = function() { traceback(20); cat("ERROR: corto la corrida\n"); quit(save = "no", status = 1) })

notificar <- function( mensaje ) {
  invisible(NULL)  # notificacion externa desactivada
}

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
  if (requireNamespace("ulimit", quietly = TRUE)) ulimit::memory_limit( MemTotal )
}

action_limitar_memoria( 4 )  # 4 GB para el OS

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

yaml_parametros <- "config-epic.yaml"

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

#etapas
PARAM$etapa$dataquality <- config$etapa$dataquality
PARAM$etapa$datadrifting <- config$etapa$datadrifting
PARAM$etapa$FEintrames <- config$etapa$FEintrames
PARAM$etapa$FEhistlags <- config$etapa$FEhistlags
PARAM$etapa$FEhisttends <- config$etapa$FEhisttends


# produccion
PARAM$train_final <- config$produccion$train_final
PARAM$future <-  config$produccion$future
PARAM$BO_ranking <- config$produccion$ranking_BO
PARAM$cortes <- config$produccion$cortes
PARAM$undersampling_final <- config$produccion$undersampling_final
PARAM$hp_conversion <- config$produccion$hp_conversion

# training y future
PARAM$semilla_primigenia <- config$training$semilla_primigenia
PARAM$train <- config$training$train
PARAM$validate <- config$training$validate
PARAM$trainingstrategy$undersampling <- config$training$undersampling

PARAM$hyperparametertuning$kmaldicion <- config$bayesian$kmaldicion       # se va a quedar con el menor
PARAM$hyperparametertuning$ksemillerio <- config$bayesian$ksemillerio     # con 1 y 1 hay una sola particion y una sola semilla en la busqueda
PARAM$hyperparametertuning$repe <- config$bayesian$repe
PARAM$hyperparametertuning$iteraciones_inteligentes <-config$bayesian$iteraciones_inteligentes      # iteraciones bayesianas INTELIGENTES
PARAM$hyperparametertuning$metrica <-config$bayesian$metrica      # iteraciones bayesianas INTELIGENTES

PARAM$notify <- config$notify
PARAM$pesos <- config$pesos   # AGREGADO: pesos por mes (NULL o esquema 'ninguno' = Epic tal cual)

# Aqui se cargan los bordes de los hiperparametros de la BO
# Construir el espacio usando todas las entradas de bayesian$hs.

PARAM$hypeparametertuning$hs <- do.call(
  paradox::ps,
  config$lgbm$hs
)

hiperparam <- as.data.table(PARAM$hypeparametertuning$hs)[["id"]]
PARAM$hyperparametertuning$init <- 4 * length( hiperparam )

PARAM

# chequeamos q existan directorios
if (!dir.exists(PARAM$data_dir)) {
  stop("No existe el directorio de datasets: ", PARAM$data_dir)
}

if (!dir.exists(PARAM$exp_dir)) {
  stop("No existe el directorio de experimentos: ", PARAM$exp_dir)
}

PARAM$experimento <- config$exp_name

# diapositiva: produccion con 10 semillas
PARAM$semillas_finales_n <- config$produccion$semillas_finales  

# Parametros LightGBM

# parametros fijos del LightGBM que se pisaran con la parte variable de la BO
PARAM$lgbm$param_fijos <- config$lgbm$fijos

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


# carpeta de trabajo
dir.create(file.path(PARAM$exp_dir, PARAM$experimento), showWarnings = FALSE, recursive = TRUE)
file.copy( yaml_parametros, file.path(PARAM$exp_dir, PARAM$experimento), overwrite= TRUE)
setwd(file.path(PARAM$exp_dir, PARAM$experimento))

# lectura del dataset (solo hasta el mes del future: no hace falta mas)
dataset <- fread(archivo_ternaria, stringsAsFactors = TRUE)
stopifnot("clase_ternaria" %in% colnames(dataset))
setorder(dataset, numero_de_cliente, foto_mes)
cat("Meses:", paste(sort(unique(dataset$foto_mes)), collapse = ", "), "|", nrow(dataset), "filas x", ncol(dataset), "columnas\n")
bitacora("Dataset lectura")
# campos a quitar ANTES del feature engineering (parametro agregado; vacio = Epic tal cual)
if (length(config$campos_quitar) > 0) {
  q <- intersect(unlist(config$campos_quitar), colnames(dataset))
  stopifnot(length(q) == length(unlist(config$campos_quitar)))
  dataset[, (q) := NULL]
  cat("Campos quitados:", q, "
"); bitacora(paste("Campos quitados:", paste(q, collapse = " ")))
}

# AGREGADO: meses que se SACAN del dataset antes del feature engineering (el mes y sus lags no existen; vacio = Epic tal cual)
if (length(config$meses_quitar) > 0) {
  mq <- unlist(config$meses_quitar)
  stopifnot(!any(c(PARAM$train, PARAM$train_final, PARAM$validate, PARAM$future) %in% mq))
  n0 <- nrow(dataset)
  dataset <- dataset[!(foto_mes %in% mq)]
  cat("Meses quitados antes del FE:", paste(mq, collapse = " "), "| filas", n0, "->", nrow(dataset), "\n")
  bitacora(paste("Meses quitados antes del FE:", paste(mq, collapse = " ")))
}

# AGREGADO: se define aca porque tambien se usa con dataquality: FALSE
campos_excluidos <- config$training$campos_excluidos

if( PARAM$etapa$dataquality ) {

  # campos_excluidos <- c("numero_de_cliente", "foto_mes", "clase_ternaria")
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
}

# meses que me interesan para el ajuste de variables monetarias
vfoto_mes <- c(
  201901, 201902, 201903, 201904, 201905, 201906,
  201907, 201908, 201909, 201910, 201911, 201912,
  202001, 202002, 202003, 202004, 202005, 202006,
  202007, 202008, 202009, 202010, 202011, 202012,
  202101, 202102, 202103, 202104, 202105, 202106,
  202107, 202108, 202109
)

# momento 1.0  31-dic-2020 a las 23:59
vIPC <- c(
  1.9903030878, 1.9174403544, 1.8296186587,
  1.7728862972, 1.7212488323, 1.6776304408,
  1.6431248196, 1.5814483345, 1.4947526791,
  1.4484037589, 1.3913580777, 1.3404220402,
  1.3154288912, 1.2921698342, 1.2472681797,
  1.2300475145, 1.2118694724, 1.1881073259,
  1.1693969743, 1.1375456949, 1.1065619600,
  1.0681100000, 1.0370000000, 1.0000000000,
  0.9680542110, 0.9344152616, 0.8882274350,
  0.8532444140, 0.8251880213, 0.8003763543,
  0.7763107219, 0.7566381305, 0.7289384687
)

vdolar_blue <- c(
   39.045455,  38.402500,  41.639474,
   44.274737,  46.095455,  45.063333,
   43.983333,  54.842857,  61.059524,
   65.545455,  66.750000,  72.368421,
   77.477273,  78.191667,  82.434211,
  101.087500, 126.236842, 125.857143,
  130.782609, 133.400000, 137.954545,
  170.619048, 160.400000, 153.052632,
  157.900000, 149.780952, 143.615385,
  146.250000, 153.550000, 162.000000,
  178.478261, 180.878788, 184.357143
)

vdolar_oficial <- c(
   38.430000,  39.428000,  42.542105,
   44.354211,  46.088636,  44.955000,
   43.751429,  54.650476,  58.790000,
   61.403182,  63.012632,  63.011579,
   62.983636,  63.580556,  65.200000,
   67.872000,  70.047895,  72.520952,
   75.324286,  77.488500,  79.430909,
   83.134762,  85.484737,  88.181667,
   91.474000,  93.997778,  96.635909,
   98.526000,  99.613158, 100.619048,
  101.619048, 102.569048, 103.781818
)

vUVA <- c(
  2.001408838932958,  1.950325472789153,  1.89323032351521,
  1.8247220405493787, 1.746027787673673,  1.6871348409529485,
  1.6361678865622313, 1.5927529755859773, 1.5549162794128493,
  1.4949100586391746, 1.4197729500774545, 1.3678188186372326,
  1.3136508617223726, 1.2690535173062818, 1.2381595983200178,
  1.211656735577568,  1.1770808941405335, 1.1570338657445522,
  1.1388769475653255, 1.1156993751209352, 1.093638313080772,
  1.0657171590878205, 1.0362173587708712, 1.0,
  0.9669867858358365, 0.9323750098728378, 0.8958202912590305,
  0.8631993702994263, 0.8253893405524657, 0.7928918905364516,
  0.7666323845128089, 0.7428976357662823, 0.721615762047849
)

tb_indices <- as.data.table( list(
  "IPC" = vIPC,
  "dolar_blue" = vdolar_blue,
  "dolar_oficial" = vdolar_oficial,
  "UVA" = vUVA
  )
)

tb_indices[[ 'foto_mes' ]] <- vfoto_mes

tb_indices

drift_deflacion <- function(campos_monetarios) {
  cat( "inicio drift_deflacion()\n")

  dataset[tb_indices,
    on = c("foto_mes"),
    (campos_monetarios) := .SD * i.IPC,
    .SDcols = campos_monetarios
  ]

  cat( "fin drift_deflacion()\n")
}

# por como fueron armados los nombres de campos,
#  estos son los campos que expresan variables monetarias
campos_monetarios <- colnames(dataset)
campos_monetarios <- campos_monetarios[campos_monetarios %like%
  "^(m|Visa_m|Master_m|vm_m)"]

campos_monetarios

# ejecuto el Data Drifting
setorder( dataset, numero_de_cliente, foto_mes )

if( PARAM$etapa$datadrifting ) {
  bitacora("Data Drifting START")
  drift_deflacion(campos_monetarios)
  bitacora("Data Drifting END")
}

if( !require("lubridate")) install.packages("lubridate", repos = "http://cran.us.r-project.org")
require("lubridate")

# esta funcion atributos presentes existe debido a que las modalidades poseen datasets con distinta cantidad de campos
atributos_presentes <- function( patributos )
{
  atributos <- unique( patributos )
  comun <- intersect( atributos, colnames(dataset) )

  return(  length( atributos ) == length( comun ) )
}

# Esta es la parte que los alumnos deben desplegar todo su ingenio
# Agregar aqui sus PROPIAS VARIABLES manuales

AgregarVariables_IntraMes <- function(dataset) {
  cat( "inicio AgregarVariables_IntraMes()\n")
  gc(verbose= FALSE)
  # INICIO de la seccion donde se deben hacer cambios con variables nuevas

  # el mes 1,2, ..12
  if( atributos_presentes( c("foto_mes") ))
    dataset[, kmes := foto_mes %% 100]

  # creo un ctr_quarter que tenga en cuenta cuando
  # los clientes hace 3 menos meses que estan
  # ya que seria injusto considerar las transacciones medidas en menor tiempo
  if( atributos_presentes( c("ctrx_quarter") ))
    dataset[, ctrx_quarter_normalizado := as.numeric(ctrx_quarter) ]

  if( atributos_presentes( c("ctrx_quarter", "cliente_antiguedad") ))
    dataset[cliente_antiguedad == 1, ctrx_quarter_normalizado := ctrx_quarter * 5]

  if( atributos_presentes( c("ctrx_quarter", "cliente_antiguedad") ))
    dataset[cliente_antiguedad == 2, ctrx_quarter_normalizado := ctrx_quarter * 2]

  if( atributos_presentes( c("ctrx_quarter", "cliente_antiguedad") ))
    dataset[
      cliente_antiguedad == 3,
      ctrx_quarter_normalizado := ctrx_quarter * 1.2
    ]

   if(atributos_presentes(c("foto_mes")))
    dataset[,foto_mes_formato_fecha := as.Date(paste(substr(dataset$foto_mes,1,4),substr(dataset$foto_mes,5,6),"01",sep='-'))]

  #dataset$foto_mes_formato_fecha <<- as.Date(paste(substr(dataset$foto_mes,1,4),substr(dataset$foto_mes,5,6),"01",sep='-'))

  if(atributos_presentes(c("cantidad_total_transacciones"))){
   auxiliarmenos1 <- dataset[,list(numero_de_cliente,foto_mes_formato_fecha, cantidad_total_transacciones)]
   auxiliarmenos2 <- dataset[,list(numero_de_cliente,foto_mes_formato_fecha,cantidad_total_transacciones)]
   # auxiliarmenos1$foto_mes_formato_fecha <- as.Date(auxiliarmenos1$foto_mes_formato_fecha)
   # auxiliarmenos2$foto_mes_formato_fecha <- as.Date(auxiliarmenos2$foto_mes_formato_fecha)
   auxiliarmenos1$foto_mes_formato_fecha <- auxiliarmenos1$foto_mes_formato_fecha  %m-%  months(1)
   auxiliarmenos2$foto_mes_formato_fecha <- auxiliarmenos2$foto_mes_formato_fecha %m-% months(2)
   auxiliarmenos1$codigo <- paste(auxiliarmenos1$numero_de_cliente,auxiliarmenos1$foto_mes_formato_fecha,sep='-')
   auxiliarmenos2$codigo <- paste(auxiliarmenos2$numero_de_cliente,auxiliarmenos2$foto_mes_formato_fecha,sep='-')

   dataset[, codigo := paste(numero_de_cliente, foto_mes_formato_fecha, sep='-') ]

   dataset[ auxiliarmenos1,
            on = "codigo",
            transaccionesmenos1 := i.cantidad_total_transacciones ]

   dataset[ auxiliarmenos2,
            on = "codigo",
            transaccionesmenos2 := i.cantidad_total_transacciones ]

   dataset[, cantidad_total_transacciones_quarter := rowSums(cbind(cantidad_total_transacciones +
    transaccionesmenos1 + transaccionesmenos2),na.rm=T) ]

   dataset[, codigo := NULL ]
   dataset[, transaccionesmenos1 := NULL ]
   dataset[, transaccionesmenos2 := NULL ]
   dataset[, foto_mes_formato_fecha := NULL ]
   rm(auxiliarmenos1)
   rm(auxiliarmenos2)
  }


  if( atributos_presentes( c("cantidad_total_transacciones_quarter") ))
    dataset[, cantidad_total_transacciones_quarter_normalizado := cantidad_total_transacciones_quarter]

  if( atributos_presentes( c("cantidad_total_transacciones_quarter", "cliente_antiguedad") ))
    dataset[cliente_antiguedad == 1, cantidad_total_transacciones_quarter_normalizado := cantidad_total_transacciones_quarter * 5]

  if( atributos_presentes( c("cantidad_total_transacciones_quarter", "cliente_antiguedad") ))
    dataset[cliente_antiguedad == 2, cantidad_total_transacciones_quarter_normalizado := cantidad_total_transacciones_quarter * 2]

  if( atributos_presentes( c("cantidad_total_transacciones_quarter", "cliente_antiguedad") ))
    dataset[cliente_antiguedad == 3, cantidad_total_transacciones_quarter_normalizado := cantidad_total_transacciones_quarter * 1.2]

  # variable extraida de una tesis de maestria de Irlanda
  if( atributos_presentes( c("mpayroll", "cliente_edad") ))
    dataset[, mpayroll_sobre_edad := mpayroll / cliente_edad]

  # se crean los nuevos campos para MasterCard  y Visa,
  #  teniendo en cuenta los NA's
  # varias formas de combinar Visa_status y Master_status
  if( atributos_presentes( c("Master_status", "Visa_status") ))
  {
    dataset[, vm_status01 := pmax(Master_status, Visa_status, na.rm = TRUE)]
    dataset[, vm_status02 := Master_status + Visa_status]

    dataset[, vm_status03 := pmax(
      ifelse(is.na(Master_status), 10, Master_status),
      ifelse(is.na(Visa_status), 10, Visa_status)
    )]

    dataset[, vm_status04 := ifelse(is.na(Master_status), 10, Master_status)
      + ifelse(is.na(Visa_status), 10, Visa_status)]

    dataset[, vm_status05 := ifelse(is.na(Master_status), 10, Master_status)
      + 100 * ifelse(is.na(Visa_status), 10, Visa_status)]

    dataset[, vm_status06 := ifelse(is.na(Visa_status),
      ifelse(is.na(Master_status), 10, Master_status),
      Visa_status
    )]

    dataset[, mv_status07 := ifelse(is.na(Master_status),
      ifelse(is.na(Visa_status), 10, Visa_status),
      Master_status
    )]
  }


  # combino MasterCard y Visa
  if( atributos_presentes( c("Master_mfinanciacion_limite", "Visa_mfinanciacion_limite") ))
    dataset[, vm_mfinanciacion_limite := rowSums(cbind(Master_mfinanciacion_limite, Visa_mfinanciacion_limite), na.rm = TRUE)]

  if( atributos_presentes( c("Master_Fvencimiento", "Visa_Fvencimiento") ))
    dataset[, vm_Fvencimiento := pmin(Master_Fvencimiento, Visa_Fvencimiento, na.rm = TRUE)]

  if( atributos_presentes( c("Master_Finiciomora", "Visa_Finiciomora") ))
    dataset[, vm_Finiciomora := pmin(Master_Finiciomora, Visa_Finiciomora, na.rm = TRUE)]

  if( atributos_presentes( c("Master_msaldototal", "Visa_msaldototal") ))
    dataset[, vm_msaldototal := rowSums(cbind(Master_msaldototal, Visa_msaldototal), na.rm = TRUE)]

  if( atributos_presentes( c("Master_msaldopesos", "Visa_msaldopesos") ))
    dataset[, vm_msaldopesos := rowSums(cbind(Master_msaldopesos, Visa_msaldopesos), na.rm = TRUE)]

  if( atributos_presentes( c("Master_msaldodolares", "Visa_msaldodolares") ))
    dataset[, vm_msaldodolares := rowSums(cbind(Master_msaldodolares, Visa_msaldodolares), na.rm = TRUE)]

  if( atributos_presentes( c("Master_mconsumospesos", "Visa_mconsumospesos") ))
    dataset[, vm_mconsumospesos := rowSums(cbind(Master_mconsumospesos, Visa_mconsumospesos), na.rm = TRUE)]

  if( atributos_presentes( c("Master_mconsumosdolares", "Visa_mconsumosdolares") ))
    dataset[, vm_mconsumosdolares := rowSums(cbind(Master_mconsumosdolares, Visa_mconsumosdolares), na.rm = TRUE)]

  if( atributos_presentes( c("Master_mlimitecompra", "Visa_mlimitecompra") ))
    dataset[, vm_mlimitecompra := rowSums(cbind(Master_mlimitecompra, Visa_mlimitecompra), na.rm = TRUE)]

  if( atributos_presentes( c("Master_madelantopesos", "Visa_madelantopesos") ))
    dataset[, vm_madelantopesos := rowSums(cbind(Master_madelantopesos, Visa_madelantopesos), na.rm = TRUE)]

  if( atributos_presentes( c("Master_madelantodolares", "Visa_madelantodolares") ))
    dataset[, vm_madelantodolares := rowSums(cbind(Master_madelantodolares, Visa_madelantodolares), na.rm = TRUE)]

  if( atributos_presentes( c("Master_fultimo_cierre", "Visa_fultimo_cierre") ))
    dataset[, vm_fultimo_cierre := pmax(Master_fultimo_cierre, Visa_fultimo_cierre, na.rm = TRUE)]

  if( atributos_presentes( c("Master_mpagado", "Visa_mpagado") ))
    dataset[, vm_mpagado := rowSums(cbind(Master_mpagado, Visa_mpagado), na.rm = TRUE)]

  if( atributos_presentes( c("Master_mpagospesos", "Visa_mpagospesos") ))
    dataset[, vm_mpagospesos := rowSums(cbind(Master_mpagospesos, Visa_mpagospesos), na.rm = TRUE)]

  if( atributos_presentes( c("Master_mpagosdolares", "Visa_mpagosdolares") ))
    dataset[, vm_mpagosdolares := rowSums(cbind(Master_mpagosdolares, Visa_mpagosdolares), na.rm = TRUE)]

  if( atributos_presentes( c("Master_fechaalta", "Visa_fechaalta") ))
    dataset[, vm_fechaalta := pmax(Master_fechaalta, Visa_fechaalta, na.rm = TRUE)]

  if( atributos_presentes( c("Master_mconsumototal", "Visa_mconsumototal") ))
    dataset[, vm_mconsumototal := rowSums(cbind(Master_mconsumototal, Visa_mconsumototal), na.rm = TRUE)]

  if( atributos_presentes( c("Master_cconsumos", "Visa_cconsumos") ))
    dataset[, vm_cconsumos := rowSums(cbind(Master_cconsumos, Visa_cconsumos), na.rm = TRUE)]

  if( atributos_presentes( c("Master_cadelantosefectivo", "Visa_cadelantosefectivo") ))
    dataset[, vm_cadelantosefectivo := rowSums(cbind(Master_cadelantosefectivo, Visa_cadelantosefectivo), na.rm = TRUE)]

  if( atributos_presentes( c("Master_mpagominimo", "Visa_mpagominimo") ))
    dataset[, vm_mpagominimo := rowSums(cbind(Master_mpagominimo, Visa_mpagominimo), na.rm = TRUE)]

  # a partir de aqui juego con la suma de Mastercard y Visa
  if( atributos_presentes( c("Master_mlimitecompra", "vm_mlimitecompra") ))
    dataset[, vmr_Master_mlimitecompra := Master_mlimitecompra / vm_mlimitecompra]

  if( atributos_presentes( c("Visa_mlimitecompra", "vm_mlimitecompra") ))
    dataset[, vmr_Visa_mlimitecompra := Visa_mlimitecompra / vm_mlimitecompra]

  if( atributos_presentes( c("vm_msaldototal", "vm_mlimitecompra") ))
    dataset[, vmr_msaldototal := vm_msaldototal / vm_mlimitecompra]

  if( atributos_presentes( c("vm_msaldopesos", "vm_mlimitecompra") ))
    dataset[, vmr_msaldopesos := vm_msaldopesos / vm_mlimitecompra]

  if( atributos_presentes( c("vm_msaldopesos", "vm_msaldototal") ))
    dataset[, vmr_msaldopesos2 := vm_msaldopesos / vm_msaldototal]

  if( atributos_presentes( c("vm_msaldodolares", "vm_mlimitecompra") ))
    dataset[, vmr_msaldodolares := vm_msaldodolares / vm_mlimitecompra]

  if( atributos_presentes( c("vm_msaldodolares", "vm_msaldototal") ))
    dataset[, vmr_msaldodolares2 := vm_msaldodolares / vm_msaldototal]

  if( atributos_presentes( c("vm_mconsumospesos", "vm_mlimitecompra") ))
    dataset[, vmr_mconsumospesos := vm_mconsumospesos / vm_mlimitecompra]

  if( atributos_presentes( c("vm_mconsumosdolares", "vm_mlimitecompra") ))
    dataset[, vmr_mconsumosdolares := vm_mconsumosdolares / vm_mlimitecompra]

  if( atributos_presentes( c("vm_madelantopesos", "vm_mlimitecompra") ))
    dataset[, vmr_madelantopesos := vm_madelantopesos / vm_mlimitecompra]

  if( atributos_presentes( c("vm_madelantodolares", "vm_mlimitecompra") ))
    dataset[, vmr_madelantodolares := vm_madelantodolares / vm_mlimitecompra]

  if( atributos_presentes( c("vm_mpagado", "vm_mlimitecompra") ))
    dataset[, vmr_mpagado := vm_mpagado / vm_mlimitecompra]

  if( atributos_presentes( c("vm_mpagospesos", "vm_mlimitecompra") ))
    dataset[, vmr_mpagospesos := vm_mpagospesos / vm_mlimitecompra]

  if( atributos_presentes( c("vm_mpagosdolares", "vm_mlimitecompra") ))
    dataset[, vmr_mpagosdolares := vm_mpagosdolares / vm_mlimitecompra]

  if( atributos_presentes( c("vm_mconsumototal", "vm_mlimitecompra") ))
    dataset[, vmr_mconsumototal := vm_mconsumototal / vm_mlimitecompra]

  if( atributos_presentes( c("vm_mpagominimo", "vm_mlimitecompra") ))
    dataset[, vmr_mpagominimo := vm_mpagominimo / vm_mlimitecompra]

  # Aqui debe usted agregar sus propias nuevas variables

  # valvula de seguridad para evitar valores infinitos
  # paso los infinitos a NULOS
  infinitos <- lapply(
    names(dataset),
    function(.name) dataset[, sum(is.infinite(get(.name)))]
  )

  infinitos_qty <- sum(unlist(infinitos))
  if (infinitos_qty > 0) {
    cat(
      "ATENCION, hay", infinitos_qty,
      "valores infinitos en tu dataset. Seran pasados a NA\n"
    )
    dataset[mapply(is.infinite, dataset)] <<- NA
  }


  # valvula de seguridad para evitar valores NaN  que es 0/0
  # paso los NaN a 0 , decision polemica si las hay
  # se invita a asignar un valor razonable segun la semantica del campo creado
  nans <- lapply(
    names(dataset),
    function(.name) dataset[, sum(is.nan(get(.name)))]
  )

  nans_qty <- sum(unlist(nans))
  if (nans_qty > 0) {
    cat(
      "ATENCION, hay", nans_qty,
      "valores NaN 0/0 en tu dataset. Seran pasados arbitrariamente a 0\n"
    )

    cat("Si no te gusta la decision, modifica a gusto el programa!\n\n")
    dataset[mapply(is.nan, dataset)] <<- 0
  }

  cat( "fin AgregarVariables_IntraMes()\n")
}

# agrego las variables intra mes
if( PARAM$etapa$FEintrames) {
  bitacora("FE intra mes START")  
  AgregarVariables_IntraMes(dataset)

  # agrego unoas a mano
  local({
    requeridas <- c("Visa_mconsumototal","Master_mconsumototal","Visa_cconsumos","Master_cconsumos",
      "Visa_mpagado","Master_mpagado","Visa_mpagominimo","Master_mpagominimo",
      "Visa_msaldototal","Master_msaldototal","mpayroll")
    stopifnot(all(requeridas %in% names(dataset)))
    cociente <- function(n,d) { r <- rep(NA_real_,length(n)); ok <- is.finite(n) & is.finite(d) & d>0; r[ok] <- n[ok]/d[ok]; r[!is.finite(r)] <- NA_real_; r }
    dataset[, fe_ticket_tarjetas := cociente(Visa_mconsumototal+Master_mconsumototal,Visa_cconsumos+Master_cconsumos)]
    dataset[, fe_pagos_sobre_minimo := cociente(Visa_mpagado+Master_mpagado,Visa_mpagominimo+Master_mpagominimo)]
    dataset[, fe_saldo_sobre_nomina := cociente(Visa_msaldototal+Master_msaldototal,mpayroll)]
    dataset[, fe_proporcion_consumos_visa := cociente(Visa_cconsumos,Visa_cconsumos+Master_cconsumos)]
  })

  ncol(dataset)
  colnames(dataset)
  
  # AGREGADO: columna fecha auxiliar que queda cuando no existe cantidad_total_transacciones
  if ("foto_mes_formato_fecha" %in% colnames(dataset)) dataset[, foto_mes_formato_fecha := NULL]
  cat("FE intra mes:", ncol(dataset), "columnas\n")
  bitacora("FE intra mes END")
}

if( PARAM$etapa$FEhistlags ) {
  bitacora("Feature Engineering Historico lags START")   

  setorder(dataset, numero_de_cliente, foto_mes)

  campos_lag <- setdiff(colnames(dataset), campos_excluidos)
  campos_lag <- campos_lag[sapply(dataset[, ..campos_lag], is.numeric)]
  cat("Lags y deltas para", length(campos_lag), "variables\n")

  t0 <- Sys.time()
  dataset[, (paste0(campos_lag, "_lag1")) := shift(.SD, n = 1, fill = NA, type = "lag"), by = numero_de_cliente, .SDcols = campos_lag]
  dataset[, (paste0(campos_lag, "_lag2")) := shift(.SD, n = 2, fill = NA, type = "lag"), by = numero_de_cliente, .SDcols = campos_lag]
  if (!isFALSE(config$lag12)) dataset[, (paste0(campos_lag, "_lag12")) := shift(.SD, n = 12, fill = NA, type = "lag"), by = numero_de_cliente, .SDcols = campos_lag]

  for (campo in campos_lag) {
    dataset[, paste0(campo, "_delta1") := get(campo) - get(paste0(campo, "_lag1"))]
    dataset[, paste0(campo, "_delta2") := get(campo) - get(paste0(campo, "_lag2"))]
    if (!isFALSE(config$lag12)) dataset[, paste0(campo, "_delta12") := get(campo) - get(paste0(campo, "_lag12"))]
  }
  cat("Listo en", round(as.numeric(Sys.time() - t0, units = "secs"), 1), "seg |", ncol(dataset), "columnas\n")
  
  bitacora("Feature Engineering Historico lags END")
}

if( !require("Rcpp")) install.packages("Rcpp", repos = "http://cran.us.r-project.org")
require("Rcpp")

# se calculan para los 6 meses previos el minimo, maximo y
#  tendencia calculada con cuadrados minimos
# la formula de calculo de la tendencia puede verse en
#  https://stats.libretexts.org/Bookshelves/Introductory_Statistics/Book%3A_Introductory_Statistics_(Shafer_and_Zhang)/10%3A_Correlation_and_Regression/10.04%3A_The_Least_Squares_Regression_Line
# para la maxíma velocidad esta funcion esta escrita en lenguaje C,
# y no en la porqueria de R o Python

cppFunction("NumericVector fhistC(NumericVector pcolumna, IntegerVector pdesde )
{
  /* Aqui se cargan los valores para la regresion */
  double  x[100] ;
  double  y[100] ;

  int n = pcolumna.size();
  NumericVector out( 5*n );

  for(int i = 0; i < n; i++)
  {
    //lag
    if( pdesde[i]-1 < i )  out[ i + 4*n ]  =  pcolumna[i-1] ;
    else                   out[ i + 4*n ]  =  NA_REAL ;


    int  libre    = 0 ;
    int  xvalor   = 1 ;

    for( int j= pdesde[i]-1;  j<=i; j++ )
    {
       double a = pcolumna[j] ;

       if( !R_IsNA( a ) )
       {
          y[ libre ]= a ;
          x[ libre ]= xvalor ;
          libre++ ;
       }

       xvalor++ ;
    }

    /* Si hay al menos dos valores */
    if( libre > 1 )
    {
      double  xsum  = x[0] ;
      double  ysum  = y[0] ;
      double  xysum = xsum * ysum ;
      double  xxsum = xsum * xsum ;
      double  vmin  = y[0] ;
      double  vmax  = y[0] ;

      for( int h=1; h<libre; h++)
      {
        xsum  += x[h] ;
        ysum  += y[h] ;
        xysum += x[h]*y[h] ;
        xxsum += x[h]*x[h] ;

        if( y[h] < vmin )  vmin = y[h] ;
        if( y[h] > vmax )  vmax = y[h] ;
      }

      out[ i ]  =  (libre*xysum - xsum*ysum)/(libre*xxsum -xsum*xsum) ;
      out[ i + n ]    =  vmin ;
      out[ i + 2*n ]  =  vmax ;
      out[ i + 3*n ]  =  ysum / libre ;
    }
    else
    {
      out[ i       ]  =  NA_REAL ;
      out[ i + n   ]  =  NA_REAL ;
      out[ i + 2*n ]  =  NA_REAL ;
      out[ i + 3*n ]  =  NA_REAL ;
    }
  }

  return  out;
}")


# calcula la tendencia de las variables cols de los ultimos 6 meses
# la tendencia es la pendiente de la recta que ajusta por cuadrados minimos
# La funcionalidad de ratioavg es autoria de  Daiana Sparta,  UAustral  2021

TendenciaYmuchomas <- function(
    dataset, cols, ventana = 6, tendencia = TRUE,
    minimo = TRUE, maximo = TRUE, promedio = TRUE,
    ratioavg = FALSE, ratiomax = FALSE) {
  gc(verbose= FALSE)
  # Esta es la cantidad de meses que utilizo para la historia
  ventana_regresion <- ventana

  last <- nrow(dataset)

  # creo el vector_desde que indica cada ventana
  # de esta forma se acelera el procesamiento ya que lo hago una sola vez
  vector_ids <- dataset[ , numero_de_cliente ]

  vector_desde <- seq(
    -ventana_regresion + 2,
    nrow(dataset) - ventana_regresion + 1
  )

  vector_desde[1:ventana_regresion] <- 1

  for (i in 2:last) {
    if (vector_ids[i - 1] != vector_ids[i]) {
      vector_desde[i] <- i
    }
  }
  for (i in 2:last) {
    if (vector_desde[i] < vector_desde[i - 1]) {
      vector_desde[i] <- vector_desde[i - 1]
    }
  }

  for (campo in cols) {
    nueva_col <- fhistC(dataset[, get(campo)], vector_desde)

    if (tendencia) {
      dataset[, paste0(campo, "_tend", ventana) :=
        nueva_col[(0 * last + 1):(1 * last)]]
    }

    if (minimo) {
      dataset[, paste0(campo, "_min", ventana) :=
        nueva_col[(1 * last + 1):(2 * last)]]
    }

    if (maximo) {
      dataset[, paste0(campo, "_max", ventana) :=
        nueva_col[(2 * last + 1):(3 * last)]]
    }

    if (promedio) {
      dataset[, paste0(campo, "_avg", ventana) :=
        nueva_col[(3 * last + 1):(4 * last)]]
    }

    if (ratioavg) {
      dataset[, paste0(campo, "_ratioavg", ventana) :=
        get(campo) / nueva_col[(3 * last + 1):(4 * last)]]
    }

    if (ratiomax) {
      dataset[, paste0(campo, "_ratiomax", ventana) :=
        get(campo) / nueva_col[(2 * last + 1):(3 * last)]]
    }
  }
}

if( PARAM$etapa$FEhisttends ) {

  bitacora("Feature Engineering Historico tendencias START")

  posibles <- setdiff( colnames(dataset), 
  grep("lag|delta", colnames(dataset), value= TRUE) )

  cols_tendenciales <- copy( setdiff(
    posibles,
    c("numero_de_cliente", "foto_mes", "clase_ternaria")
  ) )

  cols_tendenciales <- intersect(cols_tendenciales, colnames(dataset))
  cols_tendenciales
  setorder(dataset, numero_de_cliente, foto_mes)

  setalloccol(dataset, ncol(dataset) + 6L * length(cols_tendenciales) + 100L)   # AGREGADO: reservo lugar
  ncol_antes <- ncol(dataset)
  # en esta corrido, solo genero la tendencia
  TendenciaYmuchomas(dataset,
    cols= cols_tendenciales,
    ventana= 6, # 6 meses de historia
    tendencia= if (is.null(config$tends)) TRUE else isTRUE(config$tends$tendencia),   # AGREGADO
    minimo= FALSE,
    maximo= FALSE,
    promedio= isTRUE(config$tends$promedio),   # AGREGADO
    ratioavg= FALSE,
    ratiomax= FALSE
  )

  ncol(dataset)
  colnames(dataset)
  stopifnot(ncol(dataset) == ncol_antes + length(cols_tendenciales) *   # AGREGADO: que no falte ninguna
    ((if (is.null(config$tends)) TRUE else isTRUE(config$tends$tendencia)) + isTRUE(config$tends$promedio)))
  cat("Despues de tendencias/promedios:", ncol(dataset), "columnas |", sum(grepl("_avg6$", colnames(dataset))), "promedios |",
      sum(grepl("_tend6$", colnames(dataset))), "tendencias\n")
  bitacora("Feature Engineering Historico tendencias END")

}

# clase01: BAJA+1 y BAJA+2 son 1, CONTINUA es 0
dataset[, clase01 := ifelse(clase_ternaria %in% c("BAJA+2", "BAJA+1"), 1L, 0L)]

dataset_train <- dataset[foto_mes %in% PARAM$train]
dataset_train_final <- dataset[foto_mes %in% PARAM$train_final]
dataset_validate <- dataset[foto_mes %in% PARAM$validate]

# AGREGADO: un modelo por tipo de baja. Con 'grupo' en el yaml el modelo aprende CONTINUA contra las bajas
# de ese grupo; las bajas de los otros grupos no se usan para entrenar ni validar. El future queda completo.
# Reglas del trabajo de perfiles (en este orden de prioridad).
grupo_baja <- function(dt) {
  v0 <- function(x) fifelse(is.na(x), 0, as.numeric(x))
  fcase(
    v0(dt$cpayroll_trx) > 0, "Termo",
    dt$Visa_status %in% c(7, 9) | dt$Master_status %in% c(7, 9), "Barracas",
    v0(dt$mplazo_fijo_pesos) + v0(dt$mplazo_fijo_dolares) + v0(dt$minversion1_pesos) +
      v0(dt$minversion1_dolares) + v0(dt$minversion2) > 0, "PapiFutbol",
    v0(-dt$mcuenta_corriente) > 2000 | (!is.na(dt$ctrx_quarter) & dt$ctrx_quarter <= 5), "Panqueque",
    default = "Hincha")
}
otra_baja <- function(dt) {
  if (is.null(config$grupo)) return(rep(FALSE, nrow(dt)))
  dt$clase_ternaria %in% c("BAJA+1", "BAJA+2") & grupo_baja(dt) != config$grupo
}
if (!is.null(config$grupo)) {
  stopifnot(config$grupo %in% c("Termo", "Barracas", "PapiFutbol", "Panqueque", "Hincha"))
  stopifnot(all(c("cpayroll_trx", "Visa_status", "Master_status", "mplazo_fijo_pesos", "mplazo_fijo_dolares",
    "minversion1_pesos", "minversion1_dolares", "minversion2", "mcuenta_corriente", "ctrx_quarter") %in% colnames(dataset_validate)))
  for (nom in c("dataset_train_final", "dataset_validate")) {
    x <- get(nom)
    b <- x$clase_ternaria %in% c("BAJA+1", "BAJA+2")
    cat("Grupo", config$grupo, "|", nom, "| bajas del grupo:", sum(b & !otra_baja(x)), "de", sum(b),
        "| BAJA+2 del grupo:", sum(x$clase_ternaria == "BAJA+2" & !otra_baja(x)), "\n")
  }
  dataset_validate <- dataset_validate[!otra_baja(dataset_validate)]
}
dfuture <- dataset[foto_mes %in% PARAM$future]   # datos del futuro, para aplicar el modelo
rm(dataset); gc(full = TRUE, verbose = FALSE)

dataset_train[, .N, list(foto_mes, clase_ternaria)]
dataset_train_final[, .N, list(foto_mes, clase_ternaria)]

# Hago el UNDESAMPLING de la clase mayoritaria

set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")
dataset_train[, azar := runif(nrow(dataset_train))]
dataset_train[, training := 0L]

dataset_train[
  foto_mes %in% PARAM$train  &
    (azar <= PARAM$trainingstrategy$undersampling | clase_ternaria %in% c("BAJA+1", "BAJA+2")),
  training := 1L
]
dataset_train[otra_baja(dataset_train), training := 0L]   # AGREGADO

# los campos que se van a utilizar

campos_buenos <- setdiff(
  colnames(dataset_train),
  c("clase_ternaria", "clase01", "azar", "training")
)
cat("Columnas para entrenar:", length(campos_buenos),"\n")

# AGREGADO: canaritos asesinos (receta de la catedra). Solo usa los meses de train_final, nunca el future.
if (!is.null(config$canaritos)) {
  cn <- config$canaritos
  stopifnot(!any(PARAM$future %in% PARAM$train_final))
  set.seed(PARAM$semilla_primigenia, kind = "L'Ecuyer-CMRG")
  filas <- which(runif(nrow(dataset_train_final)) <= PARAM$undersampling_final |
                 dataset_train_final$clase_ternaria %in% c("BAJA+1", "BAJA+2"))
  q <- ceiling(cn$proporcion * length(campos_buenos))
  nombres_can <- paste0("canarito_", seq_len(q))
  mcan <- matrix(runif(length(filas) * q), ncol = q, dimnames = list(NULL, nombres_can))
  X <- cbind(data.matrix(dataset_train_final[filas, campos_buenos, with = FALSE]), mcan)
  rm(mcan); gc(verbose = FALSE)
  dcan <- lgb.Dataset(data = X, label = dataset_train_final$clase01[filas])
  rm(X); gc(verbose = FALSE)
  bitacora(paste("Canaritos: entreno modelo de importancia con", q, "canaritos"))
  pcan <- modifyList(PARAM$lgbm$param_fijos, c(cn$param, list(seed = PARAM$semilla_primigenia[1])))
  mod_can <- lgb.train(data = dcan, params = pcan, serializable = FALSE)
  imp <- lgb.importance(mod_can)
  rk <- data.table(Feature = c(campos_buenos, nombres_can))
  rk[, canarito := Feature %in% nombres_can]
  rk[imp, on = "Feature", Gain := i.Gain]
  rk[is.na(Gain), Gain := 0]
  rk[, id := frank(-Gain, ties.method = "random")]
  corte <- rk[canarito == TRUE, mean(id) + cn$desvios * sd(id)]
  rk[, queda := !canarito & id < corte & Gain > 0]
  setorder(rk, id)
  fwrite(rk, "canaritos_ranking.csv")
  n0 <- length(campos_buenos)
  campos_buenos <- campos_buenos[campos_buenos %in% rk[queda == TRUE, Feature]]
  stopifnot(length(campos_buenos) >= 20)
  txt <- sprintf("Canaritos: punto de asesinato %.0f | variables %d -> %d", corte, n0, length(campos_buenos))
  cat(txt, "\n"); bitacora(txt)
  rm(dcan, mod_can, imp); gc(full = TRUE, verbose = FALSE)
}

dataset_validate[, .N, foto_mes]

bitacora("Training meses")

# Cada corrida de la BO arranca con un log limpio:
# si ya existe BO_log.txt, se archiva con fecha y hora en el nombre
giter <- 0
GLOBAL_metrica_mayor <- -Inf

if( file.exists("BO_log.txt") ) {
  tblog <- fread("BO_log.txt")
  giter <- tblog[, max(iter)]
  GLOBAL_metrica_mayor <- tblog[, max(metrica)]
  rm("tblog")
}

# genero numeros primos
primos <- generate_primes(min = 100000, max = 1000000)

set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")  # inicializo con mi primer semilla

# me quedo con por ejemplo 50 primos al azar
sem_qty <- PARAM$hyperparametertuning$kmaldicion * PARAM$hyperparametertuning$ksemillerio
PARAM$semillas_BO <- sample(primos, sem_qty)
PARAM$semillas_BO
bitacora("Bayesian Optimization semillas")

# En el argumento x llegan los parametros de la bayesiana

Estimar_lightgbm_one <- function(xs, subiter, semillas_local) {

  # x pisa (o agrega) a param_fijos
  param_completo <- modifyList(PARAM$lgbm$param_fijos, xs)
  if( "min_sum_hessian_in_leaf_log" %in% names(param_completo) )  param_completo$min_sum_hessian_in_leaf <-  2.0^param_completo$min_sum_hessian_in_leaf_log

  xx <- copy(param_completo)

  tb_pred <- copy( dvalidate[, list( gan, clase01 )])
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

  # Calculo metricas
  setorder( tb_pred, -prob)
  tb_pred[, gan_acum := cumsum(gan)]
  tb_pred[, gan_suave := frollmean(gan_acum, n=1001, align="center", na.rm=TRUE)]
  ganancia_max <- tb_pred[, max(gan_suave, na.rm=TRUE)]
  tb_pred[, pos_acum := cumsum(clase01)]
  area <- tb_pred[ clase01==0, sum(pos_acum)]
  AUC <- (area / tb_pred[ clase01==0, .N ] ) / tb_pred[ clase01==0, max(pos_acum) ] 

  # obtengo la metrica (AUC en validacion)
  xx$columnas <- ncol(dtrain)
  xx$registros <- nrow(dtrain)
  xx$validate <- nrow(validate_matrix)

  xx$ksemillerio <- length( semillas_local )
  xx$arbolitos <- mean(kpi$arb_real)
  xx$hojas_min <-  mean(unlist(lapply(kpi$vhojas,min)))
  xx$hojas_mean <- mean(unlist(lapply(kpi$vhojas,mean)))
  xx$hojas_max <- mean(unlist(lapply(kpi$vhojas,max)))
  xx$hojas_total <- sum(kpi$hojas_total)

  xx$auc <- AUC
  xx$ganancia <- ganancia_max
  xx$subiter <- subiter
  xx$iter <- giter
  xx$metrica <- ifelse( PARAM$hyperparametertuning$metrica == "auc", xx$auc, xx$ganancia)

  return(xx)
}

Estimar_lightgbm <- function(xs) {

  flush.console()

  # si ya fue consultado, lo devuelvo  
  xstabla <- as.data.table(xs)
  if( file.exists( "BO_log.txt") ) {
      
     tb6 <- fread( "BO_log.txt" )
     tb7 <- tb6[ xstabla ,
       on= names(xs),
     ]

     if( tb7[ !is.na(fecha),.N ] >  0 ) {
       vmetrica <- tb7[, min(metrica, na.rm=TRUE)]
       if( vmetrica != Inf ) return( list( "metrica" = vmetrica ) )
     }
     
  }

  giter <<- giter + 1

  semillas_local <- PARAM$semillas_BO[ seq(PARAM$hyperparametertuning$ksemillerio) ]
  res1 <- Estimar_lightgbm_one( xs, 1, semillas_local)

  cat( res1$metrica, "\t" )
  flush.console()
  if( res1$metrica > GLOBAL_metrica_mayor & 
      PARAM$hyperparametertuning$kmaldicion > 1 ) {
      
    menor <- res1$metrica
    for( i in 2:PARAM$hyperparametertuning$kmaldicion ) {
      
      desde <- PARAM$hyperparametertuning$ksemillerio * (i-1) + 1
      hasta <- desde + PARAM$hyperparametertuning$ksemillerio  - 1
      semillas_local <- PARAM$semillas_BO[ desde:hasta ]
      
      res <- Estimar_lightgbm_one( xs, i, semillas_local)
      cat( res$metrica, "\t" )
      flush.console()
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

# AGREGADO: peso por mes de entrenamiento (Grupo A, "Escalon 202010").
# peso 1 hasta el mes anterior al corte y peso_desde_corte desde el corte; se reescala a promedio 1
# sobre las filas usadas (por separado en la busqueda y en el entrenamiento final, porque se llama por separado).
peso_por_mes <- function(foto_mes) {
  p <- PARAM$pesos
  if (is.null(p) || is.null(p$esquema) || p$esquema == "ninguno") return(NULL)
  stopifnot(p$esquema == "escalon", !is.null(p$corte), !is.null(p$peso_desde_corte))
  w <- ifelse(foto_mes >= p$corte, as.numeric(p$peso_desde_corte), 1.0)
  w <- w / mean(w)
  cat("Pesos por mes:", paste(names(tapply(w, foto_mes, mean)), round(tapply(w, foto_mes, mean), 3), collapse = " | "), "\n")
  w
}

# dejo los datos de training en el formato que necesita LightGBM

# AGREGADO: con 'hp_fijos' en el yaml no hay bayesiana
if (is.null(config$hp_fijos)) {

dtrain <- lgb.Dataset(
  data = data.matrix(dataset_train[training == 1L, campos_buenos, with = FALSE]),
  label = dataset_train[training == 1L, clase01],
  weight = peso_por_mes(dataset_train[training == 1L, foto_mes]),
  free_raw_data = FALSE
)

nrow(dtrain)
ncol(dtrain)
gc(full= TRUE, verbose= FALSE)
bitacora("dtrain creado")

dataset_validate[, .N, foto_mes]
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


instance <- OptimInstanceBatchSingleCrit$new(
  objective = objective,
  terminator = trm("evals", n_evals = PARAM$hyperparametertuning$init + PARAM$hyperparametertuning$iteraciones_inteligentes)
)

# Si ya hay rondas ejecutadas, las reutilizo
if( file.exists( "BO_log.txt" ) ){
  hiperparam <- as.data.table(PARAM$hypeparametertuning$hs)[["id"]]
  tb_initial_design <- fread('BO_log.txt')
  if( nrow(tb_initial_design) >= 4 * length(hiperparam) ) {
    instance$eval_batch(tb_initial_design[, hiperparam, with=FALSE ])
  }
}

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
bayesiana_salida <- optimizer$optimize(instance)
bitacora("Bayesian Optimization END")

# control: deben ser init + iteraciones_inteligentes 
cat("Evaluaciones de la BO:", nrow(instance$archive$data),
    "| esperadas:", PARAM$hyperparametertuning$init + PARAM$hyperparametertuning$iteraciones_inteligentes, "\n")

marcar_tiempo("bayesiana", t0_bo)

} else {
  fwrite(as.data.table(c(config$hp_fijos, list(iter = 1L, metrica = 0))), "BO_log.txt", sep = "\t")
  cat("SIN bayesiana. Hiperparametros fijos:", paste(names(config$hp_fijos), unlist(config$hp_fijos), collapse = " | "), "\n")
  bitacora("SIN Bayesian Optimization: hiperparametros fijos")
}


# libero la memoria de la BO
rm(list = Filter(exists, c("dtrain", "dvalidate", "validate_matrix"))); gc(full = TRUE, verbose = FALSE)

set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")  # inicializo con mi primer semilla

dataset_train_final[, azar := runif(.N)]
dataset_train_final[ azar <= PARAM$undersampling_final | clase_ternaria %in% c("BAJA+1", "BAJA+2"),
  training:= 1L
]
dataset_train_final[otra_baja(dataset_train_final), training := 0L]   # AGREGADO
cat("Entrenamiento final: positivos", dataset_train_final[training == 1L, sum(clase01)], "| filas",
    dataset_train_final[training == 1L, .N], "\n")

dtrain_final <- lgb.Dataset(
  data= data.matrix(dataset_train_final[training==1L, campos_buenos, with = FALSE]),
  label= dataset_train_final[training==1L, clase01],
  weight= peso_por_mes(dataset_train_final[training==1L, foto_mes])
)

dataset_train_final[training== 1L, .N, foto_mes ]

bitacora("Final Training START")

# genero numeros primos

primos <- generate_primes(min = 100000, max = 1000000)

set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")  # inicializo con mi primer semilla

# me quedo con por ejemplo primos al azar
PARAM$semillas_final <- sample(primos, PARAM$semillas_finales_n)
PARAM$semillas_final
bitacora("Final Training semillas")

dir.create("modelitos", showWarnings= FALSE, recursive= FALSE)

# cargo los mejores hiperparametros, que son los de mayor metrica
tb_bayesiana <- fread("BO_log.txt")
tb_bayesiana <- copy( tb_bayesiana)
setorder(tb_bayesiana, -metrica)

# Impresion de los MEJORES hiperparametros de la Bayesian Optimization
print( as.list(tb_bayesiana[1]) )

for( ra in  PARAM$BO_ranking ) {

PARAM$out$lgbm$mejores_hiperparametros <- as.list(tb_bayesiana[ra]) 

param_final <- modifyList(PARAM$lgbm$param_fijos,
  PARAM$out$lgbm$mejores_hiperparametros)

# Ajusto hiperparametros debido a diferencia en el ratio de undersampling
if( PARAM$hp_conversion == TRUE ) {
  param_final$min_sum_hessian_in_leaf <- param_final$min_sum_hessian_in_leaf  * 
    ( PARAM$undersampling_final / PARAM$trainingstrategy$undersampling )
}

for (j in seq_along(PARAM$semillas_final)) {
  sem <- PARAM$semillas_final[j]
  t1 <- Sys.time()

  archivo <- paste0("./modelitos/modelito",
    "_i", PARAM$out$lgbm$mejores_hiperparametros$iter,
    "_s", sem, 
    ".txt"
  )

  if( file.exists( archivo ) )  next 

  param_semilla <- param_final
  param_semilla$seed <- sem

  modelito_final <- lgb.train(
    data= dtrain_final,
    param= param_semilla,
    serializable= FALSE   # AGREGADO: no guardar una copia del modelo dentro de R
  )

  lgb.save(
    booster= modelito_final,
    filename= archivo
  )
    
  # AGREGADO: sin importancia de variables si el modelo es enorme (superaria los 2 GB de texto de R)
  if (param_semilla$num_iterations * param_semilla$num_leaves <= 2e6) {
  tb_impo <- lgb.importance(modelito_final)
  tb_impo[, semilla := sem]
  tb_impo[, iter := PARAM$out$lgbm$mejores_hiperparametros$iter]

  if( !exists( "tb_importancia" )  )  {
    tb_importancia <- copy( tb_impo )
  } else {
    tb_importancia <-  rbindlist( list( tb_importancia, tb_impo))
  }
  }

  suppressWarnings(rm("tb_impo")); rm("modelito_final"); gc(verbose = FALSE)
  bitacora(paste0("Final Training  iter= ", j, "  ,BO_rank=", ra ) )
}
}


if (exists("tb_importancia")) {   # AGREGADO
tb_importancia_prom <- tb_importancia[, list(
  Gain_prom= mean(Gain), 
  Gain_sd= sd(Gain),
  Cover_prom= mean(Cover), 
  Frequency_prom = mean(Frequency) ), 
  by= list(Feature, iter)
]


setorder(tb_importancia_prom, -Gain_prom)
fwrite(tb_importancia, "feature_importance_por_semilla.csv")
fwrite(tb_importancia_prom, "feature_importance_promedio.csv")
}

bitacora("Final Training END")

bitacora("Final Prediction START")

get_ganancia <- function( ptbl, piter ) {

  prefijo <- paste0( "iter", piter, "_sem")
  tbl <- copy( ptbl)
  tbl[, prob_final := rowMeans(.SD, na.rm = TRUE), 
  .SDcols = colnames(tbl)[colnames(tbl)  %like% prefijo]
  ]

  # PARCHE 202108: el mes futuro no tiene clase -> sin metricas
  if (all(is.na(tbl$clase_ternaria))) {
    res <- list(ganancia_max = NA_real_, envios_max = NA_integer_, auc = NA_real_)
    for( corte in PARAM$cortes ) res[[ paste0("env", corte) ]] <- NA_real_
    return( res )
  }
  tbl[, gan := ifelse(clase_ternaria == "BAJA+2", 1.0725, -0.0275)]

  setorder(tbl, -prob_final)
  tbl[, ganancia_acumulada := cumsum(gan)]
  tbl[, gan_suave := frollmean(ganancia_acumulada, n=1001, align="center", na.rm=TRUE)]

  # ganancia_max <- tb_prediccion[, max(ganancia_acumulada)]
  res <- list()
  res$ganancia_max <- tbl[, max(gan_suave, na.rm=TRUE)]
  res$envios_max <- which.max(tbl$gan_suave)

  tbl[, pos := ifelse( clase_ternaria == "BAJA+2", 1, 0 ) ]
  tbl[, pos_acum := cumsum(pos)]
  area <- tbl[ pos==0, sum(pos_acum)]
  res$auc <- (area / tbl[ pos==0, .N ] ) / tbl[ pos==0, max(pos_acum) ] 

  for( corte in PARAM$cortes ) res[[ paste0("env", corte) ]]  <- tbl[ corte, ganancia_acumulada ]

  return( res )
}

rm("tb_metricas")
tb_prediccion <- copy( dfuture[, list(numero_de_cliente, foto_mes, clase_ternaria) ] )
X_future <- data.matrix(dfuture[, campos_buenos, with = FALSE])

for( ra in  PARAM$BO_ranking ) {

iter_actual <- tb_bayesiana[ra, iter]

for (j in seq_along(PARAM$semillas_final)) {
  sem <- PARAM$semillas_final[j]
  t1 <- Sys.time()

  archivo <- paste0("./modelitos/modelito",
    "_i", iter_actual,
    "_s", sem, 
    ".txt"
  )

  if( !file.exists(archivo) )  next

  modelito_final <- lgb.load(archivo)

  # aplico el modelo a los datos del futuro
  prediccion <- predict(modelito_final, X_future)
  # AGREGADO: acumulo predicciones con menos arboles
  for (k in unlist(config$produccion$curva_arboles)) {
    clave <- as.character(k)
    pk <- predict(modelito_final, X_future, num_iteration = k)
    if (!exists("curva_suma")) curva_suma <- list()
    curva_suma[[clave]] <- if (is.null(curva_suma[[clave]])) pk else curva_suma[[clave]] + pk
  }
  
  tb_prediccion[, paste0("iter",  iter_actual, "_sem", sem) :=  prediccion ]
  
  res <- get_ganancia( tb_prediccion, iter_actual )

  res$qsemillas <- j
  res$iter <- iter_actual
  res$ranking <- ra

  if( !exists( "tb_metricas" )  )  {
    tb_metricas <- as.data.table( res )
  } else {
    tb_metricas <-  rbindlist( list( tb_metricas, res))
  }
             
  rm("prediccion"); rm("modelito_final"); gc(verbose = FALSE)
  
  bitacora(paste0("Final Prediction  ranking=", ra, "  ,iter=", j ) )
}


prefijo <- paste0( "iter", iter_actual, "_sem")
tb_prediccion[, 
   paste0("prob_final_", iter_actual):= rowMeans(.SD, na.rm = TRUE), 
  .SDcols = colnames(tb_prediccion)[colnames(tb_prediccion)  %like% prefijo]
]

}

fwrite( tb_prediccion, 
  file= paste0("prob_", paste(PARAM$future, collapse="_"), "_por_iter_semilla.txt"),
  sep= "\t"
)

# PARCHE 202108: CSV con la probabilidad (promedio de las semillas) por cliente
{
  pf <- grep("^prob_final_", colnames(tb_prediccion), value = TRUE)[1]
  fwrite(tb_prediccion[, list(numero_de_cliente, foto_mes, prob = get(pf))],
         paste0("prob_", paste(PARAM$future, collapse="_"), "_por_cliente.csv"))
}

fwrite( tb_metricas[ qsemillas == PARAM$semillas_finales_n ],
  file= "tb_metricas_last.txt",
  sep= "\t"
)


tb_metricas[ qsemillas == PARAM$semillas_finales_n ]

tb_imprimir <- tb_metricas[ qsemillas == PARAM$semillas_finales_n ]

for( i in seq(nrow(tb_imprimir) ) ) {
    notificar( paste0( "Epic : ", tb_imprimir[i, ganancia_max] ) )
}

# AGREGADO: metricas del semillerio con cada cantidad de arboles
if (exists("curva_suma")) {
  n_sem <- sum(grepl("^iter.*_sem", colnames(tb_prediccion)))
  tb_curva <- rbindlist(lapply(names(curva_suma), function(clave) {
    tbl <- tb_prediccion[, list(clase_ternaria)]
    tbl[, iter0_sem1 := curva_suma[[clave]] / n_sem]
    c(list(arboles = as.integer(clave), semillas = n_sem), get_ganancia(tbl, 0))
  }))
  fwrite(tb_curva, "curva_arboles.txt", sep = "\t")
  tb_pc <- tb_prediccion[, list(numero_de_cliente, foto_mes, clase_ternaria)]
  for (clave in names(curva_suma)) tb_pc[, paste0("arboles_", clave) := curva_suma[[clave]] / n_sem]
  fwrite(tb_pc, "prob_curva_arboles.txt", sep = "\t")
  print(tb_curva[, 1:5])
}

bitacora("Final Prediction END")

bitacora("Fin")

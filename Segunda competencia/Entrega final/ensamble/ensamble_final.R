# ensamble_final.R
# Arma la entrega de la competencia 02 (jarmoluk-lovrich.csv) a partir de las predicciones de 202108.
# Autor: Agustin Lovrich (equipo Jarmoluk - Lovrich).
#
# Receta: H64 + rare64, cada uno con 6 semillas primigenias (3 mias y 3 de Patricio).
#   H64     6 corridas de wf-epic.R, 128 semillas cada una  -> columna prob_final_<iter>
#   rare64  6 corridas de rare64_prod.R, 10 semillas cada una -> columna prob_final
#
# Pasos:
#   1. leo las 12 predicciones y controlo que todas tengan los mismos clientes de 202108
#   2. dentro de cada receta promedio las probabilidades de sus 6 primigenias
#   3. paso cada receta a ranking (posicion relativa entre 0 y 1) y promedio los dos rankings.
#      Uso rankings y no probabilidades porque H64 y rare64 dan probabilidades en escalas muy
#      distintas (rare64 entrena con otro undersampling): promediando rankings pesan igual.
#   4. ordeno de mayor a menor y me quedo con los primeros N_ENVIOS clientes
#   5. controlo que sean numero_de_cliente de 202108, sin repetidos, y grabo un cliente por linea
#
# Uso: Rscript ensamble_final.R <carpeta_resultados> <competencia_02_crudo.csv> <salida.csv>
# <carpeta_resultados> tiene una subcarpeta por corrida, tal como las devuelve correr.sh:
#   C2P-H64-p238591  C2P-H64-p472103  C2P-H64-p619477          (H64, Agustin)
#   C2-G-H64-p123457 C2-G-H64-p400009 C2-G-H64-p849991         (H64, Patricio)
#   rare64prod_<primigenia> para las 6 primigenias                 (rare64)

suppressMessages(library(data.table))

args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 3)
carpeta <- args[1]
archivo_crudo <- args[2]
salida <- args[3]

N_ENVIOS <- 11678   # corte final (ver validacion/validacion_202106.R)

PRIM_AGUSTIN  <- c("238591", "472103", "619477")
PRIM_PATRICIO <- c("123457", "400009", "849991")

# ranking relativo: el cliente con mayor probabilidad vale 1, el de menor vale casi 0
rk <- function(p) frank(p) / length(p)
promedio <- function(lista) Reduce(`+`, lista) / length(lista)

# lee una columna de probabilidades, controla que sea todo 202108 sin clientes repetidos
# y la devuelve ordenada por numero_de_cliente
leer <- function(archivo, columna) {
  t <- fread(archivo, select = c("numero_de_cliente", "foto_mes", columna))
  stopifnot(all(t$foto_mes == 202108), !anyDuplicated(t$numero_de_cliente))
  setorder(t, numero_de_cliente)
  t
}

# 1. Lectura. La primera corrida fija el orden de los clientes; las demas tienen que coincidir.
base <- leer(file.path(carpeta, "C2P-H64-p238591", "prob_202108_por_iter_semilla.txt"), "prob_final_1")
ids <- base$numero_de_cliente

columna <- function(archivo, col) {
  t <- leer(archivo, col)
  stopifnot(identical(t$numero_de_cliente, ids))
  t[[col]]
}

# En los archivos de H64 la columna se llama prob_final_1 porque en produccion hay una sola
# fila en BO_log.txt (la de hp_fijos) y su iter es 1.
H64 <- c(
  list(base$prob_final_1),
  lapply(PRIM_AGUSTIN[-1], function(p)
    columna(file.path(carpeta, paste0("C2P-H64-p", p), "prob_202108_por_iter_semilla.txt"), "prob_final_1")),
  lapply(PRIM_PATRICIO, function(p)
    columna(file.path(carpeta, paste0("C2-G-H64-p", p), "prob_202108_por_iter_semilla.txt"), "prob_final_1"))
)

RARE64 <- lapply(c(PRIM_AGUSTIN, PRIM_PATRICIO), function(p)
  columna(file.path(carpeta, paste0("rare64prod_", p), "prob_202108_por_semilla.txt"), "prob_final"))

# 2 y 3. Promedio dentro de cada receta y despues promedio de rankings entre recetas
score <- (rk(promedio(H64)) + rk(promedio(RARE64))) / 2

# 4. Los N_ENVIOS clientes con mayor score
entrega <- ids[order(-score)][1:N_ENVIOS]

# 5. Controles contra el dataset original: subconjunto de los clientes de 202108
crudo <- fread(archivo_crudo, select = c("numero_de_cliente", "foto_mes"))
ids_202108 <- crudo[foto_mes == 202108, numero_de_cliente]
stopifnot(length(entrega) == N_ENVIOS, N_ENVIOS >= 8500, N_ENVIOS <= 14000,
          !anyDuplicated(entrega), !anyNA(entrega), all(entrega %in% ids_202108))

# Un numero_de_cliente por linea, sin encabezado (con fin de linea \n, como el archivo entregado)
fwrite(data.table(numero_de_cliente = entrega), salida, col.names = FALSE, eol = "\n")
cat("Entrega:", salida, "|", length(entrega), "clientes | todos en 202108:", all(entrega %in% ids_202108), "\n")

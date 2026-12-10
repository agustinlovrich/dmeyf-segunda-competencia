# validacion_202106.R
# Eleccion del ensamble y del corte, midiendo en 202106 (ultimo mes con clase completa).
# Autor: Agustin Lovrich (equipo Jarmoluk - Lovrich).
#
# Usa las predicciones de 202106 del paso 1 (corridas con bayesiana, modelo final hasta 202104):
#   H64     6 primigenias (3 de Agustin y 3 de Patricio)
#   rare64  10 primigenias: las mismas 6 mas 100193 y 230047 (Agustin) y 345643 y 750019 (Patricio)
#
# Que calcula:
#   1. H64 solo, rare64 solo y H64 + rare64 con 6, 8 y 10 primigenias de rare64
#   2. para cada uno: meseta (maximo de la ganancia acumulada suavizada con media movil de 1001
#      envios) y promedio de la ganancia acumulada en los cortes 9000, 9500, ..., 13000
#   3. para el ensamble elegido (6 + 6): la curva entre 11000 y 12600 envios, para ver donde
#      deja de subir (de ahi sale el corte de 11678)
#
# Uso: Rscript validacion_202106.R <carpeta_202106> <competencia_02_crudo.csv>
# <carpeta_202106> tiene una subcarpeta por corrida, tal como las devuelven los scripts:
#   C2-H64-p<primigenia>   con prob_202106_por_iter_semilla.txt (o chico.txt, ver abajo)
#   rare64_<primigenia>    con prob_202106_por_semilla.rds

suppressMessages(library(data.table))

args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 2)
carpeta <- args[1]
archivo_crudo <- args[2]

H64_PRIM   <- c("238591", "472103", "619477", "123457", "400009", "849991")
RARE_6     <- H64_PRIM
RARE_EXTRA <- c("100193", "230047", "345643", "750019")

# Clase de 202106 a partir del dataset original:
# BAJA+2 = el cliente esta en 202107 pero no en 202108
crudo <- fread(archivo_crudo, select = c("numero_de_cliente", "foto_mes"))
ids <- sort(crudo[foto_mes == 202106, numero_de_cliente])
en_07 <- ids %in% crudo[foto_mes == 202107, numero_de_cliente]
en_08 <- ids %in% crudo[foto_mes == 202108, numero_de_cliente]
baja2 <- en_07 & !en_08
rm(crudo); gc(verbose = FALSE)
gan <- ifelse(baja2, 1.0725, -0.0275)   # ganancia por cliente, en millones
cat("Clientes 202106:", length(ids), "| BAJA+2:", sum(baja2), "\n")

rk <- function(p) frank(p) / length(p)
promedio <- function(lista) Reduce(`+`, lista) / length(lista)

# H64: prob_final del archivo de prediccion. Para 619477 solo se bajo de la VM chico.txt, que
# tiene a los 58597 clientes con mayor probabilidad: los demas reciben la mitad del minimo
# (quedan al final del ranking, lejos de la zona de corte).
leer_h64 <- function(p) {
  dir <- file.path(carpeta, paste0("C2-H64-p", p))
  f <- file.path(dir, "prob_202106_por_iter_semilla.txt")
  if (file.exists(f)) {
    col <- grep("^prob_final", names(fread(f, nrows = 0)), value = TRUE)
    t <- fread(f, select = c("numero_de_cliente", col))
    setorder(t, numero_de_cliente)
    stopifnot(length(t$numero_de_cliente) == length(ids), all(t$numero_de_cliente == ids))
    return(t[[col]])
  }
  t <- fread(file.path(dir, "chico.txt"))
  cols <- grep("^iter[0-9]+_sem", names(t), value = TRUE)
  pc <- rowMeans(as.matrix(t[, ..cols]))
  p_todos <- rep(min(pc) / 2, length(ids))
  p_todos[match(t$numero_de_cliente, ids)] <- pc
  p_todos
}

# rare64: matriz clientes x semillas, en el orden de numero_de_cliente (asi la arma rare64.R)
leer_rare <- function(p) {
  m <- readRDS(file.path(carpeta, paste0("rare64_", p), "prob_202106_por_semilla.rds"))
  stopifnot(nrow(m) == length(ids))
  rowMeans(m)
}

H64  <- promedio(lapply(H64_PRIM, leer_h64))
RARE <- lapply(setNames(nm = c(RARE_6, RARE_EXTRA)), leer_rare)

curva <- function(score) {
  acum <- cumsum(gan[order(-score)])
  list(acum = acum, suave = frollmean(acum, 1001, align = "center"))
}
medidas <- function(score) {
  cv <- curva(score)
  c(meseta = max(cv$suave, na.rm = TRUE), promedio_9k_13k = mean(cv$acum[seq(9000, 13000, 500)]))
}
ensamble <- function(prim_rare) (rk(H64) + rk(promedio(RARE[prim_rare]))) / 2

candidatos <- list(
  "H64 solo (6)"                        = H64,
  "rare64 solo (6)"                     = promedio(RARE[RARE_6]),
  "H64 + rare64 6 (entregado)"          = ensamble(RARE_6),
  "H64 + rare64 8 (sin 100193, 230047)" = ensamble(c(RARE_6, "345643", "750019")),
  "H64 + rare64 10 (todas)"             = ensamble(c(RARE_6, RARE_EXTRA))
)
cat("\nGanancia en 202106 (millones)\n")
print(round(t(sapply(candidatos, medidas)), 1))

# Curva del ensamble entregado alrededor del corte
cv <- curva(candidatos[["H64 + rare64 6 (entregado)"]])
pico <- max(cv$suave, na.rm = TRUE)
cat("\nEnsamble entregado: pico de la suavizada", round(pico, 1), "en", which.max(cv$suave), "envios\n")
dentro <- which(cv$suave >= pico - 3)
cat("A menos de 3 M del pico entre", min(dentro), "y", max(dentro), "envios\n\n")
tabla <- data.table(envios = c(seq(11000, 12400, 100), 11678))
tabla[, suavizada := cv$suave[envios]]
tabla[, distancia_al_pico := suavizada - pico]
tabla[, sube_cada_100 := (cv$suave[envios + 250] - cv$suave[envios - 250]) / 5]
setorder(tabla, envios)
print(tabla[, lapply(.SD, round, 2)])

suppressMessages(library(data.table)); G2<-1072500; G0<--27500
gm <- function(p,cl){o<-order(-p); g<-cumsum(ifelse(cl[o]=="BAJA+2",G2,G0))/1e6; max(frollmean(g,2001,align="center",na.rm=TRUE,hasNA=TRUE),na.rm=TRUE)}
a<-fread("resultados/cache/202106_h256_i1500_hasta202012_sin_ninguno_n3.csv"); b<-fread("resultados/cache/202106_h256_i1500_hasta202104_sin_ninguno_n3.csv")
pc<-grep("^p_",names(a),value=TRUE); ga<-sapply(pc,function(c) gm(a[[c]],a$clase_ternaria)); gb<-sapply(pc,function(c) gm(b[[c]],b$clase_ternaria)); d<-ga-gb
cat(sprintf("meseta por semilla sin2021: %s | vigente: %s | dif pareada %.2f | t %.2f\n", paste(round(ga,1),collapse=" "), paste(round(gb,1),collapse=" "), mean(d), mean(d)/(sd(d)/sqrt(3))))

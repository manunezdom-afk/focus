#!/bin/sh
# Codifica las tres copias web del tráiler desde el máster y suaviza los destellos.
# uso: codificar.sh MASTER.mp4 CARPETA_DE_SALIDA
# suavizar.vf oscurece 73 cuadros sueltos (rebotes de los golpes y parpadeo del teléfono) para no pasar
# de 3 destellos por segundo. Va por número de cuadro: si cambia el montaje, hay que volver a medir.
set -e
M=$1; S=$2; V=$(cat "$(dirname "$0")/suavizar.vf")
ffmpeg -v error -y -i "$M" -map 0:v:0 -map 0:a:0 -vf "$V,scale=1280:-2" -c:v libx264 -preset slow -crf 26 -pix_fmt yuv420p -g 96 -c:a aac -b:a 128k -movflags +faststart "$S/trailer-3.mp4"
ffmpeg -v error -y -i "$M" -map 0:v:0 -map 0:a:0 -vf "$V" -c:v libsvtav1 -preset 6 -crf 43 -pix_fmt yuv420p10le -g 96 -svtav1-params "tune=0:film-grain=8:film-grain-denoise=1" -c:a aac -b:a 160k -movflags +faststart "$S/trailer-3-av1.mp4"
ffmpeg -v error -y -i "$M" -map 0:v:0 -map 0:a:0 -vf "$V" -c:v libx265 -preset medium -crf 28 -pix_fmt yuv420p -tag:v hvc1 -x265-params "keyint=96:log-level=error" -c:a aac -b:a 160k -movflags +faststart "$S/trailer-3-hevc.mp4"

#!/bin/bash
# Control de calidad de un video terminado: ./post/revisar.sh video.mp4 [hoja.jpg]
# Formato, tramos en negro o congelados, sonoridad y una hoja con un cuadro por segundo.
V=$1; O=${2:-${V%.mp4}-hoja.jpg}
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,pix_fmt,color_space,nb_frames,duration,sample_rate,channels -show_entries format=size,duration,bit_rate -of compact=p=0:nk=0 "$V"
W=$(ffprobe -v error -select_streams v -show_entries stream=width -of csv=p=0 "$V" | tr -d ,); H=$(ffprobe -v error -select_streams v -show_entries stream=height -of csv=p=0 "$V" | tr -d ,)
[ "$W" -gt "$H" ] && { E=300:-2; T=10x8; } || { E=150:-2; T=15x5; }
ffmpeg -hide_banner -nostats -i "$V" -vf "scale=640:-2,blackdetect=d=0.08:pix_th=0.04:pic_th=0.995,freezedetect=n=0.0006:d=0.5" -an -f null - 2>&1 | grep -oE "black_start:[0-9.]+ black_end:[0-9.]+|freeze_(start|end): [0-9.]+" | tr '\n' ' '; echo "← negro o congelado"
ffmpeg -hide_banner -nostats -i "$V" -vn -af ebur128=peak=true:framelog=quiet -f null - 2>&1 | grep -aE "^ +(I:|LRA:|Peak:)" | tr -s ' ' | tr '\n' ' '; echo
ffmpeg -v error -y -i "$V" -vf "fps=1:start_time=0.5,scale=$E,tile=$T:padding=3:color=0x444444" -frames:v 1 -q:v 3 "$O" && echo "hoja: $O"

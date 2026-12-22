#!/bin/bash
# Copias livianas (menos de 30 MB) para mandar por mensaje: ./post/livianas.sh out/focus-trailer-3-4k-pronto.mp4 …
for V in "$@"; do
  W=$(ffprobe -v error -select_streams v -show_entries stream=width -of csv=p=0 "$V" | tr -d ,); H=$(ffprobe -v error -select_streams v -show_entries stream=height -of csv=p=0 "$V" | tr -d ,)
  [ "$W" -gt "$H" ] && { S=1920:1080; N=horizontal; } || { S=1080:1920; N=vertical; }
  F=; [[ "$V" == *pronto* ]] && F=-pronto; O="$(dirname "$V")/focus-trailer-3-movil-$N$F.mp4"; P=$(mktemp -d)
  A=(-v error -y -i "$V" -vf "scale=$S:flags=lanczos,hqdn3d=1.2:1:2:2,format=yuv420p" -c:v libx264 -preset slow -b:v 2750k -maxrate 9M -bufsize 14M -passlogfile "$P/x" -x264-params colorprim=bt709:transfer=bt709:colormatrix=bt709)
  ffmpeg "${A[@]}" -pass 1 -an -f null /dev/null && ffmpeg "${A[@]}" -pass 2 -c:a aac -b:a 192k -movflags +faststart -metadata title=Focus "$O" && echo "$O $(($(stat -f %z "$O") / 1048576)) MB"; rm -r "$P"
done

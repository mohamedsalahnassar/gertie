#!/bin/sh
# The small films both libraries are tested with. 96 x 80: colours in rows 0-48, mask in rows 56-80 (solid above, clear below).
# Every picture is a little brighter than the one before, so that a test can tell which one it sees.
cd "$(dirname "$0")/../ios/Tests/GertieTests/Films" || exit 1
film() { ffmpeg -y -loglevel error -f lavfi -i "color=black:s=96x80:r=30:d=2,format=gray,geq=lum='if(lt(Y,56),40+3*N,if(lt(Y,68),255,0))',scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,setparams=color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709:range=tv" -c:v libx264 -preset slow -crf 12 -force_key_frames 0,1 -movflags +faststart -fflags +bitexact -metadata "comment=$2" "$1.mp4"; }
parts='"color":[0,0,96,48],"mask":[0,56,96,24]'
film good       "{\"gertie\":1,\"fps\":30,\"intro\":[0,30],\"loop\":[30,60],$parts,\"ink\":\"dark\"}"
film loop-only  "{\"gertie\":1,\"fps\":30,\"loop\":[0,60],$parts}"
film intro-only "{\"gertie\":1,\"fps\":30,\"intro\":[0,60],$parts}"
film plain      "made with care"
film newer      '{"gertie":2,"fps":30,"loop":[0,60]}'
film no-frames  "{\"gertie\":1,\"fps\":30,\"intro\":[0,30],\"loop\":[30,90],$parts}"
film no-pixels  '{"gertie":1,"fps":30,"loop":[0,60],"color":[0,0,96,48],"mask":[0,56,96,48]}'
film garbage    '{"gertie":1,"fps":30,"loop":[0,'
head -c 1500 good.mp4 > cut-off.mp4

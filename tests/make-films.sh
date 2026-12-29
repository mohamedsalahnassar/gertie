#!/bin/sh
# The small films both libraries are tested with. 96 x 80: colours in rows 0-48, mask in rows 56-80 (solid above, clear below).
# Every picture is a little brighter than the one before, so that a test can tell which one it sees.
cd "$(dirname "$0")/../ios/Tests/GertieTests/Films" || exit 1
# film name tag [seconds just before which a key frame begins]
film() { ffmpeg -y -loglevel error -f lavfi -i "color=black:s=96x80:r=30:d=2,format=gray,geq=lum='if(lt(Y,56),40+3*N,if(lt(Y,68),255,0))',scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,setparams=color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709:range=tv" -c:v libx264 -preset slow -crf 12 -force_key_frames "${3:-0,1}" -movflags +faststart -fflags +bitexact -metadata "comment=$2" "$1.mp4"; }
parts='"color":[0,0,96,48],"mask":[0,56,96,24]'
film good       "{\"gertie\":1,\"fps\":30,\"intro\":[0,30],\"loop\":[30,60],$parts,\"ink\":\"dark\"}"
film loop-only  "{\"gertie\":1,\"fps\":30,\"loop\":[0,60],$parts}"
film intro-only "{\"gertie\":1,\"fps\":30,\"intro\":[0,60],$parts}"
film plain      "made with care"
film newer      '{"gertie":3,"fps":30,"loop":[0,60]}'
film no-frames  "{\"gertie\":1,\"fps\":30,\"intro\":[0,30],\"loop\":[30,90],$parts}"
film no-pixels  '{"gertie":1,"fps":30,"loop":[0,60],"color":[0,0,96,48],"mask":[0,56,96,48]}'
film garbage    '{"gertie":1,"fps":30,"loop":[0,'
clips='"clips":{"a":[0,20],"b":[20,35],"c":[35,45],"d":[45,60]}'
steps='"timelines":{"main":["a",{"play":"b","times":2},{"play":"c","speed":0.5},{"hold":0.5},"d"],"other":["d","c"]},"cues":{"land":37},"stills":{"other":50}'
film steps      "{\"gertie\":2,\"fps\":30,$clips,$steps,$parts,\"ink\":\"light\"}" 0,0.65,1.15,1.49
film no-key     "{\"gertie\":2,\"fps\":30,$clips,$steps,$parts}"
head -c 1500 good.mp4 > cut-off.mp4

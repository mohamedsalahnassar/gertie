#!/bin/sh
# Films of unusual kinds, which only the tests on a device need. Every picture is a little brighter than the one before, as in tests/make-films.sh.
cd "$(dirname "$0")/assets" || exit 1
draw() { echo "color=black:s=$1:r=$2:d=$3,format=gray,geq=lum='$4',scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,setparams=color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709:range=tv"; }
end="-movflags +faststart -fflags +bitexact"
# 60 pictures a second and upright, 80 x 160, the mask beside the colours
ffmpeg -y -loglevel error -f lavfi -i "$(draw 168x160 60 2 'if(lt(X,80),40+1.5*N,if(gt(X,87),if(lt(Y,80),255,0),0))')" -c:v libx264 -crf 12 -force_key_frames 0,0.99 $end -metadata 'comment={"gertie":2,"fps":60,"color":[0,0,80,160],"mask":[88,0,80,160],"clips":{"in":[0,60],"on":[60,120]},"timelines":{"main":["in",{"go":"rest"}],"rest":[{"play":"on","times":"forever"}]}}' sixty.mp4
# smaller than what many video chips take
ffmpeg -y -loglevel error -f lavfi -i "$(draw 32x24 30 2 '40+3*N')" -c:v libx264 -crf 12 -force_key_frames 0,1 $end -metadata 'comment={"gertie":2,"fps":30,"clips":{"a":[0,30],"b":[30,60]},"timelines":{"main":["a","b"]}}' tiny.mp4
# H.265
ffmpeg -y -loglevel error -f lavfi -i "$(draw 160x120 30 2 '40+3*N')" -c:v libx265 -x265-params log-level=error:open-gop=0 -crf 12 -force_key_frames 0,1 -tag:v hvc1 $end -metadata 'comment={"gertie":2,"fps":30,"clips":{"a":[0,30],"b":[30,60]},"timelines":{"main":["b","a"]}}' hevc.mp4
# a video from a phone: with sound, lying on its side and to be turned by 90 degrees. As shown, the upper quarter is bright
ffmpeg -y -loglevel error -f lavfi -i "$(draw 160x120 30 1 'if(lt(X,40),235,60)')" -f lavfi -i "sine=440:d=1" -c:v libx264 -crf 12 -c:a aac $end lying.mp4 && ffmpeg -y -loglevel error -display_rotation:v:0 -90 -i lying.mp4 -c copy $end turned.mp4 && rm lying.mp4
# where the parts of a picture meet: dark blue with white all around it, and a white mask with the blue all around that. Nothing of the one may be seen in the other
ffmpeg -y -loglevel error -f lavfi -i "color=black:s=416x192:r=30:d=1,format=yuv420p,geq=lum='if(gt(X,207),60+175*between(X,240,399)*between(Y,32,159),235-175*between(X,32,191)*between(Y,32,159))':cb='128+52*if(gt(X,103),1-between(X,120,199)*between(Y,16,79),between(X,16,95)*between(Y,16,79))':cr='128-18*if(gt(X,103),1-between(X,120,199)*between(Y,16,79),between(X,16,95)*between(Y,16,79))',setparams=color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709:range=tv" -c:v libx264 -crf 1 $end -metadata 'comment={"gertie":2,"fps":30,"color":[32,32,160,128],"mask":[240,32,160,128],"clips":{"a":[0,30]},"timelines":{"main":["a"]}}' edges.mp4

Small blue 16×16 media fixtures generated with FFmpeg from the `color` source.
Each file contains one frame and no user content. Formats: PNG, JPEG, GIF,
WebP, AVIF (AV1), MP4 (H.264), WebM (VP8).

Generation uses `ffmpeg -f lavfi -i color=c=blue:s=16x16:d=0.1 -frames:v 1
-threads 1 preview.<extension>`. AVIF adds `-c:v libaom-av1 -still-picture 1`,
MP4 adds `-c:v libx264 -pix_fmt yuv420p`, and WebM adds `-c:v libvpx`.

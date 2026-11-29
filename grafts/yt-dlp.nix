{ prev, final, ... }:
# rusty-v8 fails to build on the 26.05 channel, which leaves deno (yt-dlp's
# default JS runtime, required for YouTube) uncached and unbuildable.
# The unstable channel's deno comes from the binary cache.
# Drop once deno builds on the base channel again.
prev.yt-dlp.override { jsRuntime = final.unstable.deno; }

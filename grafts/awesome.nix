{
  prev,
  inputs,
  ...
}:
prev.awesome.overrideAttrs (old: {
  pname = "myAwesome";
  version = "master";
  patches = [];
  postPatch = ''
    chmod +x /build/source/tests/examples/_postprocess.lua
    patchShebangs /build/source/tests/examples/_postprocess.lua
  '';
  # The doc example images are rendered with pango during the build, and
  # fontconfig needs a writable cache dir for that.
  preBuild =
    (old.preBuild or "")
    + ''
      export XDG_CACHE_HOME="$TMPDIR/cache"
    '';
  src = inputs.awesomewm-src;
  lua = prev.lua5_3;
})

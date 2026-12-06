{
  final,
  inputs,
  ...
}:
final.python3Packages.callPackage ({
    lib,
    fetchFromGitHub,
    buildPythonPackage,
    hatchling,
    netaddr,
    paramiko,
  }:
    buildPythonPackage rec {
      pname = "adminapi";
      # Upstream declares the version as dynamic (hatch reads __version__), so
      # take it from the same file. That keeps the derivation in step with the
      # built METADATA, which pythonMetadataCheckPhase compares against.
      version = let
        initFile = "${src}/packages/adminapi/adminapi/__init__.py";
        matches = lib.filter (m: m != null) (
          map (builtins.match ''__version__ = "([^"]+)"'') (lib.splitString "\n" (builtins.readFile initFile))
        );
      in
        if matches == []
        then throw "adminapi: no __version__ line in ${initFile}"
        else lib.head (lib.head matches);
      pyproject = true;

      src = inputs.serveradmin-src;
      # Repo migrated to uv workspace; adminapi now lives in packages/adminapi
      setSourceRoot = "sourceRoot=$(echo */packages/adminapi)";

      build-system = [hatchling];
      propagatedBuildInputs = [netaddr paramiko];

      # nixpkgs ships paramiko 4.x; upstream still pins <4
      pythonRelaxDeps = ["paramiko"];

      doInstallCheck = false;
      doCheck = false;

      meta = with lib; {
        description = "Central server database management system of InnoGames - client module";
        homepage = "https://github.com/innogames/serveradmin";
        license = licenses.mit;
        maintainers = ["gurkan.gur"];
        platforms = platforms.linux;
      };
    }) {}

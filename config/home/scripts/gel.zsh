# Autoloaded as the function gel. A program cannot change the directory of the
# shell that started it, so the gel program writes the directory it wants to
# end up in to GEL_CD_FILE and this function goes there.
local cdfile=${XDG_RUNTIME_DIR:-$HOME/.cache}/gel-cd.$$
local rc

GEL_CD_FILE=$cdfile command gel "$@"
rc=$?

if [[ -s $cdfile ]]; then
  builtin cd -- "$(<$cdfile)" || rc=$?
fi
command rm -f -- "$cdfile"

return $rc

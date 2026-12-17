#!/bin/bash
# configure and make must work whether or not libintl.h is found.
#
# Runs configure in two scratch copies of the source tree and then, if
# configure set up tool/mlconfig/po, the "make update-gmo" that building
# mlconfig runs there:
#
#   normal      as configured here. If NLS is available, update-gmo must
#               work (nothing changed for working setups).
#   no libintl  libintl.h treated as missing (ac_cv_header_libintl_h=no).
#               mlconfig must still be set up, and make must not fail in
#               tool/mlconfig/po. Without the fix it does, because
#               mlconfig.pot is never generated.
#
# Needs: git, GTK+ development files (mlconfig needs them) and, for the
# normal case, gettext (msgfmt, xgettext, msgmerge on PATH, and libintl.h
# found by configure; on macOS with Homebrew, e.g.
# CPPFLAGS=-I/opt/homebrew/opt/gettext/include). Runs on any OS.
# Settings: CONFIGURE_ARGS (extra configure options), CPPFLAGS, LDFLAGS.

. "$(dirname "$0")/lib.sh"

command -v git > /dev/null || skip "needs git"
git -C "$SRC_DIR" rev-parse --git-dir > /dev/null 2>&1 || skip "$SRC_DIR isn't a git checkout"
make_tmp

read -r -a extra <<< "$CONFIGURE_ARGS"
args=(--with-tools=mlconfig ${extra[@]+"${extra[@]}"})
if [ "$(uname -s)" = Darwin ]; then
  case $CONFIGURE_ARGS in
    *--with-gui*) ;;
    *) args+=(--with-gui=quartz) ;;
  esac
fi

# copy_tree DIR: copy the files git tracks (as they are in the working tree).
copy_tree() {
  mkdir -p "$1"
  (cd "$SRC_DIR" && git ls-files -z |
    while IFS= read -r -d '' f; do
      [ -e "$f" ] && printf '%s\0' "$f"
    done | tar --null -T - -cf -) | (cd "$1" && tar -xf -)
}

# run_configure DIR [VAR=VALUE...]
run_configure() {
  local dir=$1
  shift
  log "configure ${args[*]} $*"
  (cd "$dir" && env "$@" ./configure "${args[@]}") > "$dir.configure.log" 2>&1 ||
    fail "configure failed; end of $dir.configure.log:
$(tail -n 15 "$dir.configure.log")"
}

# update_gmo DIR: what "make" in tool/mlconfig runs in po.
update_gmo() {
  make -C "$1/tool/mlconfig/po" update-gmo > "$1.make.log" 2>&1
}

# normal
copy_tree "$TMP/normal"
run_configure "$TMP/normal"
[ -f "$TMP/normal/tool/mlconfig/Makefile" ] ||
  skip "configure didn't set up mlconfig (GTK+ development files missing?)"
po=$TMP/normal/tool/mlconfig/po/Makefile
if [ -f "$po" ] && ! grep -q '^XGETTEXT = :' "$po" && command -v msgmerge > /dev/null; then
  update_gmo "$TMP/normal" || fail "normal: make update-gmo fails in tool/mlconfig/po:
$(tail -n 5 "$TMP/normal.make.log")"
  log "normal: tool/mlconfig/po set up, make update-gmo works"
else
  log "normal: no NLS here (libintl.h or gettext tools not found), nothing to compare"
fi

# no libintl
copy_tree "$TMP/nointl"
run_configure "$TMP/nointl" ac_cv_header_libintl_h=no
[ -f "$TMP/nointl/tool/mlconfig/Makefile" ] || fail "no libintl: mlconfig isn't set up any more"
if [ -f "$TMP/nointl/tool/mlconfig/po/Makefile" ]; then
  update_gmo "$TMP/nointl" || fail "no libintl: make fails in tool/mlconfig/po:
$(tail -n 5 "$TMP/nointl.make.log")"
  log "no libintl: tool/mlconfig/po set up, make update-gmo works"
else
  log "no libintl: tool/mlconfig/po not set up, mlconfig built without translations"
fi

pass "configure and make work with and without libintl.h"

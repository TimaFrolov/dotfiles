{ combinators, lib }:
var: separator:
let
  runtime-var = "RUNTIME_READONLY_${var}";
in
assert lib.isValidPosixName var;
with combinators;
include-once "readonly-paths-from-var-${var}" (compose [
  (add-runtime ''
    ${runtime-var}=()
    IFS=${lib.escapeShellArg separator} read -ra DIRS <<< "''${${var}-}"
    if ((''${#DIRS[@]})); then
      while IFS= read -r -d ''' P; do
        ${runtime-var}+=(--ro-bind "$P" "$P")
      done < <(realpath -eszq -- "''${DIRS[@]}")
    fi
  '')
  (unsafe-add-raw-args ''"''${${runtime-var}[@]}"'')
])
